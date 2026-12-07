import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_cafes_screen.dart';
import '../../features/admin/presentation/admin_home_screen.dart';
import '../../features/admin/presentation/admin_moderation_screen.dart';
import '../../features/admin/presentation/admin_quests_screen.dart';
import '../../features/admin/presentation/admin_reports_screen.dart';
import '../../features/authentication/application/auth_providers.dart';
import '../../features/authentication/presentation/forgot_password_screen.dart';
import '../../features/authentication/presentation/sign_in_screen.dart';
import '../../features/authentication/presentation/sign_up_screen.dart';
import '../../features/authentication/presentation/verify_email_screen.dart';
import '../../features/cafe/presentation/cafe_details_screen.dart';
import '../../features/checkin/check_in_screen.dart';
import '../../features/gallery/presentation/cafe_gallery_screen.dart';
import '../../features/explore/presentation/explore_screen.dart';
import '../../features/leaderboard/presentation/hall_of_fame_screen.dart';
import '../../features/leaderboard/presentation/leaderboard_screen.dart';
import '../../features/map/presentation/map_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/onboarding/application/onboarding_controller.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/passport/presentation/passport_screen.dart';
import '../../features/profile/presentation/privacy_notice_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/settings_screen.dart';
import '../../features/quests/presentation/quest_camera_screen.dart';
import '../../shared/widgets/app_shell.dart';
import '../../shared/widgets/splash_view.dart';
import 'redirect.dart';
import 'routes.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run redirects whenever auth, onboarding or admin status changes.
  final refresh = ValueNotifier<int>(0);
  void bump(_, _) => refresh.value++;
  ref.listen(authStateProvider, bump);
  ref.listen(onboardingSeenProvider, bump);
  ref.listen(isAdminProvider, bump);
  ref.onDispose(refresh.dispose);

  RouteGuardState guard() {
    final auth = ref.read(authStateProvider);
    final user = auth.value;
    return RouteGuardState(
      onboardingSeen: ref.read(onboardingSeenProvider),
      authResolved: !auth.isLoading || auth.hasValue,
      signedIn: user != null,
      needsVerification: user != null && needsEmailVerification(user),
      isAdmin: ref.read(isAdminProvider).value,
    );
  }

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) => resolveRedirect(state.uri.toString(), guard()),
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SplashView()),
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInScreen()),
      GoRoute(path: Routes.signUp, builder: (_, _) => const SignUpScreen()),
      GoRoute(path: Routes.forgotPassword, builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: Routes.verifyEmail, builder: (_, _) => const VerifyEmailScreen()),
      GoRoute(path: Routes.privacyNotice, builder: (_, _) => const PrivacyNoticeScreen()),
      GoRoute(
        path: '/cafe/:id',
        parentNavigatorKey: _rootKey,
        // The gallery is its own page now; keep old ?tab=gallery links working.
        redirect: (_, st) => st.uri.path == '/cafe/${st.pathParameters['id']}' && st.uri.queryParameters['tab'] == 'gallery'
            ? Routes.cafeGallery(st.pathParameters['id']!)
            : null,
        builder: (_, st) => CafeDetailsScreen(
          cafeId: st.pathParameters['id']!,
          initialTab: st.uri.queryParameters['tab'] == 'quest' ? 1 : 0,
        ),
        routes: [
          GoRoute(path: 'quest', parentNavigatorKey: _rootKey, builder: (_, st) => QuestCameraScreen(cafeId: st.pathParameters['id']!)),
          GoRoute(path: 'gallery', parentNavigatorKey: _rootKey, builder: (_, st) => CafeGalleryScreen(cafeId: st.pathParameters['id']!)),
          GoRoute(path: 'check-in', parentNavigatorKey: _rootKey, builder: (_, st) => CheckInScreen(cafeId: st.pathParameters['id']!)),
        ],
      ),
      GoRoute(path: Routes.notifications, parentNavigatorKey: _rootKey, builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: Routes.settings, parentNavigatorKey: _rootKey, builder: (_, _) => const SettingsScreen()),
      GoRoute(path: Routes.hallOfFame, parentNavigatorKey: _rootKey, builder: (_, _) => const HallOfFameScreen()),
      GoRoute(
        path: Routes.admin,
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AdminHomeScreen(),
        routes: [
          GoRoute(path: 'cafes', builder: (_, _) => const AdminCafesScreen(), routes: [
            GoRoute(path: 'new', builder: (_, _) => const AdminCafeFormScreen()),
            GoRoute(path: ':id', builder: (_, st) => AdminCafeFormScreen(cafeId: st.pathParameters['id'])),
          ]),
          GoRoute(path: 'quests', builder: (_, _) => const AdminQuestsScreen(), routes: [
            GoRoute(path: 'new', builder: (_, _) => const AdminQuestFormScreen()),
            GoRoute(path: ':id', builder: (_, st) => AdminQuestFormScreen(questId: st.pathParameters['id'])),
          ]),
          GoRoute(path: 'badges', builder: (_, _) => const AdminBadgesScreen()),
          GoRoute(path: 'moderation', builder: (_, _) => const AdminModerationScreen()),
          GoRoute(path: 'reports', builder: (_, _) => const AdminReportsScreen()),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: Routes.explore, builder: (_, _) => const ExploreScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.map, builder: (_, _) => const MapScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.leaderboard, builder: (_, _) => const LeaderboardScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.passport, builder: (_, _) => const PassportScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen())]),
        ],
      ),
    ],
  );
});
