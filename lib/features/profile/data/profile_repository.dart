
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';
import '../../../shared/models/app_user.dart';
import '../../quests/application/quest_service.dart';

/// Profile writes. Users may change only their own display name, avatar,
/// photo default and notification settings; firestore.rules rejects anything
/// else (XP, level, role, counters).
class ProfileRepository {
  ProfileRepository(this._db, this._functions, this._storage);
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseStorage _storage;

  DocumentReference<Map<String, dynamic>> _doc(String uid) => _db.collection('users').doc(uid);

  Future<void> setDisplayName(String uid, String name) =>
      _doc(uid).update({'displayName': name.trim(), 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> setDefaultPhotoPublic(String uid, bool public) =>
      _doc(uid).update({'defaultPhotoPublic': public, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> setNotifPref(String uid, NotifPref pref, bool on) =>
      _doc(uid).update({'notifPrefs.${pref.name}': on, 'updatedAt': FieldValue.serverTimestamp()});

  /// Compresses and uploads a new profile picture, then saves its URL.
  Future<void> setAvatar(String uid, Uint8List raw) async {
    final jpeg = await compute(_avatarCompress, raw);
    final ref = _storage.ref('avatars/$uid/avatar.jpg');
    await ref.putData(jpeg, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _doc(uid).update({'avatarUrl': url, 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> removeAvatar(String uid) async {
    await _doc(uid).update({'avatarUrl': null, 'updatedAt': FieldValue.serverTimestamp()});
    try {
      await _storage.ref('avatars/$uid/avatar.jpg').delete();
    } catch (_) {/* nothing uploaded */}
  }

  /// Data Privacy Act: erases the account and its data on the server. The
  /// caller must have signed in within the last five minutes.
  Future<void> deleteAccount() => _functions.httpsCallable('deleteAccount').call<void>();
}

Uint8List _avatarCompress(Uint8List raw) => compressJpeg(raw, maxBytes: 300 * 1024);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(firestoreProvider), ref.watch(functionsProvider), ref.watch(storageProvider)),
);
