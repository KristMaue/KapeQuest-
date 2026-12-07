import { describe, expect, it } from "vitest";
import { dayKey, isVotingOpen, phtClock, previousWeekId, votingClosesAt, weekId, weekStart } from "../src/shared/time";
import { distanceMeters, encodeGeohash } from "../src/shared/geo";
import { levelFor } from "../src/shared/levels";
import { ballotDelta, pointsFor, rankRows, rateLimit, validateRankings } from "../src/shared/scoring";
import { checkTimeRule, comboComplete, isExpired, sanitizeTimeRule } from "../src/shared/questRules";
import { formatHours, parseCsv, parseHours, toCsv } from "../src/shared/csv";

// 2026-12-07 is a Monday.
const pht = (iso: string) => new Date(iso + "+08:00");

describe("time (Philippine Time weeks)", () => {
  it("names ISO weeks in PHT", () => {
    expect(weekId(pht("2026-12-07T00:00:00"))).toBe("2026-W50");
    expect(weekId(pht("2026-12-06T23:59:59"))).toBe("2026-W49");
    // Sunday 20:00 UTC is already Monday 04:00 in Manila.
    expect(weekId(new Date("2026-12-06T20:00:00Z"))).toBe("2026-W50");
    expect(weekId(pht("2027-01-01T12:00:00"))).toBe("2026-W53");
    expect(weekId(pht("2027-01-04T12:00:00"))).toBe("2027-W01");
  });
  it("closes voting Sunday 23:59 PHT", () => {
    const close = votingClosesAt(pht("2026-12-09T10:00:00"));
    expect(close.toISOString()).toBe(pht("2026-12-13T23:59:00").toISOString());
    expect(isVotingOpen(pht("2026-12-13T23:58:59"))).toBe(true);
    expect(isVotingOpen(pht("2026-12-13T23:59:30"))).toBe(false);
  });
  it("finds week start, previous week, day key and clock", () => {
    expect(weekStart(pht("2026-12-13T23:00:00")).toISOString()).toBe(pht("2026-12-07T00:00:00").toISOString());
    expect(previousWeekId(pht("2026-12-07T08:00:00"))).toBe("2026-W49");
    expect(dayKey(new Date("2026-12-06T17:00:00Z"))).toBe("2026-12-07");
    expect(phtClock(pht("2026-12-13T08:30:00"))).toEqual({ hour: 8, minute: 30, weekday: 7 });
  });
});

describe("geo", () => {
  it("measures short distances accurately", () => {
    // ~111 m per 0.001° latitude.
    const d = distanceMeters(10.33, 123.9, 10.331, 123.9);
    expect(d).toBeGreaterThan(110);
    expect(d).toBeLessThan(112);
  });
  it("encodes geohashes", () => {
    expect(encodeGeohash(57.64911, 10.40744, 11)).toBe("u4pruydqqvj");
  });
});

describe("levels (SDD Appendix B)", () => {
  it.each([
    [0, 1], [99, 1], [100, 2], [299, 2], [300, 3], [600, 4], [999, 4], [1000, 5], [1600, 6], [99999, 6],
  ])("%i XP is level %i", (xp, level) => expect(levelFor(xp).level).toBe(level));
  it("uses the SDD titles", () => {
    expect(levelFor(1600).title).toBe("Cebu Coffee Legend");
    expect(levelFor(0).title).toBe("Coffee Curious");
  });
});

