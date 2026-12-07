/** Ranked-ballot scoring (SDD castBallot / closeWeeklyCycle). Pure, unit-tested. */

export const MAX_BALLOT = 5;

/** Points for a 0-based position: 1st = 5 ... 5th = 1. */
export function pointsFor(position: number): number {
  return position >= 0 && position < MAX_BALLOT ? MAX_BALLOT - position : 0;
}

export function validateRankings(rankings: unknown): string | null {
  if (!Array.isArray(rankings)) return "Your ballot is malformed.";
  if (rankings.length === 0) return "Pick at least one café.";
  if (rankings.length > MAX_BALLOT) return `You can rank up to ${MAX_BALLOT} cafés.`;
  if (!rankings.every((r) => typeof r === "string" && r.length > 0 && r.length < 200)) {
    return "Your ballot is malformed.";
  }
  if (new Set(rankings).size !== rankings.length) return "Each café can appear only once.";
  return null;
}

export interface Delta {
  points: number;
  voters: number;
}

/**
 * Per-café change to apply to the leaderboard when a user's ballot goes from
 * [oldRanks] (or none) to [newRanks].
 */
export function ballotDelta(oldRanks: string[] | null, newRanks: string[]): Map<string, Delta> {
  const out = new Map<string, Delta>();
  const add = (id: string, points: number, voters: number) => {
    const d = out.get(id) ?? { points: 0, voters: 0 };
    d.points += points;
    d.voters += voters;
    out.set(id, d);
  };
  (oldRanks ?? []).forEach((id, i) => add(id, -pointsFor(i), -1));
  newRanks.forEach((id, i) => add(id, pointsFor(i), 1));
  for (const [id, d] of out) if (d.points === 0 && d.voters === 0) out.delete(id);
  return out;
}

export interface Row {
  cafeId: string;
  points: number;
  voterCount: number;
}

/** Winner order: points, then voter count (tie-breaker), then café id for a stable result. */
export function rankRows<T extends Row>(rows: T[]): T[] {
  return [...rows]
    .filter((r) => r.points > 0)
    .sort((a, b) => b.points - a.points || b.voterCount - a.voterCount || a.cafeId.localeCompare(b.cafeId));
}

/** Sliding-window rate limit: keeps edits in the last hour and says whether one more is allowed. */
export function rateLimit(editTimesMs: number[], nowMs: number, maxPerHour = 10): { allowed: boolean; kept: number[] } {
  const kept = editTimesMs.filter((t) => nowMs - t < 3600000);
  return { allowed: kept.length < maxPerHour, kept };
}
