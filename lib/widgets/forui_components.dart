import 'package:flutter/material.dart';

/// Forui + MEMORIC 스타일의 플랫 디자인 토큰 및 공통 컴포넌트
class FColors {
  static const Color canvas = Color(0xFFF6F8FB);
  static const Color surface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF4F6FA);
  static const Color surfaceTint = Color(0xFFF0F9FD);
  static const Color border = Color(0xFFE7ECF2);
  static const Color borderTint = Color(0xFFD5E9FC);
  static const Color divider = Color(0xFFF1F3F7);
  static const Color primary = Color(0xFF3592FD);
  static const Color primaryDark = Color(0xFF237FEA);
  static const Color emerald = Color(0xFF10B981);
  static const Color textPrimary = Color(0xFF181B20);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textMuted = Color(0xFF9CA3AF);
}

/// 그림자 없이 1px 보더로 경계를 구분하는 표준 카드
class FCardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;
  final double borderRadius;

  const FCardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.backgroundColor = FColors.surface,
    this.borderColor = FColors.border,
    this.borderRadius = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: child,
    );
  }
}

/// Forui FTabs 스타일의 세그먼트 컨트롤
class FSegmentedTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  const FSegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = const EdgeInsets.all(3),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: FColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: FColors.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(labels.length, (idx) {
          final selected = idx == selectedIndex;
          return GestureDetector(
            onTap: () => onChanged(idx),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: selected
                    ? Border.all(color: FColors.border, width: 1)
                    : null,
              ),
              child: Text(
                labels[idx],
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? FColors.textPrimary : FColors.textSecondary,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Forui FBadge 스타일의 필 배지
class FBadgePill extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final Color? borderColor;
  final IconData? icon;
  final VoidCallback? onTap;

  const FBadgePill({
    super.key,
    required this.label,
    this.backgroundColor = FColors.surfaceTint,
    this.textColor = FColors.primary,
    this.borderColor,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          if (icon != null) ...[
            const SizedBox(width: 4),
            Icon(icon, size: 14, color: textColor),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: content,
    );
  }
}

/// Forui FTileGroup 스타일의 그룹형 리스트 카드
class FTileGroup extends StatelessWidget {
  final List<Widget> children;
  final double borderRadius;

  const FTileGroup({
    super.key,
    required this.children,
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: FColors.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: FColors.border, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                color: FColors.divider,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Forui FTile 스타일의 리스트 아이템
class FTileItem extends StatelessWidget {
  final IconData leadingIcon;
  final Color leadingIconColor;
  final Color leadingBgColor;
  final String title;
  final String subtitle;
  final String trailingTitle;
  final String? trailingSubtitle;
  final VoidCallback? onTap;

  const FTileItem({
    super.key,
    required this.leadingIcon,
    this.leadingIconColor = FColors.primary,
    this.leadingBgColor = FColors.surfaceTint,
    required this.title,
    required this.subtitle,
    required this.trailingTitle,
    this.trailingSubtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: leadingBgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(leadingIcon, color: leadingIconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: FColors.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: FColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    trailingTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: FColors.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (trailingSubtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      trailingSubtitle!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: FColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: FColors.textMuted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 섹션 제목 행
class FSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const FSectionHeader({
    super.key,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: FColors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
