/// Week and day keys in Philippine Time (UTC+8, no daylight saving).
///
/// Mirrors functions/src/shared/time.ts exactly; both sides are tested with
/// the same examples. The server is authoritative; the app uses these only
/// for display (countdowns, "this week" labels, eligibility hints).
abstract final class PhWeek {
  static const offset = Duration(hours: 8);

  /// A UTC DateTime whose fields read as Manila wall-clock time.
  static DateTime toPht(DateTime d) => d.toUtc().add(offset);

  static String _p(int n) => n.toString().padLeft(2, '0');

  /// ISO week id, e.g. 2026-W50.
  static String weekId(DateTime d) {
    final p = toPht(d);
    final day = (p.weekday - 1); // Monday = 0
    final thursday = DateTime.utc(p.year, p.month, p.day - day + 3);
    final isoYear = thursday.year;
    final jan4 = DateTime.utc(isoYear, 1, 4);
    final week1Monday = DateTime.utc(isoYear, 1, 4 - (jan4.weekday - 1));
    final week = thursday.difference(week1Monday).inDays ~/ 7 + 1;
    return '$isoYear-W${_p(week)}';
  }

  static String dayKey(DateTime d) {
    final p = toPht(d);
    return '${p.year}-${_p(p.month)}-${_p(p.day)}';
  }

  /// Monday 00:00 PHT of the week containing [d], as a real instant (UTC).
  static DateTime weekStart(DateTime d) {
    final p = toPht(d);
    final monday = DateTime.utc(p.year, p.month, p.day - (p.weekday - 1));
    return monday.subtract(offset);
  }

  /// Voting closes Sunday 23:59 PHT.
  static DateTime votingClosesAt(DateTime d) =>
      weekStart(d).add(const Duration(days: 6, hours: 23, minutes: 59));

  static bool isVotingOpen(DateTime d) => d.isBefore(votingClosesAt(d));

  static String previousWeekId(DateTime d) => weekId(weekStart(d).subtract(const Duration(days: 1)));

  /// "Week 50, 2026" from "2026-W50".
  static String label(String weekId) {
    final parts = weekId.split('-W');
    if (parts.length != 2) return weekId;
    return 'Week ${int.tryParse(parts[1]) ?? parts[1]}, ${parts[0]}';
  }

  /// "Dec 7 – 13" for a week id, in PHT.
  static String rangeLabel(String weekId) {
    final parts = weekId.split('-W');
    final year = int.tryParse(parts.first);
    final week = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (year == null || week == null) return weekId;
    final jan4 = DateTime.utc(year, 1, 4);
    final monday = DateTime.utc(year, 1, 4 - (jan4.weekday - 1) + (week - 1) * 7);
    final sunday = monday.add(const Duration(days: 6));
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final end = monday.month == sunday.month ? '${sunday.day}' : '${m[sunday.month - 1]} ${sunday.day}';
    return '${m[monday.month - 1]} ${monday.day} – $end';
  }
}
