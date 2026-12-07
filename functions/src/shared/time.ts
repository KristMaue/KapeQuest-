/**
 * Week and day keys in Philippine Time (UTC+8, no daylight saving).
 *
 * A KapeQuest week runs Monday 00:00 to Sunday 23:59:59 PHT and is named by
 * its ISO-8601 week, e.g. "2026-W49". The Flutter app has an identical copy
 * (lib/core/utils/week.dart); tests on both sides pin the same examples.
 */

export const PHT_OFFSET_MS = 8 * 60 * 60 * 1000;

/** A Date whose UTC fields read as the wall-clock time in Manila. */
export function toPht(d: Date): Date {
  return new Date(d.getTime() + PHT_OFFSET_MS);
}

function pad(n: number, w = 2): string {
  return String(n).padStart(w, "0");
}

/** ISO week id, e.g. 2026-W49, for the PHT calendar date of [d]. */
export function weekId(d: Date): string {
  const p = toPht(d);
  // ISO week: the week containing the Thursday belongs to that Thursday's year.
  const day = (p.getUTCDay() + 6) % 7; // Monday = 0
  const thursday = new Date(Date.UTC(p.getUTCFullYear(), p.getUTCMonth(), p.getUTCDate() - day + 3));
  const isoYear = thursday.getUTCFullYear();
  const jan4 = new Date(Date.UTC(isoYear, 0, 4));
  const jan4Day = (jan4.getUTCDay() + 6) % 7;
  const week1Monday = Date.UTC(isoYear, 0, 4 - jan4Day);
  const week = Math.floor((thursday.getTime() - week1Monday) / (7 * 86400000)) + 1;
  return `${isoYear}-W${pad(week)}`;
}

/** Calendar day in PHT, e.g. 2026-12-07. */
export function dayKey(d: Date): string {
  const p = toPht(d);
  return `${p.getUTCFullYear()}-${pad(p.getUTCMonth() + 1)}-${pad(p.getUTCDate())}`;
}

/** Hour (0-23) and weekday (1 = Monday ... 7 = Sunday) in PHT. */
export function phtClock(d: Date): { hour: number; minute: number; weekday: number } {
  const p = toPht(d);
  const wd = p.getUTCDay();
  return { hour: p.getUTCHours(), minute: p.getUTCMinutes(), weekday: wd === 0 ? 7 : wd };
}

/** Start of the PHT week (Monday 00:00 PHT) containing [d], as a real instant. */
export function weekStart(d: Date): Date {
  const p = toPht(d);
  const day = (p.getUTCDay() + 6) % 7;
  const mondayPht = Date.UTC(p.getUTCFullYear(), p.getUTCMonth(), p.getUTCDate() - day);
  return new Date(mondayPht - PHT_OFFSET_MS);
}

/** When voting closes for the week containing [d]: Sunday 23:59:00 PHT. */
export function votingClosesAt(d: Date): Date {
  return new Date(weekStart(d).getTime() + 6 * 86400000 + (23 * 60 + 59) * 60000);
}

export function isVotingOpen(d: Date): boolean {
  return d.getTime() < votingClosesAt(d).getTime();
}

/** The week id before the one containing [d]. */
export function previousWeekId(d: Date): string {
  return weekId(new Date(weekStart(d).getTime() - 86400000));
}
