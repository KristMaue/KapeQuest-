import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { db } from "../../src/admin";
import { announceWeek, castBallot, closeWeek } from "../../src/votes";
import { call, clearFirestore, doc, expectFail, restoreClock, seedCafe, seedUser, setNow } from "./helpers";

// Wednesday of ISO week 2026-W51 (Dec 14–20), voting open until Sunday 23:59 PHT.
const WEEK = "2026-W51";
const CAFES = ["kapel", "psalms", "brew", "daily", "fifth"];

/** A check-in this week at each café, which makes them eligible for the user's ballot. */
async function visited(uid: string, cafeIds: string[], week = WEEK) {
  await seedUser(uid);
  await Promise.all(cafeIds.map((cafeId) =>
    db.collection("checkins").doc(`${uid}_${cafeId}_${week}`).set({ uid, cafeId, weekId: week, dayKey: "2026-12-16" })));
}

const vote = (uid: string, rankings: string[]) => call(castBallot, uid, { rankings });
const row = (cafeId: string) => doc(`leaderboard/${WEEK}/cafes/${cafeId}`);

beforeEach(async () => {
  await clearFirestore();
  setNow("2026-12-16T10:00:00");
  await Promise.all(CAFES.map((id) => seedCafe(id, { name: id.toUpperCase(), photos: [`https://example.test/${id}.jpg`] })));
});
afterEach(restoreClock);

describe("castBallot", () => {
  it("scores 5 points for first place down to 1 for fifth", async () => {
    await visited("u1", CAFES);
    await vote("u1", ["kapel", "psalms", "brew"]);

    expect(await row("kapel")).toMatchObject({ points: 5, voterCount: 1, cafeName: "KAPEL" });
    expect(await row("psalms")).toMatchObject({ points: 4, voterCount: 1 });
    expect(await row("brew")).toMatchObject({ points: 3, voterCount: 1 });
    expect(await row("daily")).toBeUndefined();
    expect(await doc(`leaderboard/${WEEK}`)).toMatchObject({ status: "open", ballotCount: 1 });
  });

  it("replaces a changed ballot instead of counting it twice", async () => {
    await visited("u1", CAFES);
    await vote("u1", ["kapel", "psalms"]);
    await vote("u1", ["psalms", "daily"]);

    expect(await row("kapel")).toMatchObject({ points: 0, voterCount: 0 });
    expect(await row("psalms")).toMatchObject({ points: 5, voterCount: 1 });
    expect(await row("daily")).toMatchObject({ points: 4, voterCount: 1 });
    expect(await doc(`leaderboard/${WEEK}`)).toMatchObject({ ballotCount: 1 });
    expect(await doc(`ballots/${WEEK}_u1`)).toMatchObject({ rankings: ["psalms", "daily"], editCount: 1 });
  });

  it("only allows cafés the voter checked in at this week", async () => {
    await visited("u1", ["kapel"]);
    await visited("u1", ["psalms"], "2026-W50");
    await expectFail(vote("u1", ["kapel", "psalms"]), "permission-denied");
    await expectFail(vote("u1", ["kapel", "kapel"]), "invalid-argument");
    await expectFail(vote("u1", []), "invalid-argument");
  });

  it("limits ballot changes to 10 an hour", async () => {
    await visited("u1", CAFES);
    for (let i = 0; i < 10; i++) await vote("u1", i % 2 ? ["kapel"] : ["psalms"]);
    await expectFail(vote("u1", ["brew"]), "resource-exhausted");
    setNow("2026-12-16T11:01:00");
    await vote("u1", ["brew"]);
  });

  it("refuses ballots after Sunday 23:59 or once the week is closed", async () => {
    await visited("u1", CAFES);
    setNow("2026-12-20T23:59:30");
    await expectFail(vote("u1", ["kapel"]), "failed-precondition");

    setNow("2026-12-16T10:00:00");
    await closeWeek(WEEK);
    await expectFail(vote("u1", ["kapel"]), "failed-precondition");
    expect(await doc(`ballots/${WEEK}_u1`)).toBeUndefined();
  });
});

describe("Café of the Week", () => {
  it("picks the most points, breaking ties by number of voters", async () => {
    await visited("u1", CAFES);
    await visited("u2", CAFES);
    await visited("u3", CAFES);
    await vote("u1", ["kapel", "psalms"]);
    await vote("u2", ["daily", "brew", "psalms", "kapel"]);
    await vote("u3", ["brew", "psalms"]);
    // Totals: psalms 4+3+4 = 11 (3 voters), brew 4+5 = 9, kapel 5+2 = 7, daily 5.

    const res = await closeWeek(WEEK);
    expect(res).toEqual({ winner: "psalms", count: 4 });

    const result = await doc(`weeklyResults/${WEEK}`);
    expect(result).toMatchObject({
      winnerCafeId: "psalms", winnerName: "PSALMS", winnerPhoto: "https://example.test/psalms.jpg",
      winnerPoints: 11, winnerVoters: 3, announced: false,
    });
    expect(result!.top10.map((r: { cafeId: string; rank: number }) => [r.cafeId, r.rank]))
      .toEqual([["psalms", 1], ["brew", 2], ["kapel", 3], ["daily", 4]]);
    expect(await row("brew")).toMatchObject({ rank: 2 });
    expect(await doc(`leaderboard/${WEEK}`)).toMatchObject({ status: "closed" });
  });

  it("breaks a points tie by voter count", async () => {
    await visited("u1", CAFES);
    await visited("u2", CAFES);
    await visited("u3", CAFES);
    await vote("u1", ["daily"]);
    await vote("u2", ["brew", "psalms", "kapel"]);
    await vote("u3", ["brew", "psalms", "fifth", "kapel"]);
    // Totals: brew 10, psalms 8, daily 5 from 1 voter, kapel 3 + 2 = 5 from 2 voters, fifth 3.
    // kapel sorts after daily by id, so only the voter count can put it first.

    await closeWeek(WEEK);
    const top = (await doc(`weeklyResults/${WEEK}`))!.top10 as { cafeId: string; points: number; voterCount: number }[];
    expect(top.map((r) => [r.cafeId, r.points, r.voterCount])).toEqual([
      ["brew", 10, 2], ["psalms", 8, 2], ["kapel", 5, 2], ["daily", 5, 1], ["fifth", 3, 1],
    ]);
  });

  it("gives the same result when closed twice", async () => {
    await visited("u1", CAFES);
    await vote("u1", ["kapel", "psalms"]);
    const first = await closeWeek(WEEK);
    const second = await closeWeek(WEEK);
    expect(second).toEqual(first);
    expect(await doc(`weeklyResults/${WEEK}`)).toMatchObject({ winnerCafeId: "kapel", winnerPoints: 5 });
  });

  it("has no winner when nobody voted", async () => {
    expect(await closeWeek(WEEK)).toEqual({ winner: null, count: 0 });
    expect(await doc(`weeklyResults/${WEEK}`)).toMatchObject({ winnerCafeId: null, top10: [] });
  });

  it("announces the result once", async () => {
    await visited("u1", CAFES);
    await vote("u1", ["daily"]);
    await closeWeek(WEEK);

    expect(await announceWeek("2026-W40")).toBeNull();
    const announced = await announceWeek(WEEK);
    expect(announced).toMatchObject({ winnerCafeId: "daily" });
    const at = (await doc(`weeklyResults/${WEEK}`))!.announcedAt;
    expect(at).toBeTruthy();

    await announceWeek(WEEK);
    expect((await doc(`weeklyResults/${WEEK}`))!.announcedAt).toEqual(at);
  });
});
