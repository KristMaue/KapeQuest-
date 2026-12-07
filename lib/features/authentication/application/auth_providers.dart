import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';
import '../../../shared/models/app_user.dart';
import '../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(firebaseAuthProvider), ref.watch(functionsProvider)),
);

/// Emits on sign-in, sign-out, and profile changes (including emailVerified
/// after reload()).
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).userChanges(),
);

/// Email/password accounts must verify their email. Google and Apple accounts
/// are already verified by the provider.
bool needsEmailVerification(User user) {
  final isPasswordOnly = user.providerData.isNotEmpty && user.providerData.every((p) => p.providerId == 'password');
  return isPasswordOnly && !user.emailVerified;
}

/// The signed-in user's Firestore profile. Null until the server-side
/// onUserCreated function has written it (usually under a second).
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(null);
  var asked = false;
  return ref.watch(firestoreProvider).collection('users').doc(uid).snapshots().map((d) {
    if (!d.exists && !d.metadata.isFromCache && !asked) {
      // Google/Apple sign-in, or the trigger is slow: ask the server once.
      asked = true;
      ref.read(authRepositoryProvider).ensureProfile();
    }
    return d.exists ? AppUser.fromDoc(d) : null;
  });
});

/// Admin access comes from a custom claim, not from a field the client
/// could edit. Rules check the same claim.
final isAdminProvider = FutureProvider<bool>((ref) async {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return false;
  return ref.watch(authRepositoryProvider).isAdmin(refresh: true);
});

/// Runs auth actions and exposes loading and error state to the forms.
class AuthController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<bool> run(Future<void> Function(AuthRepository repo) action) async {
    state = const AsyncLoading();
    try {
      await action(_repo);
      state = const AsyncData(null);
      return true;
    } on AuthFailure catch (e, st) {
      // A cancelled Google/Apple sheet is not an error.
      state = e.cancelled ? const AsyncData(null) : AsyncError(e, st);
      return false;
    }
  }

  void clearError() => state = const AsyncData(null);
}

final authControllerProvider = AsyncNotifierProvider<AuthController, void>(AuthController.new);
