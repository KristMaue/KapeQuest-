import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';

/// Whether this device has finished onboarding. Stored locally, because
/// onboarding happens before sign-in.
class OnboardingController extends Notifier<bool> {
  static const key = 'onboarding_seen_v1';

  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(key) ?? false;

  Future<void> complete() async {
    await ref.read(sharedPreferencesProvider).setBool(key, true);
    state = true;
  }
}

final onboardingSeenProvider = NotifierProvider<OnboardingController, bool>(OnboardingController.new);
