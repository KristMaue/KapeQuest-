import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/utils/geo.dart';
import '../../core/utils/week.dart';
import 'review.dart';

/// Amenities stored on a café document.
enum Amenity {
  wifi('Wi-Fi', Icons.wifi_rounded),
  quiet('Quiet', Icons.volume_off_outlined),
  outlets('Outlets', Icons.power_outlined);

  const Amenity(this.label, this.icon);
  final String label;
  final IconData icon;

  static Amenity? parse(Object? v) => Amenity.values.where((a) => a.name == v).firstOrNull;
}

/// The filter chips on Explore and Map.
enum AmenityFilter {
  wifi('Wi-Fi', Icons.wifi_rounded),
  quiet('Quiet', Icons.volume_off_outlined),
  openNow('Open Now', Icons.schedule_rounded),
  open24('24/7', Icons.nightlight_outlined),
  outlets('Outlets', Icons.power_outlined),
  topRated('4★ & up', Icons.star_rounded);

  const AmenityFilter(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Opening time on one day, in minutes after midnight (PHT). [close] may be
/// less than or equal to [open] when the café closes after midnight.
class DayHours {
  const DayHours(this.open, this.close);
  final int open;
  final int close;

  bool get overnight => close <= open;

  static int? parseTime(Object? v) {
    if (v is! String) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(v.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
    if (h > 24 || min > 59) return null;
    return h * 60 + min;
  }

  static DayHours? fromMap(Object? v) {
    if (v is! Map) return null;
    final o = parseTime(v['open']), c = parseTime(v['close']);
    return o == null || c == null ? null : DayHours(o, c);
  }

  static String fmt(int minutes) {
    final m = minutes % (24 * 60);
    final h = m ~/ 60, mm = m % 60;
    final suffix = h < 12 ? 'AM' : 'PM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return mm == 0 ? '$h12 $suffix' : '$h12:${mm.toString().padLeft(2, '0')} $suffix';
  }

  static String hhmm(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  Map<String, String> toMap() => {'open': hhmm(open), 'close': hhmm(close)};

  @override
  String toString() => '${fmt(open)} – ${fmt(close)}';
}

class OpenStatus {
  const OpenStatus(this.isOpen, this.label, {this.known = true});
  final bool isOpen;
  final String label;

  /// False when the café has no hours listed, so it is neither open nor closed.
  final bool known;
}

/// `cafes/{cafeId}` (SDD data dictionary).
class Cafe {
  const Cafe({
    required this.id,
    required this.name,
    this.description = '',
    this.address = '',
    this.lat,
    this.lng,
    this.geohash,
    this.hours = const {},
    this.is24h = false,
    this.amenities = const {},
    this.verified = false,
    this.checkInRadiusM = 50,
    this.photos = const [],
    this.activeQuestId,
    this.isActive = true,
    this.isSample = false,
    this.source,
    this.communityCoverPath,
    this.rating,
  });

  static const dayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  static const dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  final String id;
  final String name;
  final String description;
  final String address;
  final double? lat;
  final double? lng;
  final String? geohash;

  /// Keyed by weekday, 1 = Monday ... 7 = Sunday. A missing day means closed.
  final Map<int, DayHours> hours;
  final bool is24h;
  final Set<Amenity> amenities;
  final bool verified;
  final int checkInRadiusM;
  final List<String> photos;
  final String? activeQuestId;
  final bool isActive;

  /// Fictional development data from scripts/seed.mjs; labelled in the UI.
  final bool isSample;

  /// Where the café's details came from, such as "openstreetmap"; null if
  /// an admin entered it. The app credits the source on the café page.
  final String? source;

  bool get fromOpenStreetMap => source == 'openstreetmap';

  /// Whether any opening hours are known. Most imported cafés have none.
  bool get hasHours => is24h || hours.isNotEmpty;

  /// Storage path of the newest public quest photo taken here, kept up to
  /// date by the onPhotoWrite function. Used as the cover when an admin
  /// hasn't uploaded one.
  final String? communityCoverPath;

  /// Average stars and review count, or null before the first review.
  final CafeRating? rating;

  String? get coverUrl => photos.isEmpty ? null : photos.first;

  /// The community photo to show as the cover, only when there's no admin cover.
  String? get coverPhotoPath => photos.isEmpty ? communityCoverPath : null;
  bool get hasLocation => lat != null && lng != null;

  double? distanceFrom(double? userLat, double? userLng) {
    if (!hasLocation || userLat == null || userLng == null) return null;
    return Geo.distanceMeters(userLat, userLng, lat!, lng!);
  }

  bool hasAmenity(Amenity a) => amenities.contains(a);

  /// Open at [now], evaluated in Philippine Time.
  bool isOpenAt(DateTime now) {
    if (is24h) return true;
    final p = PhWeek.toPht(now);
    final minute = p.hour * 60 + p.minute;
    final today = hours[p.weekday];
    if (today != null) {
      if (!today.overnight && minute >= today.open && minute < today.close) return true;
      if (today.overnight && minute >= today.open) return true;
    }
    final yesterday = hours[p.weekday == 1 ? 7 : p.weekday - 1];
    return yesterday != null && yesterday.overnight && minute < yesterday.close;
  }

  bool isOpenNow() => isOpenAt(DateTime.now());

  OpenStatus statusAt(DateTime now) {
    if (is24h) return const OpenStatus(true, 'Open 24/7');
    if (hours.isEmpty) return const OpenStatus(false, 'Hours not listed', known: false);
    final p = PhWeek.toPht(now);
    final minute = p.hour * 60 + p.minute;
    final today = hours[p.weekday];
    if (isOpenAt(now)) {
      final yesterday = hours[p.weekday == 1 ? 7 : p.weekday - 1];
      final closing = (today != null && minute >= today.open) ? today.close : yesterday?.close;
      return OpenStatus(true, closing == null ? 'Open now' : 'Open · closes ${DayHours.fmt(closing)}');
    }
    if (today != null && minute < today.open) return OpenStatus(false, 'Closed · opens ${DayHours.fmt(today.open)}');
    for (var i = 1; i <= 7; i++) {
      final wd = (p.weekday - 1 + i) % 7 + 1;
      final h = hours[wd];
      if (h != null) {
        return OpenStatus(
          false,
          i == 1 ? 'Closed · opens tomorrow ${DayHours.fmt(h.open)}' : 'Closed · opens ${dayNames[wd - 1].substring(0, 3)}',
        );
      }
    }
    return const OpenStatus(false, 'Hours not listed');
  }

  bool matches(Set<AmenityFilter> filters, DateTime now) => filters.every((f) => switch (f) {
        AmenityFilter.wifi => hasAmenity(Amenity.wifi),
        AmenityFilter.quiet => hasAmenity(Amenity.quiet),
        AmenityFilter.outlets => hasAmenity(Amenity.outlets),
        AmenityFilter.open24 => is24h,
        AmenityFilter.openNow => isOpenAt(now),
        AmenityFilter.topRated => (rating?.average ?? 0) >= 4,
      });

  bool hasAll(Set<AmenityFilter> filters) => matches(filters, DateTime.now());

  /// Search by name or area/address, case- and accent-insensitive.
  bool matchesQuery(String query) {
    final q = fold(query.trim());
    if (q.isEmpty) return true;
    final hay = fold('$name $address');
    return q.split(RegExp(r'\s+')).every(hay.contains);
  }

  static String fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[àáâä]'), 'a')
      .replaceAll(RegExp('[èéêë]'), 'e')
      .replaceAll(RegExp('[ìíîï]'), 'i')
      .replaceAll(RegExp('[òóôö]'), 'o')
      .replaceAll(RegExp('[ùúûü]'), 'u')
      .replaceAll('ñ', 'n');

  factory Cafe.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) => Cafe.fromMap(doc.id, doc.data() ?? const {});

  factory Cafe.fromMap(String id, Map<String, dynamic> d) {
    final geo = d['geo'];
    final rawHours = (d['hours'] as Map?) ?? const {};
    final name = (d['name'] as String?)?.trim() ?? '';
    return Cafe(
      id: id,
      name: name.isEmpty ? 'Unnamed café' : name,
      description: d['description'] as String? ?? '',
      address: d['address'] as String? ?? '',
      lat: geo is GeoPoint ? geo.latitude : null,
      lng: geo is GeoPoint ? geo.longitude : null,
      geohash: d['geohash'] as String?,
      hours: {
        for (var i = 0; i < 7; i++)
          i + 1: ?DayHours.fromMap(rawHours[dayKeys[i]]),
      },
      is24h: d['is24h'] == true,
      amenities: {
        for (final a in (d['amenities'] as List?) ?? const [])
          ?Amenity.parse(a),
      },
      verified: d['verified'] == true,
      checkInRadiusM: ((d['checkInRadiusM'] as num?)?.toInt() ?? 50).clamp(50, 100),
      photos: [for (final p in (d['photos'] as List?) ?? const []) if (p is String && p.isNotEmpty) p],
      activeQuestId: d['activeQuestId'] as String?,
      isActive: d['isActive'] != false,
      isSample: d['isSample'] == true,
      source: d['source'] as String?,
      communityCoverPath: (d['communityCover'] as Map?)?['storagePath'] as String?,
      rating: CafeRating.fromMap(d['rating']),
    );
  }

  Cafe copyWith({
    String? name,
    String? description,
    String? address,
    double? lat,
    double? lng,
    Map<int, DayHours>? hours,
    bool? is24h,
    Set<Amenity>? amenities,
    bool? verified,
    int? checkInRadiusM,
    List<String>? photos,
    String? activeQuestId,
    bool clearQuest = false,
    bool? isActive,
    bool? isSample,
  }) =>
      Cafe(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        address: address ?? this.address,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        geohash: geohash,
        hours: hours ?? this.hours,
        is24h: is24h ?? this.is24h,
        amenities: amenities ?? this.amenities,
        verified: verified ?? this.verified,
        checkInRadiusM: checkInRadiusM ?? this.checkInRadiusM,
        photos: photos ?? this.photos,
        activeQuestId: clearQuest ? null : (activeQuestId ?? this.activeQuestId),
        isActive: isActive ?? this.isActive,
        isSample: isSample ?? this.isSample,
        source: source,
        communityCoverPath: communityCoverPath,
        rating: rating,
      );

  /// Fields an admin edits. The onCafeWrite function also recomputes geohash,
  /// so an outdated client can't leave it wrong.
  Map<String, dynamic> toAdminMap() => {
        'name': name.trim(),
        'nameLower': name.trim().toLowerCase(),
        'description': description.trim(),
        'address': address.trim(),
        if (hasLocation) 'geo': GeoPoint(lat!, lng!),
        if (hasLocation) 'geohash': Geo.geohash(lat!, lng!),
        'hours': {for (final e in hours.entries) dayKeys[e.key - 1]: e.value.toMap()},
        'is24h': is24h,
        'amenities': [for (final a in amenities) a.name],
        'verified': verified,
        'checkInRadiusM': checkInRadiusM,
        'photos': photos,
        'activeQuestId': activeQuestId,
        'isActive': isActive,
        'isSample': isSample,
      };
}
