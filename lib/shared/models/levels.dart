/// XP levels from SDD Appendix B. The server (functions/src/shared/levels.ts)
/// holds the same table and is the only writer of XP and level. The app uses
/// this copy to draw progress toward the next level.
class LevelInfo {
  const LevelInfo(this.level, this.title, this.minXp);
  final int level;
  final String title;
  final int minXp;
}

abstract final class Levels {
  static const table = <LevelInfo>[
    LevelInfo(1, 'Coffee Curious', 0),
    LevelInfo(2, 'Bean Seeker', 100),
    LevelInfo(3, 'Café Hopper', 300),
    LevelInfo(4, 'Barista Master', 600),
    LevelInfo(5, 'Roast Ranger', 1000),
    LevelInfo(6, 'Cebu Coffee Legend', 1600),
  ];

  static LevelInfo forXp(int xp) => table.lastWhere((l) => xp >= l.minXp, orElse: () => table.first);

  static LevelInfo? next(int xp) {
    final i = table.indexOf(forXp(xp));
    return i + 1 < table.length ? table[i + 1] : null;
  }

  /// 0..1 progress from the current level to the next.
  static double progress(int xp) {
    final current = forXp(xp);
    final nxt = next(xp);
    if (nxt == null) return 1;
    return ((xp - current.minXp) / (nxt.minXp - current.minXp)).clamp(0, 1).toDouble();
  }
}

/// XP per action (SDD Appendix B), for display only.
abstract final class XpRewards {
  static const firstCheckIn = 20;
  static const questCompleted = 50;
  static const returnVisitQuest = 30;
  static const comboQuest = 100;
}
