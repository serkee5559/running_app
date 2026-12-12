import 'package:flutter/material.dart';
import '../widgets/forui_components.dart';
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

  static const List<({String label, Widget screen})> _subMenus = [
    (label: '페이스', screen: PaceCalculatorScreen()),
    (label: '트랙', screen: TrackCalculatorScreen()),
    (label: 'VO2Max', screen: Vo2MaxScreen()),
    (label: '트레드밀', screen: TreadmillScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final active = _subMenus[_subIndex];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: FColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: List.generate(_subMenus.length, (i) {
                final item = _subMenus[i];
                final selected = i == _subIndex;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _subIndex = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected
                              ? FColors.textPrimary
                              : FColors.textSecondary,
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
