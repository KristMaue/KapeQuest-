// Firebase options for the real "kapequest" project.
//
// Android values come from android/app/google-services.json. They identify
// the project and are not secret; access is controlled by Firestore and
// Storage rules, and the API key is restricted to this app.
//
// While USE_EMULATORS is true, Auth, Firestore, Storage and Functions all run
// on the local emulators; the real project is only used to get a push
// notification token (Firebase Cloud Messaging).
//
// iOS has no app registered in the project yet: its appId is a placeholder,
// so iOS works with the emulators only. Register an iOS app and run
//   flutterfire configure --project=kapequest
// to fill it in. See docs/SETUP.md.
// ignore_for_file: type=lint

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('KapeQuest supports Android and iOS only.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBSuRBnFQySG-abCg6E3Ne0JVIrGSRL-i4',
    appId: '1:812989906784:android:519ad28075f807d10b6805',
    messagingSenderId: '812989906784',
    projectId: 'kapequest',
    storageBucket: 'kapequest.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBSuRBnFQySG-abCg6E3Ne0JVIrGSRL-i4',
    appId: '1:812989906784:ios:0000000000000000',
    messagingSenderId: '812989906784',
    projectId: 'kapequest',
    storageBucket: 'kapequest.firebasestorage.app',
    iosBundleId: 'com.kapequest.kapequest',
  );
}
