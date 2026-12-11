import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firebase_run_service.dart';
import '../services/health_sync_service.dart';
import '../services/kakao_auth_service.dart';

class RunRecord {
  final String id;
  final String dateLabel;
  final String title;
  final double distanceKm;
  final int durationSeconds;
  final String source; // 'Garmin', 'Apple Health', 'Health Connect', '직접 입력'

  const RunRecord({
    required this.id,
    required this.dateLabel,
    required this.title,
    required this.distanceKm,
    required this.durationSeconds,
    required this.source,
  });

  String get paceFormatted {
    if (distanceKm <= 0 || durationSeconds <= 0) return "--'--\"";
    final secPerKm = (durationSeconds / distanceKm).round();
    final m = secPerKm ~/ 60;
    final s = secPerKm % 60;
    return "${m.toString().padLeft(2, '0')}'${s.toString().padLeft(2, '0')}\"";
  }

  String get durationFormatted {
    final h = durationSeconds ~/ 3600;
    final m = (durationSeconds % 3600) ~/ 60;
    final s = durationSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dateLabel': dateLabel,
        'title': title,
        'distanceKm': distanceKm,
        'durationSeconds': durationSeconds,
        'source': source,
      };

  factory RunRecord.fromJson(Map<String, dynamic> json) => RunRecord(
        id: json['id'] as String,
        dateLabel: json['dateLabel'] as String,
        title: json['title'] as String,
        distanceKm: (json['distanceKm'] as num).toDouble(),
        durationSeconds: json['durationSeconds'] as int,
        source: json['source'] as String? ?? '직접 입력',
      );
}

class MyRunScreen extends StatefulWidget {
  const MyRunScreen({super.key});

  @override
  State<MyRunScreen> createState() => _MyRunScreenState();
}

class _MyRunScreenState extends State<MyRunScreen> {
  static const Color _tealPrimary = Color(0xFF5B5CE6);
  static const String _recordsKey = 'my_run_records_v1';

  final KakaoAuthService _kakaoAuth = KakaoAuthService();
  final FirebaseRunService _firebaseRuns = FirebaseRunService();

