import 'package:flutter/material.dart';
import 'forui_components.dart';

class LabeledDivider extends StatelessWidget {
  final String label;
  final Color color;

  const LabeledDivider({
    super.key,
    required this.label,
    this.color = FColors.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            color: FColors.divider,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            color: FColors.divider,
          ),
        ),
      ],
    );
  }
}

class StyledDropdown<T> extends StatelessWidget {
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? label;
  final String? hint;
  final Color? fillColor;
  final Color textColor;

  const StyledDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.hint,
    this.fillColor,
    this.textColor = FColors.textPrimary,
  });

  Widget _unwrapAlign(Widget w) {
    if (w is Align && w.child != null) {
      return w.child!;
    }
    return w;
  }

  DropdownMenuItem<T>? _findSelectedItem() {
    for (final item in items) {
      if (item.value == value) {
        return item;
      }
    }
    return null;
  }

  Future<void> _openBottomSheet(BuildContext context) async {
    if (items.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final maxHeight = MediaQuery.of(ctx).size.height * 0.55;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    label ?? hint ?? '항목 선택',
                    textAlign: TextAlign.left,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: FColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (_, index) {
                      final item = items[index];
                      final isSelected = item.value == value;
                      return Material(
                        color: isSelected
                            ? FColors.surfaceTint
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.pop(ctx);
                            onChanged(item.value);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 24),
                                Expanded(
                                  child: DefaultTextStyle.merge(
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? FColors.primary
                                          : FColors.textPrimary,
                                    ),
                                    child: Center(
                                      child: _unwrapAlign(item.child),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 24,
                                  child: isSelected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: FColors.primary,
                                          size: 20,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedItem = _findSelectedItem();

    return Material(
      color: fillColor ?? FColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openBottomSheet(context),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const SizedBox(width: 16),
              Expanded(
                child: selectedItem != null
                    ? DefaultTextStyle.merge(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                        child: Center(
                          child: _unwrapAlign(selectedItem.child),
                        ),
                      )
                    : Center(
                        child: Text(
                          hint ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: FColors.textMuted,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
              Icon(
                Icons.expand_more_rounded,
                color: FColors.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ResultRowData {
  final String label;
  final String value;
  final String? unit;

  const ResultRowData({
    required this.label,
    required this.value,
    this.unit,
  });
}

class ResultCard extends StatelessWidget {
  final String title;
  final List<ResultRowData> rows;

  const ResultCard({
    super.key,
    required this.title,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    return FCardBox(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FSectionHeader(
            title: title,
            trailing: const FBadgePill(
              label: '계산 결과',
              backgroundColor: FColors.surfaceTint,
              textColor: FColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                color: FColors.divider,
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(
                      rows[i].label,
                      style: const TextStyle(
                        fontSize: 14,
                        color: FColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    rows[i].value,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: FColors.textPrimary,
                      letterSpacing: -0.3,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (rows[i].unit != null) ...[
                    const SizedBox(width: 4),
                    Text(
                      rows[i].unit!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: FColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class CalcSubmitButton extends StatelessWidget {
  final VoidCallback onPressed;
  final Color backgroundColor;
  final String label;

  const CalcSubmitButton({
    super.key,
    required this.onPressed,
    this.backgroundColor = FColors.primary,
    this.label = '계산',
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: Colors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
