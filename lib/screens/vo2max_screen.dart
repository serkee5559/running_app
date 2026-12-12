import 'package:flutter/material.dart';
import '../services/firebase_run_service.dart';
import '../utils/running_math.dart';
import '../widgets/common_widgets.dart';
import '../widgets/forui_components.dart';

class Vo2MaxScreen extends StatefulWidget {
  const Vo2MaxScreen({super.key});

  @override
  State<Vo2MaxScreen> createState() => _Vo2MaxScreenState();
}

class _Vo2MaxScreenState extends State<Vo2MaxScreen> {
  int _selectedDistanceIdx = 2; // Default 10km
  int _hours = 0;
  int _minutes = 0;
  int _seconds = 0;

  Vo2MaxResult? _result;

  static const List<String> _labels = ['1.5km', '5km', '10km', 'half', 'full'];
  static const List<double> _meters = [1500, 5000, 10000, 21097.5, 42195];

  void _calculate() {
    final totalSec = _hours * 3600 + _minutes * 60 + _seconds;
    if (totalSec <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('본인 기록 시간을 입력해 주세요.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    setState(() {
      _result = RunningMath.calculateVo2Max(
        distanceMeters: _meters[_selectedDistanceIdx],
        totalSeconds: totalSec,
      );
    });
    FirebaseUserService.logAppUsage(
      type: 'calculator_use',
      target: 'vo2max',
      counterField: 'vo2maxCalcCount',
      metadata: {
        'distance': _labels[_selectedDistanceIdx],
        'totalSeconds': totalSec,
        'vo2max': _result!.vo2max,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
      child: Column(
        children: [
          FCardBox(
            padding: const EdgeInsets.all(18),
            borderRadius: 20,
            child: Column(
              children: [
                const LabeledDivider(label: '본인 기록 입력'),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: FColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: List.generate(_labels.length, (i) {
                      final selected = i == _selectedDistanceIdx;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _selectedDistanceIdx = i);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            curve: Curves.easeOutCubic,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? FColors.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              _labels[i],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: selected
                                    ? Colors.white
                                    : FColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: StyledDropdown<int>(
                        label: '시',
                        value: _hours,
                        items: List.generate(
                          10,
                          (i) => DropdownMenuItem(
                            value: i,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$i'),
                            ),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setState(() => _hours = v);
                        },
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '시',
                        style: TextStyle(
                          color: FColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: StyledDropdown<int>(
                        label: '분',
                        value: _minutes,
                        items: List.generate(
                          60,
                          (i) => DropdownMenuItem(
                            value: i,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$i'),
                            ),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setState(() => _minutes = v);
                        },
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '분',
                        style: TextStyle(
                          color: FColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: StyledDropdown<int>(
                        label: '초',
                        value: _seconds,
                        items: List.generate(
                          60,
                          (i) => DropdownMenuItem(
                            value: i,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$i'),
                            ),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setState(() => _seconds = v);
                        },
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Text(
                        '초',
                        style: TextStyle(
                          color: FColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '※ 자료 출처 - Jack Daniels의 러닝 공식',
                    style: TextStyle(
                      color: FColors.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                CalcSubmitButton(
                  onPressed: _calculate,
                  backgroundColor: FColors.primary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_result != null)
            ResultCard(
              title: '예상 기록',
              rows: [
                ResultRowData(
                  label: 'vo2max',
                  value: _result!.vo2max.toStringAsFixed(1),
                  unit: '(ml/kg/min)',
                ),
                ResultRowData(
                  label: '1.5km',
                  value: RunningMath.formatColon(_result!.sec1500m),
                ),
                ResultRowData(
                  label: '5km',
                  value: RunningMath.formatColon(_result!.sec5km),
                ),
                ResultRowData(
                  label: '10km',
                  value: RunningMath.formatColon(_result!.sec10km),
                ),
                ResultRowData(
                  label: 'half',
                  value: RunningMath.formatColon(_result!.secHalf),
                ),
                ResultRowData(
                  label: 'full',
                  value: RunningMath.formatColon(_result!.secFull),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
