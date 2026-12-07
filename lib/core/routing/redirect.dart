import 'routes.dart';

/// Everything the router needs to decide where a user may go. Kept as plain
/// data so the rules can be unit-tested without Firebase.
class RouteGuardState {
  const RouteGuardState({
    required this.onboardingSeen,
    required this.authResolved,
    required this.signedIn,
    required this.needsVerification,
    this.isAdmin,
  });

  final bool onboardingSeen;

  /// False until Firebase Auth has reported the first auth state.
  final bool authResolved;
  final bool signedIn;
  final bool needsVerification;

  /// Null while the admin claim is still being checked.
  final bool? isAdmin;
}

/// Returns the path to redirect to, or null to allow [location].
String? resolveRedirect(String location, RouteGuardState s) {
  final path = Uri.parse(location).path;

  if (!s.authResolved) return null; // splash stays until auth is known

  if (!s.onboardingSeen && !s.signedIn) {
    return path == Routes.onboarding || path == Routes.privacyNotice ? null : Routes.onboarding;
  }

  if (!s.signedIn) {
    return Routes.publicRoutes.contains(path) && path != Routes.onboarding ? null : Routes.signIn;
  }

  if (s.needsVerification) {
    return path == Routes.verifyEmail || path == Routes.privacyNotice ? null : Routes.verifyEmail;
  }

  // Signed in and verified: leave the auth and onboarding flow.
  if (Routes.authRoutes.contains(path) || path == Routes.onboarding || path == Routes.verifyEmail || path == '/') {
    return Routes.explore;
  }

  // Admin area: blocked once we know the user isn't an admin. Firestore
  // rules and Cloud Functions enforce the same check on the server.
  if (path.startsWith(Routes.admin) && s.isAdmin == false) return Routes.explore;

  return null;
}
