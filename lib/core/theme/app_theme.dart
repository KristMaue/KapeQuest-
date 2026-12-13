import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  /// The light theme (the Figma design). Also selects the light palette.
  static ThemeData light() {
    AppColors.applyBrightness(Brightness.light);
    return current();
  }

  /// The dark theme. Also selects the dark palette.
  static ThemeData dark() {
    AppColors.applyBrightness(Brightness.dark);
    return current();
  }

  /// The theme for whichever palette [AppColors] has active.
  static ThemeData current() {
    final dark = AppColors.isDark;
    final brightness = dark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF3D210E),
      brightness: brightness,
    ).copyWith(
      primary: AppColors.roast,
      onPrimary: Colors.white,
      secondary: AppColors.terracotta,
      onSecondary: Colors.white,
      tertiary: AppColors.sage,
      onTertiary: Colors.white,
      surface: AppColors.cream,
      onSurface: AppColors.ink,
      onSurfaceVariant: dark ? AppColors.inkMuted : null,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.foam,
      surfaceContainer: AppColors.foam,
      surfaceContainerHigh: dark ? AppColors.parchment : null,
      surfaceContainerHighest: dark ? AppColors.parchment : null,
      outline: AppColors.latte,
      outlineVariant: AppColors.latte,
      error: AppColors.error,
    );

    final text = AppTypography.textTheme();
    // Figma: #F1EDE9 pill, 28px radius, 1px border at 50% #CDC5BE.
    final fieldBorder = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(28)),
      borderSide: BorderSide(color: AppColors.latte.withValues(alpha: 0.5)),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.cream,
      canvasColor: dark ? AppColors.cream : null,
      cardColor: dark ? AppColors.surface : null,
      fontFamily: AppTypography.sans,
      textTheme: text,
      iconTheme: dark ? IconThemeData(color: AppColors.ink) : null,
      splashFactory: InkSparkle.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // Matches the Figma "Contextual Header": white bar, latte hairline,
      // centred 16pt semibold title.
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        shape: Border(bottom: BorderSide(color: AppColors.latte)),
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(fontFamily: AppTypography.sans, fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.foam,
        contentPadding: const EdgeInsets.fromLTRB(17, 14, 17, 14),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: AppColors.roast, width: 1.4)),
        errorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: AppColors.error)),
        focusedErrorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: AppColors.error, width: 1.4)),
        hintStyle: text.bodyMedium?.copyWith(color: AppColors.inkFaint),
        labelStyle: text.bodyMedium?.copyWith(color: AppColors.inkMuted),
        errorStyle: text.bodySmall?.copyWith(color: AppColors.error),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.roast,
        disabledColor: AppColors.foam,
        side: BorderSide(color: AppColors.latte),
        shape: const StadiumBorder(),
        labelStyle: text.labelMedium?.copyWith(color: AppColors.ink),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: AppColors.creamFixed),
        checkmarkColor: AppColors.creamFixed,
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
      ),
      // Dark only, so light mode keeps Material's defaults from the design.
      listTileTheme: dark ? ListTileThemeData(iconColor: AppColors.inkMuted, textColor: AppColors.ink) : null,
      switchTheme: dark
          ? SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.inkFaint),
              trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.roast : AppColors.foam),
              trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : AppColors.latte),
            )
          : null,
      segmentedButtonTheme: dark
          ? SegmentedButtonThemeData(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.roast : AppColors.surface),
                foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.ink),
                iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.inkMuted),
                side: WidgetStatePropertyAll(BorderSide(color: AppColors.latte)),
              ),
            )
          : null,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF3A2C23) : AppColors.espresso,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.creamFixed),
        actionTextColor: dark ? AppColors.caramel : null,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radii.sm)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: Radii.sheet),
        showDragHandle: true,
        dragHandleColor: AppColors.latte,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radii.md)),
      ),
      popupMenuTheme: dark ? PopupMenuThemeData(color: AppColors.surface, surfaceTintColor: Colors.transparent) : null,
      dividerTheme: DividerThemeData(color: AppColors.latte, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.roast,
        linearTrackColor: AppColors.latte,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? AppColors.caramel : AppColors.roast,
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