  KakaoUserProfile? _profile;
  List<RunRecord> _records = [];
  late final PageController _monthPageController;
  int _dragStartMonthPage = 0;
  double _dragAccumulatedDx = 0.0;
  double _trackpadAccumulatedDx = 0.0;
  DateTime _trackpadSwipeUnlockAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _isCalendarMode = false;
  int? _selectedDay;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _monthPageController = PageController(initialPage: 0);
    _loadState();
  }

  @override
  void dispose() {
    _monthPageController.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedProfile = await _kakaoAuth.getSavedProfile();
    final raw = prefs.getString(_recordsKey);
    List<RunRecord> loaded = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        loaded = decoded
            .map((e) => RunRecord.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }
    loaded = HealthSyncService.deduplicateRunsByPriority(loaded);
    if (mounted) {
      setState(() {
        _profile = savedProfile;
        _records = loaded;
      });
      if (savedProfile != null) {
        final remoteRuns =
            await _firebaseRuns.fetchUserRuns(savedProfile.userId);
        if (mounted && remoteRuns.isNotEmpty) {
          final mergedMap = <String, RunRecord>{
            for (final r in loaded) r.id: r,
          };
          for (final remote in remoteRuns) {
            final local = mergedMap[remote.id];
            if (local == null) {
              mergedMap[remote.id] = remote;
            } else if ((remote.source == 'Apple Health' ||
                    remote.source == 'Health Connect') &&
                local.source != 'Apple Health' &&
                local.source != 'Health Connect') {
              // 로컬에 더 구체적인 출처(Garmin/Strava 등)가 있으면 유지
              mergedMap[remote.id] = local;
            } else {
              mergedMap[remote.id] = remote;
            }
          }
          final merged = HealthSyncService.deduplicateRunsByPriority(
            mergedMap.values.toList(),
          );
          final keptIds = merged.map((r) => r.id).toSet();
          setState(() => _records = merged);
          await _saveRecords();
          for (final remote in remoteRuns) {
            if (remote.id.startsWith('health_') &&
                !keptIds.contains(remote.id)) {
              _firebaseRuns.deleteRun(savedProfile.userId, remote.id);
            }
          }
        }
      }
    }
  }

  Future<void> _saveRecords() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _recordsKey,
      jsonEncode(_records.map((e) => e.toJson()).toList()),
    );
  }

  void _openAddRecordDialog() {
    final titleCtrl = TextEditingController(text: '아침 조깅');
    final distCtrl = TextEditingController(text: '10.0');
    final minCtrl = TextEditingController(text: '50');
    final secCtrl = TextEditingController(text: '00');
    String selectedSource = '직접 입력';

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
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '러닝 기록 추가',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: '운동 이름',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: distCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: '거리 (km)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '분',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: secCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '초',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      const sources = [
                        (value: '직접 입력', label: '직접 입력'),
                        (value: 'Apple Health', label: 'Apple 건강'),
                        (value: 'Health Connect', label: 'Android 헬스 커넥트'),
                      ];
                      showModalBottomSheet<void>(
                        context: ctx,
                        backgroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(22),
                          ),
                        ),
                        builder: (sheetCtx) {
                          return SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: Container(
                                      width: 40,
                                      height: 4,
                                      margin: const EdgeInsets.only(bottom: 14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDADFE5),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 6),
                                    child: Text(
                                      '출처 선택',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF181A2A),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ...sources.map((s) {
                                    final isSelected = s.value == selectedSource;
                                    return Material(
                                      color: isSelected
                                          ? const Color(0xFFEEF0FF)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: () {
                                          Navigator.pop(sheetCtx);
                                          setModalState(() => selectedSource = s.value);
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 13,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  s.label,
                                                  style: TextStyle(
                                                    fontSize: 15.5,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                    color: isSelected
                                                        ? _tealPrimary
                                                        : const Color(0xFF181A2A),
                                                  ),
                                                ),
                                              ),
                                              if (isSelected)
                                                const Icon(
                                                  Icons.check_rounded,
                                                  color: _tealPrimary,
                                                  size: 20,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: '출처',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(
                          Icons.expand_more_rounded,
                          color: _tealPrimary,
                        ),
                      ),
                      child: Text(
                        selectedSource == 'Apple Health'
                            ? 'Apple 건강'
                            : selectedSource == 'Health Connect'
                                ? 'Android 헬스 커넥트'
                                : '직접 입력',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () {
                        final dist = double.tryParse(distCtrl.text.trim()) ?? 0;
                        final mins = int.tryParse(minCtrl.text.trim()) ?? 0;
                        final secs = int.tryParse(secCtrl.text.trim()) ?? 0;
                        final totalSec = mins * 60 + secs;
                        if (dist <= 0 || totalSec <= 0) return;

                        final now = DateTime.now();
                        final record = RunRecord(
                          id: now.millisecondsSinceEpoch.toString(),
                          dateLabel: '${now.month}월 ${now.day}일',
                          title: titleCtrl.text.trim().isEmpty
                              ? '러닝'
                              : titleCtrl.text.trim(),
                          distanceKm: dist,
                          durationSeconds: totalSec,
                          source: selectedSource,
                        );
                        setState(() {
                          _records.insert(0, record);
                        });
                        _saveRecords();
                        if (_profile != null) {
                          _firebaseRuns.saveRun(_profile!.userId, record);
                          FirebaseUserService.logAppUsage(
                            type: 'run_add',
                            target: record.id,
                            counterField: 'runAddCount',
                            metadata: {
                              'distanceKm': record.distanceKm,
                              'durationSeconds': record.durationSeconds,
                              'source': record.source,
                            },
                          );
                        }
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _tealPrimary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '기록 저장',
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

  String _formatDateTimeDetail(RunRecord r) {
    int? ms;
    if (r.id.startsWith('health_')) {
      final parts = r.id.split('_');
      if (parts.length >= 2) {
        ms = int.tryParse(parts[1]);
      }
    } else {
      ms = int.tryParse(r.id);
    }
    if (ms == null || ms <= 0) return r.dateLabel;
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final wd = weekdays[dt.weekday - 1];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')} ($wd) $hh:$mm';
  }

  List<RunSplit> _buildEstimatedSplits(RunRecord r) {
    final List<RunSplit> splits = [];
    if (r.distanceKm <= 0 || r.durationSeconds <= 0) return splits;

    final secPerKm = (r.durationSeconds / r.distanceKm).round();
    final fullKm = r.distanceKm.floor();
    final maxFull = fullKm > 50 ? 50 : fullKm;
    int cumulativeSec = 0;
    for (int km = 1; km <= maxFull; km++) {
      cumulativeSec += secPerKm;
      splits.add(
        RunSplit(
          index: km,
          distanceKm: 1.0,
          durationSeconds: secPerKm,
          paceSecPerKm: secPerKm,
          arrivalSeconds: cumulativeSec,
        ),
      );
    }
    final remKm = r.distanceKm - fullKm;
    if (remKm >= 0.05) {
      final remSec = (secPerKm * remKm).round();
      cumulativeSec += remSec;
      splits.add(
        RunSplit(
          index: fullKm + 1,
          distanceKm: double.parse(remKm.toStringAsFixed(2)),
          durationSeconds: remSec,
          paceSecPerKm: secPerKm,
          arrivalSeconds:
              r.durationSeconds > 0 ? r.durationSeconds : cumulativeSec,
        ),
      );
    }
    return splits;
  }

  void _openRecordDetail(RunRecord r) {
    final avgSpeedKmh = (r.distanceKm > 0 && r.durationSeconds > 0)
        ? (r.distanceKm / (r.durationSeconds / 3600.0))
        : 0.0;
    final estimatedSplits = _buildEstimatedSplits(r);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return _RunDetailSheet(
          record: r,
          dateTimeText: _formatDateTimeDetail(r),
          avgSpeedKmh: avgSpeedKmh,
          initialSplits: estimatedSplits,
          onDelete: () async {
            setState(() {
              _records.removeWhere((item) => item.id == r.id);
            });
            await _saveRecords();
            if (_profile != null) {
              await _firebaseRuns.deleteRun(_profile!.userId, r.id);
            }
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
        );
      },
    );
  }

  DateTime? _extractRecordDate(RunRecord r) {
    int? ms;
    if (r.id.startsWith('health_')) {
      final parts = r.id.split('_');
      if (parts.length >= 2) {
        ms = int.tryParse(parts[1]);
      }
    } else {
      ms = int.tryParse(r.id);
    }
    if (ms != null && ms > 0) {
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    final match = RegExp(r'(\d+)월\s*(\d+)일').firstMatch(r.dateLabel);
    if (match != null) {
      final m = int.tryParse(match.group(1) ?? '');
      final d = int.tryParse(match.group(2) ?? '');
      if (m != null && d != null) {
        return DateTime(DateTime.now().year, m, d);
      }
    }
    return null;
  }

  Future<void> _refreshRecords() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await _loadState();
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  DateTime _monthForPage(int pageIndex) {
    final now = DateTime.now();
    return DateTime(now.year, now.month - pageIndex);
  }

  int _pageForMonth(DateTime month) {
    final now = DateTime.now();
    final diff = (now.year - month.year) * 12 + (now.month - month.month);
    return diff < 0 ? 0 : diff;
  }

  int _totalMonthPages() {
    final now = DateTime.now();
    int maxOffset = 23;
    for (final r in _records) {
      final dt = _extractRecordDate(r);
      if (dt != null) {
        final diff = (now.year - dt.year) * 12 + (now.month - dt.month);
        if (diff > maxOffset) maxOffset = diff;
      }
    }
    final selectedDiff = (now.year - _selectedMonth.year) * 12 +
        (now.month - _selectedMonth.month);
    if (selectedDiff > maxOffset) maxOffset = selectedDiff;
    return maxOffset + 1;
  }

  void _toggleDayFilter(int day) {
    setState(() {
      _selectedDay = (_selectedDay == day) ? null : day;
    });
  }

  String _formatGroupDateHeader(RunRecord r) {
    final dt = _extractRecordDate(r);
    if (dt == null) return r.dateLabel;
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final wd = weekdays[dt.weekday - 1];
    return '${dt.month}월 ${dt.day}일 ($wd)';
  }

  List<DateTime> _availableMonths() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final set = <String, DateTime>{
      '${currentMonth.year}-${currentMonth.month}': currentMonth,
      '${_selectedMonth.year}-${_selectedMonth.month}': DateTime(
        _selectedMonth.year,
        _selectedMonth.month,
      ),
    };
    for (final r in _records) {
      final dt = _extractRecordDate(r);
      if (dt != null) {
        final key = '${dt.year}-${dt.month}';
        set[key] = DateTime(dt.year, dt.month);
      }
    }
    final list = set.values.toList()
      ..sort((a, b) => b.compareTo(a));
    return list;
  }

  String _formatTotalDuration(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final months = _availableMonths();
    final activeMonth = months.any(
      (m) => m.year == _selectedMonth.year && m.month == _selectedMonth.month,
    )
        ? _selectedMonth
        : months.first;

    final monthRecords = _records.where((r) {
      final dt = _extractRecordDate(r);
      return dt != null &&
          dt.year == activeMonth.year &&
          dt.month == activeMonth.month;
    }).toList();



    final filteredRecords = _selectedDay == null
        ? monthRecords
        : monthRecords.where((r) {
            final dt = _extractRecordDate(r);
            return dt != null && dt.day == _selectedDay;
          }).toList();

    final Map<String, ({String header, List<RunRecord> items})> groupedMap = {};
    for (final r in filteredRecords) {
      final dt = _extractRecordDate(r);
      final key = dt != null
          ? '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'
          : r.dateLabel;
      groupedMap.putIfAbsent(
        key,
        () => (header: _formatGroupDateHeader(r), items: <RunRecord>[]),
      );
      groupedMap[key]!.items.add(r);
    }
    final dateGroups = groupedMap.values.toList();

    return RefreshIndicator(
      color: _tealPrimary,
      onRefresh: _refreshRecords,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context)
                    .scale(1.0)
                    .clamp(1.0, 1.35);
                final cardInnerWidth =
                    (constraints.maxWidth - 38).clamp(200.0, 800.0);
                final cellWidth = (cardInnerWidth - 36) / 7;
                final cellHeight = cellWidth / 0.92;
                final calendarGridHeight = 6 * cellHeight + 5 * 6;
                final baseHeaderAndStats = 266.0 * textScale;
                final chartSectionHeight = _isCalendarMode
                    ? (26.0 * textScale + calendarGridHeight + 10.0)
                    : (150.0 + 6.0 + 18.0 * textScale + 8.0);
                final pageViewHeight = baseHeaderAndStats + chartSectionHeight;

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  height: pageViewHeight,
                  child: Listener(
                    onPointerSignal: (event) {
                      if (event is PointerScrollEvent &&
                          event.scrollDelta.dx.abs() >
                              event.scrollDelta.dy.abs()) {
                        final now = DateTime.now();
                        if (now.isBefore(_trackpadSwipeUnlockAt)) {
                          // 같은 관성 스와이프 버스트 동안은 추가 이동 차단
                          _trackpadSwipeUnlockAt =
                              now.add(const Duration(milliseconds: 260));
                          return;
                        }
                        _trackpadAccumulatedDx += event.scrollDelta.dx;
                        if (_trackpadAccumulatedDx.abs() < 16.0) return;

                        final currentPage = _pageForMonth(_selectedMonth);
                        final deltaPage =
                            _trackpadAccumulatedDx < 0 ? 1 : -1;
                        final targetPage = (currentPage + deltaPage)
                            .clamp(0, _totalMonthPages() - 1);
                        _trackpadAccumulatedDx = 0.0;
                        _trackpadSwipeUnlockAt =
                            now.add(const Duration(milliseconds: 420));

                        if (targetPage != currentPage &&
                            _monthPageController.hasClients) {
                          _monthPageController.animateToPage(
                            targetPage,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                          );
                        }
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (_) {
                        _dragStartMonthPage = _monthPageController.hasClients
                            ? (_monthPageController.page?.round() ??
                                _pageForMonth(_selectedMonth))
                            : _pageForMonth(_selectedMonth);
                        _dragAccumulatedDx = 0.0;
                      },
                      onHorizontalDragUpdate: (details) {
                        if (!_monthPageController.hasClients) return;
                        final w = constraints.maxWidth;
                        if (w <= 0) return;
                        _dragAccumulatedDx += details.delta.dx;
                        final maxPage = _totalMonthPages() - 1;
                        final minPx = math.max(
                          0.0,
                          (_dragStartMonthPage - 1) * w,
                        );
                        final maxPx = math.min(
                          maxPage * w,
                          (_dragStartMonthPage + 1) * w,
                        );
                        final targetPx =
                            (_dragStartMonthPage * w + _dragAccumulatedDx)
                                .clamp(minPx, maxPx);
                        _monthPageController.jumpTo(targetPx);
                      },
                      onHorizontalDragEnd: (details) {
                        if (!_monthPageController.hasClients) return;
                        final w = constraints.maxWidth;
                        final vx = details.primaryVelocity ?? 0.0;
                        final maxPage = _totalMonthPages() - 1;
                        int targetPage = _dragStartMonthPage;
                        if (vx > 220 || _dragAccumulatedDx > w * 0.25) {
                          targetPage = _dragStartMonthPage + 1;
                        } else if (vx < -220 ||
                            _dragAccumulatedDx < -w * 0.25) {
                          targetPage = _dragStartMonthPage - 1;
                        }
                        targetPage = targetPage.clamp(0, maxPage);
                        _monthPageController.animateToPage(
                          targetPage,
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                        );
                      },
                      onHorizontalDragCancel: () {
                        if (!_monthPageController.hasClients) return;
                        _monthPageController.animateToPage(
                          _dragStartMonthPage.clamp(
                            0,
                            _totalMonthPages() - 1,
                          ),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                        );
                      },
                      child: PageView.builder(
                        controller: _monthPageController,
                        reverse: true,
                        physics: const NeverScrollableScrollPhysics(),
                        clipBehavior: Clip.none,
                        itemCount: _totalMonthPages(),
                        onPageChanged: (pageIndex) {
                          final nextMonth = _monthForPage(pageIndex);
                          setState(() {
                            _selectedMonth = nextMonth;
                            _selectedDay = null;
                          });
                        },
                        itemBuilder: (_, pageIndex) {
                          final pageMonth = _monthForPage(pageIndex);
                          return Align(
                            alignment: Alignment.topCenter,
                            child: _buildMonthlySummaryCard(
                              pageMonth,
                              months,
                              activeMonth,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _selectedDay == null
                        ? '${activeMonth.year}년 ${activeMonth.month}월 러닝 기록'
                        : '${activeMonth.month}월 $_selectedDay일 러닝 기록',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF181A2A),
                    ),
                  ),
                  if (_selectedDay != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => _selectedDay = null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF0FF),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '전체 보기',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _tealPrimary,
                              ),
                            ),
                            SizedBox(width: 3),
                            Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: _tealPrimary,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (dateGroups.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFECEEF6)),
                ),
                child: Center(
                  child: Text(
                    _selectedDay != null
                        ? '${activeMonth.month}월 $_selectedDay일에는 러닝 기록이 없습니다.'
                        : '이 달의 러닝 기록이 없습니다.\n우측 상단 설정에서 건강 앱을 연동하거나 [기록 추가]를 눌러보세요.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF888888),
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                ),
              )
            else
              ...dateGroups.map((group) {
                final groupDist = group.items.fold<double>(
                  0,
                  (sum, r) => sum + r.distanceKm,
                );
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFECEEF6)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            group.header,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF181A2A),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF0FF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${groupDist.toStringAsFixed(1)} km · ${group.items.length}건',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _tealPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 1, color: Color(0xFFF1F3F9)),
                      ...group.items.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final r = entry.value;
                        return Column(
                          children: [
                            if (idx > 0)
                              const Divider(height: 1, color: Color(0xFFF5F6FA)),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              onTap: () => _openRecordDetail(r),
                              leading: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEF0FF),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.directions_run,
                                  color: _tealPrimary,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                r.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                              subtitle: Text(
                                r.source,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${r.distanceKm.toStringAsFixed(1)} km',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      color: Color(0xFF181A2A),
                                    ),
                                  ),
                                  Text(
                                    '${r.durationFormatted} (${r.paceFormatted})',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlySummaryCard(
    DateTime cardMonth,
    List<DateTime> months,
    DateTime activeMonth,
  ) {
    final monthRecords = _records.where((r) {
      final dt = _extractRecordDate(r);
      return dt != null &&
          dt.year == cardMonth.year &&
          dt.month == cardMonth.month;
    }).toList();

    final totalDist =
        monthRecords.fold<double>(0, (sum, r) => sum + r.distanceKm);
    final totalSec =
        monthRecords.fold<int>(0, (sum, r) => sum + r.durationSeconds);
    final avgPace = (totalDist > 0 && totalSec > 0)
        ? RunRecord(
            id: '',
            dateLabel: '',
            title: '',
            distanceKm: totalDist,
            durationSeconds: totalSec,
            source: '',
          ).paceFormatted
        : "--'--\"";

    final daysInMonth =
        DateTime(cardMonth.year, cardMonth.month + 1, 0).day;
    final Map<int, double> dailyDistances = {};
    for (final r in monthRecords) {
      final dt = _extractRecordDate(r);
      if (dt != null) {
        dailyDistances[dt.day] = (dailyDistances[dt.day] ?? 0) + r.distanceKm;
      }
    }
    final activeDays = dailyDistances.values.where((v) => v > 0).length;
    final avgDailyKm = activeDays > 0 ? totalDist / activeDays : 0.0;
    final isActiveCard =
        cardMonth.year == activeMonth.year && cardMonth.month == activeMonth.month;
    final cardSelectedDay = isActiveCard ? _selectedDay : null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFECEEF6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(22),
                      ),
                    ),
                    builder: (sheetCtx) {
                      final maxHeight =
                          MediaQuery.of(sheetCtx).size.height * 0.5;
                      return SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 40,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDADFE5),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 6),
                                child: Text(
                                  '연/월 선택',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF181A2A),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: maxHeight),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: months.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 4),
                                  itemBuilder: (_, index) {
                                    final m = months[index];
                                    final isSelected =
                                        m.year == activeMonth.year &&
                                            m.month == activeMonth.month;
                                    return Material(
                                      color: isSelected
                                          ? const Color(0xFFEEF0FF)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: () {
                                          Navigator.pop(sheetCtx);
                                          final targetPage = _pageForMonth(m);
                                          setState(() {
                                            _selectedMonth = m;
                                            _selectedDay = null;
                                          });
                                          if (_monthPageController.hasClients) {
                                            _monthPageController.animateToPage(
                                              targetPage,
                                              duration: const Duration(
                                                milliseconds: 280,
                                              ),
                                              curve: Curves.easeOutCubic,
                                            );
                                          }
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 13,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${m.year}년 ${m.month}월',
                                                  style: TextStyle(
                                                    fontSize: 15.5,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                    color: isSelected
                                                        ? _tealPrimary
                                                        : const Color(
                                                            0xFF181A2A),
                                                  ),
                                                ),
                                              ),
                                              if (isSelected)
                                                const Icon(
                                                  Icons.check_rounded,
                                                  color: _tealPrimary,
                                                  size: 20,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F7FB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFECEEF6)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${cardMonth.year}년 ${cardMonth.month}월',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF181A2A),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.expand_more_rounded,
                        color: _tealPrimary,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: '새로고침',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _isRefreshing ? null : _refreshRecords,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F7FB),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFECEEF6),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: _isRefreshing
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _tealPrimary,
                                ),
                              )
                            : const Icon(
                                Icons.refresh_rounded,
                                size: 18,
                                color: _tealPrimary,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _openAddRecordDialog,
                    icon: const Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    label: const Text(
                      '기록 추가',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: _tealPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                totalDist.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.0,
                  height: 1.0,
                  color: Color(0xFF141B24),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'km',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _tealPrimary,
                ),
              ),
              const Spacer(),
              if (avgDailyKm > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0FF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '1회 평균 ${avgDailyKm.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5B5CE6),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _MonthlyStatCard(
                icon: Icons.directions_run_rounded,
                accentColor: _tealPrimary,
                value: '${monthRecords.length}회',
                label: '러닝 횟수',
              ),
              const SizedBox(width: 8),
              _MonthlyStatCard(
                icon: Icons.speed_rounded,
                accentColor: const Color(0xFF7C3AED),
                value: avgPace,
                label: '평균 페이스',
              ),
              const SizedBox(width: 8),
              _MonthlyStatCard(
                icon: Icons.timer_outlined,
                accentColor: const Color(0xFF10B981),
                value: _formatTotalDuration(totalSec),
                label: '누적 시간',
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _isCalendarMode ? '월간 출석 달력' : '일별 거리 추이',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF5C6672),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F7FB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFECEEF6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModeToggleChip(
                      label: '그래프',
                      icon: Icons.bar_chart_rounded,
                      selected: !_isCalendarMode,
                      onTap: () => setState(() => _isCalendarMode = false),
                    ),
                    _ModeToggleChip(
                      label: '달력',
                      icon: Icons.calendar_month_rounded,
                      selected: _isCalendarMode,
                      onTap: () => setState(() => _isCalendarMode = true),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isCalendarMode)
            _MonthlyRunCalendar(
              month: cardMonth,
              daysInMonth: daysInMonth,
              dailyDistances: dailyDistances,
              selectedDay: cardSelectedDay,
              onDayTap: _toggleDayFilter,
            )
          else
            _MonthlyRunBarChart(
              daysInMonth: daysInMonth,
              dailyDistances: dailyDistances,
              averageKm: avgDailyKm,
              selectedDay: cardSelectedDay,
              onDayTap: _toggleDayFilter,
            ),
        ],
      ),
    );
  }
}

