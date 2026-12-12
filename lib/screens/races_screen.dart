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
import '../widgets/forui_components.dart';

class RacesScreen extends StatefulWidget {
  const RacesScreen({super.key});

  @override
  State<RacesScreen> createState() => _RacesScreenState();
}

class _RacesScreenState extends State<RacesScreen> {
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
    final activeRegion =
        options.contains(_selectedRegion) ? _selectedRegion : '전체';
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
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _RaceDetailScreen(
          race: race,
          avgRating: avg,
          reviewCount: count,
          initialUserRating: _userRatings[race.id] ?? 5.0,
          isFavorite: _favoriteIds.contains(race.id),
          onToggleFavorite: () => _toggleFavorite(race.id),
          onSaveRating: (rating) => _saveUserRating(race.id, rating),
          onOpenWebsite: () => _openOfficialWebsite(race),
        ),
      ),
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
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? FColors.textPrimary : FColors.textSecondary,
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
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: FColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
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
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
          child: FCardBox(
            padding: const EdgeInsets.all(10),
            borderRadius: 16,
            child: Row(
              children: [
                Material(
                  color: _onlyFavorites
                      ? const Color(0xFFFFF8E6)
                      : FColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () =>
                        setState(() => _onlyFavorites = !_onlyFavorites),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 46,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.star_rounded,
                              color: _onlyFavorites
                                  ? const Color(0xFFF59E0B)
                                  : FColors.textMuted,
                              size: 18,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '관심',
                              style: TextStyle(
                                color: _onlyFavorites
                                    ? const Color(0xFFB45309)
                                    : FColors.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                const SizedBox(width: 8),
                Material(
                  color: FColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: _isSyncing ? null : _refreshRaces,
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Center(
                        child: _isSyncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: FColors.primary,
                                ),
                              )
                            : const Icon(
                                Icons.refresh_rounded,
                                color: FColors.textPrimary,
                                size: 20,
                              ),
                      ),
                    ),
                  ),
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
                    style: TextStyle(
                      color: FColors.textSecondary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 108),
                  itemCount: months.length,
                  itemBuilder: (context, mIdx) {
                    final month = months[mIdx];
                    final monthRaces = byMonth[month]!;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FSectionHeader(
                            title: '$month월',
                            trailing: FBadgePill(
                              label: '${monthRaces.length}개',
                              backgroundColor: FColors.surfaceSubtle,
                              textColor: FColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          FTileGroup(
                            borderRadius: 18,
                            children: monthRaces.map((race) {
                              final isFav = _favoriteIds.contains(race.id);
                              final (avg, count) = _effectiveRating(race);
                              return InkWell(
                                onTap: () => _openRaceDetail(race),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    12,
                                    14,
                                    12,
                                  ),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        onPressed: () =>
                                            _toggleFavorite(race.id),
                                        icon: Icon(
                                          Icons.star_rounded,
                                          color: isFav
                                              ? const Color(0xFFF59E0B)
                                              : const Color(0xFFD1D5DB),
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
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: FColors.textPrimary,
                                                letterSpacing: -0.2,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${race.dateText}  ·  ${race.distances}  ·  ${race.region}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: FColors.textSecondary,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        width: 62,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 7,
                                          horizontal: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: FColors.surfaceTint,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Column(
                                          children: [
                                            Text(
                                              avg != null
                                                  ? avg.toStringAsFixed(1)
                                                  : '없음',
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w800,
                                                color: FColors.primary,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              '$count명',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: FColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _RaceDetailScreen extends StatefulWidget {
  final Race race;
  final double? avgRating;
  final int reviewCount;
  final double initialUserRating;
  final bool isFavorite;
  final Future<void> Function() onToggleFavorite;
  final Future<void> Function(double rating) onSaveRating;
  final Future<void> Function() onOpenWebsite;

  const _RaceDetailScreen({
    required this.race,
    required this.avgRating,
    required this.reviewCount,
    required this.initialUserRating,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onSaveRating,
    required this.onOpenWebsite,
  });

  @override
  State<_RaceDetailScreen> createState() => _RaceDetailScreenState();
}

class _RaceDetailScreenState extends State<_RaceDetailScreen> {
  late double _selectedRating;
  late bool _isFavorite;

  @override
  void initState() {
    super.initState();
    _selectedRating = widget.initialUserRating;
    _isFavorite = widget.isFavorite;
  }

  @override
  Widget build(BuildContext context) {
    final race = widget.race;
    final hasUrl = race.url.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: FColors.canvas,
      appBar: AppBar(
        backgroundColor: FColors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          '대회 상세',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: FColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () async {
              setState(() => _isFavorite = !_isFavorite);
              await widget.onToggleFavorite();
            },
            icon: Icon(
              Icons.star_rounded,
              color: _isFavorite
                  ? const Color(0xFFF59E0B)
                  : FColors.textMuted,
              size: 26,
            ),
            tooltip: '관심 대회',
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FCardBox(
                padding: const EdgeInsets.all(18),
                borderRadius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: FColors.surfaceTint,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.emoji_events_rounded,
                            color: FColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                race.title,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: FColors.textPrimary,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${race.isOverseas ? '해외 대회' : '국내 대회'} · ${race.region}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: FColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FBadgePill(
                          label: widget.avgRating != null
                              ? '★ ${widget.avgRating!.toStringAsFixed(1)} (${widget.reviewCount})'
                              : '평점 없음',
                          backgroundColor: FColors.surfaceTint,
                          textColor: FColors.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: FColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '대회 일정',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: FColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  race.dateText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: FColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: FColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  race.isOverseas ? '개최 국가' : '개최 지역',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: FColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  race.region,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: FColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: FColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '참가 종목',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: FColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            race.distances,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: FColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: TextButton.icon(
                        onPressed: widget.onOpenWebsite,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(
                          hasUrl
                              ? (race.isOverseas
                                  ? '마라톤GO 상세 보기'
                                  : '공식 홈페이지 바로가기')
                              : '공식 홈페이지 바로가기 (주소 미수집)',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: hasUrl
                              ? FColors.surfaceTint
                              : FColors.surfaceSubtle,
                          foregroundColor:
                              hasUrl ? FColors.primary : FColors.textMuted,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (race.description.isNotEmpty) ...[
                const SizedBox(height: 14),
                FCardBox(
                  padding: const EdgeInsets.all(18),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FSectionHeader(title: '대회 소개'),
                      const SizedBox(height: 10),
                      Text(
                        race.description,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: FColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FCardBox(
                padding: const EdgeInsets.all(18),
                borderRadius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FSectionHeader(
                      title: '내 평점 남기기',
                      trailing: FBadgePill(
                        label: '${_selectedRating.toStringAsFixed(1)}점',
                        backgroundColor: FColors.surfaceTint,
                        textColor: FColors.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: FColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(5, (i) {
                          final starVal = (i + 1).toDouble();
                          final active = starVal <= _selectedRating;
                          return IconButton(
                            onPressed: () {
                              setState(() => _selectedRating = starVal);
                            },
                            icon: Icon(
                              active
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: active
                                  ? const Color(0xFFF59E0B)
                                  : FColors.textMuted,
                              size: 34,
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () async {
                          await widget.onSaveRating(_selectedRating);
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('평점이 저장되었습니다.'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          '평점 저장',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
