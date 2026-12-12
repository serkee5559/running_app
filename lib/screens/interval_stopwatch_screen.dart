import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../widgets/forui_components.dart';

enum _IntervalKind { lap, rest }

class _GpsPoint {
  final double lat;
  final double lng;
  final DateTime time;

  const _GpsPoint({
    required this.lat,
    required this.lng,
    required this.time,
  });
}

class _IntervalEntry {
  final _IntervalKind kind;
  final int number;
  final int durationMs;
  final double distanceMeters;

  const _IntervalEntry({
    required this.kind,
    required this.number,
    required this.durationMs,
    required this.distanceMeters,
  });
}

class IntervalStopwatchScreen extends StatefulWidget {
  const IntervalStopwatchScreen({super.key});

  @override
  State<IntervalStopwatchScreen> createState() =>
      _IntervalStopwatchScreenState();
}

class _IntervalStopwatchScreenState extends State<IntervalStopwatchScreen> {
  static const Color _mint = Color(0xFF10B981);

  bool _isStarting = false;
  String? _statusMessage;

  Future<bool> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        setState(() {
          _statusMessage = '기기의 위치 서비스(GPS)가 꺼져 있습니다. 설정에서 켜 주세요.';
        });
      }
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      if (mounted) {
        setState(() {
          _statusMessage = '위치 권한이 거부되어 GPS 거리 측정이 비활성화되었습니다.';
        });
      }
      return false;
    }
    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        setState(() {
          _statusMessage = '위치 권한이 영구 거부되었습니다. 기기 설정에서 위치 권한을 허용해 주세요.';
        });
      }
      return false;
    }
    return true;
  }

  Future<void> _startIntervalPopup() async {
    if (_isStarting) return;
    setState(() {
      _isStarting = true;
      _statusMessage = null;
    });

    final ok = await _ensureLocationPermission();
    if (!mounted) return;
    setState(() => _isStarting = false);
    if (!ok) return;

    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const _IntervalRunFullPopup(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FCardBox(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
            borderRadius: 20,
            child: Column(
              children: [
                const Row(
                  children: [
                    FBadgePill(
                      label: 'GPS 준비',
                      backgroundColor: FColors.surfaceTint,
                      textColor: FColors.primary,
                      borderColor: FColors.borderTint,
                      icon: Icons.gps_not_fixed,
                    ),
                    Spacer(),
                    FBadgePill(
                      label: '총 0.00 km',
                      backgroundColor: FColors.surfaceSubtle,
                      textColor: FColors.textSecondary,
                      borderColor: FColors.border,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  '랩 1 타임',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: FColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '00:00.00',
                    style: TextStyle(
                      fontSize: 54,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      height: 1.0,
                      color: FColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '전체 시간  00:00.00',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: FColors.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: _CircleControlButton(
                    label: '시작',
                    size: 104,
                    fontSize: 19,
                    isLoading: _isStarting,
                    backgroundColor: FColors.primary,
                    foregroundColor: Colors.white,
                    onTap: _isStarting ? null : _startIntervalPopup,
                  ),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A), width: 1),
              ),
              child: Text(
                _statusMessage!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF7A5600),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: FCardBox(
              padding: const EdgeInsets.all(16),
              borderRadius: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FSectionHeader(
                    title: '랩 · 휴식 기록',
                    trailing: FBadgePill(
                      label: '대기 중',
                      backgroundColor: FColors.surfaceSubtle,
                      textColor: FColors.textSecondary,
                      borderColor: FColors.border,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: FColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FColors.border, width: 1),
                      ),
                      child: const Center(
                        child: Text(
                          '시작 버튼을 누르면 전체 화면으로 전환되며\nGPS 거리와 함께 랩·휴식 기록이 쌓입니다.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: FColors.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntervalRunFullPopup extends StatefulWidget {
  const _IntervalRunFullPopup();

  @override
  State<_IntervalRunFullPopup> createState() => _IntervalRunFullPopupState();
}

class _IntervalRunFullPopupState extends State<_IntervalRunFullPopup> {
  static const Color _indigo = Color(0xFF3592FD);
  static const Color _mint = Color(0xFF10B981);
  static const Color _red = Color(0xFFEF4444);
  static const Color _amber = Color(0xFFF59E0B);

  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  StreamSubscription<Position>? _positionSub;

  bool _isRunning = true;
  String? _statusMessage;

  int _totalBaseMs = 0;
  int _segmentStartTotalMs = 0;

  double _totalMeters = 0.0;
  double _segmentStartMeters = 0.0;
  double? _lastAccuracyMeters;
  final List<_GpsPoint> _points = [];

  _IntervalKind _currentKind = _IntervalKind.lap;
  int _lapCount = 1;
  int _restCount = 0;

  final List<_IntervalEntry> _completedEntries = [];

  @override
  void initState() {
    super.initState();
    _stopwatch.start();
    _startTicker();
    _startPositionStream();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _positionSub?.cancel();
    _stopwatch.stop();
    super.dispose();
  }

  int get _currentTotalMs => _totalBaseMs + _stopwatch.elapsedMilliseconds;

  int get _currentSegmentMs =>
      (_currentTotalMs - _segmentStartTotalMs).clamp(0, 1 << 31);

  double get _currentSegmentMeters =>
      (_totalMeters - _segmentStartMeters).clamp(0.0, double.infinity);

  LocationSettings _buildLocationSettings() {
    if (kIsWeb) {
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.fitness,
        distanceFilter: 5,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 5,
        intervalDuration: const Duration(seconds: 2),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (!mounted || !_isRunning) return;
      setState(() {});
    });
  }

  void _startPositionStream() {
    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: _buildLocationSettings(),
    ).listen(
      (pos) {
        if (!mounted || !_isRunning) return;
        _onNewPosition(pos);
      },
      onError: (Object err) {
        if (!mounted) return;
        setState(() {
          _statusMessage = 'GPS 수신 오류: $err';
        });
      },
    );
  }

  void _onNewPosition(Position pos) {
    final accuracy = pos.accuracy;
    setState(() {
      _lastAccuracyMeters = accuracy;
      _statusMessage = null;
    });

    if (!kIsWeb && accuracy > 35) return;

    final newPoint = _GpsPoint(
      lat: pos.latitude,
      lng: pos.longitude,
      time: DateTime.now(),
    );

    if (_points.isNotEmpty) {
      final prev = _points.last;
      final deltaMeters = Geolocator.distanceBetween(
        prev.lat,
        prev.lng,
        newPoint.lat,
        newPoint.lng,
      );
      final dtSec =
          newPoint.time.difference(prev.time).inMilliseconds / 1000.0;

      if (deltaMeters < 1.5) return;
      if (dtSec > 0 && (deltaMeters / dtSec) > 12.0) return;

      setState(() {
        _totalMeters += deltaMeters;
        _points.add(newPoint);
      });
    } else {
      setState(() {
        _points.add(newPoint);
      });
    }
  }

  void _handleResume() {
    _points.clear();
    setState(() {
      _isRunning = true;
      _stopwatch.start();
    });
    _startTicker();
    _startPositionStream();
  }

  void _handlePause() {
    _ticker?.cancel();
    _positionSub?.cancel();
    _stopwatch.stop();
    setState(() {
      _totalBaseMs += _stopwatch.elapsedMilliseconds;
      _stopwatch.reset();
      _isRunning = false;
    });
  }

  void _handleResetAndClose() {
    _ticker?.cancel();
    _positionSub?.cancel();
    _stopwatch.stop();
    _stopwatch.reset();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _confirmClose() async {
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('인터벌을 종료할까요?'),
        content: const Text('종료하면 현재 인터벌 기록이 초기화됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('계속하기'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('종료'),
          ),
        ],
      ),
    );
    if (exit == true) {
      _handleResetAndClose();
    }
  }

  void _recordAndSwitch(_IntervalKind nextKind) {
    if (!_isRunning) return;
    final nowTotalMs = _currentTotalMs;
    final segmentMs = (nowTotalMs - _segmentStartTotalMs).clamp(0, 1 << 31);
    final segmentMeters =
        (_totalMeters - _segmentStartMeters).clamp(0.0, double.infinity);
    final currentNumber =
        _currentKind == _IntervalKind.lap ? _lapCount : _restCount;

    setState(() {
      _completedEntries.insert(
        0,
        _IntervalEntry(
          kind: _currentKind,
          number: currentNumber,
          durationMs: segmentMs,
          distanceMeters: segmentMeters,
        ),
      );
      _segmentStartTotalMs = nowTotalMs;
      _segmentStartMeters = _totalMeters;
      _currentKind = nextKind;
      if (nextKind == _IntervalKind.lap) {
        _lapCount++;
      } else {
        _restCount++;
      }
    });
  }

  String _formatMs(int ms) {
    final totalCentis = (ms ~/ 10);
    final centis = totalCentis % 100;
    final totalSeconds = totalCentis ~/ 100;
    final seconds = totalSeconds % 60;
    final minutes = (totalSeconds ~/ 60) % 60;
    final hours = totalSeconds ~/ 3600;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    final cc = centis.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss.$cc';
    }
    return '$mm:$ss.$cc';
  }

  String _formatSegmentDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(2)} km';
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _currentTotalMs;
    final currentSegMs = _currentSegmentMs;
    final currentSegMeters = _currentSegmentMeters;
    final currentNumber =
        _currentKind == _IntervalKind.lap ? _lapCount : _restCount;

    final completedLaps = _completedEntries
        .where((e) => e.kind == _IntervalKind.lap)
        .toList();
    int? fastestLapMs;
    int? slowestLapMs;
    if (completedLaps.length >= 2) {
      fastestLapMs = completedLaps
          .map((e) => e.durationMs)
          .reduce((a, b) => a < b ? a : b);
      slowestLapMs = completedLaps
          .map((e) => e.durationMs)
          .reduce((a, b) => a > b ? a : b);
      if (fastestLapMs == slowestLapMs) {
        fastestLapMs = null;
        slowestLapMs = null;
      }
    }

    final statusLabel = !_isRunning
        ? '일시정지'
        : _currentKind == _IntervalKind.lap
            ? '질주 · 랩 $_lapCount'
            : '휴식 · 휴식 $_restCount';

    final statusColor = !_isRunning
        ? _red
        : _currentKind == _IntervalKind.lap
            ? _indigo
            : const Color(0xFFB45309);
    final statusBg = !_isRunning
        ? const Color(0xFFFEF2F2)
        : _currentKind == _IntervalKind.lap
            ? FColors.surfaceTint
            : const Color(0xFFFFF8E6);
    final statusBorder = !_isRunning
        ? const Color(0xFFFECACA)
        : _currentKind == _IntervalKind.lap
            ? FColors.borderTint
            : const Color(0xFFFDE68A);

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          _confirmClose();
        }
      },
      child: Scaffold(
        backgroundColor: FColors.canvas,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      '인터벌 러닝',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: FColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: _confirmClose,
                      icon: const Icon(Icons.close_rounded, size: 24),
                      color: FColors.textSecondary,
                      tooltip: '닫기',
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FCardBox(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                  borderRadius: 20,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          FBadgePill(
                            label: statusLabel,
                            backgroundColor: statusBg,
                            textColor: statusColor,
                            borderColor: statusBorder,
                            icon: _isRunning
                                ? Icons.gps_fixed
                                : Icons.gps_not_fixed,
                          ),
                          const Spacer(),
                          FBadgePill(
                            label: _lastAccuracyMeters != null
                                ? '총 ${(_totalMeters / 1000.0).toStringAsFixed(2)} km · ±${_lastAccuracyMeters!.round()}m'
                                : '총 ${(_totalMeters / 1000.0).toStringAsFixed(2)} km',
                            backgroundColor: FColors.surfaceSubtle,
                            textColor: FColors.textPrimary,
                            borderColor: FColors.border,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _currentKind == _IntervalKind.lap
                            ? '랩 $_lapCount 타임'
                            : '휴식 $_restCount 타임',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _currentKind == _IntervalKind.lap
                              ? _indigo
                              : _amber,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _formatMs(currentSegMs),
                          style: TextStyle(
                            fontSize: 54,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.5,
                            height: 1.0,
                            color: _currentKind == _IntervalKind.lap
                                ? FColors.textPrimary
                                : const Color(0xFFB45309),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '전체 시간  ${_formatMs(totalMs)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: FColors.textSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (_isRunning)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _CircleControlButton(
                              label: '중단',
                              size: 64,
                              fontSize: 13.5,
                              backgroundColor: const Color(0xFFFEE2E2),
                              foregroundColor: _red,
                              onTap: _handlePause,
                            ),
                            _CircleControlButton(
                              label: '휴식',
                              size: 64,
                              fontSize: 13.5,
                              backgroundColor: FColors.surfaceTint,
                              foregroundColor: _indigo,
                              onTap: () =>
                                  _recordAndSwitch(_IntervalKind.rest),
                            ),
                            _CircleControlButton(
                              label: '랩',
                              size: 136,
                              fontSize: 24,
                              backgroundColor: _indigo,
                              foregroundColor: Colors.white,
                              onTap: () =>
                                  _recordAndSwitch(_IntervalKind.lap),
                            ),
                          ],
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _CircleControlButton(
                              label: '재설정',
                              size: 68,
                              fontSize: 14,
                              backgroundColor: FColors.surfaceSubtle,
                              foregroundColor: FColors.textPrimary,
                              onTap: _handleResetAndClose,
                            ),
                            _CircleControlButton(
                              label: '시작',
                              size: 104,
                              fontSize: 19,
                              backgroundColor: _indigo,
                              foregroundColor: Colors.white,
                              onTap: _handleResume,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFDE68A),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF7A5600),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: FCardBox(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    borderRadius: 18,
                    child: ListView.separated(
                      itemCount: 1 + _completedEntries.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        color: FColors.divider,
                      ),
                      itemBuilder: (_, index) {
                        if (index == 0) {
                          return _IntervalRecordRow(
                            kind: _currentKind,
                            number: currentNumber,
                            durationText: _formatMs(currentSegMs),
                            distanceText:
                                _formatSegmentDistance(currentSegMeters),
                            isLive: true,
                          );
                        }
                        final entry = _completedEntries[index - 1];
                        final isFastest = entry.kind == _IntervalKind.lap &&
                            fastestLapMs != null &&
                            entry.durationMs == fastestLapMs;
                        final isSlowest = entry.kind == _IntervalKind.lap &&
                            slowestLapMs != null &&
                            entry.durationMs == slowestLapMs;

                        return _IntervalRecordRow(
                          kind: entry.kind,
                          number: entry.number,
                          durationText: _formatMs(entry.durationMs),
                          distanceText:
                              _formatSegmentDistance(entry.distanceMeters),
                          isFastest: isFastest,
                          isSlowest: isSlowest,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleControlButton extends StatelessWidget {
  final String label;
  final double size;
  final double fontSize;
  final bool isLoading;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onTap;

  const _CircleControlButton({
    required this.label,
    required this.size,
    required this.fontSize,
    this.isLoading = false,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: isLoading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: foregroundColor,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  color: foregroundColor,
                ),
              ),
      ),
    );
  }
}

class _IntervalRecordRow extends StatelessWidget {
  final _IntervalKind kind;
  final int number;
  final String durationText;
  final String distanceText;
  final bool isLive;
  final bool isFastest;
  final bool isSlowest;

  const _IntervalRecordRow({
    required this.kind,
    required this.number,
    required this.durationText,
    required this.distanceText,
    this.isLive = false,
    this.isFastest = false,
    this.isSlowest = false,
  });

  @override
  Widget build(BuildContext context) {
    final isRest = kind == _IntervalKind.rest;
    final label = isRest ? '휴식 $number' : '랩 $number';

    Color textColor;
    if (isFastest) {
      textColor = const Color(0xFF059669);
    } else if (isSlowest) {
      textColor = const Color(0xFFEF4444);
    } else if (isRest) {
      textColor = const Color(0xFFD97706);
    } else {
      textColor = FColors.textPrimary;
    }

    final pillBg = isFastest
        ? const Color(0xFFECFDF5)
        : isSlowest
            ? const Color(0xFFFEF2F2)
            : isRest
                ? const Color(0xFFFFF8E6)
                : FColors.surfaceTint;
    final pillText = isFastest
        ? const Color(0xFF059669)
        : isSlowest
            ? const Color(0xFFEF4444)
            : isRest
                ? const Color(0xFFD97706)
                : FColors.primary;
    final pillBorder = isFastest
        ? const Color(0xFFA7F3D0)
        : isSlowest
            ? const Color(0xFFFECACA)
            : isRest
                ? const Color(0xFFFDE68A)
                : FColors.borderTint;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          FBadgePill(
            label: isRest ? '휴식' : '랩',
            backgroundColor: pillBg,
            textColor: pillText,
            borderColor: pillBorder,
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: isLive ? FontWeight.w800 : FontWeight.w600,
              color: textColor,
            ),
          ),
          if (isLive) ...[
            const SizedBox(width: 6),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: isRest
                    ? const Color(0xFFF59E0B)
                    : FColors.primary,
                shape: BoxShape.circle,
              ),
            ),
          ],
          const Spacer(),
          FBadgePill(
            label: distanceText,
            backgroundColor: FColors.surfaceSubtle,
            textColor: FColors.textSecondary,
            borderColor: FColors.border,
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 82,
            child: Text(
              durationText,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 15,
                fontWeight: isLive ? FontWeight.w800 : FontWeight.w600,
                color: textColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
