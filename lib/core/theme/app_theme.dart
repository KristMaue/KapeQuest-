import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.roast,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.roast,
      onPrimary: Colors.white,
      secondary: AppColors.terracotta,
      onSecondary: Colors.white,
      tertiary: AppColors.sage,
      onTertiary: Colors.white,
      surface: AppColors.cream,
      onSurface: AppColors.ink,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.foam,
      surfaceContainer: AppColors.foam,
      outline: AppColors.latte,
      outlineVariant: AppColors.latte,
      error: AppColors.error,
    );

    final text = AppTypography.textTheme();
    // Figma: #F1EDE9 pill, 28px radius, 1px border at 50% #CDC5BE.
    const fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(28)),
      borderSide: BorderSide(color: Color(0x80CDC5BE)),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.cream,
      fontFamily: AppTypography.sans,
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // Matches the Figma "Contextual Header": white bar, latte hairline,
      // centred 16pt semibold title.
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        shape: Border(bottom: BorderSide(color: AppColors.latte)),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(fontFamily: AppTypography.sans, fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.foam,
        contentPadding: const EdgeInsets.fromLTRB(17, 14, 17, 14),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.roast, width: 1.4)),
        errorBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.error)),
        focusedErrorBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.error, width: 1.4)),
        hintStyle: text.bodyMedium?.copyWith(color: AppColors.inkFaint),
        labelStyle: text.bodyMedium?.copyWith(color: AppColors.inkMuted),
        errorStyle: text.bodySmall?.copyWith(color: AppColors.error),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.roast,
        disabledColor: AppColors.foam,
        side: const BorderSide(color: AppColors.latte),
        shape: const StadiumBorder(),
        labelStyle: text.labelMedium?.copyWith(color: AppColors.ink),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: AppColors.cream),
        checkmarkColor: AppColors.cream,
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.espresso,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.cream),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radii.sm)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: Radii.sheet),
        showDragHandle: true,
        dragHandleColor: AppColors.latte,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radii.md)),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.latte, thickness: 1, space: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.roast,
        linearTrackColor: AppColors.latte,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.roast,
          minimumSize: const Size(Space.touch, Space.touch),
          textStyle: text.labelLarge,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
