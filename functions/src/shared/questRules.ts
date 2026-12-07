/**
 * Server-side quest checks (SDD submitQuest). No machine learning: a quest is
 * verified by time limit, location and the optional time/visit rule below.
 */
import { phtClock } from "./time";

/** Optional extra condition for "Time and Visit" quests. All fields optional. */
export interface TimeRule {
  /** Today's check-in at this café happened before this PHT hour (e.g. 9 = before 9 AM). */
  beforeHour?: number;
  /** Today's check-in happened at or after this PHT hour (e.g. 20 = after 8 PM). */
  afterHour?: number;
  /** Allowed PHT weekdays, 1 = Monday ... 7 = Sunday. */
  weekdays?: number[];
  /** Submission is at least this many minutes after today's check-in. */
  minStayMinutes?: number;
  /** The user checked in at this many different cafés today (this one included). */
  minCafesToday?: number;
  /** The user had another check-in at this café within this many days before today. */
  returnWithinDays?: number;
  /** The user's check-in was the first one at this café today. */
  firstCheckInToday?: boolean;
}

export interface RuleContext {
  now: Date;
  checkInAt: Date;
  cafesToday: number;
  previousVisitWithinDays: number | null; // days since the last earlier visit, or null if none
  wasFirstCheckInToday: boolean;
}

const DAY_NAMES = ["", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

function hourLabel(h: number): string {
  const suffix = h < 12 ? "AM" : "PM";
  const h12 = h % 12 === 0 ? 12 : h % 12;
  return `${h12} ${suffix}`;
}

/** Returns null when the rule is met, or a reason the user can understand. */
export function checkTimeRule(rule: TimeRule | undefined | null, ctx: RuleContext): string | null {
  if (!rule) return null;
  const checkIn = phtClock(ctx.checkInAt);
  const now = phtClock(ctx.now);

  if (rule.beforeHour != null && checkIn.hour >= rule.beforeHour) {
    return `This quest needs a check-in before ${hourLabel(rule.beforeHour)}.`;
  }
  if (rule.afterHour != null && checkIn.hour < rule.afterHour) {
    return `This quest needs a check-in after ${hourLabel(rule.afterHour)}.`;
  }
  if (rule.weekdays && rule.weekdays.length > 0 && !rule.weekdays.includes(now.weekday)) {
    const names = rule.weekdays.map((d) => DAY_NAMES[d]).join(" or ");
    return `This quest can only be completed on ${names}.`;
  }
  if (rule.minStayMinutes != null) {
    const stayed = (ctx.now.getTime() - ctx.checkInAt.getTime()) / 60000;
    if (stayed < rule.minStayMinutes) {
      const left = Math.ceil(rule.minStayMinutes - stayed);
      return `Stay a little longer: ${left} more minute${left === 1 ? "" : "s"} after your check-in.`;
    }
  }
  if (rule.minCafesToday != null && ctx.cafesToday < rule.minCafesToday) {
    return `Check in at ${rule.minCafesToday} different cafés today to finish this quest.`;
  }
  if (rule.returnWithinDays != null) {
    const d = ctx.previousVisitWithinDays;
    if (d == null || d > rule.returnWithinDays) {
      return `This quest is for a return visit within ${rule.returnWithinDays} days.`;
    }
  }
  if (rule.firstCheckInToday && !ctx.wasFirstCheckInToday) {
    return "Someone else checked in here first today.";
  }
  return null;
}

export function sanitizeTimeRule(raw: unknown): TimeRule | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  const out: TimeRule = {};
  const int = (v: unknown, min: number, max: number) =>
    typeof v === "number" && Number.isInteger(v) && v >= min && v <= max ? v : undefined;
  out.beforeHour = int(r.beforeHour, 1, 23);
  out.afterHour = int(r.afterHour, 0, 23);
  if (Array.isArray(r.weekdays)) {
    const days = r.weekdays.filter((d): d is number => typeof d === "number" && d >= 1 && d <= 7);
    if (days.length) out.weekdays = days;
  }
  out.minStayMinutes = int(r.minStayMinutes, 1, 600);
  out.minCafesToday = int(r.minCafesToday, 2, 10);
  out.returnWithinDays = int(r.returnWithinDays, 1, 60);
  if (r.firstCheckInToday === true) out.firstCheckInToday = true;
  for (const k of Object.keys(out) as (keyof TimeRule)[]) if (out[k] === undefined) delete out[k];
  return Object.keys(out).length ? out : null;
}

/** Quest time limit check: [startedAt] and [now] are server timestamps. */
export function isExpired(startedAt: Date, now: Date, limitMinutes: number): boolean {
  return now.getTime() - startedAt.getTime() > limitMinutes * 60000;
}

/** Whether a user's accepted quests this week cover every part of a combo. */
export function comboComplete(parts: string[], acceptedQuestIds: Set<string>): boolean {
  return parts.length > 0 && parts.every((p) => acceptedQuestIds.has(p));
}
