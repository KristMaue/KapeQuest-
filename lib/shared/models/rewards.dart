/// Results returned by the checkIn, startQuest and submitQuest Cloud Functions.
class CheckInResult {
  const CheckInResult({required this.newStamp, required this.xpAwarded, this.levelUp = false, this.levelTitle, this.activeQuestTitle});
  final bool newStamp;
  final int xpAwarded;
  final bool levelUp;
  final String? levelTitle;
  final String? activeQuestTitle;

  factory CheckInResult.fromMap(Map<String, dynamic> d) => CheckInResult(
        newStamp: d['newStamp'] == true,
        xpAwarded: (d['xpAwarded'] as num?)?.toInt() ?? 0,
        levelUp: d['levelUp'] == true,
        levelTitle: d['levelTitle'] as String?,
        activeQuestTitle: (d['activeQuest'] as Map?)?['title'] as String?,
      );
}

/// A running quest attempt. The window is measured by the server; the app
/// only displays it.
class QuestSession {
  const QuestSession({
    required this.submissionId,
    required this.cafeId,
    required this.questId,
    required this.title,
    required this.instructions,
    required this.needsNote,
    required this.timeLimitMin,
    required this.expiresAt,
  });

  final String submissionId;
  final String cafeId;
  final String questId;
  final String title;
  final String instructions;
  final bool needsNote;
  final int timeLimitMin;

  /// Device-clock instant when the server's window closes (skew-corrected).
  final DateTime expiresAt;

  Duration remaining([DateTime? now]) {
    final r = expiresAt.difference(now ?? DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  bool get expired => remaining() == Duration.zero;

  factory QuestSession.fromMap(String cafeId, Map<String, dynamic> d, {DateTime? receivedAt}) {
    // Convert server instants to the device clock using the skew between the
    // server's "now" and when the response arrived.
    final serverNow = (d['serverNow'] as num).toInt();
    final skew = (receivedAt ?? DateTime.now()).millisecondsSinceEpoch - serverNow;
    return QuestSession(
      submissionId: d['submissionId'] as String,
      cafeId: cafeId,
      questId: d['questId'] as String,
      title: d['title'] as String? ?? 'Quest',
      instructions: d['instructions'] as String? ?? '',
      needsNote: d['proof'] == 'photo_note',
      timeLimitMin: (d['timeLimitMin'] as num?)?.toInt() ?? 30,
      expiresAt: DateTime.fromMillisecondsSinceEpoch((d['expiresAt'] as num).toInt() + skew),
    );
  }
}

class QuestResult {
  const QuestResult({
    required this.photoId,
    required this.visibility,
    required this.xpAwarded,
    required this.returnVisit,
    this.levelUp = false,
    this.levelTitle,
    this.badges = const [],
    this.combos = const [],
  });

  final String photoId;
  final String visibility;
  final int xpAwarded;
  final bool returnVisit;
  final bool levelUp;
  final String? levelTitle;
  final List<String> badges;
  final List<String> combos;

  factory QuestResult.fromMap(Map<String, dynamic> d) => QuestResult(
        photoId: d['photoId'] as String,
        visibility: d['visibility'] as String? ?? 'private',
        xpAwarded: (d['xpAwarded'] as num?)?.toInt() ?? 0,
        returnVisit: d['returnVisit'] == true,
        levelUp: d['levelUp'] == true,
        levelTitle: d['levelTitle'] as String?,
        badges: [for (final b in (d['badges'] as List?) ?? const []) if (b is Map) '${b['name']}'],
        combos: [for (final c in (d['combos'] as List?) ?? const []) if (c is Map) '${c['title']}'],
      );
}
