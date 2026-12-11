import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firebase_run_service.dart';
import '../services/kakao_auth_service.dart';
import '../theme/app_theme.dart';
import 'interval_stopwatch_screen.dart';
import 'my_run_screen.dart';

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

class _LiveSplit {
  final int km;
  final int splitSeconds;
  final int totalSeconds;

  const _LiveSplit({
    required this.km,
    required this.splitSeconds,
    required this.totalSeconds,
  });
}

class RunTrackerScreen extends StatefulWidget {
  final VoidCallback? onRunSaved;

  const RunTrackerScreen({super.key, this.onRunSaved});

  @override
  State<RunTrackerScreen> createState() => _RunTrackerScreenState();
}

class _RunTrackerScreenState extends State<RunTrackerScreen> {
  static const Color _teal = Color(0xFF5B5CE6);
  static const Color _blue = Color(0xFF7C3AED);

  int _subIndex = 0;

  final TextEditingController _titleController =
      TextEditingController(text: '야외 러닝');

  bool _isStarting = false;
  String? _statusMessage;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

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
          _statusMessage = '위치 권한이 거부되어 GPS 러닝을 시작할 수 없습니다.';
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

  Future<void> _startRunPopup() async {
    if (_isStarting) return;
    setState(() {
      _isStarting = true;
      _statusMessage = null;
    });

    final ok = await _ensureLocationPermission();
    if (!mounted) return;
    setState(() => _isStarting = false);
    if (!ok) return;

    final titleText = _titleController.text.trim().isEmpty
        ? '야외 러닝'
        : _titleController.text.trim();

    final savedMessage =
        await Navigator.of(context, rootNavigator: true).push<String>(
      MaterialPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => _GpsRunFullPopup(title: titleText),
      ),
    );

