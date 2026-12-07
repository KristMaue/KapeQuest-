import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/providers.dart';
import '../../core/utils/week.dart';
import '../../shared/models/rewards.dart';
import '../authentication/application/auth_providers.dart';
import '../discovery/application/location_service.dart';

/// SDD CheckInService. The app only collects a GPS fix and asks the checkIn
/// Cloud Function; the server verifies the distance, rejects mocked
/// locations and duplicates, and awards the stamp and XP.
class CheckInService {
  CheckInService(this._functions, this._location);
  final FirebaseFunctions _functions;
  final LocationService _location;

  Future<CheckInResult> checkIn(String cafeId) async {
    final fix = await _location.preciseFix();
    final res = await _functions.httpsCallable('checkIn').call<Map<String, dynamic>>({
      'cafeId': cafeId,
      ...fix.toPayload(),
    });
    return CheckInResult.fromMap(Map<String, dynamic>.from(res.data));
  }
}

final checkInServiceProvider = Provider<CheckInService>(
  (ref) => CheckInService(ref.watch(functionsProvider), ref.watch(locationServiceProvider)),
);

/// Whether the user has checked in at a café today (PHT). Queried by uid so
/// security rules can verify ownership.
final checkedInTodayProvider = StreamProvider.autoDispose.family<bool, String>((ref, cafeId) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(false);
  return ref
      .watch(firestoreProvider)
      .collection('checkins')
      .where('uid', isEqualTo: uid)
      .where('cafeId', isEqualTo: cafeId)
      .where('dayKey', isEqualTo: PhWeek.dayKey(DateTime.now()))
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isNotEmpty);
});

/// Cafés the user checked in at during the current voting week: the cafés
/// they may rank on the ballot. Map of cafeId -> café name.
final weekCheckinsProvider = StreamProvider<Map<String, String>>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(const {});
  return ref
      .watch(firestoreProvider)
      .collection('checkins')
      .where('uid', isEqualTo: uid)
      .where('weekId', isEqualTo: PhWeek.weekId(DateTime.now()))
      .snapshots()
      .map((s) => {for (final d in s.docs) d.get('cafeId') as String: (d.data()['cafeName'] as String?) ?? 'Café'});
});

/// Total check-ins, for profile statistics.
final checkinCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return 0;
  final agg = await ref.watch(firestoreProvider).collection('checkins').where('uid', isEqualTo: uid).count().get();
  return agg.count ?? 0;
});

