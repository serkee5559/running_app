import 'package:flutter/material.dart';
import '../services/firebase_run_service.dart';
import '../utils/running_math.dart';
import '../widgets/common_widgets.dart';

class TrackCalculatorScreen extends StatefulWidget {
  const TrackCalculatorScreen({super.key});

  @override
  State<TrackCalculatorScreen> createState() => _TrackCalculatorScreenState();
}

class _TrackCalculatorScreenState extends State<TrackCalculatorScreen> {
  static const Color _brickRed = Color(0xFF5B5CE6);
  static const Color _darkBrick = Color(0xFF084F47);
  static const Color _lightTab = Color(0xFFDDF2EF);
  static const Color _footerBg = Color(0xFF17A595);

  int _tabIndex = 0; // 0: 1rap, 1: 거리/시간, 2: 페이스

  // Tab 0: 1rap (empty by default)
  int? _lapSeconds;

  // Tab 1: 거리/시간 (0 by default)
  int _distInt = 0;
  int _distDec = 0;
  int _durHour = 0;
  int _durMin = 0;
  int _durSec = 0;

  // Tab 2: 페이스 (empty by default)
  int? _paceMin;
  int? _paceSec;
  int? _lapsCount;

  TrackResult? _result;

  static const List<String> _tabs = ['1rap', '거리/시간', '페이스'];

  void _calculate() {
    if (_tabIndex == 0) {
      if (_lapSeconds == null || _lapSeconds! <= 0) {
        _showInputHint('400m 랩 타임(초)을 선택해 주세요.');
        return;
      }
      setState(() {
        _result = RunningMath.calculateTrackFrom1Lap(_lapSeconds!);
      });
      FirebaseUserService.logAppUsage(
        type: 'calculator_use',
        target: 'track',
        counterField: 'trackCalcCount',
        metadata: {'mode': '1rap', 'lapSeconds': _lapSeconds},
      );
    } else if (_tabIndex == 1) {
      final km = _distInt + (_distDec / 10.0);
      final totalSec = _durHour * 3600 + _durMin * 60 + _durSec;
      if (km <= 0 || totalSec <= 0) {
        _showInputHint('총 거리와 총 시간을 입력해 주세요.');
        return;
      }
      setState(() {
        _result = RunningMath.calculateTrackFromDistanceTime(
          distanceKm: km,
          totalSeconds: totalSec,
        );
      });
      FirebaseUserService.logAppUsage(
        type: 'calculator_use',
        target: 'track',
        counterField: 'trackCalcCount',
        metadata: {
          'mode': 'distance_time',
          'distanceKm': km,
          'totalSeconds': totalSec,
        },
      );
    } else {
      if (_paceMin == null || _paceSec == null || _lapsCount == null) {
        _showInputHint('페이스와 Laps를 선택해 주세요.');
        return;
      }
      final paceSec = _paceMin! * 60 + _paceSec!;
      setState(() {
        _result = RunningMath.calculateTrackFromPaceLaps(
          paceSecPerKm: paceSec,
          laps: _lapsCount!,
        );
      });
      FirebaseUserService.logAppUsage(
        type: 'calculator_use',
        target: 'track',
        counterField: 'trackCalcCount',
        metadata: {
          'mode': 'pace',
          'paceSecPerKm': paceSec,
          'laps': _lapsCount,
        },
      );
    }
  }

