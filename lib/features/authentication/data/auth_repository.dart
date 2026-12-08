import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/env.dart';

/// A sign-in error worded for the user.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.cancelled = false});
  final String message;

  /// The user closed the Google or Apple sheet; show nothing.
  final bool cancelled;

  @override
  String toString() => message;
}

/// Wraps Firebase Authentication. The users/{uid} document is created on the
/// server by the `onUserCreated` Cloud Function, so the client never writes
/// XP, level or role.
class AuthRepository {
  AuthRepository(this._auth, this._functions);
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;
  bool _googleReady = false;

  Stream<User?> userChanges() => _auth.userChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signInWithEmail(String email, String password) =>
      _guard(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));

  Future<void> signUpWithEmail({required String name, required String email, required String password}) =>
      _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
        await cred.user?.updateDisplayName(name.trim());
        await ensureProfile(displayName: name.trim());
        await cred.user?.sendEmailVerification();
      });

  /// Asks the server to create users/{uid} if the onUserCreate trigger hasn't
  /// yet. Safe to call repeatedly; it never overwrites XP, level or role.
  Future<void> ensureProfile({String? displayName}) async {
    try {
      await _functions.httpsCallable('ensureProfile').call<void>({'displayName': ?displayName});
    } catch (e) {
      debugPrint('ensureProfile failed: $e');
    }
  }

  /// The sign-in providers on this account (password, google.com, apple.com).
  List<String> get providerIds => [for (final p in _auth.currentUser?.providerData ?? const <UserInfo>[]) p.providerId];

  /// Re-authenticates before sensitive actions such as deleting the account.
  Future<void> reauthenticate({String? password}) => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) throw const AuthFailure('You are signed out.');
        final ids = providerIds;
        if (password != null && user.email != null) {
          await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
        } else if (ids.contains('google.com')) {
          final google = GoogleSignIn.instance;
          if (!_googleReady) {
            await google.initialize(serverClientId: Env.googleServerClientId.isEmpty ? null : Env.googleServerClientId);
            _googleReady = true;
          }
          final account = await google.authenticate();
          final idToken = account.authentication.idToken;
          if (idToken == null) throw const AuthFailure('Google didn’t return a sign-in token.');
          await user.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: idToken));
        } else if (ids.contains('apple.com')) {
          await user.reauthenticateWithProvider(AppleAuthProvider());
        } else {
          throw const AuthFailure('Enter your password to continue.');
        }
        await user.getIdToken(true);
      });

  Future<void> resendVerification() => _guard(() async => _auth.currentUser?.sendEmailVerification());

  /// Reloads the user and returns whether the email is now verified.
  Future<bool> refreshVerified() async {
    await _auth.currentUser?.reload();
    final user = _auth.currentUser;
    if (user?.emailVerified ?? false) {
      // Force a fresh ID token so security rules see email_verified = true.
      await user!.getIdToken(true);
      return true;
    }
    return false;
  }

  /// Firebase sends a reset link; the password is changed on Firebase's
  /// secure hosted page (or a custom action URL later).
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  Future<void> signInWithGoogle() => _guard(() async {
        final google = GoogleSignIn.instance;
        if (!_googleReady) {
          await google.initialize(
            serverClientId: Env.googleServerClientId.isEmpty ? null : Env.googleServerClientId,
          );
          _googleReady = true;
        }
        final account = await google.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) {
          throw const AuthFailure('Google didn’t return a sign-in token. Check GOOGLE_SERVER_CLIENT_ID in docs/SETUP.md.');
        }
        await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      });

  /// Uses Firebase's built-in Apple provider: native sheet on iOS, web flow
  /// on Android. Needs the Apple service set up in the Firebase console.
  Future<void> signInWithApple() => _guard(() async {
        final provider = AppleAuthProvider()
          ..addScope('email')
          ..addScope('name');
        await _auth.signInWithProvider(provider);
      });

  Future<void> signOut() async {
    if (_googleReady) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {/* not signed in with Google */}
    }
    await _auth.signOut();
  }

  /// Admin role is a custom claim set by the `setAdmin` function.
  Future<bool> isAdmin({bool refresh = false}) async {
    final token = await _auth.currentUser?.getIdTokenResult(refresh);
    return token?.claims?['admin'] == true;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthFailure {
      rethrow;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure('', cancelled: true);
      }
      // Not a user error: the build has no Google client set up yet.
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        throw const AuthFailure(
            'Google sign-in isn’t set up for this build yet (see GOOGLE_SERVER_CLIENT_ID in docs/SETUP.md). Use email and password for now.');
      }
      throw AuthFailure('Google sign-in failed (${e.code.name}).');
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseError(e);
    } catch (e) {
      debugPrint('Auth error: $e');
      throw const AuthFailure('Something went wrong. Check your connection and try again.');
    }
  }

  @visibleForTesting
  static AuthFailure mapFirebaseError(FirebaseAuthException e) {
    return switch (e.code) {
      'invalid-email' => const AuthFailure('That email address doesn’t look right.'),
      'user-disabled' => const AuthFailure('This account has been disabled. Contact support.'),
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        const AuthFailure('Email or password is incorrect.'),
      'email-already-in-use' => const AuthFailure('An account already uses this email. Try signing in.'),
      'weak-password' => const AuthFailure('Choose a stronger password.'),
      'too-many-requests' => const AuthFailure('Too many attempts. Wait a moment and try again.'),
      'network-request-failed' => const AuthFailure('You seem to be offline. Check your connection.'),
      'account-exists-with-different-credential' =>
        const AuthFailure('This email is linked to another sign-in method. Use that one instead.'),
      'web-context-canceled' || 'canceled' || 'popup-closed-by-user' => const AuthFailure('', cancelled: true),
      'operation-not-allowed' => const AuthFailure('This sign-in method isn’t enabled for the project yet.'),
      'requires-recent-login' => const AuthFailure('For security, sign in again and retry.'),
      _ => AuthFailure(e.message ?? 'Sign-in failed. Please try again.'),
    };
  }
}
