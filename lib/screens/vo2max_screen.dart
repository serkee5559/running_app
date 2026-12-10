import 'package:flutter/material.dart';
import '../services/firebase_run_service.dart';
import '../utils/running_math.dart';
import '../widgets/common_widgets.dart';

class Vo2MaxScreen extends StatefulWidget {
  const Vo2MaxScreen({super.key});

  @override
  State<Vo2MaxScreen> createState() => _Vo2MaxScreenState();
}

class _Vo2MaxScreenState extends State<Vo2MaxScreen> {
  static const Color _vividRed = Color(0xFF2352C4);
  static const Color _darkRed = Color(0xFF11296B);
  static const Color _footerRed = Color(0xFF3F70E0);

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
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: _vividRed,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: _vividRed.withOpacity(0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                  child: Column(
                    children: [
                      const LabeledDivider(label: '본인 기록 입력'),
                      const SizedBox(height: 14),
                      Row(
                        children: List.generate(_labels.length, (i) {
                          final selected = i == _selectedDistanceIdx;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: i < _labels.length - 1 ? 6 : 0,
                              ),
                              child: GestureDetector(
                                onTap: () {
                                  setState(() => _selectedDistanceIdx = i);
                                },
                                child: Container(
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? Colors.white
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.3,
                                    ),
                                  ),
                                  child: Text(
                                    _labels[i],
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          selected ? _vividRed : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 18),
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
                            child:
                                Text('시', style: TextStyle(color: Colors.white)),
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
                            child:
                                Text('분', style: TextStyle(color: Colors.white)),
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
                            child:
                                Text('초', style: TextStyle(color: Colors.white)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          '※ 자료 출처 - Jack Daniels의 러닝 공식',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  decoration: const BoxDecoration(
                    color: _footerRed,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(18),
                    ),
                  ),
                  child: CalcSubmitButton(
                    onPressed: _calculate,
                    backgroundColor: _darkRed,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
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
