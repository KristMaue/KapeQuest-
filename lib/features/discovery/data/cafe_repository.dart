import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/geo.dart';
import '../../../shared/models/cafe.dart';

/// Reads cafés from Firestore. Firestore's offline cache keeps the last list
/// available without a connection (offline browsing).
class CafeRepository {
  CafeRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _cafes => _db.collection('cafes');

  /// Every active café, sorted by name.
  Stream<List<Cafe>> watchActive() => _cafes
      .where('isActive', isEqualTo: true)
      .snapshots()
      .map((s) => s.docs.map(Cafe.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name)));

  Stream<Cafe?> watchCafe(String id) =>
      _cafes.doc(id).snapshots().map((d) => d.exists ? Cafe.fromDoc(d) : null);

  /// SDD getNearbyCafes: geohash range queries over the cell containing the
  /// user and its eight neighbours, then an exact distance filter.
  Future<List<Cafe>> nearby(double lat, double lng, {double radiusM = 5000}) async {
    // Precision 5 cells are ~4.9 km; precision 4 ~39 km. Neighbours of the
    // centre cell cover at least one full cell in every direction.
    final precision = radiusM <= 4500 ? 5 : 4;
    final prefixes = GeohashCells.withNeighbours(Geo.geohash(lat, lng, precision: precision));
    final snaps = await Future.wait(prefixes.map((p) => _cafes
        .where('isActive', isEqualTo: true)
        .orderBy('geohash')
        .startAt([p])
        .endAt(['$p'])
        .get()));
    final seen = <String>{};
    final out = <Cafe>[];
    for (final s in snaps) {
      for (final d in s.docs) {
        if (!seen.add(d.id)) continue;
        final c = Cafe.fromDoc(d);
        final dist = c.distanceFrom(lat, lng);
        if (dist != null && dist <= radiusM) out.add(c);
      }
    }
    out.sort((a, b) => a.distanceFrom(lat, lng)!.compareTo(b.distanceFrom(lat, lng)!));
    return out;
  }
}

/// Geohash neighbour arithmetic (adjacent cells), used by [CafeRepository.nearby].
abstract final class GeohashCells {
  static const _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';
  static const _neighbour = {
    'n': ['p0r21436x8zb9dcf5h7kjnmqesgutwvy', 'bc01fg45238967deuvhjyznpkmstqrwx'],
    's': ['14365h7k9dcfesgujnmqp0r2twvyx8zb', '238967debc01fg45kmstqrwxuvhjyznp'],
    'e': ['bc01fg45238967deuvhjyznpkmstqrwx', 'p0r21436x8zb9dcf5h7kjnmqesgutwvy'],
    'w': ['238967debc01fg45kmstqrwxuvhjyznp', '14365h7k9dcfesgujnmqp0r2twvyx8zb'],
  };
  static const _border = {
    'n': ['prxz', 'bcfguvyz'],
    's': ['028b', '0145hjnp'],
    'e': ['bcfguvyz', 'prxz'],
    'w': ['0145hjnp', '028b'],
  };

  static String adjacent(String hash, String dir) {
    final last = hash[hash.length - 1];
    var parent = hash.substring(0, hash.length - 1);
    final type = hash.length % 2; // 0 = even length, 1 = odd
    if (_border[dir]![type].contains(last) && parent.isNotEmpty) parent = adjacent(parent, dir);
    return parent + _base32[_neighbour[dir]![type].indexOf(last)];
  }

  static List<String> withNeighbours(String h) {
    final n = adjacent(h, 'n'), s = adjacent(h, 's');
    return [h, n, s, adjacent(h, 'e'), adjacent(h, 'w'), adjacent(n, 'e'), adjacent(n, 'w'), adjacent(s, 'e'), adjacent(s, 'w')];
  }
}
