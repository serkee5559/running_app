import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/races_data.dart';
import '../models/race.dart';
import '../services/race_repository.dart';
import '../services/firebase_rating_service.dart';
import '../services/firebase_run_service.dart';
import '../widgets/common_widgets.dart';

class RacesScreen extends StatefulWidget {
  const RacesScreen({super.key});

  @override
  State<RacesScreen> createState() => _RacesScreenState();
}

class _RacesScreenState extends State<RacesScreen> {
  static const Color _purpleDark = Color(0xFF5B5CE6);
  static const Color _purpleLight = Color(0xFF7C3AED);
  static const Color _badgeBg = Color(0xFFEEF0FF);
  static const Color _titlePurple = Color(0xFF181A2A);
  static const String _favPrefKey = 'favorite_races_v1';
  static const String _ratingPrefKey = 'user_race_ratings_v1';

  bool _isOverseasTab = false;
  bool _onlyFavorites = false;
  String _selectedRegion = '전체';
  String _sortBy = '월별';

  final RaceRepository _repository = RaceRepository();
  final FirebaseRatingService _ratingService = FirebaseRatingService();
  List<Race> _races = kInitialRaces;
  List<Race> _overseasRaces = [];
  bool _isSyncing = false;
  Set<String> _favoriteIds = {};
  Map<String, double> _userRatings = {};
  Map<String, RaceRatingStat> _firebaseStats = {};

