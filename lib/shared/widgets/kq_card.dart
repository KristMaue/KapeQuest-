import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// Rounded Figma-style card. Use [dark] for the single featured card on a
/// screen (e.g. Cafe of the Week).
class KqCard extends StatelessWidget {
  const KqCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(Space.md),
    this.dark = false,
    this.color,
    this.flat = false,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool dark;
  final Color? color;
  final bool flat;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final bg = color ?? (dark ? AppColors.roast : AppColors.surface);
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Container(
        // Figma cards: white with a latte hairline; the dark featured card
        // gets the gold border used by the Café of the Week banner.
        decoration: BoxDecoration(
          color: bg,
          borderRadius: Radii.card,
          border: flat
              ? null
              : Border.all(color: dark ? AppColors.goldLight : AppColors.latte, width: dark ? 2 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: Radii.card,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}