  void _showInputHint(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatMinSecKorean(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '$m분 $s초';
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: _brickRed,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: _brickRed.withOpacity(0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(18)),
                  child: Row(
                    children: List.generate(_tabs.length, (i) {
                      final selected = i == _tabIndex;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _tabIndex = i;
                              _result = null;
                            });
                          },
                          child: Container(
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected ? _brickRed : _lightTab,
                              border: i < _tabs.length - 1
                                  ? Border(
                                      right: BorderSide(
                                        color: Colors.white.withOpacity(0.6),
                                      ),
                                    )
                                  : null,
                            ),
                            child: Text(
                              _tabs[i],
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : _brickRed,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
                  child: _buildTabBody(),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                  decoration: const BoxDecoration(
                    color: _footerBg,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(18),
                    ),
                  ),
                  child: CalcSubmitButton(
                    onPressed: _calculate,
                    backgroundColor: _darkBrick,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_result != null)
            ResultCard(
              title: '필요한 페이스',
              rows: _buildResultRows(),
            ),
        ],
      ),
    );
  }

  Widget _buildTabBody() {
    if (_tabIndex == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              const Text(
                '400m',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StyledDropdown<int?>(
                  label: '400m 랩 타임 (초)',
                  value: _lapSeconds,
                  hint: '선택',
                  items: List.generate(
                    151,
                    (i) => i + 50,
                  )
                      .map((sec) => DropdownMenuItem<int?>(
                            value: sec,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$sec'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _lapSeconds = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                '초',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (_lapSeconds != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 26),
              child: Text(
                _formatMinSecKorean(_lapSeconds!),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.85),
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ],
      );
    } else if (_tabIndex == 1) {
      return Column(
        children: [
          const LabeledDivider(label: '총 거리'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StyledDropdown<int>(
                  label: '총 거리 (km)',
                  value: _distInt,
                  items: List.generate(51, (i) => i)
                      .map((d) => DropdownMenuItem(
                            value: d,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$d'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _distInt = v);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: StyledDropdown<int>(
                  label: '총 거리 (소수점)',
                  value: _distDec,
                  items: List.generate(10, (i) => i)
                      .map((d) => DropdownMenuItem(
                            value: d,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$d'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _distDec = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'km',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const LabeledDivider(label: '총 시간'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StyledDropdown<int>(
                  label: '시',
                  value: _durHour,
                  items: List.generate(10, (i) => i)
                      .map((h) => DropdownMenuItem(
                            value: h,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$h'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _durHour = v);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('시', style: TextStyle(color: Colors.white)),
              ),
              Expanded(
                child: StyledDropdown<int>(
                  label: '분',
                  value: _durMin,
                  items: List.generate(60, (i) => i)
                      .map((m) => DropdownMenuItem(
                            value: m,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$m'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _durMin = v);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('분', style: TextStyle(color: Colors.white)),
              ),
              Expanded(
                child: StyledDropdown<int>(
                  label: '초',
                  value: _durSec,
                  items: List.generate(60, (i) => i)
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$s'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _durSec = v);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Text('초', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ],
      );
    } else {
      return Column(
        children: [
          const LabeledDivider(label: '페이스'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StyledDropdown<int?>(
                  label: '페이스 (분)',
                  value: _paceMin,
                  hint: '분',
                  items: List.generate(13, (i) => i + 2)
                      .map((m) => DropdownMenuItem<int?>(
                            value: m,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$m'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _paceMin = v);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  ':',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: StyledDropdown<int?>(
                  label: '페이스 (초)',
                  value: _paceSec,
                  hint: '초',
                  items: List.generate(60, (i) => i)
                      .map((s) => DropdownMenuItem<int?>(
                            value: s,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text(s.toString().padLeft(2, '0')),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _paceSec = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const LabeledDivider(label: 'Laps'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StyledDropdown<int?>(
                  label: 'Laps',
                  value: _lapsCount,
                  hint: '선택',
                  items: List.generate(105, (i) => i + 1)
                      .map((l) => DropdownMenuItem<int?>(
                            value: l,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('$l'),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _lapsCount = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Laps',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      );
    }
  }

  List<ResultRowData> _buildResultRows() {
    final r = _result!;
    if (_tabIndex == 0) {
      return [
        ResultRowData(
          label: '시속',
          value: r.speedKmh.toStringAsFixed(1),
          unit: 'km/h',
        ),
        ResultRowData(
          label: '1km',
          value: RunningMath.formatMmSs(r.secPerKm ?? 0),
        ),
      ];
    } else if (_tabIndex == 1) {
      return [
        ResultRowData(
          label: 'Laps',
          value: '${r.laps ?? 0}',
          unit: 'Laps',
        ),
        ResultRowData(
          label: '시속',
          value: r.speedKmh.toStringAsFixed(1),
          unit: 'km/h',
        ),
        ResultRowData(
          label: '400m',
          value: (r.lap400Seconds ?? 0).toStringAsFixed(1),
          unit: '초',
        ),
        ResultRowData(
          label: '1km',
          value: RunningMath.formatMmSs(r.secPerKm ?? 0),
        ),
      ];
    } else {
      return [
        ResultRowData(
          label: '총거리',
          value: '${r.totalMeters ?? 0}',
          unit: 'm',
        ),
        ResultRowData(
          label: '총시간',
          value: RunningMath.formatColon(r.totalSeconds ?? 0),
        ),
        ResultRowData(
          label: '시속',
          value: r.speedKmh.toStringAsFixed(1),
          unit: 'km/h',
        ),
        ResultRowData(
          label: '400m',
          value: (r.lap400Seconds ?? 0).toStringAsFixed(1),
          unit: '초',
        ),
      ];
    }
  }
}
