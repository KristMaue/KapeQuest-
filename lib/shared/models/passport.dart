import 'package:cloud_firestore/cloud_firestore.dart';

enum StampState { visit, gold }

/// `users/{uid}/stamps/{cafeId}`.
class Stamp {
  const Stamp({required this.cafeId, required this.cafeName, required this.state, this.cafePhoto, this.firstVisitAt, this.goldAt});
  final String cafeId;
  final String cafeName;
  final String? cafePhoto;
  final StampState state;
  final DateTime? firstVisitAt;
  final DateTime? goldAt;

  bool isGold() => state == StampState.gold;

  factory Stamp.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Stamp(
      cafeId: doc.id,
      cafeName: d['cafeName'] as String? ?? 'Café',
      cafePhoto: d['cafePhoto'] as String?,
      state: d['state'] == 'gold' ? StampState.gold : StampState.visit,
      firstVisitAt: (d['firstVisitAt'] as Timestamp?)?.toDate(),
      goldAt: (d['goldAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// `badges/{badgeId}`: the badge catalogue.
class BadgeDef {
  const BadgeDef({required this.id, required this.name, this.description = '', this.rarity = 'common', this.icon = ''});
  final String id;
  final String name;
  final String description;
  final String rarity; // common | rare

  /// A Material icon key (see BadgeIcon), or `asset:<file>` for artwork in assets/badges.
  final String icon;

  bool get isRare => rarity == 'rare';

  factory BadgeDef.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return BadgeDef(
      id: doc.id,
      name: d['name'] as String? ?? doc.id,
      description: d['description'] as String? ?? '',
      rarity: d['rarity'] == 'rare' ? 'rare' : 'common',
      icon: (d['iconUrl'] ?? d['icon']) as String? ?? '',
    );
  }

  Map<String, dynamic> toAdminMap() => {
        'name': name.trim(),
        'description': description.trim(),
        'rarity': rarity,
        'iconUrl': icon.trim(),
        'icon': icon.trim(),
      };
}

/// `users/{uid}/badges/{badgeId}`.
class EarnedBadge {
  const EarnedBadge({required this.badgeId, this.earnedAt, this.questId, this.name, this.rarity});
  final String badgeId;
  final DateTime? earnedAt;
  final String? questId;
  final String? name;
  final String? rarity;

  factory EarnedBadge.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return EarnedBadge(
      badgeId: doc.id,
      earnedAt: (d['earnedAt'] as Timestamp?)?.toDate(),
      questId: d['questId'] as String?,
      name: d['name'] as String?,
      rarity: d['rarity'] as String?,
    );
  }
}

/// `photos/{photoId}`: metadata for a quest photo.
class QuestPhoto {
  const QuestPhoto({
    required this.id,
    required this.uid,
    required this.cafeId,
    required this.storagePath,
    required this.visibility,
    this.cafeName = '',
    this.questTitle = '',
    this.ownerName = '',
    this.questId,
    this.hidden = false,
    this.reportCount = 0,
    this.note,
    this.createdAt,
    this.needsReview = false,
  });

  final String id;
  final String uid;
  final String cafeId;
  final String cafeName;
  final String? questId;
  final String questTitle;
  final String ownerName;
  final String storagePath;
  final String visibility; // public | private
  final bool hidden;
  final int reportCount;
  final String? note;
  final DateTime? createdAt;
  final bool needsReview;

  bool isPublic() => visibility == 'public';

  factory QuestPhoto.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return QuestPhoto(
      id: doc.id,
      uid: d['uid'] as String? ?? '',
      cafeId: d['cafeId'] as String? ?? '',
      cafeName: d['cafeName'] as String? ?? '',
      questId: d['questId'] as String?,
      questTitle: d['questTitle'] as String? ?? '',
      ownerName: d['ownerName'] as String? ?? '',
      storagePath: d['storagePath'] as String? ?? '',
      visibility: d['visibility'] == 'public' ? 'public' : 'private',
      hidden: d['hidden'] == true,
      reportCount: (d['reportCount'] as num?)?.toInt() ?? 0,
      note: d['note'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      needsReview: d['needsReview'] == true,
    );
  }
}
