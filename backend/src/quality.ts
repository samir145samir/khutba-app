import { normWords } from "./providers.ts";

/**
 * Is the sound good enough to translate? With too much echo or murmur every
 * recognizer invents sentences, and an invented sentence in a sermon is worse
 * than none. A single chunk does not show it, but two different recognizers
 * do. The limits are set so that a large echoing hall (31 % wrong words) is
 * never stopped, a dome (109 %) and loud murmur (133 %) are, after one to two
 * minutes (measured in backend/lab, 22 December 2026).
 */
export interface Heard { a: string[]; b: string[]; phone?: boolean }

const WINDOW = 7;        // chunks, a good minute
const STOP_BELOW = 0.18;
export const RESUME_WINDOW = 3; // back quickly once the phone was moved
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
  return judge(last, bad, { a, b: normWords(control) });
}

/** The same for a piece that the phone recognized itself. There is no second
 *  recognizer then, only the phone's own verdict: a piece it could not
 *  understand counts as all words wrong, one it trusts as all words right,
 *  each with about as many words as are spoken in that time. "stop": the phone
 *  has looked at several pieces itself and hardly understands anything. What
 *  was heard before does not count any more then. */
export function judgePhone(last: Heard[], bad: boolean, text: string, sec: number, poor: boolean, stop = false): { last: Heard[]; bad: boolean } {
  if (!poor && normWords(text).length < 3) return { last, bad };
  const a: string[] = Array(Math.max(3, Math.round(sec * 2))).fill(poor ? "-" : "+");
  const now = judge(last, bad, { a, b: poor ? [] : a, phone: true });
  return poor && stop ? { last: now.last.slice(-1), bad: true } : now;
}

function judge(last: Heard[], bad: boolean, heard: Heard): { last: Heard[]; bad: boolean } {
  last = [...last, heard].slice(-WINDOW);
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
