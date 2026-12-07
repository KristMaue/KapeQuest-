/** XP rewards and levels from SDD Appendix B. The server is the only writer of XP. */

export const XP = {
  firstCheckIn: 20,
  questCompleted: 50, // default; a quest's own xpReward overrides it
  returnVisitQuest: 30,
  comboQuest: 100, // default; a combo's own xpReward overrides it
} as const;

export const LEVELS: ReadonlyArray<{ level: number; title: string; minXp: number }> = [
  { level: 1, title: "Coffee Curious", minXp: 0 },
  { level: 2, title: "Bean Seeker", minXp: 100 },
  { level: 3, title: "Café Hopper", minXp: 300 },
  { level: 4, title: "Barista Master", minXp: 600 },
  { level: 5, title: "Roast Ranger", minXp: 1000 },
  { level: 6, title: "Cebu Coffee Legend", minXp: 1600 },
];

export function levelFor(xp: number): { level: number; title: string; minXp: number } {
  let current = LEVELS[0];
  for (const l of LEVELS) if (xp >= l.minXp) current = l;
  return current;
}
