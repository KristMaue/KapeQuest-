import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/routing/app_router.dart';
import 'features/authentication/application/auth_providers.dart';
import 'features/notifications/notification_service.dart';
import 'core/services/app_keys.dart';
import 'core/services/firebase_bootstrap.dart';
import 'core/services/providers.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
import 'shared/widgets/backend_setup_screen.dart';

class KapeQuestApp extends ConsumerStatefulWidget {
  const KapeQuestApp({super.key});

  @override
  ConsumerState<KapeQuestApp> createState() => _KapeQuestAppState();
}

class _KapeQuestAppState extends ConsumerState<KapeQuestApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Follow the phone's light/dark setting when the user picked "System".
  @override
  void didChangePlatformBrightness() {
    if (ref.read(themeModeProvider) == ThemeMode.system) setState(() {});
  }

  Brightness _brightness(ThemeMode mode) => switch (mode) {
        ThemeMode.light => Brightness.light,
        ThemeMode.dark => Brightness.dark,
        ThemeMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness,
      };

  /// Screens read [AppColors] directly, so a palette switch has to rebuild
  /// every widget, not just the ones that depend on [Theme]. Marking each
  /// element dirty rebuilds them in place, keeping navigation, scroll
  /// positions and form input. Allowed here because they are all
  /// descendants of the widget being built.
  void _rebuildAll() {
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = _brightness(ref.watch(themeModeProvider));
    if (AppColors.applyBrightness(brightness)) _rebuildAll();
    final theme = AppTheme.current();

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
        theme: theme,
        home: BackendSetupScreen(result: backend),
      );
    }

    return MaterialApp.router(
      title: 'KapeQuest',
      debugShowCheckedModeBanner: false,
      theme: theme,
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
        // Status bar icons that contrast with the page on screens without an app bar.
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppColors.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: content,
        );
      },
    );
  }
}
