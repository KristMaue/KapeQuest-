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

  /// MapTiler API key for the map tiles (free account at cloud.maptiler.com).
  /// Without one the map falls back to OpenStreetMap's own tile servers,
  /// which are only meant for light use such as development.
  static const maptilerKey = String.fromEnvironment('MAPTILER_KEY');

  /// MapTiler map style for the tiles, and the one used in dark mode
  /// (set MAPTILER_DARK_STYLE to "" to use [maptilerStyle] in both themes).
  static const maptilerStyle = String.fromEnvironment('MAPTILER_STYLE', defaultValue: 'streets-v4');
  static const maptilerDarkStyle = String.fromEnvironment('MAPTILER_DARK_STYLE', defaultValue: 'streets-v4-dark');

  /// Region the Cloud Functions are deployed to (closest to Cebu).
  static const functionsRegion = String.fromEnvironment('FUNCTIONS_REGION', defaultValue: 'asia-southeast1');
}
