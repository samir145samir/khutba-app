/** Which hint an older app shows. The owner decides it for every version in the
 *  dashboard; a new version starts with "nothing". Versions are build numbers:
 *  the visible number is the same for all of them. */
export type Hint = "none" | "banner" | "must";
export const HINTS: Hint[] = ["none", "banner", "must"];
export type Release = { build: number; since: number; hint: Hint };

export function validBuild(x: unknown): x is number {
  return typeof x === "number" && Number.isInteger(x) && x > 0 && x < 1e9;
}

/** Only versions newer than the one on the phone count, so whoever has the
 *  newest is never asked. `build`: the version the hint belongs to; the app
 *  shows a banner that was tapped away again only for a newer one. */
export function hintFor(have: number, releases: Release[]): { hint: Hint; build: number } {
  const newer = releases.filter((r) => r.build > have && r.hint !== "none");
  if (!newer.length) return { hint: "none", build: 0 };
  return { hint: newer.some((r) => r.hint === "must") ? "must" : "banner", build: Math.max(...newer.map((r) => r.build)) };
}
