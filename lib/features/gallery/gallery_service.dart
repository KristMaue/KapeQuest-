import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/providers.dart';
import '../../shared/models/passport.dart';
import '../authentication/application/auth_providers.dart';

/// SDD GalleryService. Reads go straight to Firestore (rules hide private
/// and hidden photos); every change goes through a Cloud Function so the
/// Storage file and its download links stay in step.
class GalleryService {
  GalleryService(this._functions, this._storage);
  final FirebaseFunctions _functions;
  final FirebaseStorage _storage;

  /// A download URL, requested only when the user may read the file.
  Future<String> url(String storagePath) => _storage.ref(storagePath).getDownloadURL();

  Future<void> setVisibility(String photoId, {required bool public}) => _functions
      .httpsCallable('setPhotoVisibility')
      .call<void>({'photoId': photoId, 'visibility': public ? 'public' : 'private'});

  Future<void> delete(String photoId) => _functions.httpsCallable('deletePhoto').call<void>({'photoId': photoId});

  Future<void> report(String photoId, String reason) =>
      _functions.httpsCallable('reportPhoto').call<void>({'photoId': photoId, 'reason': reason});
}

final galleryServiceProvider = Provider<GalleryService>(
  (ref) => GalleryService(ref.watch(functionsProvider), ref.watch(storageProvider)),
);

/// Public, visible quest photos for a café, newest first.
final cafeGalleryProvider = StreamProvider.autoDispose.family<List<QuestPhoto>, String>((ref, cafeId) => ref
    .watch(firestoreProvider)
    .collection('photos')
    .where('cafeId', isEqualTo: cafeId)
    .where('visibility', isEqualTo: 'public')
    .where('hidden', isEqualTo: false)
    .orderBy('createdAt', descending: true)
    .limit(60)
    .snapshots()
    .map((s) => s.docs.map(QuestPhoto.fromDoc).toList()));

/// The signed-in user's own quest photos (public and private).
final myPhotosProvider = StreamProvider<List<QuestPhoto>>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(const []);
  return ref
      .watch(firestoreProvider)
      .collection('photos')
      .where('uid', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(QuestPhoto.fromDoc).toList());
});

/// Resolved download URL per storage path, cached while in use.
final photoUrlProvider = FutureProvider.autoDispose.family<String, String>((ref, path) {
  ref.keepAlive();
  return ref.watch(galleryServiceProvider).url(path);
});

/// Report reasons offered in the report dialog.
const reportReasons = [
  'Inappropriate or offensive',
  'Not related to the café or quest',
  'Shows someone without consent',
  'Spam or advertising',
  'Something else',
];
