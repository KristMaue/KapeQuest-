import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';
import '../../../shared/models/passport.dart';
import '../../authentication/application/auth_providers.dart';

/// SDD StampService: the user's stamps, keyed by café id. Read-only in the
/// app; only the checkIn and submitQuest functions write them.
final myStampsProvider = StreamProvider<Map<String, Stamp>>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(const {});
  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(uid)
      .collection('stamps')
      .snapshots()
      .map((s) => {for (final d in s.docs) d.id: Stamp.fromDoc(d)});
});

/// SDD BadgeService: the badge catalogue...
final badgeCatalogProvider = StreamProvider<Map<String, BadgeDef>>((ref) {
  if (ref.watch(authStateProvider).value == null) return Stream.value(const {});
  return ref
      .watch(firestoreProvider)
      .collection('badges')
      .snapshots()
      .map((s) => {for (final d in s.docs) d.id: BadgeDef.fromDoc(d)});
});

/// ...and the badges this user earned, newest first.
final myBadgesProvider = StreamProvider<List<EarnedBadge>>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(const []);
  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(uid)
      .collection('badges')
      .snapshots()
      .map((s) => s.docs.map(EarnedBadge.fromDoc).toList()
        ..sort((a, b) => (b.earnedAt ?? DateTime(3000)).compareTo(a.earnedAt ?? DateTime(3000))));
});
