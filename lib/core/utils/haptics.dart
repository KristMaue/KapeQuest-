import 'package:flutter/services.dart';

/// Haptic feedback, kept to meaningful moments only.
abstract final class Haptics {
  /// Ordinary button press.
  static void tap() => HapticFeedback.selectionClick();

  /// Toggles such as favourite or a filter chip.
  static void toggle() => HapticFeedback.lightImpact();

  /// Successful check-in, quest, or vote (the form asks for lightImpact on vote).
  static void success() => HapticFeedback.lightImpact();

  /// Earning a gold stamp or a badge.
  static void reward() => HapticFeedback.mediumImpact();

  static void error() => HapticFeedback.vibrate();
}
