import 'package:flutter/material.dart';
import '../services/firebase_run_service.dart';
import '../utils/running_math.dart';
import '../widgets/common_widgets.dart';
import '../widgets/forui_components.dart';

class TreadmillScreen extends StatefulWidget {
  const TreadmillScreen({super.key});

  @override
  State<TreadmillScreen> createState() => _TreadmillScreenState();
}

class _TreadmillScreenState extends State<TreadmillScreen> {
  static const Color _panelBg = FColors.textPrimary;
  static const Color _ledYellow = Color(0xFFDDF834);
  static const Color _ledOff = Color(0xFF282C34);

  int _intPart = 0;
  int _decPart = 0;
  bool _hasInput = false;
  bool _editingInt = true;

  double get _speedKmh => _intPart + (_decPart / 10.0);

  void _logTreadmillUsage() {
    if (!_hasInput || _speedKmh <= 0) return;
    FirebaseUserService.logAppUsage(
      type: 'calculator_use',
      target: 'treadmill',
      counterField: 'treadmillCalcCount',
      metadata: {'speedKmh': _speedKmh},
    );
  }

  void _adjustSpeed(int deltaTenths) {
    final baseTenths = _hasInput ? (_intPart * 10 + _decPart) : 100;
    final nextTenths = (baseTenths + deltaTenths).clamp(30, 250);
    setState(() {
      _hasInput = true;
      _intPart = nextTenths ~/ 10;
      _decPart = nextTenths % 10;
    });
    _logTreadmillUsage();
  }

