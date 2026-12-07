import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/community.dart';
import '../../authentication/application/auth_providers.dart';

/// SDD VoteService. Ballots are cast through the castBallot Cloud Function,
/// which checks eligibility and updates totals in a transaction. The app
/// never writes points.
class VoteService {
  VoteService(this._functions);
  final FirebaseFunctions _functions;

  Future<void> castBallot(List<String> rankings) {
    if (rankings.isEmpty || rankings.length > 5 || rankings.toSet().length != rankings.length) {
      throw ArgumentError('A ballot has 1 to 5 different cafés.');
    }
    return _functions.httpsCallable('castBallot').call<void>({'rankings': rankings});
  }
}

final voteServiceProvider = Provider<VoteService>((ref) => VoteService(ref.watch(functionsProvider)));

/// The current voting week id; re-emits when the PHT week rolls over.
final currentWeekProvider = StreamProvider<String>((ref) async* {
  var current = PhWeek.weekId(DateTime.now());
  yield current;
  await for (final _ in Stream<void>.periodic(const Duration(minutes: 1))) {
    final next = PhWeek.weekId(DateTime.now());
    if (next != current) {
      current = next;
      yield current;
    }
  }
});

String _week(Ref ref) => ref.watch(currentWeekProvider).value ?? PhWeek.weekId(DateTime.now());

/// Live top 10 for this week: points, then voter count (tie-breaker).
final leaderboardProvider = StreamProvider<List<LeaderboardEntry>>((ref) {
  if (ref.watch(authStateProvider).value == null) return Stream.value(const []);
  return ref
      .watch(firestoreProvider)
      .collection('leaderboard')
      .doc(_week(ref))
      .collection('cafes')
      .orderBy('points', descending: true)
      .orderBy('voterCount', descending: true)
      .limit(10)
      .snapshots()
      .map((s) => s.docs
          .map((d) => LeaderboardEntry.fromMap(d.id, d.data()))
          .where((e) => e.points > 0)
          .toList());
});

/// Number of ballots cast this week.
final ballotCountProvider = StreamProvider<int>((ref) {
  if (ref.watch(authStateProvider).value == null) return Stream.value(0);
  return ref
      .watch(firestoreProvider)
      .collection('leaderboard')
      .doc(_week(ref))
      .snapshots()
      .map((d) => (d.data()?['ballotCount'] as num?)?.toInt() ?? 0);
});

/// The user's ballot for this week, if any.
final myBallotProvider = StreamProvider<Ballot?>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(null);
  return ref
      .watch(firestoreProvider)
      .collection('ballots')
      .where('uid', isEqualTo: uid)
      .where('weekId', isEqualTo: _week(ref))
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isEmpty ? null : Ballot.fromDoc(s.docs.first));
});

/// The latest announced Café of the Week (announced Monday 8:00 AM PHT).
final cafeOfWeekProvider = StreamProvider<WeeklyResult?>((ref) {
  if (ref.watch(authStateProvider).value == null) return Stream.value(null);
  return ref
      .watch(firestoreProvider)
      .collection('weeklyResults')
      .where('announced', isEqualTo: true)
      .orderBy('weekId', descending: true)
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isEmpty ? null : WeeklyResult.fromDoc(s.docs.first))
      .map((r) => r?.winnerCafeId == null ? null : r);
});

/// SDD getHallOfFame: the last 20 announced winners.
final hallOfFameProvider = StreamProvider<List<WeeklyResult>>((ref) {
  if (ref.watch(authStateProvider).value == null) return Stream.value(const []);
  return ref
      .watch(firestoreProvider)
      .collection('weeklyResults')
      .where('announced', isEqualTo: true)
      .orderBy('weekId', descending: true)
      .limit(20)
      .snapshots()
      .map((s) => s.docs.map(WeeklyResult.fromDoc).where((r) => r.winnerCafeId != null).toList());
});

enum RankTrend { up, down, same, newEntry }

/// Ranking indicator: compares this week's position with last week's result.
RankTrend trendFor(String cafeId, int currentRank, WeeklyResult? lastWeek) {
  final previous = lastWeek?.rankOf(cafeId);
  if (previous == null) return RankTrend.newEntry;
  if (currentRank < previous) return RankTrend.up;
  if (currentRank > previous) return RankTrend.down;
  return RankTrend.same;
}
