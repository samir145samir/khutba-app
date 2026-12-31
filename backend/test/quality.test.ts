import { test } from "node:test";
import assert from "node:assert/strict";
import { needsControl, agreement, judgeSound, judgePhone, type Heard } from "../src/quality.ts";

const words = (from: number, n: number, p = "w") => Array.from({ length: n }, (_, i) => p + String.fromCharCode(97 + ((from + i) % 26)) + String.fromCharCode(97 + (((from + i) / 26) % 26))).join(" ");
const play = (pairs: [string, string][], bad = false, last: Heard[] = []) => { const out: boolean[] = []; for (const [a, b] of pairs) { const r = judgeSound(last, bad, a, b); last = r.last; bad = r.bad; out.push(bad); } return { out, bad, last }; };

test("agreement counts words in the same order", () => {
  assert.equal(agreement(["a", "b", "c", "d"], ["a", "b", "x", "d"]), 0.75);
  assert.equal(agreement(["a"], []), 0);
});

test("clear sound is never stopped, hopeless sound after a minute", () => {
  assert.equal(play(Array.from({ length: 30 }, (_, i) => [words(i * 9, 20), words(i * 9, 20)])).out.includes(true), false);
  assert.deepEqual(play(Array.from({ length: 7 }, (_, i) => [words(i * 9, 20), words(i * 9, 20, "z")])).out, [false, false, false, false, false, false, true]);
});

test("half the words the same (a hall with echo) is good enough", () => {
  assert.equal(play(Array.from({ length: 20 }, (_, i) => [words(i, 20), words(i, 10) + " " + words(i, 10, "z")])).out.includes(true), false);
});

test("starts again when the phone was moved", () => {
  const bad = play(Array.from({ length: 8 }, (_, i) => [words(i, 20), words(i, 20, "z")]));
  assert.equal(play(Array.from({ length: 3 }, (_, i) => [words(i, 20), words(i, 20)]), true, bad.last).bad, false);
});

test("pauses and the prayer say nothing about the sound", () => {
  assert.equal(play(Array.from({ length: 20 }, () => ["", words(0, 9)])).bad, false);
});

test("second opinion: always at first and in doubt, else every third time", () => {
  const good = { a: ["a", "b", "c"], b: ["a", "b", "c"] }, poor = { a: ["a", "b", "c"], b: ["x", "y", "z"] };
  const used = (h: any[], bad = false) => [1, 2, 3, 4, 5, 6].filter((n) => needsControl(h, bad, n)).length;
  assert.equal(used([good]), 6);
  assert.equal(used(Array(7).fill(good)), 2);
  assert.equal(used([...Array(6).fill(good), poor]), 6);
  assert.equal(used(Array(7).fill(good), true), 6);
});

/** "g": the phone trusts its text, "p": it understood nothing, " ": a pause. */
const phone = (pieces: string, bad = false, last: Heard[] = []) => { const out: boolean[] = []; for (const c of pieces) { const r = judgePhone(last, bad, c === "g" ? words(0, 20) : "", 15, c === "p"); last = r.last; bad = r.bad; out.push(bad); } return { out, bad, last }; };

test("the phone's own verdict: stops after the same good minute, starts again as quickly", () => {
  assert.deepEqual(phone("ppppppp").out, [false, false, false, false, false, false, true]);
  assert.equal(phone("g", true, phone("ppppppp").last).bad, false);
  assert.equal(phone("gpgpgpgpgpgpgppgppgppgppg").out.includes(true), false);
  assert.equal(phone("p" + " ".repeat(20)).bad, false);
});

test("the phone says stop: at once, and clear speech starts it again", () => {
  const { last } = phone("ggggg"), s = judgePhone(last, false, "", 15, true, true);
  assert.equal(s.bad, true);
  assert.equal(phone("p", true, s.last).bad, true);
  assert.equal(phone("ggg", true, s.last).bad, false);
  assert.equal(judgePhone(last, false, words(0, 20), 15, false, true).bad, false);
});

test("the phone's verdict and the second recognizer count together", () => {
  const three = phone("ppp"), other = (n: number, p: string): [string, string][] => Array.from({ length: n }, (_, i) => [words(i * 9, 30), words(i * 9, 30, p)]);
  assert.equal(play(other(3, "z"), false, three.last).bad, false);
  assert.equal(play(other(4, "z"), false, three.last).bad, true);      // both hear nothing sensible
  assert.equal(play(other(4, "w"), false, three.last).bad, false);
  const bad = phone("ppppppp");
  assert.equal(play(other(1, "z"), true, bad.last).bad, true);
  assert.equal(play(other(1, "w"), true, bad.last).bad, false);        // sound that is clear again
  assert.equal(needsControl(bad.last, false, 1), true);
});
