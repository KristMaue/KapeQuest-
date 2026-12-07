import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../config/env.dart';

/// Result of starting Firebase. The app never pretends to be connected: if
/// only the placeholder options exist and emulators are off, [status] says so
/// and the UI shows setup instructions.
enum BackendStatus { production, emulators, notConfigured, failed }

class BootstrapResult {
  const BootstrapResult(this.status, [this.error]);
  final BackendStatus status;
  final Object? error;
  bool get isReady => status == BackendStatus.production || status == BackendStatus.emulators;
}

abstract final class FirebaseBootstrap {
  static Future<BootstrapResult> init() async {
    final options = DefaultFirebaseOptions.currentPlatform;
    final isPlaceholder = options.projectId.startsWith('demo-');

    if (isPlaceholder && !Env.useEmulators) {
      return const BootstrapResult(BackendStatus.notConfigured);
    }

    try {
      await Firebase.initializeApp(options: options);

      if (Env.useEmulators) {
        final host = Env.emulatorHost;
        await FirebaseAuth.instance.useAuthEmulator(host, 9099);
        FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
        FirebaseStorage.instance.useStorageEmulator(host, 9199);
        FirebaseFunctions.instanceFor(region: Env.functionsRegion).useFunctionsEmulator(host, 5001);
        return const BootstrapResult(BackendStatus.emulators);
      }

      // App Check: debug providers in debug builds (register the debug token
      // printed in the log in Firebase Console > App Check), attestation in
      // release. Failure here must not block startup; enforcement is decided
      // server-side by ENFORCE_APP_CHECK.
      try {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kReleaseMode ? const AndroidPlayIntegrityProvider() : const AndroidDebugProvider(),
          providerApple: kReleaseMode ? const AppleDeviceCheckProvider() : const AppleDebugProvider(),
        );
      } catch (e) {
        debugPrint('App Check activation failed: $e');
      }

      // Offline cache for cafés, passport and leaderboard reads.
      FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true, cacheSizeBytes: 50 * 1024 * 1024);
      return const BootstrapResult(BackendStatus.production);
    } catch (e, st) {
      debugPrint('Firebase init failed: $e\n$st');
      return BootstrapResult(BackendStatus.failed, e);
    }
  }
}
