import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum QuestCategory {
  photoColor('photo_color', 'Photo and Color', Icons.palette_outlined),
  drinkFood('drink_food', 'Drink and Food', Icons.local_cafe_outlined),
  cafeDetail('cafe_detail', 'Café Detail', Icons.search_rounded),
  socialSelfie('social_selfie', 'Social and Selfie', Icons.people_outline),
  timeVisit('time_visit', 'Time and Visit', Icons.schedule_rounded),
  combo('combo', 'Combo', Icons.auto_awesome_outlined);

  const QuestCategory(this.key, this.label, this.icon);
  final String key;
  final String label;
  final IconData icon;

  static QuestCategory parse(Object? v) =>
      QuestCategory.values.firstWhere((c) => c.key == v, orElse: () => QuestCategory.photoColor);
}

/// `quests/{questId}` (SDD data dictionary).
class Quest {
  const Quest({
    required this.id,
    required this.title,
    this.instructions = '',
    this.category = QuestCategory.photoColor,
    this.type = 'single',
    this.parts = const [],
    this.badgeId,
    this.xpReward = 50,
    this.timeLimitMin = 30,
    this.timeRule,
    this.proof = 'photo',
    this.isActive = true,
    this.inactiveReason,
  });

  final String id;
  final String title;
  final String instructions;
  final QuestCategory category;
  final String type; // single | combo
  final List<String> parts;
  final String? badgeId;
  final int xpReward;
  final int timeLimitMin;
  final Map<String, dynamic>? timeRule;
  final String proof; // photo | photo_note
  final bool isActive;
  final String? inactiveReason;

  bool isCombo() => type == 'combo';
  bool isTimeBased() => timeRule != null && timeRule!.isNotEmpty;
  bool get needsNote => proof == 'photo_note';

  /// Plain-language summary of the time/visit rule, if any.
  List<String> ruleHints() {
    final r = timeRule;
    if (r == null) return const [];
    String h(int x) => '${x % 12 == 0 ? 12 : x % 12} ${x < 12 ? 'AM' : 'PM'}';
    const days = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    int? n(String k) => (r[k] as num?)?.toInt();
    return [
      if (n('beforeHour') case final b?) 'Check in before ${h(b)}',
      if (n('afterHour') case final a?) 'Check in after ${h(a)}',
      if (r['weekdays'] is List)
        'Only on ${(r['weekdays'] as List).whereType<num>().map((d) => days[d.toInt()]).join(' or ')}',
      if (n('minStayMinutes') case final s?) 'Stay at least $s minutes after checking in',
      if (n('minCafesToday') case final c?) 'Check in at $c different cafés today',
      if (n('returnWithinDays') case final d?) 'A return visit within $d days',
      if (r['firstCheckInToday'] == true) 'Be the first explorer to check in here today',
    ];
  }

  factory Quest.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Quest(
      id: doc.id,
      title: d['title'] as String? ?? 'Quest',
      instructions: d['instructions'] as String? ?? '',
      category: QuestCategory.parse(d['category']),
      type: d['type'] == 'combo' ? 'combo' : 'single',
      parts: [for (final p in (d['parts'] as List?) ?? const []) if (p is String) p],
      badgeId: d['badgeId'] as String?,
      xpReward: (d['xpReward'] as num?)?.toInt() ?? (d['type'] == 'combo' ? 100 : 50),
      timeLimitMin: (d['timeLimitMin'] as num?)?.toInt() ?? 30,
      timeRule: (d['timeRule'] as Map?)?.cast<String, dynamic>(),
      proof: d['proof'] == 'photo_note' ? 'photo_note' : 'photo',
      isActive: d['isActive'] == true,
      inactiveReason: d['inactiveReason'] as String?,
    );
  }

  Map<String, dynamic> toAdminMap() => {
        'title': title.trim(),
        'instructions': instructions.trim(),
        'category': category.key,
        'type': type,
        'parts': parts,
        'badgeId': badgeId,
        'xpReward': xpReward,
        'timeLimitMin': timeLimitMin,
        'timeRule': timeRule,
        'proof': proof,
        'isActive': isActive,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// A quest attempt: `submissions/{uid}_{cafeId}_{questId}_{weekId}`.
class QuestSubmission {
  const QuestSubmission({required this.id, required this.status, this.startedAt, this.rejectReason, this.photoId});
  final String id;
  final String status; // started | accepted | rejected
  final DateTime? startedAt;
  final String? rejectReason;
  final String? photoId;

  bool get accepted => status == 'accepted';

  factory QuestSubmission.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return QuestSubmission(
      id: doc.id,
      status: d['status'] as String? ?? 'started',
      startedAt: (d['startedAt'] as Timestamp?)?.toDate(),
      rejectReason: d['rejectReason'] as String?,
      photoId: d['photoId'] as String?,
    );
  }
}
