import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 4-pt spacing scale, radii and shadows used across every screen.
abstract final class Space {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;

  /// Horizontal page padding.
  static const page = EdgeInsets.symmetric(horizontal: lg);

  /// Minimum touch target (44 pt, as the requirements specify).
  static const touch = 44.0;
}

abstract final class Radii {
  static const sm = Radius.circular(10);
  static const md = Radius.circular(16);
  static const lg = Radius.circular(22);
  static const pill = Radius.circular(999);

  static const card = BorderRadius.all(md);
  static const sheet = BorderRadius.vertical(top: lg);
}

abstract final class Shadows {
  static List<BoxShadow> get soft => [
        BoxShadow(color: AppColors.shadow(0x14), blurRadius: 18, offset: const Offset(0, 6)),
      ];
  static List<BoxShadow> get lifted => [
        BoxShadow(color: AppColors.shadow(0x26), blurRadius: 28, offset: const Offset(0, 12)),
      ];
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 450);
  static const curve = Curves.easeOutCubic;
}
