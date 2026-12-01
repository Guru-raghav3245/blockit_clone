import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/widgets/motion.dart';

/// Shared building blocks for the habit screens, matching the Settings/Stats look.

class HabitSectionLabel extends StatelessWidget {
  final String text;
  const HabitSectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppConstants.textMuted,
        letterSpacing: 2.0,
      ),
    ),
  );
}

/// Bordered card used across the app (cardColor, 24 radius, borderColor outline).
class HabitCardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;
  final VoidCallback? onTap;

  const HabitCardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppConstants.cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor ?? AppConstants.borderColor),
      ),
      child: child,
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

/// Rounded-square icon badge like the Settings permission tiles.
class HabitIconBox extends StatelessWidget {
  final IconData icon;
  final bool on;
  const HabitIconBox(this.icon, {super.key, this.on = true});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: on
          ? AppConstants.primaryAccent.withOpacity(0.15)
          : AppConstants.borderColor.withOpacity(0.5),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(
      icon,
      size: 24,
      color: on ? AppConstants.primaryAccent : AppConstants.textMuted,
    ),
  );
}

/// Icon + title/subtitle + trailing widget, laid out like a Settings tile.
class HabitTileRow extends StatelessWidget {
  final IconData icon;
  final bool on;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const HabitTileRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.on = true,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      HabitIconBox(icon, on: on),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppConstants.textPrimary,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle!,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppConstants.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 12), trailing!],
    ],
  );
}

/// Small rounded status pill ("NOW", "DONE", streak count...).
class HabitPill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const HabitPill(this.text, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(0.15),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: 0.5,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}