  static const List<String> _sortOptions = ['평점', '월별', '이름순'];

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _loadInitialRaces();
  }

  Future<void> _loadInitialRaces() async {
    final cachedDomestic = await _repository.loadCachedOrInitial();
    final cachedOverseas = await _repository.loadCachedOrInitialOverseas();
    if (mounted) {
      setState(() {
        _races = cachedDomestic;
        _overseasRaces = cachedOverseas;
      });
    }
    final results = await Future.wait([
      _repository.syncRemoteRaces(),
      _repository.syncOverseasRaces(),
      _ratingService.fetchAllRatingStats(),
    ]);
    final (remoteDomestic, syncedDomestic) = results[0] as (List<Race>, bool);
    final (remoteOverseas, syncedOverseas) = results[1] as (List<Race>, bool);
    final stats = results[2] as Map<String, RaceRatingStat>;
    if (mounted) {
      setState(() {
        if (syncedDomestic) _races = remoteDomestic;
        if (syncedOverseas || remoteOverseas.isNotEmpty) {
          _overseasRaces = remoteOverseas;
        }
        if (stats.isNotEmpty) _firebaseStats = stats;
      });
    }
  }

  Future<void> _refreshRaces() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    final results = await Future.wait([
      _repository.syncRemoteRaces(),
      _repository.syncOverseasRaces(),
      _ratingService.fetchAllRatingStats(),
    ]);
    final (remoteDomestic, syncedDomestic) = results[0] as (List<Race>, bool);
    final (remoteOverseas, syncedOverseas) = results[1] as (List<Race>, bool);
    final stats = results[2] as Map<String, RaceRatingStat>;
    if (!mounted) return;
    setState(() {
      _races = remoteDomestic;
      _overseasRaces = remoteOverseas;
      if (stats.isNotEmpty) _firebaseStats = stats;
      _isSyncing = false;
      _onlyFavorites = false;
      _selectedRegion = '전체';
      _sortBy = '월별';
    });
    final synced = _isOverseasTab ? syncedOverseas : syncedDomestic;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          synced
              ? (_isOverseasTab
                  ? '최신 해외 대회 일정을 스크래핑했습니다.'
                  : '최신 국내 대회 정보를 동기화했습니다.')
              : '네트워크 연결을 확인해 주세요. 저장된 목록을 표시합니다.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final favs = prefs.getStringList(_favPrefKey) ?? [];
    final ratingsRaw = prefs.getString(_ratingPrefKey);
    Map<String, double> ratings = {};
    if (ratingsRaw != null && ratingsRaw.isNotEmpty) {
      final decoded = jsonDecode(ratingsRaw) as Map<String, dynamic>;
      ratings = decoded.map((k, v) => MapEntry(k, (v as num).toDouble()));
    }
    if (mounted) {
      setState(() {
        _favoriteIds = favs.toSet();
        _userRatings = ratings;
      });
    }
  }

  Future<void> _toggleFavorite(String raceId) async {
    bool added = false;
    setState(() {
      if (_favoriteIds.contains(raceId)) {
        _favoriteIds.remove(raceId);
      } else {
        _favoriteIds.add(raceId);
        added = true;
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favPrefKey, _favoriteIds.toList());
    if (added) {
      FirebaseUserService.logAppUsage(
        type: 'race_favorite',
        target: raceId,
        counterField: 'favoriteRaceCount',
      );
    }
  }

  Future<void> _saveUserRating(String raceId, double rating) async {
    setState(() {
      _userRatings[raceId] = rating;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ratingPrefKey, jsonEncode(_userRatings));

    FirebaseUserService.logAppUsage(
      type: 'race_rating',
      target: raceId,
      metadata: {'rating': rating},
    );

    final ok = await _ratingService.submitRating(raceId, rating);
    if (ok) {
      final stats = await _ratingService.fetchAllRatingStats();
      if (mounted && stats.isNotEmpty) {
        setState(() => _firebaseStats = stats);
      }
    }
  }

  (double?, int) _effectiveRating(Race race) {
    final sb = _firebaseStats[race.id];
    if (sb != null) {
      return (sb.avgRating, sb.reviewCount);
    }
    final userRating = _userRatings[race.id];
    if (userRating == null) {
      return (race.rating, race.reviewCount);
    }
    final baseCount = race.reviewCount;
    final baseTotal = (race.rating ?? 0) * baseCount;
    final newCount = baseCount + 1;
    final newAvg = (baseTotal + userRating) / newCount;
    return (newAvg, newCount);
  }

  List<String> get _regionOptions {
    if (!_isOverseasTab) return kRaceRegions;
    final countries = _overseasRaces
        .map((r) => r.region)
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['전체', ...countries];
  }

  List<Race> get _filteredRaces {
    final source = _isOverseasTab ? _overseasRaces : _races;
    final options = _regionOptions;
    final activeRegion = options.contains(_selectedRegion) ? _selectedRegion : '전체';
    final list = source.where((r) {
      if (_onlyFavorites && !_favoriteIds.contains(r.id)) return false;
      if (activeRegion != '전체' && r.region != activeRegion) return false;
      return true;
    }).toList();

    if (_sortBy == '평점') {
      list.sort((a, b) {
        final monthCmp = a.month.compareTo(b.month);
        if (monthCmp != 0) return monthCmp;
        final ra = _effectiveRating(a).$1 ?? -1;
        final rb = _effectiveRating(b).$1 ?? -1;
        return rb.compareTo(ra);
      });
    } else if (_sortBy == '이름순') {
      list.sort((a, b) => a.title.compareTo(b.title));
    } else {
      list.sort((a, b) => a.month.compareTo(b.month));
    }
    return list;
  }

  Future<void> _openOfficialWebsite(Race race) async {
    final target = race.url.trim();
    if (target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('해당 대회의 공식 홈페이지 주소가 아직 수집되지 않았습니다.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(target);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('웹페이지를 열 수 없습니다.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _openRaceDetail(Race race) {
    FirebaseUserService.logAppUsage(
      type: 'race_view',
      target: race.id,
      counterField: 'raceViewCount',
      metadata: {'title': race.title},
    );
    final (avg, count) = _effectiveRating(race);
    double selectedRating = _userRatings[race.id] ?? 5.0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          race.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: _titlePurple,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _badgeBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          avg != null
                              ? '★ ${avg.toStringAsFixed(1)} ($count명)'
                              : '평점 없음',
                          style: const TextStyle(
                            color: _purpleDark,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '일정: ${race.dateText}  |  ${race.isOverseas ? '국가' : '지역'}: ${race.region}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF555555),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '종목: ${race.distances}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF666666),
                    ),
                  ),
                  if (race.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      race.description,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () => _openOfficialWebsite(race),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(
                        race.url.trim().isNotEmpty
                            ? (race.isOverseas
                                ? '마라톤GO 상세 보기'
                                : '공식 홈페이지 바로가기')
                            : '공식 홈페이지 바로가기 (주소 미수집)',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: race.url.trim().isNotEmpty
                            ? _purpleDark
                            : const Color(0xFF888888),
                        side: BorderSide(
                          color: race.url.trim().isNotEmpty
                              ? _purpleDark
                              : const Color(0xFFCCCCCC),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '내 평점 남기기',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: List.generate(5, (i) {
                      final starVal = (i + 1).toDouble();
                      return IconButton(
                        onPressed: () {
                          setModalState(() => selectedRating = starVal);
                        },
                        icon: Icon(
                          starVal <= selectedRating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: _purpleDark,
                          size: 32,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () {
                        _saveUserRating(race.id, selectedRating);
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _purpleDark,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '평점 저장',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildScopeTab({required String label, required bool isOverseas}) {
    final selected = _isOverseasTab == isOverseas;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_isOverseasTab != isOverseas) {
            setState(() {
              _isOverseasTab = isOverseas;
              _selectedRegion = '전체';
            });
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(
                    colors: [_purpleDark, _purpleLight],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  )
                : null,
            color: selected ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF5A6A7E),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final races = _filteredRaces;
    final regionOptions = _regionOptions;
    final activeRegion =
        regionOptions.contains(_selectedRegion) ? _selectedRegion : '전체';

    // Group by month when sorted by month or rating
    final Map<int, List<Race>> byMonth = {};
    for (final r in races) {
      byMonth.putIfAbsent(r.month, () => []).add(r);
    }
    final months = byMonth.keys.toList()..sort();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF0F7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFECEEF6)),
            ),
            child: Row(
              children: [
                _buildScopeTab(label: '국내 대회', isOverseas: false),
                _buildScopeTab(label: '해외 대회', isOverseas: true),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_purpleDark, _purpleLight],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: _purpleDark.withOpacity(0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                InkWell(
                  onTap: () => setState(() => _onlyFavorites = !_onlyFavorites),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.star,
                          color: _onlyFavorites
                              ? const Color(0xFFFFE066)
                              : Colors.white.withOpacity(0.7),
                          size: 26,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '나의 대회',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StyledDropdown<String>(
                    label: _isOverseasTab ? '국가' : '지역',
                    value: activeRegion,
                    items: regionOptions
                        .map((reg) => DropdownMenuItem(
                              value: reg,
                              child: Text(
                                reg,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedRegion = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StyledDropdown<String>(
                    label: '정렬',
                    value: _sortBy,
                    items: _sortOptions
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(s),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _sortBy = v);
                    },
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: _isSyncing ? null : _refreshRaces,
                  icon: _isSyncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.refresh, color: Colors.white),
                  tooltip: '최신 대회 동기화',
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: races.isEmpty
              ? const Center(
                  child: Text(
                    '조건에 맞는 대회가 없습니다.',
                    style: TextStyle(color: Color(0xFF777777), fontSize: 15),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
                  itemCount: months.length,
                  itemBuilder: (context, mIdx) {
                    final month = months[mIdx];
                    final monthRaces = byMonth[month]!;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 8),
                          child: Text(
                            '$month월',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1A1A1A),
                            ),
                          ),
                        ),
                        const Divider(height: 1, color: Color(0xFFE1EAF2)),
                        ...monthRaces.map((race) {
                          final isFav = _favoriteIds.contains(race.id);
                          final (avg, count) = _effectiveRating(race);
                          return InkWell(
                            onTap: () => _openRaceDetail(race),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: Color(0xFFE9F0F6),
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    onPressed: () => _toggleFavorite(race.id),
                                    icon: Icon(
                                      Icons.star,
                                      color: isFav
                                          ? const Color(0xFFF5B400)
                                          : const Color(0xFFB8C9D9),
                                      size: 24,
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          race.title,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: _titlePurple,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${race.distances}  |  ${race.region}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: Color(0xFF5A6A7E),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 66,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _badgeBg,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          avg != null
                                              ? avg.toStringAsFixed(1)
                                              : '없음',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF5B5CE6),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$count명 참여',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Color(0xFF5A6A7E),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
