import 'package:cloud_firestore/cloud_firestore.dart';

/// `leaderboard/{weekId}/cafes/{cafeId}`.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.cafeId,
    required this.cafeName,
    required this.points,
    required this.voterCount,
    this.cafePhoto,
    this.rank,
  });
  final String cafeId;
  final String cafeName;
  final String? cafePhoto;
  final int points;
  final int voterCount;
  final int? rank;

  factory LeaderboardEntry.fromMap(String id, Map<String, dynamic> d) => LeaderboardEntry(
        cafeId: d['cafeId'] as String? ?? id,
        cafeName: d['cafeName'] as String? ?? 'Café',
        cafePhoto: d['cafePhoto'] as String?,
        points: (d['points'] as num?)?.toInt() ?? 0,
        voterCount: (d['voterCount'] as num?)?.toInt() ?? 0,
        rank: (d['rank'] as num?)?.toInt(),
      );
}

/// `weeklyResults/{weekId}`.
class WeeklyResult {
  const WeeklyResult({
    required this.weekId,
    this.winnerCafeId,
    this.winnerName,
    this.winnerPhoto,
    this.winnerPoints = 0,
    this.winnerVoters = 0,
    this.top10 = const [],
    this.announced = false,
    this.announcedAt,
  });

  final String weekId;
  final String? winnerCafeId;
  final String? winnerName;
  final String? winnerPhoto;
  final int winnerPoints;
  final int winnerVoters;
  final List<LeaderboardEntry> top10;
  final bool announced;
  final DateTime? announcedAt;

  /// 1-based rank of [cafeId] in this week's top 10, or null.
  int? rankOf(String cafeId) {
    final i = top10.indexWhere((e) => e.cafeId == cafeId);
    return i < 0 ? null : i + 1;
  }

  factory WeeklyResult.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return WeeklyResult(
      weekId: doc.id,
      winnerCafeId: d['winnerCafeId'] as String?,
      winnerName: d['winnerName'] as String?,
      winnerPhoto: d['winnerPhoto'] as String?,
      winnerPoints: (d['winnerPoints'] as num?)?.toInt() ?? 0,
      winnerVoters: (d['winnerVoters'] as num?)?.toInt() ?? 0,
      top10: [
        for (final r in (d['top10'] as List?) ?? const [])
          if (r is Map) LeaderboardEntry.fromMap(r['cafeId'] as String? ?? '', r.cast<String, dynamic>()),
      ],
      announced: d['announced'] == true,
      announcedAt: (d['announcedAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// `ballots/{weekId}_{uid}`.
class Ballot {
  const Ballot({required this.weekId, required this.rankings, this.updatedAt, this.editCount = 0});
  final String weekId;
  final List<String> rankings;
  final DateTime? updatedAt;
  final int editCount;

  /// Points this ballot gives [cafeId]: 5 for first ... 1 for fifth.
  int points(String cafeId) {
    final i = rankings.indexOf(cafeId);
    return i < 0 ? 0 : 5 - i;
  }

  factory Ballot.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Ballot(
      weekId: d['weekId'] as String? ?? '',
      rankings: [for (final r in (d['rankings'] as List?) ?? const []) if (r is String) r],
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
      editCount: (d['editCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// `users/{uid}/notifications/{id}`: in-app inbox written by Cloud Functions.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.cafeId,
    this.route,
    this.read = false,
    this.createdAt,
  });
  final String id;
  final String type;
  final String title;
  final String body;
  final String? cafeId;
  final String? route;
  final bool read;
  final DateTime? createdAt;

  factory AppNotification.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    String? nonEmpty(Object? v) => v is String && v.isNotEmpty ? v : null;
    return AppNotification(
      id: doc.id,
      type: d['type'] as String? ?? 'general',
      title: d['title'] as String? ?? '',
      body: d['body'] as String? ?? '',
      cafeId: nonEmpty(d['cafeId']),
      route: nonEmpty(d['route']),
      read: d['read'] == true,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
