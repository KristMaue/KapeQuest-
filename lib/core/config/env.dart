/// Build-time configuration, passed with --dart-define or
/// --dart-define-from-file=env/dev.json. No secrets live in the app: Google
/// Maps keys are restricted per app in Google Cloud, and every privileged
/// operation runs in Cloud Functions.
abstract final class Env {
  /// Connect to the local Firebase Emulator Suite instead of production.
  static const useEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Host for the emulators. 10.0.2.2 is the Android emulator's alias for
  /// the development machine; use the PC's LAN IP for a physical phone.
  static const emulatorHost = String.fromEnvironment('EMULATOR_HOST', defaultValue: '10.0.2.2');

  /// OAuth "Web client" id from the Firebase project. Android needs it to get
  /// an ID token from Google Sign-In.
  static const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  /// Region the Cloud Functions are deployed to (closest to Cebu).
  static const functionsRegion = String.fromEnvironment('FUNCTIONS_REGION', defaultValue: 'asia-southeast1');

  /// Set to true once Google Maps keys are added to the native projects.
  static const mapsConfigured = bool.fromEnvironment('MAPS_CONFIGURED');
}
