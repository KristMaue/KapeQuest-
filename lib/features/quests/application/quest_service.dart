import 'dart:async';
import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../../core/services/providers.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/quest.dart';
import '../../../shared/models/rewards.dart';
import '../../authentication/application/auth_providers.dart';
import '../../discovery/application/location_service.dart';

/// Quest photos are compressed on the phone to at most 500 KB (SDD).
const maxQuestPhotoBytes = 500 * 1024;

/// Resizes and re-encodes a camera JPEG until it fits [maxBytes]. Runs in an
/// isolate (see [QuestService.compress]) so the UI stays smooth.
Uint8List compressJpeg(Uint8List input, {int maxBytes = maxQuestPhotoBytes}) {
  final decoded = img.decodeImage(input);
  if (decoded == null) throw const AppException('Couldn’t read the photo. Please retake it.');
  var image = img.bakeOrientation(decoded);
  var maxSide = 1600;
  var quality = 85;
  while (true) {
    final longest = max(image.width, image.height);
    final scaled = longest > maxSide
        ? img.copyResize(image,
            width: image.width >= image.height ? maxSide : null,
            height: image.height > image.width ? maxSide : null,
            interpolation: img.Interpolation.average)
        : image;
    final out = img.encodeJpg(scaled, quality: quality);
    if (out.lengthInBytes <= maxBytes) return out;
    if (quality > 55) {
      quality -= 10;
    } else if (maxSide > 640) {
      maxSide = (maxSide * 0.8).round();
      image = scaled;
    } else {
      throw const AppException('This photo is too detailed to send. Please retake it.');
    }
  }
}

Uint8List _compressEntry(Uint8List bytes) => compressJpeg(bytes);

/// SDD QuestService. startQuest and submitQuest run on the server; the app
/// compresses and uploads the in-app camera photo, then asks for verification.
class QuestService {
  QuestService(this._functions, this._storage, this._location, this._uid);
  final FirebaseFunctions _functions;
  final FirebaseStorage _storage;
  final LocationService _location;
  final String? _uid;

  Future<QuestSession> start(String cafeId) async {
    final res = await _functions.httpsCallable('startQuest').call<Map<String, dynamic>>({'cafeId': cafeId});
    return QuestSession.fromMap(cafeId, Map<String, dynamic>.from(res.data), receivedAt: DateTime.now());
  }

  Future<Uint8List> compress(Uint8List raw) => compute(_compressEntry, raw);

  /// Uploads [jpeg] (already compressed) and asks the server to verify the
  /// quest. [onStage] reports progress for the UI.
  Future<QuestResult> submit(
    QuestSession session,
    Uint8List jpeg, {
    String? note,
    void Function(String stage)? onStage,
  }) async {
    final uid = _uid;
    if (uid == null) throw const AppException('Sign in to submit quests.');
    if (jpeg.lengthInBytes > maxQuestPhotoBytes) throw const AppException('The photo is still too large. Please retake it.');

    onStage?.call('Checking your location…');
    final fix = await _location.preciseFix();

    onStage?.call('Uploading photo…');
    final photoId = '${DateTime.now().millisecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(36)}';
    final ref = _storage.ref('quest_photos/$uid/$photoId.jpg');
    await _uploadWithRetry(ref, jpeg);

    onStage?.call('Verifying your quest…');
    final res = await _functions.httpsCallable('submitQuest').call<Map<String, dynamic>>({
      'submissionId': session.submissionId,
      'photoId': photoId,
      'note': ?note,
      ...fix.toPayload(),
    });
    return QuestResult.fromMap(Map<String, dynamic>.from(res.data));
  }

  /// Uploads with up to three attempts (SDD reliability: upload retry).
  Future<void> _uploadWithRetry(Reference ref, Uint8List bytes) async {
    final meta = SettableMetadata(contentType: 'image/jpeg', customMetadata: {'source': 'in_app_camera'});
    for (var attempt = 1;; attempt++) {
      try {
        await ref.putData(bytes, meta);
        return;
      } on FirebaseException catch (e) {
        if (attempt >= 3 || e.code == 'unauthorized' || e.code == 'unauthenticated') rethrow;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }
  }
}

final questServiceProvider = Provider<QuestService>((ref) => QuestService(
      ref.watch(functionsProvider),
      ref.watch(storageProvider),
      ref.watch(locationServiceProvider),
      ref.watch(authStateProvider).value?.uid,
    ));

final questProvider = StreamProvider.autoDispose.family<Quest?, String>((ref, id) => ref
    .watch(firestoreProvider)
    .collection('quests')
    .doc(id)
    .snapshots()
    .map((d) => d.exists ? Quest.fromDoc(d) : null));

/// This week's attempt at a café's quest, if any (queried by uid for rules).
final mySubmissionProvider = StreamProvider.autoDispose.family<QuestSubmission?, (String cafeId, String questId)>((ref, key) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(null);
  return ref
      .watch(firestoreProvider)
      .collection('submissions')
      .where('uid', isEqualTo: uid)
      .where('cafeId', isEqualTo: key.$1)
      .where('questId', isEqualTo: key.$2)
      .where('weekId', isEqualTo: PhWeek.weekId(DateTime.now()))
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isEmpty ? null : QuestSubmission.fromDoc(s.docs.first));
});

/// Quest ids the user completed this week (for combo progress).
final weekCompletedQuestsProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(const {});
  return ref
      .watch(firestoreProvider)
      .collection('submissions')
      .where('uid', isEqualTo: uid)
      .where('weekId', isEqualTo: PhWeek.weekId(DateTime.now()))
      .where('status', isEqualTo: 'accepted')
      .snapshots()
      .map((s) => {for (final d in s.docs) d.get('questId') as String});
});

/// Active combo quests (SDD Appendix A).
final combosProvider = StreamProvider<List<Quest>>((ref) {
  if (ref.watch(authStateProvider).value == null) return Stream.value(const []);
  return ref
      .watch(firestoreProvider)
      .collection('quests')
      .where('type', isEqualTo: 'combo')
      .where('isActive', isEqualTo: true)
      .snapshots()
      .map((s) => s.docs.map(Quest.fromDoc).toList());
});

/// The running quest (timer state), shared by the café screen and the camera.
class ActiveQuest extends Notifier<QuestSession?> {
  @override
  QuestSession? build() => null;
  void set(QuestSession? s) => state = s;
}

final activeQuestProvider = NotifierProvider<ActiveQuest, QuestSession?>(ActiveQuest.new);

/// Ticks every second with the time left on [session].
final questCountdownProvider = StreamProvider.autoDispose.family<Duration, QuestSession>((ref, session) async* {
  yield session.remaining();
  while (!session.expired) {
    await Future<void>.delayed(const Duration(seconds: 1));
    yield session.remaining();
  }
});
