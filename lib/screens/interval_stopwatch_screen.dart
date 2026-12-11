import 'dart:async';
import 'package:flutter/material.dart';

enum _IntervalKind { lap, rest }

class _IntervalEntry {
  final _IntervalKind kind;
  final int number;
  final int durationMs;

  const _IntervalEntry({
    required this.kind,
    required this.number,
    required this.durationMs,
  });
}

class IntervalStopwatchScreen extends StatefulWidget {
  const IntervalStopwatchScreen({super.key});

  @override
  State<IntervalStopwatchScreen> createState() =>
      _IntervalStopwatchScreenState();
}

class _IntervalStopwatchScreenState extends State<IntervalStopwatchScreen>
    with AutomaticKeepAliveClientMixin {
  static const Color _indigo = Color(0xFF5B5CE6);
  static const Color _mint = Color(0xFF10B981);
  static const Color _red = Color(0xFFEF4444);
  static const Color _amber = Color(0xFFF59E0B);

  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;

  bool _hasStarted = false;
  bool _isRunning = false;

  int _totalBaseMs = 0;
  int _segmentStartTotalMs = 0;

  _IntervalKind _currentKind = _IntervalKind.lap;
  int _lapCount = 1;
  int _restCount = 0;

  final List<_IntervalEntry> _completedEntries = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _ticker?.cancel();
    _stopwatch.stop();
    super.dispose();
  }

  int get _currentTotalMs => _totalBaseMs + _stopwatch.elapsedMilliseconds;

  int get _currentSegmentMs =>
      (_currentTotalMs - _segmentStartTotalMs).clamp(0, 1 << 31);

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (!mounted || !_isRunning) return;
      setState(() {});
    });
  }

  void _handleStartOrResume() {
    setState(() {
      if (!_hasStarted) {
        _hasStarted = true;
        _currentKind = _IntervalKind.lap;
        _lapCount = 1;
        _restCount = 0;
        _totalBaseMs = 0;
        _segmentStartTotalMs = 0;
        _completedEntries.clear();
      }
      _isRunning = true;
      _stopwatch.start();
    });
    _startTicker();
  }

  void _handlePause() {
    _ticker?.cancel();
    _stopwatch.stop();
    setState(() {
      _totalBaseMs += _stopwatch.elapsedMilliseconds;
      _stopwatch.reset();
      _isRunning = false;
    });
  }

  void _handleReset() {
    _ticker?.cancel();
    _stopwatch.stop();
    _stopwatch.reset();
    setState(() {
      _hasStarted = false;
      _isRunning = false;
      _totalBaseMs = 0;
      _segmentStartTotalMs = 0;
      _currentKind = _IntervalKind.lap;
      _lapCount = 1;
      _restCount = 0;
      _completedEntries.clear();
    });
  }

  void _recordAndSwitch(_IntervalKind nextKind) {
    if (!_isRunning) return;
    final nowTotalMs = _currentTotalMs;
    final segmentMs = (nowTotalMs - _segmentStartTotalMs).clamp(0, 1 << 31);
    final currentNumber =
        _currentKind == _IntervalKind.lap ? _lapCount : _restCount;

    setState(() {
      _completedEntries.insert(
        0,
        _IntervalEntry(
          kind: _currentKind,
          number: currentNumber,
          durationMs: segmentMs,
        ),
      );
      _segmentStartTotalMs = nowTotalMs;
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

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final totalMs = _currentTotalMs;
    final currentSegMs = _currentSegmentMs;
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

    final statusLabel = !_hasStarted
        ? '대기 중'
        : !_isRunning
            ? '일시정지'
            : _currentKind == _IntervalKind.lap
                ? '질주 · 랩 $_lapCount'
                : '휴식 · 휴식 $_restCount';

    final statusColor = !_hasStarted
        ? const Color(0xFF6B7280)
        : !_isRunning
            ? _red
            : _currentKind == _IntervalKind.lap
                ? _indigo
                : _amber;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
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
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _formatMs(totalMs),
                    style: const TextStyle(
                      fontSize: 58,
                      fontWeight: FontWeight.w300,
                      letterSpacing: -1.5,
                      height: 1.0,
                      color: Color(0xFF141B24),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (!_isRunning && _hasStarted)
                      _CircleControlButton(
                        label: '재설정',
                        backgroundColor: const Color(0xFFF3F4F6),
                        foregroundColor: const Color(0xFF374151),
                        borderColor: const Color(0xFFE5E7EB),
                        onTap: _handleReset,
                      )
                    else
                      _CircleControlButton(
                        label: '랩',
                        backgroundColor: _isRunning
                            ? const Color(0xFFEEF0FF)
                            : const Color(0xFFF3F4F6),
                        foregroundColor: _isRunning
                            ? _indigo
                            : const Color(0xFF9CA3AF),
                        borderColor: _isRunning
                            ? _indigo.withOpacity(0.25)
                            : const Color(0xFFE5E7EB),
                        onTap: _isRunning
                            ? () => _recordAndSwitch(_IntervalKind.lap)
                            : null,
                      ),
                    _CircleControlButton(
                      label: '휴식',
                      backgroundColor: _isRunning
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFF3F4F6),
                      foregroundColor: _isRunning
                          ? const Color(0xFFD97706)
                          : const Color(0xFF9CA3AF),
                      borderColor: _isRunning
                          ? _amber.withOpacity(0.3)
                          : const Color(0xFFE5E7EB),
                      onTap: _isRunning
                          ? () => _recordAndSwitch(_IntervalKind.rest)
                          : null,
                    ),
                    if (_isRunning)
                      _CircleControlButton(
                        label: '중단',
                        backgroundColor: const Color(0xFFFEE2E2),
                        foregroundColor: _red,
                        borderColor: _red.withOpacity(0.25),
                        onTap: _handlePause,
                      )
                    else
                      _CircleControlButton(
                        label: '시작',
                        backgroundColor: const Color(0xFFD1FAE5),
                        foregroundColor: const Color(0xFF059669),
                        borderColor: _mint.withOpacity(0.3),
                        onTap: _handleStartOrResume,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFECEEF6)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: !_hasStarted
                  ? const Center(
                      child: Text(
                        '시작 버튼을 누르면 현재 구간이 실시간으로 기록됩니다.\n달리는 중 [랩] 또는 [휴식]을 눌러 구간을 쌓아보세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF8A94A0),
                          height: 1.5,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      itemCount: 1 + _completedEntries.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        color: Color(0xFFF1F3F9),
                      ),
                      itemBuilder: (_, index) {
                        if (index == 0) {
                          return _IntervalRecordRow(
                            kind: _currentKind,
                            number: currentNumber,
                            durationText: _formatMs(currentSegMs),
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
                          isFastest: isFastest,
                          isSlowest: isSlowest,
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleControlButton extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final VoidCallback? onTap;

  const _CircleControlButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 78,
        height: 78,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: foregroundColor,
            ),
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
  final bool isLive;
  final bool isFastest;
  final bool isSlowest;

  const _IntervalRecordRow({
    required this.kind,
    required this.number,
    required this.durationText,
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
      textColor = const Color(0xFF181A2A);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isFastest
                  ? const Color(0xFFD1FAE5)
                  : isSlowest
                      ? const Color(0xFFFEE2E2)
                      : isRest
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFEEF0FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              isRest ? '휴식' : '랩',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: isFastest
                    ? const Color(0xFF059669)
                    : isSlowest
                        ? const Color(0xFFEF4444)
                        : isRest
                            ? const Color(0xFFD97706)
                            : const Color(0xFF5B5CE6),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 15.5,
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
                    : const Color(0xFF5B5CE6),
                shape: BoxShape.circle,
              ),
            ),
          ],
          const Spacer(),
          Text(
            durationText,
            style: TextStyle(
              fontSize: 16,
              fontWeight: isLive ? FontWeight.w800 : FontWeight.w600,
              color: textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
