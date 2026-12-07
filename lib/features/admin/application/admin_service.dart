
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/models/quest.dart';
import '../../authentication/application/auth_providers.dart';
import '../../quests/application/quest_service.dart';

/// A report filed against a photo (`reports/{photoId}_{uid}`), admin-only.
class PhotoReport {
  const PhotoReport({required this.id, required this.reason, this.createdAt});
  final String id;
  final String reason;
  final DateTime? createdAt;
}

class CsvExport {
  const CsvExport(this.filename, this.csv, this.count);
  final String filename;
  final String csv;
  final int count;
}

/// SDD AdminService. Catalogue edits (cafés, quests, badges) are direct
/// Firestore writes allowed only by the admin custom claim in
/// firestore.rules; moderation, import, export and jobs are Cloud Functions
/// that check the same claim.
class AdminService {
  AdminService(this._db, this._functions, this._storage);
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseStorage _storage;

  // ---- Cafés ---------------------------------------------------------------
  Stream<List<Cafe>> watchAllCafes() => _db
      .collection('cafes')
      .snapshots()
      .map((s) => s.docs.map(Cafe.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name)));

  String newCafeId() => _db.collection('cafes').doc().id;

  Future<void> saveCafe(Cafe cafe, {required bool isNew}) {
    final ref = _db.collection('cafes').doc(cafe.id);
    final data = cafe.toAdminMap()..['updatedAt'] = FieldValue.serverTimestamp();
    if (isNew) data['createdAt'] = FieldValue.serverTimestamp();
    return ref.set(data, SetOptions(merge: true));
  }

  Future<void> setCafeFlag(String cafeId, String field, bool value) =>
      _db.collection('cafes').doc(cafeId).update({field: value, 'updatedAt': FieldValue.serverTimestamp()});

  /// Uploads a cover photo (compressed to ~1 MB) and returns its URL.
  Future<String> uploadCafePhoto(String cafeId, Uint8List raw) async {
    final jpeg = await compute(_cafePhotoCompress, raw);
    final ref = _storage.ref('cafes/$cafeId/${DateTime.now().millisecondsSinceEpoch}.jpg');
    await ref.putData(jpeg, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  // ---- Quests and badges ---------------------------------------------------
  Stream<List<Quest>> watchAllQuests() => _db
      .collection('quests')
      .snapshots()
      .map((s) => s.docs.map(Quest.fromDoc).toList()..sort((a, b) => a.id.compareTo(b.id)));

  Future<void> saveQuest(String id, Quest q) => _db.collection('quests').doc(id).set(q.toAdminMap(), SetOptions(merge: true));

  Future<void> setQuestActive(String id, bool active) => _db.collection('quests').doc(id).update({'isActive': active});

  Stream<List<BadgeDef>> watchBadges() => _db
      .collection('badges')
      .snapshots()
      .map((s) => s.docs.map(BadgeDef.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name)));

  Future<void> saveBadge(String id, BadgeDef b) => _db.collection('badges').doc(id).set(b.toAdminMap(), SetOptions(merge: true));

  // ---- Moderation ------------------------------------------------------------
  /// Photos with reports awaiting review, most-reported first.
  Stream<List<QuestPhoto>> watchFlaggedPhotos() => _db
      .collection('photos')
      .where('needsReview', isEqualTo: true)
      .orderBy('reportCount', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(QuestPhoto.fromDoc).toList());

  /// Photos currently hidden (auto or by an admin), for restoring.
  Stream<List<QuestPhoto>> watchHiddenPhotos() => _db
      .collection('photos')
      .where('hidden', isEqualTo: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(QuestPhoto.fromDoc).toList());

  Future<List<PhotoReport>> reportsFor(String photoId) async {
    final s = await _db.collection('reports').where('photoId', isEqualTo: photoId).orderBy('createdAt', descending: true).get();
    return [
      for (final d in s.docs)
        PhotoReport(id: d.id, reason: d.get('reason') as String? ?? '', createdAt: (d.data()['createdAt'] as Timestamp?)?.toDate()),
    ];
  }

  Future<void> moderate(String photoId, {required bool hide}) =>
      _functions.httpsCallable('moderatePhoto').call<void>({'photoId': photoId, 'action': hide ? 'hide' : 'restore'});

  Stream<List<Map<String, dynamic>>> watchModerationLog() => _db
      .collection('moderationLog')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()).toList());

  // ---- Reports, import and jobs ---------------------------------------------
  Future<CsvExport> export(String type) async {
    final r = await _functions.httpsCallable('exportReport').call<Map<String, dynamic>>({'type': type});
    final d = Map<String, dynamic>.from(r.data);
    return CsvExport(d['filename'] as String, d['csv'] as String, (d['count'] as num).toInt());
  }

  Future<int> importCafes(String csv) async {
    final r = await _functions.httpsCallable('importCafes').call<Map<String, dynamic>>({'csv': csv});
    return (r.data['imported'] as num).toInt();
  }

  Future<String> runJob(String job) async {
    final r = await _functions.httpsCallable('adminRunJob').call<Map<String, dynamic>>({'job': job});
    return r.data['message'] as String? ?? 'Done.';
  }

  Future<void> setAdmin(String email, {required bool admin}) =>
      _functions.httpsCallable('setAdmin').call<void>({'email': email, 'admin': admin});

  Future<Map<String, int>> counts() async {
    Future<int> c(Query<Map<String, dynamic>> q) async => (await q.count().get()).count ?? 0;
    final r = await Future.wait([
      c(_db.collection('cafes').where('isActive', isEqualTo: true)),
      c(_db.collection('cafes').where('verified', isEqualTo: false)),
      c(_db.collection('quests').where('isActive', isEqualTo: true)),
      c(_db.collection('photos').where('needsReview', isEqualTo: true)),
      c(_db.collection('users')),
    ]);
    return {'activeCafes': r[0], 'unverified': r[1], 'activeQuests': r[2], 'flagged': r[3], 'users': r[4]};
  }
}

Uint8List _cafePhotoCompress(Uint8List raw) => compressJpeg(raw, maxBytes: 1024 * 1024);

final adminServiceProvider = Provider<AdminService>(
  (ref) => AdminService(ref.watch(firestoreProvider), ref.watch(functionsProvider), ref.watch(storageProvider)),
);

final adminCafesProvider = StreamProvider.autoDispose<List<Cafe>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return Stream.value(const []);
  return ref.watch(adminServiceProvider).watchAllCafes();
});

final adminQuestsProvider = StreamProvider.autoDispose<List<Quest>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return Stream.value(const []);
  return ref.watch(adminServiceProvider).watchAllQuests();
});

final adminBadgesProvider = StreamProvider.autoDispose<List<BadgeDef>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return Stream.value(const []);
  return ref.watch(adminServiceProvider).watchBadges();
});

final flaggedPhotosProvider = StreamProvider.autoDispose<List<QuestPhoto>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return Stream.value(const []);
  return ref.watch(adminServiceProvider).watchFlaggedPhotos();
});

final hiddenPhotosProvider = StreamProvider.autoDispose<List<QuestPhoto>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return Stream.value(const []);
  return ref.watch(adminServiceProvider).watchHiddenPhotos();
});

final adminCountsProvider = FutureProvider.autoDispose<Map<String, int>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return Future.value(const {});
  return ref.watch(adminServiceProvider).counts();
});
