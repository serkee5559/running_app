import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firebase_run_service.dart';
import '../utils/running_math.dart';
import '../widgets/common_widgets.dart';
import '../widgets/forui_components.dart';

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
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
      child: Column(
        children: [
          FCardBox(
            padding: const EdgeInsets.all(18),
            borderRadius: 20,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: FColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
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
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            curve: Curves.easeOutCubic,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? FColors.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              _tabs[i],
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected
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
                const SizedBox(height: 18),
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
                        color: FColors.surfaceTint,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _applyPresetSeconds(p.seconds),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                p.title,
                                style: const TextStyle(
                                  color: FColors.primary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                p.subtitle,
                                style: const TextStyle(
                                  color: FColors.textSecondary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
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
                  StyledDropdown<double>(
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
                const SizedBox(height: 16),
                if (_history.isNotEmpty) ...[
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _history.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final item = _history[index];
                        return Material(
                          color: FColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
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
                                _minutes = (item.totalSeconds % 3600) ~/ 60;
                                _seconds = item.totalSeconds % 60;
                              });
                              _calculate(saveToHistory: false);
                            },
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    item.tag,
                                    style: const TextStyle(
                                      color: FColors.primary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    item.label,
                                    style: const TextStyle(
                                      color: FColors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                CalcSubmitButton(
                  onPressed: () => _calculate(saveToHistory: true),
                  backgroundColor: FColors.primary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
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
