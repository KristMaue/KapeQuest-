import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/routing/app_router.dart';
import 'features/authentication/application/auth_providers.dart';
import 'features/notifications/notification_service.dart';
import 'core/services/app_keys.dart';
import 'core/services/firebase_bootstrap.dart';
import 'core/services/providers.dart';
import 'core/theme/app_theme.dart';
import 'shared/widgets/backend_setup_screen.dart';

class KapeQuestApp extends ConsumerWidget {
  const KapeQuestApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(bootstrapResultProvider);
    if (backend.isReady) {
      // Register this device for push while signed in; unregister on sign-out.
      ref.listen(authStateProvider, (prev, next) {
        final before = prev?.value?.uid;
        final now = next.value?.uid;
        if (before == now) return;
        final push = ref.read(notificationServiceProvider);
        if (now == null) {
          push.detach();
        } else {
          push.attach(now, ref.read(routerProvider));
        }
      });
    }

    // No backend: explain what's missing instead of faking a connection.
    if (!backend.isReady) {
      return MaterialApp(
        title: 'KapeQuest',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: BackendSetupScreen(result: backend),
      );
    }

    return MaterialApp.router(
      title: 'KapeQuest',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      scaffoldMessengerKey: scaffoldMessengerKey,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        // Respect the user's text size, but cap it so layouts stay intact.
        final mq = MediaQuery.of(context);
        final scaler = mq.textScaler.clamp(maxScaleFactor: 1.3);
        Widget content = MediaQuery(data: mq.copyWith(textScaler: scaler), child: child!);
        if (backend.status == BackendStatus.emulators) {
          content = Banner(
            message: 'EMULATOR',
            location: BannerLocation.topEnd,
            color: const Color(0xFF81B29A),
            child: content,
          );
        }
        return content;
      },
    );
  }
}