class _MonthlyStatCard extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String value;
  final String label;

  const _MonthlyStatCard({
    required this.icon,
    required this.accentColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F9FC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE8EFF6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: accentColor),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7480),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF141B24),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeToggleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF5B5CE6) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: selected ? Colors.white : const Color(0xFF6B7280),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF6B7280),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyRunCalendar extends StatelessWidget {
  final DateTime month;
  final int daysInMonth;
  final Map<int, double> dailyDistances;
  final int? selectedDay;
  final ValueChanged<int> onDayTap;

  const _MonthlyRunCalendar({
    required this.month,
    required this.daysInMonth,
    required this.dailyDistances,
    required this.selectedDay,
    required this.onDayTap,
  });

  @override
  Widget build(BuildContext context) {
    const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
    final firstDay = DateTime(month.year, month.month, 1);
    final leadingEmpty = firstDay.weekday % 7;
    final totalCells = leadingEmpty + daysInMonth;
    final now = DateTime.now();

    return Column(
      children: [
        Row(
          children: weekdays.asMap().entries.map((entry) {
            final idx = entry.key;
            final label = entry.value;
            return Expanded(
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: idx == 0
                        ? const Color(0xFFEF4444)
                        : idx == 6
                            ? const Color(0xFF5B5CE6)
                            : const Color(0xFF8A94A0),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (_, index) {
            if (index < leadingEmpty) {
              return const SizedBox.shrink();
            }
            final day = index - leadingEmpty + 1;
            final km = dailyDistances[day] ?? 0.0;
            final hasRun = km > 0;
            final isSelected = selectedDay == day;
            final isToday = now.year == month.year &&
                now.month == month.month &&
                now.day == day;

            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onDayTap(day),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF5B5CE6)
                      : hasRun
                          ? const Color(0xFFEEF0FF)
                          : const Color(0xFFF9FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF5B5CE6)
                        : isToday
                            ? const Color(0xFF7C3AED)
                            : hasRun
                                ? const Color(0xFFD6DAFF)
                                : const Color(0xFFF1F3F9),
                    width: isToday && !isSelected ? 1.5 : 1.0,
                  ),
                ),
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: (hasRun || isSelected || isToday)
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : hasRun
                                ? const Color(0xFF181A2A)
                                : const Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (hasRun)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 10,
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF10B981),
                          ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              '${km.toStringAsFixed(0)}k',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF5B5CE6),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      const SizedBox(height: 11),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _MonthlyRunBarChart extends StatelessWidget {
  final int daysInMonth;
  final Map<int, double> dailyDistances;
  final double averageKm;
  final int? selectedDay;
  final ValueChanged<int> onDayTap;

  const _MonthlyRunBarChart({
    required this.daysInMonth,
    required this.dailyDistances,
    required this.averageKm,
    required this.selectedDay,
    required this.onDayTap,
  });

  @override
  Widget build(BuildContext context) {
    double maxDayKm = 0;
    for (final v in dailyDistances.values) {
      if (v > maxDayKm) maxDayKm = v;
    }

    int step;
    if (maxDayKm <= 12) {
      step = 5;
    } else if (maxDayKm <= 27) {
      step = 10;
    } else if (maxDayKm <= 42) {
      step = 15;
    } else {
      step = (((maxDayKm / 3).ceil() + 4) ~/ 5) * 5;
    }
    final maxY = (step * 3).toDouble();
    final xTicks = [1, 10, 20, daysInMonth];

    return Column(
      children: [
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 34,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${step * 3}k',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF8A94A0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${step * 2}k',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF8A94A0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${step}k',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF8A94A0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Text(
                      '0',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF8A94A0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) {
                        if (constraints.maxWidth <= 0) return;
                        final slotWidth = constraints.maxWidth / daysInMonth;
                        final tappedDay =
                            (details.localPosition.dx / slotWidth).floor() + 1;
                        onDayTap(tappedDay.clamp(1, daysInMonth));
                      },
                      child: CustomPaint(
                        painter: _MonthlyChartPainter(
                          daysInMonth: daysInMonth,
                          dailyDistances: dailyDistances,
                          maxY: maxY,
                          averageKm: averageKm,
                          selectedDay: selectedDay,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 42),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: xTicks
                .map(
                  (d) => Text(
                    '$d일',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF7B8591),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _MonthlyChartPainter extends CustomPainter {
  final int daysInMonth;
  final Map<int, double> dailyDistances;
  final double maxY;
  final double averageKm;
  final int? selectedDay;

  const _MonthlyChartPainter({
    required this.daysInMonth,
    required this.dailyDistances,
    required this.maxY,
    required this.averageKm,
    required this.selectedDay,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFEEF2F6)
      ..strokeWidth = 1;

    for (int i = 0; i <= 3; i++) {
      final y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final slotWidth = size.width / daysInMonth;
    final barWidth = (slotWidth * 0.5).clamp(3.5, 8.0);
    final trackPaint = Paint()
      ..color = const Color(0xFFF3F6F9)
      ..style = PaintingStyle.fill;
    final selectedTrackPaint = Paint()
      ..color = const Color(0xFFEEF0FF)
      ..style = PaintingStyle.fill;

    // 날짜별 연한 배경 트랙
    for (int day = 1; day <= daysInMonth; day++) {
      final centerX = (day - 0.5) * slotWidth;
      final left = centerX - barWidth / 2;
      final isSelected = selectedDay == day;
      final trackRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          isSelected ? centerX - (slotWidth * 0.42) : left,
          0,
          isSelected ? slotWidth * 0.84 : barWidth,
          size.height,
        ),
        Radius.circular(barWidth / 2),
      );
      canvas.drawRRect(trackRect, isSelected ? selectedTrackPaint : trackPaint);
    }

    // 인디고-바이올렛 그라데이션 막대 (선택된 날짜는 민트 강조)
    final barPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF5B5CE6), Color(0xFF7C3AED)],
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;
    final selectedBarPaint = Paint()
      ..color = const Color(0xFF10B981)
      ..style = PaintingStyle.fill;

    for (int day = 1; day <= daysInMonth; day++) {
      final km = dailyDistances[day] ?? 0.0;
      if (km <= 0 || maxY <= 0) continue;

      final barHeight = ((km / maxY) * size.height).clamp(5.0, size.height);
      final centerX = (day - 0.5) * slotWidth;
      final left = centerX - barWidth / 2;
      final top = size.height - barHeight;

      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: Radius.circular(barWidth / 2),
        topRight: Radius.circular(barWidth / 2),
      );
      canvas.drawRRect(rrect, selectedDay == day ? selectedBarPaint : barPaint);
    }

    // 일평균 점선
    if (averageKm > 0 && maxY > 0) {
      final clampedAvg = averageKm.clamp(0.0, maxY);
      final avgY = size.height - (clampedAvg / maxY) * size.height;
      final dashPaint = Paint()
        ..color = const Color(0xFF5B5CE6).withOpacity(0.55)
        ..strokeWidth = 1.2;

      const dashWidth = 4.0;
      const dashSpace = 4.0;
      double startX = 0;
      while (startX < size.width) {
        final endX = (startX + dashWidth).clamp(0.0, size.width);
        canvas.drawLine(Offset(startX, avgY), Offset(endX, avgY), dashPaint);
        startX += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyChartPainter oldDelegate) {
    return oldDelegate.daysInMonth != daysInMonth ||
        oldDelegate.maxY != maxY ||
        oldDelegate.averageKm != averageKm ||
        oldDelegate.selectedDay != selectedDay ||
        oldDelegate.dailyDistances != dailyDistances;
  }
}

class _RunDetailSheet extends StatefulWidget {
  final RunRecord record;
  final String dateTimeText;
  final double avgSpeedKmh;
  final List<RunSplit> initialSplits;
  final VoidCallback onDelete;

  const _RunDetailSheet({
    required this.record,
    required this.dateTimeText,
    required this.avgSpeedKmh,
    required this.initialSplits,
    required this.onDelete,
  });

  @override
  State<_RunDetailSheet> createState() => _RunDetailSheetState();
}

class _RunDetailSheetState extends State<_RunDetailSheet> {
  static const Color _tealPrimary = Color(0xFF5B5CE6);

  late List<RunSplit> _splits;
  bool _isMeasuredSplits = false;
  bool _loadingSplits = false;

  @override
  void initState() {
    super.initState();
    _splits = widget.initialSplits;
    _loadRealSplits();
  }

  Future<void> _loadRealSplits() async {
    if (!widget.record.id.startsWith('health_')) return;
    setState(() => _loadingSplits = true);
    final real = await HealthSyncService().fetchWorkoutSplits(widget.record);
    if (!mounted) return;
    setState(() {
      _loadingSplits = false;
      if (real != null && real.isNotEmpty) {
        _splits = real;
        _isMeasuredSplits = true;
      }
    });
  }

  Widget _metricBox(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F9FC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE8EFF6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7480)),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Color(0xFF141B24),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (ctx, scrollCtrl) {
        return SingleChildScrollView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDADFE5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: _tealPrimary.withOpacity(0.12),
                    child: const Icon(
                      Icons.directions_run,
                      color: _tealPrimary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF141B24),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.dateTimeText,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7480),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _tealPrimary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      r.source,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _tealPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _metricBox('총 거리', '${r.distanceKm.toStringAsFixed(2)} km'),
                  const SizedBox(width: 10),
                  _metricBox('운동 시간', r.durationFormatted),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _metricBox('평균 페이스', '${r.paceFormatted}/km'),
                  const SizedBox(width: 10),
                  _metricBox(
                    '평균 속도',
                    '${widget.avgSpeedKmh.toStringAsFixed(1)} km/h',
                  ),
                ],
              ),
              if (_splits.isNotEmpty) ...[
                const SizedBox(height: 22),
                _RunSplitBarChart(
                  splits: _splits,
                  totalDistanceKm: r.distanceKm,
                  totalDurationFormatted: r.durationFormatted,
                  avgPaceFormatted: r.paceFormatted,
                  isMeasured: _isMeasuredSplits,
                  isLoading: _loadingSplits,
                ),
              ],
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: widget.onDelete,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('이 기록 삭제'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RunSplitBarChart extends StatelessWidget {
  static const Color _tealPrimary = Color(0xFF5B5CE6);
  static const Color _blueAccent = Color(0xFF7C3AED);
  static const Color _mintAccent = Color(0xFF10B981);

  final List<RunSplit> splits;
  final double totalDistanceKm;
  final String totalDurationFormatted;
  final String avgPaceFormatted;
  final bool isMeasured;
  final bool isLoading;

  const _RunSplitBarChart({
    required this.splits,
    required this.totalDistanceKm,
    required this.totalDurationFormatted,
    required this.avgPaceFormatted,
    required this.isMeasured,
    required this.isLoading,
  });

  String _formatCumulativeDuration(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatPaceSec(int secPerKm) {
    if (secPerKm <= 0) return "--'--\"";
    final m = secPerKm ~/ 60;
    final s = secPerKm % 60;
    return "${m.toString().padLeft(2, '0')}'${s.toString().padLeft(2, '0')}\"";
  }

  @override
  Widget build(BuildContext context) {
    // 도달기록(누적 시간)으로부터 각 1km 구간의 소요시간과 1km당 구간 페이스를 계산
    final List<({RunSplit split, int arrivalSec, int paceSec})> rows = [];
    int prevArrivalSec = 0;
    for (int i = 0; i < splits.length; i++) {
      final s = splits[i];
      final arrivalSec =
          (s.arrivalSeconds != null && s.arrivalSeconds! > prevArrivalSec)
              ? s.arrivalSeconds!
              : (prevArrivalSec + s.durationSeconds);
      final deltaSec = math.max(1, arrivalSec - prevArrivalSec);
      final paceSec = s.paceSecPerKm > 0
          ? s.paceSecPerKm
          : (s.distanceKm > 0 ? (deltaSec / s.distanceKm).round() : 0);
      rows.add((split: s, arrivalSec: arrivalSec, paceSec: paceSec));
      prevArrivalSec = arrivalSec;
    }

    final paces = rows.map((r) => r.paceSec).where((p) => p > 0).toList();
    final fastestPace = paces.isEmpty ? 0 : paces.reduce(math.min);
    final slowestPace = paces.isEmpty ? 0 : paces.reduce(math.max);
    final hasVariation = fastestPace > 0 && slowestPace > fastestPace;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9FC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6ECF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                '1km 구간 페이스 차트',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF141B24),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isMeasured
                      ? _tealPrimary.withOpacity(0.12)
                      : const Color(0xFFE8EFF6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isMeasured ? '실측 도달기록' : '평균 도달 기준',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isMeasured ? _tealPrimary : const Color(0xFF6B7480),
                  ),
                ),
              ),
              const Spacer(),
              if (isLoading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _tealPrimary,
                  ),
                )
              else
                Text(
                  '평균 $avgPaceFormatted',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _blueAccent,
                  ),
                ),
            ],
          ),
          if (hasVariation) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _mintAccent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '최고 ${_formatPaceSec(fastestPace)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF059669),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '최저 ${_formatPaceSec(slowestPace)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _tealPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          const Row(
            children: [
              SizedBox(
                width: 42,
                child: Text(
                  '구간',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8A94A0),
                  ),
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  '도달',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8A94A0),
                  ),
                ),
              ),
              SizedBox(
                width: 54,
                child: Text(
                  '1k 페이스',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8A94A0),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '페이스 차트',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF8A94A0),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...rows.asMap().entries.map((entry) {
            final idx = entry.key;
            final row = entry.value;
            final s = row.split;
            double ratio;
            if (!hasVariation || row.paceSec <= 0) {
              ratio = 0.78;
            } else {
              final span = (slowestPace - fastestPace).toDouble();
              final normalized = (slowestPace - row.paceSec) / span;
              ratio = 0.30 + normalized * 0.70;
            }
            final isFastest = hasVariation && row.paceSec == fastestPace;
            final isLastPartial =
                idx == rows.length - 1 && (s.distanceKm - 1.0).abs() >= 0.05;
            final distLabel = (s.distanceKm - 1.0).abs() < 0.05
                ? '${s.index}k'
                : '+${s.distanceKm.toStringAsFixed(1)}k';
            final arrivalLabel = isLastPartial
                ? totalDurationFormatted
                : _formatCumulativeDuration(row.arrivalSec);

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.5),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isFastest
                              ? _mintAccent.withOpacity(0.14)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isFastest
                                ? _mintAccent.withOpacity(0.45)
                                : const Color(0xFFE3EAF2),
                          ),
                        ),
                        child: Text(
                          distLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isFastest
                                ? const Color(0xFF059669)
                                : const Color(0xFF3E4752),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      arrivalLabel,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B7480),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 54,
                    child: Text(
                      _formatPaceSec(row.paceSec),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            isFastest ? FontWeight.w900 : FontWeight.w700,
                        color: isFastest
                            ? const Color(0xFF059669)
                            : const Color(0xFF141B24),
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final barWidth = (constraints.maxWidth * ratio)
                            .clamp(12.0, constraints.maxWidth);
                        return Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            Container(
                              height: 12,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8EFF6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              width: barWidth,
                              height: 12,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isFastest
                                      ? const [
                                          Color(0xFF059669),
                                          Color(0xFF10B981),
                                        ]
                                      : const [_tealPrimary, _blueAccent],
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
