import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/providers.dart';

/// The user's appearance choice: follow the phone, always light, or always
/// dark. Stored on the device, so it applies before sign-in too.
class ThemeModeController extends Notifier<ThemeMode> {
  static const key = 'theme_mode_v1';

  @override
  ThemeMode build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(key);
    return ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(sharedPreferencesProvider).setString(key, mode.name);
  }

  /// Switches between light and dark, starting from what is on screen now.
  Future<void> toggle(Brightness current) => set(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
