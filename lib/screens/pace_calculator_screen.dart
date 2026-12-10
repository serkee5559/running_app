import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firebase_run_service.dart';
import '../utils/running_math.dart';
import '../widgets/common_widgets.dart';

class _PacePreset {
  final String title;
  final String subtitle;
  final int seconds;

  const _PacePreset({
    required this.title,
    required this.subtitle,
    required this.seconds,
  });
}

class _HistoryItem {
  final String tag;
  final String label;
  final double distanceKm;
  final int totalSeconds;

  const _HistoryItem({
    required this.tag,
    required this.label,
    required this.distanceKm,
    required this.totalSeconds,
  });

  Map<String, dynamic> toJson() => {
        'tag': tag,
        'label': label,
        'distanceKm': distanceKm,
        'totalSeconds': totalSeconds,
      };

  factory _HistoryItem.fromJson(Map<String, dynamic> json) => _HistoryItem(
        tag: json['tag'] as String,
        label: json['label'] as String,
        distanceKm: (json['distanceKm'] as num).toDouble(),
        totalSeconds: json['totalSeconds'] as int,
      );
}

class PaceCalculatorScreen extends StatefulWidget {
  const PaceCalculatorScreen({super.key});

  @override
  State<PaceCalculatorScreen> createState() => _PaceCalculatorScreenState();
}

class _PaceCalculatorScreenState extends State<PaceCalculatorScreen> {
  static const Color _primaryBlue = Color(0xFF5B5CE6);
  static const Color _darkBlue = Color(0xFF1F477B);
  static const Color _lightTab = Color(0xFFDCE7FB);
  static const String _historyPrefKey = 'pace_calc_history_v1';

  int _selectedTabIndex = 1; // Default 10km
  int _hours = 0;
  int _minutes = 0;
  int _seconds = 0;
  double _customKm = 10.0;

  PaceCalculationResult? _result;
  List<_HistoryItem> _history = [];

  static const List<String> _tabs = ['5km', '10km', '하프', '풀코스', 'etc.'];

