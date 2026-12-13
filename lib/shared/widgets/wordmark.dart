import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// "KapeQuest" set in the editorial serif, matching the splash artwork.
class Wordmark extends StatelessWidget {
  // ignore: prefer_initializing_formals
  const Wordmark({super.key, this.size = 28, Color? color}) : _color = color;
  final double size;
  final Color? _color;
  Color get color => _color ?? AppColors.roast;

  @override
  Widget build(BuildContext context) {
    return Text(
      'KapeQuest',
      semanticsLabel: 'KapeQuest',
      style: AppTypography.display.copyWith(fontSize: size, height: 26 / 22, color: color, letterSpacing: 0),
    );
  }
}

/// Round logo + serif wordmark, as used at the top of the onboarding,
/// auth and main screens in the Figma design.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.logoSize = 40, this.gap = 8, this.accentRing = false});

  final double logoSize;
  final double gap;

  /// Onboarding uses a 2px caramel ring; elsewhere a 1px light border.
  final bool accentRing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: logoSize,
          height: logoSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: accentRing
                ? Border.all(color: AppColors.caramel.withValues(alpha: 0.7), width: 2)
                : Border.all(color: AppColors.latte),
            boxShadow: accentRing ? null : const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
          ),
          child: ClipOval(child: Image.asset('assets/figma/logo.jpg', fit: BoxFit.cover)),
        ),
        SizedBox(width: gap),
        const Wordmark(size: 22),
      ],
    );
  }
}
