import { ranges } from "../src/verses.ts";
import { test } from "node:test";
import assert from "node:assert/strict";
import { firstPiece, firstSentence, readPhonePiece } from "../src/pieces.ts";

test("short text stays whole", () => assert.deepEqual(firstPiece("a b c", 100), ["a b c", ""]));
test("long text is cut after a sentence and nothing is lost", () => {
  const text = Array.from({ length: 400 }, (_, i) => `word${i}${i % 9 === 8 ? "." : ""}`).join(" ");
  let rest = text; const out: string[] = [];
  while (rest) { const [p, r] = firstPiece(rest, 500); assert.ok(p.length <= 650 && p.length > 0); out.push(p); rest = r; }
  assert.ok(out.length > 4);
  assert.equal(out.join(" "), text);
  assert.ok(out[0].endsWith("."));
});
test("text without spaces still ends", () => assert.equal(firstPiece("x".repeat(3000), 1000)[0].length, 1000));

test("first sentence alone, nothing lost", () => {
  assert.deepEqual(firstSentence("واحد. اثنان؟ ثلاثة"), ["واحد.", "اثنان؟ ثلاثة"]);
  assert.deepEqual(firstSentence("بلا نهاية"), ["بلا نهاية", ""]);
});

const body = (o: unknown) => readPhonePiece(JSON.stringify(o));

test("text from the phone is taken as it is, with the same cleaning as our own", () => {
  assert.deepEqual(body({ text: " أما بعد،  فاتقوا الله ", sec: 14.2, poor: false }), { text: "أما بعد، فاتقوا الله", sec: 14.2, poor: false });
  assert.deepEqual(body({ text: "", sec: 0 }), { text: "", sec: 0, poor: false });
  assert.equal(body({ text: "اشتركوا في القناة", sec: 9, poor: false })?.text, "");
  assert.equal(body({ text: Array(8).fill("سبحان الله").join(" "), sec: 9, poor: false })?.text, "سبحان الله");
});

test("a piece the phone did not understand never carries words", () =>
  assert.deepEqual(body({ text: "كلام غير مفهوم", sec: 12, poor: true }), { text: "", sec: 12, poor: true }));

test("stop only counts with a piece the phone did not understand", () => {
  assert.equal(body({ text: "", sec: 12, poor: true, unclear: true, stop: true })?.stop, true);
  assert.equal(body({ text: "Aziz kardeşlerim", sec: 12, poor: false, stop: true })?.stop, undefined);
  assert.equal(body({ text: "", sec: 12, poor: true, stop: "yes" }), null);
});

test("invisible characters are removed, vowel signs and the joiner stay", () => {
  assert.equal(body({ text: "الله\u0000\u202E أكبر\u2028كبيرا\u200B\uFEFF\uD800", sec: 5, poor: false })?.text, "الله أكبر كبيرا");
  assert.equal(body({ text: "بِسْمِ اللَّهِ می\u200Cخواهم", sec: 5, poor: false })?.text, "بِسْمِ اللَّهِ می\u200Cخواهم");
});

test("verses come by their numbers only", () => {
  assert.deepEqual(body({ text: "", sec: 12, poor: false, verses: ["16:90"] }), { text: "", sec: 12, poor: false, verses: ["16:90"] });
  assert.equal(body({ text: "a", sec: 12, poor: false, verses: [] })?.verses, undefined);
  for (const v of ["16:90", [5], ["16:90 x"], ["1:1", null], Array(31).fill("1:1")]) assert.equal(body({ text: "", sec: 5, verses: v }), null);
  assert.equal(body({ text: "a", sec: 5, noVerses: "slow" })?.noVerses, "slow");
  assert.equal(body({ text: "a", sec: 5, noVerses: "<b>" })?.noVerses, undefined);
  assert.deepEqual(ranges(["94:1", "94:2", "94:2", "94:3", "16:90", "94:5"]), ["94:1-3", "16:90", "94:5"]);
});

test("everything else is refused", () => {
  for (const o of [null, [], "text", {}, { text: "a" }, { text: 5, sec: 5 }, { text: "a", sec: "5" }, { text: "a", sec: -1 }, { text: "a", sec: 61 }, { text: "a", sec: null },
    { text: "a", sec: 5, poor: "yes" }, { text: "a", sec: 5, poor: null }, { text: "ا".repeat(4001), sec: 60, poor: false }]) assert.equal(body(o), null, JSON.stringify(o)?.slice(0, 40));
  assert.equal(readPhonePiece("{"), null);
  assert.equal(readPhonePiece(""), null);
  assert.equal(readPhonePiece(JSON.stringify({ text: "", sec: 5, x: "y".repeat(40_000) })), null);
  assert.ok(readPhonePiece(`{"text":"${"\\u0627\\u0628".repeat(2000)}","sec":60,"poor":false}`));
});
