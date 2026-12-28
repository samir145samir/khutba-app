import { test } from "node:test";
import assert from "node:assert/strict";
import { groundQuran, parseTranslation } from "../src/providers.ts";

const verse = "يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون";
const heard = "يا ايها الذين امنوا اتقوا الله";
const parallel = "يا أيها الذين آمنوا اتقوا الله وكونوا مع الصادقين";

test("a Quran flag stays when the transcribed words are the verse", () => {
  const [s] = groundQuran([{ arabic: verse, english: "O you who believe.", isQuran: true }], { pending: verse, context: [], target: "en", flush: true });
  assert.equal(s.isQuran, true);
  assert.equal(s.arabic, verse);
});

test("a verse completed from memory is not marked Quran", () => {
  const [s] = groundQuran([{ arabic: verse, english: "O you who believe.", isQuran: true }], { pending: heard, context: [], target: "en", flush: true });
  assert.equal(s.isQuran, false);
  assert.equal(s.arabic, heard);
});

test("a guessed parallel verse is not marked Quran", () => {
  const out = parseTranslation(JSON.stringify({ segments: [{ arabic: parallel, english: "guess", isQuran: true }], remainder: "" }), { pending: heard, context: [], target: "en", flush: true });
  assert.equal(out.segments[0].isQuran, false);
  assert.notEqual(out.segments[0].arabic, parallel);
});

test("ordinary speech is left alone", () => {
  const [s] = groundQuran([{ arabic: "اتقوا الله", english: "Fear Allah.", isQuran: false }], { pending: "اتقوا الله عباد الله", context: [], target: "en", flush: true });
  assert.equal(s.isQuran, false);
  assert.equal(s.arabic, "اتقوا الله");
});
