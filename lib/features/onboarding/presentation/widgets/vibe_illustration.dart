import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';

/// "Find Your Vibe" artwork: a cream cup surrounded by the amenity chips a
/// user can filter by. Built in code, since there is no image asset for this
/// screen yet. Swap it for the Figma export when available.
class VibeIllustration extends StatelessWidget {
  const VibeIllustration({super.key});

  static const _chips = [
    (Icons.wifi_rounded, 'Wi-Fi', Alignment(-0.95, -0.75)),
    (Icons.volume_off_outlined, 'Quiet', Alignment(0.95, -0.55)),
    (Icons.power_outlined, 'Outlets', Alignment(-0.9, 0.55)),
    (Icons.nightlight_round, '24/7', Alignment(0.9, 0.75)),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final size = c.biggest.shortestSide;
      return Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.62,
            height: size * 0.62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.cream.withValues(alpha: 0.08),
              border: Border.all(color: AppColors.latte.withValues(alpha: 0.25)),
            ),
          ),
          Container(
            width: size * 0.42,
            height: size * 0.42,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.cream, boxShadow: Shadows.lifted),
            child: Icon(Icons.coffee_rounded, size: size * 0.2, color: AppColors.roast),
          ),
          for (final (icon, label, align) in _chips)
            Align(
              alignment: align,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
                decoration: const BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.all(Radii.pill),
                  boxShadow: Shadows.soft,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: AppColors.terracotta),
                    const SizedBox(width: 6),
                    Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.ink)),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}
