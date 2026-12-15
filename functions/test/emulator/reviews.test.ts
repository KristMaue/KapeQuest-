import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { db } from "../../src/admin";
import {
  deleteReview, moderateReview, refreshCafeRating, reportReview, REVIEW_MAX_CHARS, reviewDocId, submitReview,
} from "../../src/reviews";
import { call, clearFirestore, doc, expectFail, restoreClock, seedCafe, seedUser, setNow } from "./helpers";

const CAFE = "cafe-a";

/** A user who has checked in at the café (holds its stamp). */
async function visitor(uid: string) {
  await seedUser(uid);
  await db.doc(`users/${uid}/stamps/${CAFE}`).set({ cafeId: CAFE, state: "visit" });
}

async function review(uid: string, rating: number, text = "") {
  await call(submitReview, uid, { cafeId: CAFE, rating, text });
}

const rating = async () => (await doc(`cafes/${CAFE}`))?.rating;

beforeEach(async () => {
  await clearFirestore();
  setNow("2026-12-16T10:00:00");
  await seedCafe(CAFE);
  await Promise.all(["u1", "u2", "u3", "u4", "u5"].map(visitor));
  await seedUser("admin1", { role: "admin" });
});
afterEach(restoreClock);

describe("submitReview", () => {
  it("only lets explorers who checked in review a café", async () => {
    await seedUser("stranger");
    await expectFail(call(submitReview, "stranger", { cafeId: CAFE, rating: 5 }), "failed-precondition");
  });

  it("saves one review per user and updates it on a second submit", async () => {
    const first = await call(submitReview, "u1", { cafeId: CAFE, rating: 4, text: "  Good beans  " });
    expect(first).toMatchObject({ created: true, reviewId: reviewDocId(CAFE, "u1") });
    expect(await doc(`reviews/${reviewDocId(CAFE, "u1")}`)).toMatchObject({
      rating: 4, text: "Good beans", hidden: false, edited: false, authorName: "Explorer u1",
    });

    const second = await call(submitReview, "u1", { cafeId: CAFE, rating: 2 });
    expect(second).toMatchObject({ created: false });
    expect(await doc(`reviews/${reviewDocId(CAFE, "u1")}`)).toMatchObject({ rating: 2, text: "", edited: true });
    expect((await db.collection("reviews").where("cafeId", "==", CAFE).get()).size).toBe(1);
  });

  it("rejects bad ratings and long text", async () => {
    for (const bad of [0, 6, 3.5, "5", null]) {
      await expectFail(call(submitReview, "u1", { cafeId: CAFE, rating: bad }), "invalid-argument");
    }
    await expectFail(call(submitReview, "u1", { cafeId: CAFE, rating: 4, text: "x".repeat(REVIEW_MAX_CHARS + 1) }), "invalid-argument");
  });

  it("refuses reviews for an inactive café", async () => {
    await db.doc(`cafes/${CAFE}`).update({ isActive: false });
    await expectFail(call(submitReview, "u1", { cafeId: CAFE, rating: 4 }), "not-found");
  });
});

describe("café rating", () => {
  it("averages visible reviews to two decimals", async () => {
    await review("u1", 5);
    await review("u2", 4);
    await review("u3", 4);
    await refreshCafeRating(CAFE);
    expect(await rating()).toEqual({ avg: 4.33, count: 3 });
  });

  it("is null when the café has no reviews left", async () => {
    await review("u1", 5);
    await refreshCafeRating(CAFE);
    expect(await rating()).toEqual({ avg: 5, count: 1 });

    await call(deleteReview, "u1", { reviewId: reviewDocId(CAFE, "u1") });
    await refreshCafeRating(CAFE);
    expect(await rating()).toBeNull();
  });

  it("counts every review when refreshes run at the same time", async () => {
    await Promise.all([review("u1", 5), review("u2", 4), review("u3", 3), review("u4", 2), review("u5", 1)]);
    await Promise.all(Array.from({ length: 5 }, () => refreshCafeRating(CAFE)));
    expect(await rating()).toEqual({ avg: 3, count: 5 });
  });
});

describe("reporting and moderation", () => {
  const id = reviewDocId(CAFE, "u1");

  it("hides a review after three reports and leaves it out of the rating", async () => {
    await review("u1", 1, "Rude staff");
    await review("u2", 5);
    for (const reporter of ["u2", "u3"]) await call(reportReview, reporter, { reviewId: id, reason: "spam" });
    expect(await doc(`reviews/${id}`)).toMatchObject({ reportCount: 2, needsReview: true, hidden: false });

    await call(reportReview, "u4", { reviewId: id, reason: "spam" });
    expect(await doc(`reviews/${id}`)).toMatchObject({ reportCount: 3, hidden: true, hiddenReason: "auto" });

    await refreshCafeRating(CAFE);
    expect(await rating()).toEqual({ avg: 5, count: 1 });

    const inbox = await db.collection("users/admin1/notifications").get();
    expect(inbox.docs.map((d) => d.get("type"))).toContain("moderation");
  });

  it("refuses self-reports and duplicate reports", async () => {
    await review("u1", 3);
    await expectFail(call(reportReview, "u1", { reviewId: id, reason: "spam" }), "failed-precondition");
    await call(reportReview, "u2", { reviewId: id, reason: "spam" });
    await expectFail(call(reportReview, "u2", { reviewId: id, reason: "spam" }), "already-exists");
    expect(await doc(`reviews/${id}`)).toMatchObject({ reportCount: 1 });
  });

  it("lets an admin hide and restore a review", async () => {
    await review("u1", 2);
    await expectFail(call(moderateReview, "u2", { reviewId: id, action: "hide" }), "permission-denied");

    await call(moderateReview, "admin1", { reviewId: id, action: "hide" }, { admin: true });
    expect(await doc(`reviews/${id}`)).toMatchObject({ hidden: true, hiddenReason: "admin", needsReview: false });
    await refreshCafeRating(CAFE);
    expect(await rating()).toBeNull();

    await call(moderateReview, "admin1", { reviewId: id, action: "restore" }, { admin: true });
    await refreshCafeRating(CAFE);
    expect(await rating()).toEqual({ avg: 2, count: 1 });
    expect((await db.collection("moderationLog").get()).size).toBe(2);
  });

  it("deletes a review with its reports, for its author only", async () => {
    await review("u1", 4);
    await call(reportReview, "u2", { reviewId: id, reason: "spam" });
    await expectFail(call(deleteReview, "u3", { reviewId: id }), "permission-denied");

    await call(deleteReview, "u1", { reviewId: id });
    expect(await doc(`reviews/${id}`)).toBeUndefined();
    expect((await db.collection("reports").where("reviewId", "==", id).get()).size).toBe(0);
  });
});
