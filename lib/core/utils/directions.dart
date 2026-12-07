import 'dart:io' show Platform;

import 'package:url_launcher/url_launcher.dart';

import '../../shared/models/cafe.dart';

/// Opens turn-by-turn directions to [cafe] in the phone's maps app.
/// Returns false if the café has no location or no app could open it.
Future<bool> openDirections(Cafe cafe) async {
  if (!cafe.hasLocation) return false;
  final lat = cafe.lat, lng = cafe.lng;
  final uri = Platform.isIOS
      ? Uri.parse('https://maps.apple.com/?daddr=$lat,$lng&q=${Uri.encodeComponent(cafe.name)}')
      : Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