  static const Map<int, List<_PacePreset>> _presetsByTab = {
    0: [
      _PacePreset(title: "17'↓", subtitle: '전국구 러너', seconds: 17 * 60),
      _PacePreset(title: "19'↓", subtitle: '신세계 입성', seconds: 19 * 60),
      _PacePreset(title: "21'↓", subtitle: '고통러너', seconds: 21 * 60),
      _PacePreset(title: "23'↓", subtitle: '중급러너', seconds: 23 * 60),
      _PacePreset(title: "25'↓", subtitle: '초보러너', seconds: 25 * 60),
      _PacePreset(title: "30'↓", subtitle: '조기축구남', seconds: 30 * 60),
    ],
    1: [
      _PacePreset(title: "36'↓", subtitle: '전국구 러너', seconds: 36 * 60),
      _PacePreset(title: "40'↓", subtitle: '신세계 입성', seconds: 40 * 60),
      _PacePreset(title: "43'↓", subtitle: '고통러너', seconds: 43 * 60),
      _PacePreset(title: "45'↓", subtitle: '중급러너', seconds: 45 * 60),
      _PacePreset(title: "50'↓", subtitle: '초보러너', seconds: 50 * 60),
      _PacePreset(title: "1h↓", subtitle: '조기축구남', seconds: 60 * 60),
    ],
    2: [
      _PacePreset(title: "1h15'↓", subtitle: '전국구 러너', seconds: 75 * 60),
      _PacePreset(title: "1h25'↓", subtitle: '신세계 입성', seconds: 85 * 60),
      _PacePreset(title: "1h30'↓", subtitle: '서브 90', seconds: 90 * 60),
      _PacePreset(title: "1h40'↓", subtitle: '중급러너', seconds: 100 * 60),
      _PacePreset(title: "1h50'↓", subtitle: '초보러너', seconds: 110 * 60),
      _PacePreset(title: "2h↓", subtitle: '완주 목표', seconds: 120 * 60),
    ],
    3: [
      _PacePreset(title: "2h40'↓", subtitle: '전국구 러너', seconds: 160 * 60),
      _PacePreset(title: "2h59'↓", subtitle: '서브 3', seconds: 179 * 60),
      _PacePreset(title: "3h15'↓", subtitle: '고수 러너', seconds: 195 * 60),
      _PacePreset(title: "3h30'↓", subtitle: '중급러너', seconds: 210 * 60),
      _PacePreset(title: "4h↓", subtitle: '서브 4', seconds: 240 * 60),
      _PacePreset(title: "4h30'↓", subtitle: '완주 목표', seconds: 270 * 60),
    ],
  };

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyPrefKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      if (mounted) {
        setState(() {
          _history = decoded
              .map((e) => _HistoryItem.fromJson(e as Map<String, dynamic>))
              .toList();
        });
      }
    }
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyPrefKey,
      jsonEncode(_history.map((e) => e.toJson()).toList()),
    );
  }

  double get _currentDistanceKm {
    switch (_selectedTabIndex) {
      case 0:
        return 5.0;
      case 1:
        return 10.0;
      case 2:
        return RunningMath.halfKm;
      case 3:
        return RunningMath.fullKm;
      default:
        return _customKm;
    }
  }

  void _applyPresetSeconds(int totalSeconds) {
    setState(() {
      _hours = totalSeconds ~/ 3600;
      _minutes = (totalSeconds % 3600) ~/ 60;
      _seconds = totalSeconds % 60;
    });
    _calculate(saveToHistory: true);
  }

  void _calculate({bool saveToHistory = true}) {
    final totalSec = _hours * 3600 + _minutes * 60 + _seconds;
    if (totalSec <= 0) {
      setState(() => _result = null);
      if (saveToHistory) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('시간을 입력해 주세요.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    final distance = _currentDistanceKm;
    final res = RunningMath.calculatePace(
      distanceKm: distance,
      totalSeconds: totalSec,
    );

    setState(() {
      _result = res;
      if (saveToHistory) {
        final tag = _selectedTabIndex == 4
            ? '${distance.toStringAsFixed(distance % 1 == 0 ? 0 : 1)}km'
            : _tabs[_selectedTabIndex];
        final item = _HistoryItem(
          tag: tag,
          label: RunningMath.formatPrime(totalSec),
          distanceKm: distance,
          totalSeconds: totalSec,
        );
        _history.removeWhere(
            (h) => h.tag == item.tag && h.totalSeconds == item.totalSeconds);
        _history.insert(0, item);
        if (_history.length > 10) {
          _history = _history.sublist(0, 10);
        }
      }
    });

    if (saveToHistory) {
      _saveHistory();
      FirebaseUserService.logAppUsage(
        type: 'calculator_use',
        target: 'pace',
        counterField: 'paceCalcCount',
        metadata: {
          'distanceKm': distance,
          'totalSeconds': totalSec,
          'pace': RunningMath.formatPrime(res.secPerKm),
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = _presetsByTab[_selectedTabIndex];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: _primaryBlue,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: _primaryBlue.withOpacity(0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                // Top Tabs
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(18)),
                  child: Row(
                    children: List.generate(_tabs.length, (i) {
                      final isSelected = i == _selectedTabIndex;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedTabIndex = i;
                              _result = null;
                            });
                          },
                          child: Container(
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected ? _primaryBlue : _lightTab,
                              border: i < _tabs.length - 1
                                  ? Border(
                                      right: BorderSide(
                                        color:
                                            Colors.white.withOpacity(0.5),
                                        width: 1,
                                      ),
                                    )
                                  : null,
                            ),
                            child: Text(
                              _tabs[i],
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: isSelected ? Colors.white : _primaryBlue,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Column(
                    children: [
                      if (presets != null) ...[
                        const LabeledDivider(label: '자동계산'),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: presets.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                            childAspectRatio: 1.55,
                          ),
                          itemBuilder: (context, index) {
                            final p = presets[index];
                            return Material(
                              color: Colors.white.withOpacity(0.22),
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => _applyPresetSeconds(p.seconds),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      p.title,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      p.subtitle,
                                      style: TextStyle(
                                        color:
                                            Colors.white.withOpacity(0.9),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                      ] else ...[
                        const LabeledDivider(label: '직접 거리 입력'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: StyledDropdown<double>(
                                label: '거리 (km)',
                                value: _customKm,
                                items: [
                                  3.0,
                                  5.0,
                                  7.0,
                                  10.0,
                                  12.0,
                                  15.0,
                                  20.0,
                                  30.0,
                                  32.195,
                                  50.0,
                                ]
                                    .map((km) => DropdownMenuItem<double>(
                                          value: km,
                                          child: Text(
                                            '${km % 1 == 0 ? km.toInt() : km} km',
                                            textAlign: TextAlign.right,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() => _customKm = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                      ],
                      const LabeledDivider(label: '수동계산'),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: StyledDropdown<int>(
                              label: '시간',
                              value: _hours,
                              items: List.generate(
                                10,
                                (i) => DropdownMenuItem(
                                  value: i,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Text('$i시간'),
                                  ),
                                ),
                              ),
                              onChanged: (v) {
                                if (v != null) setState(() => _hours = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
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
                                    child: Text('$i분'),
                                  ),
                                ),
                              ),
                              onChanged: (v) {
                                if (v != null) setState(() => _minutes = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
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
                                    child: Text('$i초'),
                                  ),
                                ),
                              ),
                              onChanged: (v) {
                                if (v != null) setState(() => _seconds = v);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Bottom bar with history chips + 계산 button
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.08),
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(18),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _history.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 6),
                            itemBuilder: (context, index) {
                              final item = _history[index];
                              return InkWell(
                                onTap: () {
                                  setState(() {
                                    if (item.tag == '5km') {
                                      _selectedTabIndex = 0;
                                    } else if (item.tag == '10km') {
                                      _selectedTabIndex = 1;
                                    } else if (item.tag == '하프') {
                                      _selectedTabIndex = 2;
                                    } else if (item.tag == '풀코스') {
                                      _selectedTabIndex = 3;
                                    } else {
                                      _selectedTabIndex = 4;
                                      _customKm = item.distanceKm;
                                    }
                                    _hours = item.totalSeconds ~/ 3600;
                                    _minutes =
                                        (item.totalSeconds % 3600) ~/ 60;
                                    _seconds = item.totalSeconds % 60;
                                  });
                                  _calculate(saveToHistory: false);
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color:
                                          Colors.white.withOpacity(0.5),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          item.tag,
                                          style: const TextStyle(
                                            color: _primaryBlue,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        item.label,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 88,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: () => _calculate(saveToHistory: true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _darkBlue,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            '계산',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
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
          const SizedBox(height: 16),
          if (_result != null)
            ResultCard(
              title: '필요한 페이스',
              rows: [
                ResultRowData(
                  label: '시속',
                  value: _result!.speedKmh.toStringAsFixed(1),
                  unit: 'km/h',
                ),
                ResultRowData(
                  label: '400m',
                  value: '${_result!.lap400Sec}"',
                ),
                ResultRowData(
                  label: '1km',
                  value: RunningMath.formatPrime(_result!.secPerKm),
                ),
                ResultRowData(
                  label: '5km',
                  value: RunningMath.formatPrime(_result!.sec5km),
                ),
                ResultRowData(
                  label: '10km',
                  value: RunningMath.formatPrime(_result!.sec10km),
                ),
                ResultRowData(
                  label: 'half',
                  value: RunningMath.formatPrime(_result!.secHalf),
                ),
                ResultRowData(
                  label: 'full',
                  value: RunningMath.formatPrime(_result!.secFull),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
