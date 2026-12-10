import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'pace_calculator_screen.dart';
import 'track_calculator_screen.dart';
import 'treadmill_screen.dart';
import 'vo2max_screen.dart';

class CalculatorsScreen extends StatefulWidget {
  const CalculatorsScreen({super.key});

  @override
  State<CalculatorsScreen> createState() => _CalculatorsScreenState();
}

class _CalculatorsScreenState extends State<CalculatorsScreen> {
  int _subIndex = 0;

  static const List<({String label, Color color, Widget screen})> _subMenus = [
    (
      label: '페이스',
      color: AppColors.blue,
      screen: PaceCalculatorScreen(),
    ),
    (
      label: '트랙',
      color: AppColors.teal,
      screen: TrackCalculatorScreen(),
    ),
    (
      label: 'VO2Max',
      color: AppColors.cobalt,
      screen: Vo2MaxScreen(),
    ),
    (
      label: '트레드밀',
      color: AppColors.navy,
      screen: TreadmillScreen(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final active = _subMenus[_subIndex];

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
              children: List.generate(_subMenus.length, (i) {
                final item = _subMenus[i];
                final selected = i == _subIndex;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _subIndex = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? active.color : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item.label,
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
        Expanded(child: active.screen),
      ],
    );
  }
}
