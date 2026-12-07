// PLACEHOLDER: no Firebase project is connected yet.
//
// These options only work with the local Firebase Emulator Suite, because
// emulators accept any project id that starts with "demo-". Run
//
//   flutterfire configure --project=<your-firebase-project-id>
//
// to overwrite this file with your real project's options.
//
// The apiKey below is a fake in the right format (AIza + 35 characters):
// the Android Firebase SDK refuses keys that don't look real, even when
// talking to emulators. It grants access to nothing.
// See docs/SETUP.md.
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
    apiKey: 'AIzaSyDemoKeyForLocalEmulatorsOnly00000',
    appId: '1:000000000000:android:0000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-kapequest',
    storageBucket: 'demo-kapequest.appspot.com',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDemoKeyForLocalEmulatorsOnly00000',
    appId: '1:000000000000:ios:0000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-kapequest',
    storageBucket: 'demo-kapequest.appspot.com',
    iosBundleId: 'com.kapequest.kapequest',
  );
}
