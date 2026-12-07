import 'package:cloud_firestore/cloud_firestore.dart';

import 'levels.dart';

enum UserRole {
  explorer,
  admin,

  /// Phase 2: verified café owner (SDD "Planned extensions"). No MVP screens.
  owner;

  static UserRole parse(Object? v) => UserRole.values.firstWhere((r) => r.name == v, orElse: () => UserRole.explorer);
}

/// Notification categories the user can switch on or off (SDD notifPrefs).
enum NotifPref {
  newQuests('New weekly quests', 'Monday 12:00 AM, when new café quests go live'),
  winner('Café of the Week', 'Monday 8:00 AM winner announcement'),
  voteReminder('Voting reminder', 'Saturday 6:00 PM, if you visited cafés but haven’t voted'),
  rewards('Rewards', 'Quest completions, XP, level-ups and badges'),
  account('Account', 'Important account and security notices');

  const NotifPref(this.label, this.description);
  final String label;
  final String description;
}

/// The signed-in user's document `users/{uid}` (SDD data dictionary).
///
/// The user can change only [displayName], [avatarUrl], [defaultPhotoPublic],
/// [notifPrefs] and the FCM token. XP, level, role and counters are written
/// by Cloud Functions (enforced in firestore.rules).
class AppUser {
  const AppUser({
    required this.uid,
    required this.displayName,
    this.email,
    this.avatarUrl,
    this.xp = 0,
    this.role = UserRole.explorer,
    this.defaultPhotoPublic = false,
    this.notifPrefs = const {},
    this.stampCount = 0,
    this.goldStampCount = 0,
    this.badgeCount = 0,
    this.createdAt,
  });

  final String uid;
  final String displayName;
  final String? email;
  final String? avatarUrl;
  final int xp;
  final UserRole role;
  final bool defaultPhotoPublic;
  final Map<String, bool> notifPrefs;
  final int stampCount;
  final int goldStampCount;
  final int badgeCount;
  final DateTime? createdAt;

  LevelInfo get level => Levels.forXp(xp);
  String levelTitle() => level.title;
  double progressToNext() => Levels.progress(xp);

  bool wants(NotifPref p) => notifPrefs[p.name] ?? true;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final name = (d['displayName'] as String?)?.trim();
    return AppUser(
      uid: doc.id,
      displayName: name == null || name.isEmpty ? 'Explorer' : name,
      email: d['email'] as String?,
      avatarUrl: d['avatarUrl'] as String?,
      xp: (d['xp'] as num?)?.toInt() ?? 0,
      role: UserRole.parse(d['role']),
      defaultPhotoPublic: d['defaultPhotoPublic'] == true,
      notifPrefs: {
        for (final e in ((d['notifPrefs'] as Map?) ?? const {}).entries)
          if (e.value is bool) e.key.toString(): e.value as bool,
      },
      stampCount: (d['stampCount'] as num?)?.toInt() ?? 0,
      goldStampCount: (d['goldStampCount'] as num?)?.toInt() ?? 0,
      badgeCount: (d['badgeCount'] as num?)?.toInt() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