  void _openNumberPicker({required bool isInteger}) {
    setState(() => _editingInt = isInteger);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: FColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final items = isInteger
            ? List.generate(23, (i) => i + 3) // 3..25 km/h
            : List.generate(10, (i) => i); // .0 .. .9
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                Text(
                  isInteger ? '시속 정수 선택 (km/h)' : '소수점 자리 선택 (.0 ~ .9)',
                  style: const TextStyle(
                    color: FColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: items.map((val) {
                    final selected = _hasInput &&
                        (isInteger ? val == _intPart : val == _decPart);
                    return SizedBox(
                      width: 60,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _hasInput = true;
                            if (isInteger) {
                              _intPart = val;
                            } else {
                              if (_intPart == 0) _intPart = 10;
                              _decPart = val;
                            }
                          });
                          Navigator.pop(ctx);
                          _logTreadmillUsage();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: selected
                              ? FColors.primary
                              : FColors.surfaceSubtle,
                          foregroundColor:
                              selected ? Colors.white : FColors.textPrimary,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          isInteger ? '$val' : '.$val',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final res = _hasInput && _speedKmh > 0
        ? RunningMath.calculateTreadmill(_speedKmh)
        : null;
    final tens = _hasInput ? (_intPart ~/ 10) : 0;
    final ones = _hasInput ? (_intPart % 10) : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FCardBox(
            padding: const EdgeInsets.all(18),
            borderRadius: 20,
            child: Column(
              children: [
                FSectionHeader(
                  title: '트레드밀 속도',
                  trailing: FBadgePill(
                    label: _hasInput
                        ? '${_speedKmh.toStringAsFixed(1)} km/h'
                        : '속도 선택',
                    backgroundColor: FColors.surfaceTint,
                    textColor: FColors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: _panelBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => _openNumberPicker(isInteger: true),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: _editingInt
                                ? Colors.white.withOpacity(0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              _SevenSegmentDigit(
                                digit: tens == 0 ? null : tens,
                                onColor: _ledYellow,
                                offColor: _ledOff,
                              ),
                              const SizedBox(width: 6),
                              _SevenSegmentDigit(
                                digit: ones,
                                onColor: _ledYellow,
                                offColor: _ledOff,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: _hasInput ? _ledYellow : _ledOff,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _openNumberPicker(isInteger: false),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: !_editingInt
                                ? Colors.white.withOpacity(0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: _SevenSegmentDigit(
                            digit: _hasInput ? _decPart : null,
                            onColor: _ledYellow,
                            offColor: _ledOff,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    IconButton.filledTonal(
                      onPressed: () => _adjustSpeed(-1),
                      style: IconButton.styleFrom(
                        backgroundColor: FColors.surfaceSubtle,
                        foregroundColor: FColors.textPrimary,
                      ),
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: Slider(
                        value: _hasInput ? _speedKmh.clamp(3.0, 25.0) : 3.0,
                        min: 3.0,
                        max: 25.0,
                        divisions: 220,
                        activeColor: FColors.primary,
                        inactiveColor: FColors.surfaceSubtle,
                        onChanged: (val) {
                          final tenths = (val * 10).round();
                          setState(() {
                            _hasInput = true;
                            _intPart = tenths ~/ 10;
                            _decPart = tenths % 10;
                          });
                        },
                        onChangeEnd: (_) => _logTreadmillUsage(),
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: () => _adjustSpeed(1),
                      style: IconButton.styleFrom(
                        backgroundColor: FColors.surfaceSubtle,
                        foregroundColor: FColors.textPrimary,
                      ),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '※ 숫자를 눌러 값을 변경해 보세요.',
                    style: TextStyle(
                      color: FColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (res != null)
            ResultCard(
              title: '예상 기록',
              rows: [
                ResultRowData(
                  label: '400m',
                  value: res.sec400m.toStringAsFixed(1),
                  unit: '초',
                ),
                ResultRowData(
                  label: '1km',
                  value: RunningMath.formatPrime(res.sec1km),
                ),
                ResultRowData(
                  label: '3km',
                  value: RunningMath.formatPrime(res.sec3km),
                ),
                ResultRowData(
                  label: '5km',
                  value: RunningMath.formatPrime(res.sec5km),
                ),
                ResultRowData(
                  label: '10km',
                  value: RunningMath.formatPrime(res.sec10km),
                ),
                ResultRowData(
                  label: 'half',
                  value: RunningMath.formatPrime(res.secHalf),
                ),
                ResultRowData(
                  label: 'full',
                  value: RunningMath.formatPrime(res.secFull),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SevenSegmentDigit extends StatelessWidget {
  final int? digit;
  final Color onColor;
  final Color offColor;

  const _SevenSegmentDigit({
    required this.digit,
    required this.onColor,
    required this.offColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 124,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(10),
      ),
      child: CustomPaint(
        painter: _SevenSegmentPainter(
          digit: digit,
          onColor: onColor,
          offColor: offColor,
        ),
      ),
    );
  }
}

class _SevenSegmentPainter extends CustomPainter {
  final int? digit;
  final Color onColor;
  final Color offColor;

  _SevenSegmentPainter({
    required this.digit,
    required this.onColor,
    required this.offColor,
  });

  // Segments: a(top), b(top-right), c(bottom-right), d(bottom), e(bottom-left), f(top-left), g(middle)
  static const Map<int, List<bool>> _digitSegments = {
    0: [true, true, true, true, true, true, false],
    1: [false, true, true, false, false, false, false],
    2: [true, true, false, true, true, false, true],
    3: [true, true, true, true, false, false, true],
    4: [false, true, true, false, false, true, true],
    5: [true, false, true, true, false, true, true],
    6: [true, false, true, true, true, true, true],
    7: [true, true, true, false, false, false, false],
    8: [true, true, true, true, true, true, true],
    9: [true, true, true, true, false, true, true],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final segments =
        digit == null ? List<bool>.filled(7, false) : _digitSegments[digit]!;
    final w = size.width;
    final h = size.height;
    final t = w * 0.16; // segment thickness
    final halfH = h / 2;
    const double gap = 2.5;

    void drawH(double x1, double x2, double y, bool on) {
      final paint = Paint()..color = on ? onColor : offColor;
      final path = Path()
        ..moveTo(x1 + gap, y)
        ..lineTo(x1 + t * 0.5 + gap, y - t * 0.5)
        ..lineTo(x2 - t * 0.5 - gap, y - t * 0.5)
        ..lineTo(x2 - gap, y)
        ..lineTo(x2 - t * 0.5 - gap, y + t * 0.5)
        ..lineTo(x1 + t * 0.5 + gap, y + t * 0.5)
        ..close();
      canvas.drawPath(path, paint);
    }

    void drawV(double x, double y1, double y2, bool on) {
      final paint = Paint()..color = on ? onColor : offColor;
      final path = Path()
        ..moveTo(x, y1 + gap)
        ..lineTo(x + t * 0.5, y1 + t * 0.5 + gap)
        ..lineTo(x + t * 0.5, y2 - t * 0.5 - gap)
        ..lineTo(x, y2 - gap)
        ..lineTo(x - t * 0.5, y2 - t * 0.5 - gap)
        ..lineTo(x - t * 0.5, y1 + t * 0.5 + gap)
        ..close();
      canvas.drawPath(path, paint);
    }

    drawH(t * 0.5, w - t * 0.5, t * 0.5, segments[0]); // a
    drawV(w - t * 0.5, t * 0.5, halfH, segments[1]); // b
    drawV(w - t * 0.5, halfH, h - t * 0.5, segments[2]); // c
    drawH(t * 0.5, w - t * 0.5, h - t * 0.5, segments[3]); // d
    drawV(t * 0.5, halfH, h - t * 0.5, segments[4]); // e
    drawV(t * 0.5, t * 0.5, halfH, segments[5]); // f
    drawH(t * 0.5, w - t * 0.5, halfH, segments[6]); // g
  }

  @override
  bool shouldRepaint(covariant _SevenSegmentPainter oldDelegate) {
    return oldDelegate.digit != digit;
  }
}
