import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Editorial serif (DM Serif Display) for brand titles and headings, and
/// DM Sans for interface text (as in the Figma design). Both are bundled in assets/fonts, so nothing
/// is downloaded at runtime.
///
/// The styles are getters so their colours follow the active light or dark
/// palette (see [AppColors]).
abstract final class AppTypography {
  static const serif = 'DMSerifDisplay';
  static const sans = 'DMSans';

  /// DM Mono for numbers in the Figma design (photo counts, timers, XP).
  static const mono = 'DMMono';

  static TextStyle get display => TextStyle(
        fontFamily: serif,
        fontSize: 34,
        height: 1.1,
        letterSpacing: -0.5,
        color: AppColors.ink,
      );
  static TextStyle get headline => TextStyle(
        fontFamily: sans,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: 0,
        color: AppColors.ink,
      );
  static TextStyle get title => TextStyle(
        fontFamily: sans,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: AppColors.ink,
      );

  /// Small uppercase section label, e.g. "NEARBY CAFÉS".
  static TextStyle get overline => TextStyle(
        fontFamily: sans,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.2,
        color: AppColors.ink,
      );

  /// The "01." index used in the stamp grid and leaderboard.
  static TextStyle get index => TextStyle(
        fontFamily: sans,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppColors.roast,
      );

  static TextTheme textTheme() => TextTheme(
        displayLarge: display,
        headlineMedium: headline,
        titleLarge: title,
        titleMedium: TextStyle(fontFamily: sans, fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.ink),
        titleSmall: TextStyle(fontFamily: sans, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink),
        bodyLarge: TextStyle(fontFamily: sans, fontSize: 15, height: 1.45, color: AppColors.ink),
        bodyMedium: TextStyle(fontFamily: sans, fontSize: 14, height: 1.45, color: AppColors.ink),
        bodySmall: TextStyle(fontFamily: sans, fontSize: 12, height: 1.4, color: AppColors.inkMuted),
        labelLarge: const TextStyle(fontFamily: sans, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0.2),
        labelMedium: const TextStyle(fontFamily: sans, fontSize: 12, fontWeight: FontWeight.w500),
        labelSmall: TextStyle(fontFamily: sans, fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.inkMuted),
      );
}
