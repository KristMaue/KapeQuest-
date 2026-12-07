import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/providers.dart';
import '../authentication/application/auth_providers.dart';

/// SDD FavoriteService: `users/{uid}/favorites/{cafeId}`, written by the user.
class FavoriteService {
  FavoriteService(this._db, this._uid);
  final FirebaseFirestore _db;
  final String? _uid;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('users').doc(_uid).collection('favorites');

  Stream<Set<String>> watch() {
    if (_uid == null) return Stream.value(const {});
    return _col.snapshots().map((s) => s.docs.map((d) => d.id).toSet());
  }

  /// Adds or removes; returns true when the café is now a favorite. Works
  /// offline too: Firestore queues the write.
  Future<bool> toggle(String cafeId, {required bool isFavorite, String? cafeName}) async {
    if (_uid == null) return isFavorite;
    if (isFavorite) {
      await _col.doc(cafeId).delete();
      return false;
    }
    await _col.doc(cafeId).set({'savedAt': FieldValue.serverTimestamp(), 'cafeName': ?cafeName});
    return true;
  }
}

final favoriteServiceProvider = Provider<FavoriteService>(
  (ref) => FavoriteService(ref.watch(firestoreProvider), ref.watch(authStateProvider).value?.uid),
);

final favoritesProvider = StreamProvider<Set<String>>((ref) => ref.watch(favoriteServiceProvider).watch());
