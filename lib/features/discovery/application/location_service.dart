import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/utils/errors.dart';

enum LocationAccess { granted, denied, deniedForever, serviceOff }

class UserLocation {
  const UserLocation({required this.lat, required this.lng, this.accuracy = 0, this.isMocked = false, this.at});
  final double lat;
  final double lng;
  final double accuracy;
  final bool isMocked;
  final DateTime? at;

  factory UserLocation.fromPosition(Position p) =>
      UserLocation(lat: p.latitude, lng: p.longitude, accuracy: p.accuracy, isMocked: p.isMocked, at: p.timestamp);

  /// Payload for the checkIn and submitQuest functions. Precise location is
  /// sent only for those two actions (SDD privacy note).
  Map<String, dynamic> toPayload() => {'lat': lat, 'lng': lng, 'accuracy': accuracy, 'isMocked': isMocked};
}

/// SDD LocationService: permission handling and GPS fixes.
class LocationService {
  Future<LocationAccess> status() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
    return _map(await Geolocator.checkPermission());
  }

  /// Asks for permission. Call only when the user does something that needs
  /// location (turning on distances, checking in), never on app start.
  Future<LocationAccess> request() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    return _map(p);
  }

  LocationAccess _map(LocationPermission p) => switch (p) {
        LocationPermission.always || LocationPermission.whileInUse => LocationAccess.granted,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        _ => LocationAccess.denied,
      };

  /// A fresh, high-accuracy fix for check-ins and quest submissions.
  Future<UserLocation> preciseFix() async {
    final access = await request();
    _throwIfBlocked(access);
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 20)),
      );
      return UserLocation.fromPosition(p);
    } on TimeoutException {
      throw const AppException('Couldn’t get a GPS fix. Step near a window or outside and try again.');
    }
  }

  /// A quick fix for distances in lists: last known position if recent.
  Future<UserLocation?> roughFix() async {
    if (await status() != LocationAccess.granted) return null;
    final last = await Geolocator.getLastKnownPosition();
    if (last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 10)) {
      return UserLocation.fromPosition(last);
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 12)),
      );
      return UserLocation.fromPosition(p);
    } catch (_) {
      return last == null ? null : UserLocation.fromPosition(last);
    }
  }

  void _throwIfBlocked(LocationAccess a) {
    switch (a) {
      case LocationAccess.serviceOff:
        throw const AppException('Turn on Location Services to check in.');
      case LocationAccess.denied:
        throw const AppException('KapeQuest needs your location to verify you’re at the café.');
      case LocationAccess.deniedForever:
        throw const AppException('Location is blocked for KapeQuest. Enable it in your phone’s Settings.');
      case LocationAccess.granted:
        return;
    }
  }

  Future<void> openSettings(LocationAccess a) =>
      a == LocationAccess.serviceOff ? Geolocator.openLocationSettings() : Geolocator.openAppSettings();
}

final locationServiceProvider = Provider<LocationService>((ref) => LocationService());

/// The user's approximate position for distances and the map. Null when
/// permission hasn't been granted; the UI then offers to turn it on.
class UserLocationController extends AsyncNotifier<UserLocation?> {
  @override
  Future<UserLocation?> build() => ref.read(locationServiceProvider).roughFix();

  Future<LocationAccess> enable() async {
    final svc = ref.read(locationServiceProvider);
    final access = await svc.request();
    if (access == LocationAccess.granted) await refresh();
    return access;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() => ref.read(locationServiceProvider).roughFix());
  }
}

final userLocationProvider = AsyncNotifierProvider<UserLocationController, UserLocation?>(UserLocationController.new);