describe("ballot scoring", () => {
  it("gives 5..1 points", () => {
    expect([0, 1, 2, 3, 4, 5].map(pointsFor)).toEqual([5, 4, 3, 2, 1, 0]);
  });
  it("validates ballots", () => {
    expect(validateRankings(["a", "b"])).toBeNull();
    expect(validateRankings([])).not.toBeNull();
    expect(validateRankings(["a", "a"])).toMatch(/once/);
    expect(validateRankings(["a", "b", "c", "d", "e", "f"])).toMatch(/up to 5/);
    expect(validateRankings("a")).not.toBeNull();
  });
  it("computes deltas for a new ballot", () => {
    const d = ballotDelta(null, ["a", "b"]);
    expect(d.get("a")).toEqual({ points: 5, voters: 1 });
    expect(d.get("b")).toEqual({ points: 4, voters: 1 });
  });
  it("computes deltas for an edited ballot", () => {
    const d = ballotDelta(["a", "b", "c"], ["b", "a", "d"]);
    expect(d.get("a")).toEqual({ points: -1, voters: 0 });
    expect(d.get("b")).toEqual({ points: 1, voters: 0 });
    expect(d.get("c")).toEqual({ points: -3, voters: -1 });
    expect(d.get("d")).toEqual({ points: 3, voters: 1 });
  });
  it("drops unchanged cafés", () => {
    expect(ballotDelta(["a"], ["a"]).size).toBe(0);
  });
  it("ranks by points then voter count", () => {
    const r = rankRows([
      { cafeId: "x", points: 10, voterCount: 2 },
      { cafeId: "y", points: 10, voterCount: 3 },
      { cafeId: "z", points: 12, voterCount: 1 },
      { cafeId: "w", points: 0, voterCount: 0 },
    ]);
    expect(r.map((x) => x.cafeId)).toEqual(["z", "y", "x"]);
  });
  it("rate-limits edits per hour", () => {
    const now = 10_000_000;
    const recent = Array.from({ length: 10 }, (_, i) => now - i * 1000);
    expect(rateLimit(recent, now).allowed).toBe(false);
    expect(rateLimit([now - 3_700_000, ...recent.slice(1)], now).allowed).toBe(true);
  });
});

describe("quest rules", () => {
  const base = {
    now: pht("2026-12-08T09:30:00"),
    checkInAt: pht("2026-12-08T08:45:00"),
    cafesToday: 1,
    previousVisitWithinDays: null,
    wasFirstCheckInToday: false,
  };
  it("checks early bird and night owl", () => {
    expect(checkTimeRule({ beforeHour: 9 }, base)).toBeNull();
    expect(checkTimeRule({ beforeHour: 8 }, base)).toMatch(/before 8 AM/);
    expect(checkTimeRule({ afterHour: 20 }, base)).toMatch(/after 8 PM/);
  });
  it("checks weekdays, stay, cafés today, return and first", () => {
    expect(checkTimeRule({ weekdays: [6, 7] }, base)).toMatch(/Saturday or Sunday/);
    expect(checkTimeRule({ weekdays: [2] }, base)).toBeNull();
    expect(checkTimeRule({ minStayMinutes: 30 }, base)).toBeNull();
    expect(checkTimeRule({ minStayMinutes: 60 }, base)).toMatch(/15 more minutes/);
    expect(checkTimeRule({ minCafesToday: 2 }, base)).toMatch(/2 different/);
    expect(checkTimeRule({ returnWithinDays: 7 }, base)).toMatch(/return visit/);
    expect(checkTimeRule({ returnWithinDays: 7 }, { ...base, previousVisitWithinDays: 3 })).toBeNull();
    expect(checkTimeRule({ firstCheckInToday: true }, base)).toMatch(/first/);
  });
  it("sanitizes rules", () => {
    expect(sanitizeTimeRule({ beforeHour: 9, junk: 1, afterHour: 99 })).toEqual({ beforeHour: 9 });
    expect(sanitizeTimeRule({})).toBeNull();
    expect(sanitizeTimeRule(null)).toBeNull();
  });
  it("enforces the time limit", () => {
    const start = new Date("2026-12-08T00:00:00Z");
    expect(isExpired(start, new Date("2026-12-08T00:30:00Z"), 30)).toBe(false);
    expect(isExpired(start, new Date("2026-12-08T00:30:01Z"), 30)).toBe(true);
  });
  it("detects completed combos", () => {
    expect(comboComplete(["a", "b"], new Set(["a", "b", "c"]))).toBe(true);
    expect(comboComplete(["a", "b"], new Set(["a"]))).toBe(false);
    expect(comboComplete([], new Set(["a"]))).toBe(false);
  });
});

describe("csv", () => {
  it("round-trips quoted fields", () => {
    const rows = [["name", "note"], ["Kape, Co", 'say "hi"\nok']];
    expect(parseCsv(toCsv(rows))).toEqual(rows);
  });
  it("parses hours", () => {
    expect(parseHours("mon-wed=07:00-22:00;sun=09:00-18:00")).toEqual({
      mon: { open: "07:00", close: "22:00" }, tue: { open: "07:00", close: "22:00" },
      wed: { open: "07:00", close: "22:00" }, sun: { open: "09:00", close: "18:00" },
    });
    expect(parseHours("mon=7-10")).toBeNull();
    expect(formatHours({ mon: { open: "07:00", close: "22:00" } })).toBe("mon=07:00-22:00");
  });
});