    if (!mounted || savedMessage == null) return;
    widget.onRunSaved?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(savedMessage)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderLight),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: List.generate(2, (i) {
                final label = i == 0 ? '러닝' : '인터벌';
                final selected = i == _subIndex;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _subIndex = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? _teal : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _subIndex,
            children: [
              _buildGpsTrackerReadyBody(),
              const IntervalStopwatchScreen(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGpsTrackerReadyBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_teal, _blue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: _teal.withOpacity(0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.gps_not_fixed,
                            color: Colors.white,
                            size: 15,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'GPS 준비',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  '00:00',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 52,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -1.5,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '경과 시간',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withOpacity(0.85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Row(
                    children: [
                      _TrackerMetric(label: '거리', value: '0.00 km'),
                      _TrackerMetric(label: '평균 페이스', value: "--'--\"/km"),
                      _TrackerMetric(label: '속도', value: '0.0 km/h'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF5D487)),
              ),
              child: Text(
                _statusMessage!,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF7A5600),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: '운동 이름',
                hintText: '예: 한강 저녁 러닝',
                filled: true,
                fillColor: const Color(0xFFF6F9FC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _isStarting ? null : _startRunPopup,
              icon: _isStarting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 28),
              label: Text(
                _isStarting ? '위치 권한 확인 중...' : 'GPS 러닝 시작',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '이동 경로 미리보기',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF141B24),
                      ),
                    ),
                    Text(
                      '0개 좌표',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7480),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 150,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F9FC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE6ECF2)),
                  ),
                  child: const Center(
                    child: Text(
                      '러닝을 시작하면 전체 화면으로 전환되며\n이동 경로가 그려집니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF8A94A0),
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GpsRunFullPopup extends StatefulWidget {
  final String title;

  const _GpsRunFullPopup({required this.title});

  @override
  State<_GpsRunFullPopup> createState() => _GpsRunFullPopupState();
}

class _GpsRunFullPopupState extends State<_GpsRunFullPopup> {
  static const Color _teal = Color(0xFF5B5CE6);
  static const Color _blue = Color(0xFF7C3AED);
  static const String _recordsKey = 'my_run_records_v1';

  StreamSubscription<Position>? _positionSub;
  Timer? _ticker;

  bool _isPaused = false;
  bool _isSaving = false;
  String? _statusMessage = 'GPS 신호를 수신 중입니다...';

  int _elapsedSeconds = 0;
  double _totalMeters = 0.0;
  double? _lastAccuracyMeters;
  double? _currentSpeedKmh;

  final List<_GpsPoint> _points = [];
  final List<_LiveSplit> _splits = [];
  int _lastSplitSecond = 0;
  int _nextKmTarget = 1;

  @override
  void initState() {
    super.initState();
    _startTicker();
    _startPositionStream();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  LocationSettings _buildLocationSettings() {
    if (kIsWeb) {
      return WebSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
        maximumAge: const Duration(seconds: 5),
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
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isPaused) return;
      setState(() {
        _elapsedSeconds++;
      });
    });
  }

  void _startPositionStream() {
    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: _buildLocationSettings(),
    ).listen(
      (pos) {
        if (!mounted || _isPaused) return;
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
      if (pos.speed >= 0) {
        _currentSpeedKmh = pos.speed * 3.6;
      }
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
        while (_totalMeters >= _nextKmTarget * 1000.0) {
          final splitSec = _elapsedSeconds - _lastSplitSecond;
          _splits.add(
            _LiveSplit(
              km: _nextKmTarget,
              splitSeconds: splitSec > 0 ? splitSec : 1,
              totalSeconds: _elapsedSeconds,
            ),
          );
          _lastSplitSecond = _elapsedSeconds;
          _nextKmTarget++;
        }
      });
    } else {
      setState(() {
        _points.add(newPoint);
      });
    }
  }

  Future<void> _confirmClose() async {
    if (_isSaving) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('러닝을 종료할까요?'),
        content: const Text('저장하지 않고 종료하면 현재 측정 기록은 사라집니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('계속 달리기'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('종료'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _finishAndSave() async {
    if (_isSaving) return;
    _positionSub?.cancel();
    _ticker?.cancel();

    final distKm = _totalMeters / 1000.0;
    final durationSec = _elapsedSeconds;

    if (durationSec < 5 || distKm < 0.01) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('기록이 너무 짧습니다'),
          content: const Text(
            '측정된 거리(10m 이상) 또는 시간이 너무 짧아 저장하지 않고 종료할까요?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('계속 달리기'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('종료'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (discard == true) {
        Navigator.of(context).pop();
      } else {
        _startTicker();
        _startPositionStream();
      }
      return;
    }

    setState(() => _isSaving = true);

    final now = DateTime.now();
    final record = RunRecord(
      id: now.millisecondsSinceEpoch.toString(),
      dateLabel: '${now.month}월 ${now.day}일',
      title: widget.title,
      distanceKm: double.parse(distKm.toStringAsFixed(2)),
      durationSeconds: durationSec,
      source: 'GPS 러닝',
    );

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_recordsKey);
    List<RunRecord> list = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        list = decoded
            .map((e) => RunRecord.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }
    list.insert(0, record);
    await prefs.setString(
      _recordsKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );

    final profile = await KakaoAuthService().getSavedProfile();
    if (profile != null) {
      await FirebaseRunService().saveRun(profile.userId, record);
      FirebaseUserService.logAppUsage(
        type: 'gps_run_save',
        target: record.id,
        counterField: 'runAddCount',
        metadata: {
          'distanceKm': record.distanceKm,
          'durationSeconds': record.durationSeconds,
          'source': record.source,
        },
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop(
      '${record.distanceKm.toStringAsFixed(2)} km (${record.durationFormatted}) 기록을 저장했습니다.',
    );
  }

  String _formatTimer(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatPace(double meters, int seconds) {
    final km = meters / 1000.0;
    if (km < 0.01 || seconds <= 0) return "--'--\"";
    final secPerKm = (seconds / km).round();
    if (secPerKm > 3600) return "--'--\"";
    final m = secPerKm ~/ 60;
    final s = secPerKm % 60;
    return "${m.toString().padLeft(2, '0')}'${s.toString().padLeft(2, '0')}\"";
  }

  @override
  Widget build(BuildContext context) {
    final distKm = _totalMeters / 1000.0;
    final avgPace = _formatPace(_totalMeters, _elapsedSeconds);
    final speedKmh = _currentSpeedKmh ??
        ((distKm > 0 && _elapsedSeconds > 0)
            ? distKm / (_elapsedSeconds / 3600.0)
            : 0.0);

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          _confirmClose();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF141B24),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _confirmClose,
                      icon: const Icon(Icons.close_rounded, size: 24),
                      color: const Color(0xFF4B5563),
                      tooltip: '닫기',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_teal, _blue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: _teal.withOpacity(0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isPaused
                                      ? Icons.pause_circle_filled
                                      : Icons.gps_fixed,
                                  color: Colors.white,
                                  size: 15,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _isPaused ? '일시정지' : 'GPS 측정 중',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (_lastAccuracyMeters != null)
                            Text(
                              '정확도 ±${_lastAccuracyMeters!.round()}m',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.9),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _formatTimer(_elapsedSeconds),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 56,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -1.5,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '경과 시간',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withOpacity(0.85),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            _TrackerMetric(
                              label: '거리',
                              value: '${distKm.toStringAsFixed(2)} km',
                            ),
                            _TrackerMetric(
                              label: '평균 페이스',
                              value: '$avgPace/km',
                            ),
                            _TrackerMetric(
                              label: '속도',
                              value: '${speedKmh.toStringAsFixed(1)} km/h',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF5D487)),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF7A5600),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 54,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving
                              ? null
                              : () => setState(() => _isPaused = !_isPaused),
                          icon: Icon(
                            _isPaused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            size: 24,
                          ),
                          label: Text(
                            _isPaused ? '계속' : '일시정지',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isPaused
                                ? _teal
                                : const Color(0xFFF59E0B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 54,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving ? null : _finishAndSave,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.stop_rounded, size: 24),
                          label: Text(
                            _isSaving ? '저장 중...' : '종료 및 저장',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E293B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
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
                          const Text(
                            '이동 경로 미리보기',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF141B24),
                            ),
                          ),
                          Text(
                            '${_points.length}개 좌표',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF6B7480),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 180,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F9FC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE6ECF2)),
                        ),
                        child: _points.length < 2
                            ? const Center(
                                child: Text(
                                  '이동하면 경로가 실시간으로 그려집니다.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF8A94A0),
                                  ),
                                ),
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: CustomPaint(
                                  painter: _RoutePathPainter(_points),
                                  size: Size.infinite,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                if (_splits.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '1km 구간 스플릿',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF141B24),
                          ),
                        ),
                        const SizedBox(height: 10),
                        ..._splits.reversed.map(
                          (s) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _teal.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${s.km} km',
                                    style: const TextStyle(
                                      color: _teal,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '구간 ${_formatTimer(s.splitSeconds)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: Color(0xFF141B24),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '누적 ${_formatTimer(s.totalSeconds)}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF6B7480),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackerMetric extends StatelessWidget {
  final String label;
  final String value;

  const _TrackerMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withOpacity(0.85),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePathPainter extends CustomPainter {
  final List<_GpsPoint> points;

  _RoutePathPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    double minLat = points.first.lat;
    double maxLat = points.first.lat;
    double minLng = points.first.lng;
    double maxLng = points.first.lng;

    for (final p in points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }

    const pad = 18.0;
    final drawW = math.max(1.0, size.width - pad * 2);
    final drawH = math.max(1.0, size.height - pad * 2);
    final latSpan = math.max(0.0001, maxLat - minLat);
    final lngSpan = math.max(0.0001, maxLng - minLng);

    Offset toOffset(_GpsPoint p) {
      final nx = (p.lng - minLng) / lngSpan;
      final ny = 1.0 - ((p.lat - minLat) / latSpan);
      return Offset(pad + nx * drawW, pad + ny * drawH);
    }

    final path = Path();
    final first = toOffset(points.first);
    path.moveTo(first.dx, first.dy);
    for (int i = 1; i < points.length; i++) {
      final pt = toOffset(points[i]);
      path.lineTo(pt.dx, pt.dy);
    }

    final linePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF5B5CE6), Color(0xFF7C3AED)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    canvas.drawPath(path, linePaint);

    final startPaint = Paint()..color = const Color(0xFF5B5CE6);
    final endPaint = Paint()..color = const Color(0xFF7C3AED);
    canvas.drawCircle(first, 5, startPaint);
    canvas.drawCircle(toOffset(points.last), 6, endPaint);
  }

  @override
  bool shouldRepaint(covariant _RoutePathPainter oldDelegate) {
    return oldDelegate.points.length != points.length;
  }
}
