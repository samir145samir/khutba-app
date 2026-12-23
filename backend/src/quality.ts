import { normWords } from "./providers.ts";

/**
 * Is the sound good enough to translate? With too much echo or murmur every
 * recognizer invents sentences, and an invented sentence in a sermon is worse
 * than none. A single chunk does not show it, but two different recognizers
 * do. The limits are set so that a large echoing hall (31 % wrong words) is
 * never stopped, a dome (109 %) and loud murmur (133 %) are, after one to two
 * minutes (measured in backend/lab, 22 December 2026).
 */
export interface Heard { a: string[]; b: string[] }

const WINDOW = 7;        // chunks, a good minute
const STOP_BELOW = 0.18;
const RESUME_WINDOW = 3; // back quickly once the phone was moved
const RESUME_FROM = 0.25;

/** Share of words two transcripts have in common, in order (1 = the same). */
export function agreement(a: string[], b: string[]): number {
  if (!a.length || !b.length) return 0;
  let prev = Array.from({ length: b.length + 1 }, (_, j) => j);
  for (let i = 1; i <= a.length; i++) {
    const cur = [i];
    for (let j = 1; j <= b.length; j++) cur[j] = Math.min(prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1), prev[j] + 1, cur[j - 1] + 1);
    prev = cur;
  }
  return Math.max(0, 1 - prev[b.length] / Math.max(a.length, b.length));
}

/** Adds one chunk heard by both recognizers and decides again. Nothing heard
 *  by the main one (a pause, the prayer) says nothing about the sound. */
export function judgeSound(last: Heard[], bad: boolean, main: string, control: string): { last: Heard[]; bad: boolean } {
  const a = normWords(main);
  if (a.length < 3) return { last, bad };
  last = [...last, { a, b: normWords(control) }].slice(-WINDOW);
  const over = (n: number) => agreement(last.slice(-n).flatMap((h) => h.a), last.slice(-n).flatMap((h) => h.b));
  if (!bad) return { last, bad: last.length >= WINDOW && over(WINDOW) < STOP_BELOW };
  return { last, bad: over(RESUME_WINDOW) < RESUME_FROM };
}

/** Is a second opinion worth it for this piece? For the first good minute and
 *  whenever the last one looked doubtful always, on clear sound every third
 *  time: Cloudflare gives only about 200 minutes of it away per day. */
export function needsControl(last: Heard[], bad: boolean, piece: number): boolean {
  const h = last[last.length - 1];
  return bad || last.length < WINDOW || agreement(h.a, h.b) < 0.4 || piece % 3 === 0;
}
