// The browser finds the same Quran verses as the app (the texts are those of
// Packages/KhutbaCore/Tests, so both copies of the rules stay in step).
import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import "../public/assets/quran.js";
import { TRANSLATORS, QURAN_SOURCES, LANGS } from "../src/web.ts";
import { execFileSync } from "node:child_process";

execFileSync("node", ["site/build.mjs"]);
const file = (n: string) => JSON.parse(fs.readFileSync(new URL(`../public/assets/quran/${n}.json`, import.meta.url), "utf8"));
const K = (globalThis as any).KhutbaQuran, index = new K.Index(file("ar"));
const ids = (t: string) => index.match(t).map((v: any) => `${v.surah}:${v.ayah}`);
const show = (segs: [string, boolean][]) => { const a = new K.Assembler(index); return segs.flatMap(([arabic, isQuran]) => a.add({ arabic, english: "x", isQuran })).map((i: any) => i.type === "verses" ? i.verses.map((v: any) => `${v.surah}:${v.ayah}`).join(",") : i.type); };

test("quran: complete, and every named translator has all verses", () => {
  assert.equal(index.verses.length, 6236);
  assert.equal(index.verses.find((v: any) => v.surah === 112 && v.ayah === 1).name, "Al-Ikhlas");
  for (const l of Object.keys(TRANSLATORS)) { assert.equal(file(l).length, 6236, l); assert.ok(LANGS.some((x) => x[0] === l), l); }
});
// Polish waits for a translation we may use: until then its readers see the English one.
const WITHOUT_VERSES = ["pl"];
test("quran: every language has verified verses; app and website name the same sources", () => {
  assert.deepEqual(LANGS.map((l) => l[0]).filter((l) => l !== "ar" && !TRANSLATORS[l]), WITHOUT_VERSES);
  const swift = fs.readFileSync(new URL("../../Packages/KhutbaCore/Sources/KhutbaCore/QuranIndex.swift", import.meta.url), "utf8");
  const app = Object.fromEntries([...swift.matchAll(/"([a-z]{2})": Source\(translator: "([^"]+)", version: "([^"]+)", key: "([^"]+)"\)/g)].map((m) => [m[1], [m[2], m[3], m[4]]]));
  assert.deepEqual(app, QURAN_SOURCES);
});
test("quran: no numbers and footnote marks of the book in the verses", () => {
  for (const l of Object.keys(TRANSLATORS)) assert.deepEqual(file(l).filter((t: string) => /\[[0-9০-৯]+\]|^\(?\d/.test(t)), [], l);
});
test("quran: only signs that the font on the page can draw", () => {
  assert.ok(!/[\u0656\u0657\u065E]/.test(JSON.stringify(file("ar"))));
});
test("quran: verses in a khutbah are found", () => {
  assert.deepEqual(ids("الله لا إله إلا هو الحي القيوم لا تأخذه سنة ولا نوم له ما في السماوات وما في الأرض"), ["2:255"]);
  assert.deepEqual(ids("قل هو الله أحد الله الصمد"), ["112:1", "112:2"]);
  assert.deepEqual(ids("يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون"), ["3:102"]);
  assert.deepEqual(ids("إن الله وملائكته يصلون على النبي يا أيها الذين آمنوا صلوا عليه وسلموا تسليما"), ["33:56"]);
  assert.deepEqual(ids("الحمد لله رب العالمين الرحمن الرحيم مالك يوم الدين"), ["1:2", "1:3", "1:4"]);
});
test("quran: short verses in a row, and a verse in pieces only once", () => {
  assert.deepEqual(show([["هل أتاك حديث الغاشية", true], ["وجوه يومئذ خاشعة", true], ["عاملة ناصبة", true], ["تصلى نارا حامية", true]]), ["88:1", "88:2", "88:3", "88:4"]);
  assert.equal(show([["ما يعمر مساجد الله من آمن بالله واليوم الآخر وأقام الصلاة وآتى الزكاة ولم يخش إلا الله", true], ["فعسى أولئك أن يكونوا من المهتدين", true]]).length, 1);
});
// The same sentences as in KhutbaCoreTests.swift.
test("quran: hadiths and dhikr that share words with a verse stay what they are", () => {
  for (const t of ["من كان يؤمن بالله واليوم الآخر فليقل خيرا أو ليصمت", "من كان يؤمن بالله واليوم الآخر فليكرم ضيفه",
    "لا إله إلا الله وحده لا شريك له له الملك وله الحمد وهو على كل شيء قدير", "أن تؤمن بالله وملائكته وكتبه ورسله واليوم الآخر وتؤمن بالقدر خيره وشره",
    "بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم"]) {
    assert.deepEqual(show([[t, false]]), ["speech"], t);
    assert.deepEqual(show([[t, true]]), ["ai-verse"], t);
  }
});
test("quran: \"In the name of Allah\" before a verse does not add 27:30 or 1:1", () => {
  const start = "أعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم ";
  for (const v of index.verses) if (v.number) assert.ok(!ids(start + v.arabic).some((x: string) => x === "1:1" || (x === "27:30" && `${v.surah}:${v.ayah}` !== x)), `${v.surah}:${v.ayah}`);
  assert.deepEqual(ids(start + "ولا تقف ما ليس لك به علم إن السمع والبصر والفؤاد كل أولئك كان عنه مسؤولا"), ["17:36"]);
  assert.deepEqual(ids("إنه من سليمان وإنه بسم الله الرحمن الرحيم"), ["27:30"]);
});
test("quran: a part of a long verse is still found", () => {
  assert.deepEqual(ids("ولقد وصينا الذين أوتوا الكتاب من قبلكم وإياكم أن اتقوا الله"), ["4:131"]);
  assert.deepEqual(ids("إن أكرمكم عند الله أتقاكم إن الله عليم خبير"), ["49:13"]);
});
test("quran: ordinary speech stays speech", () => {
  assert.deepEqual(ids("أيها الناس اتقوا الله في السر والعلن واعلموا أن الدنيا دار ممر وليست دار مقر"), []);
  assert.deepEqual(ids("إن الحمد لله نحمده ونستعينه ونستغفره"), []);
  assert.deepEqual(show([["اتقوا الله", false]]), ["speech"]);
});
test("quran: a quote after \"Allah says\" is found from few words, words in several verses are not", () => {
  assert.deepEqual(show([["قال الله تعالى", false], ["وأقيموا الصلاة وآتوا الزكاة واركعوا مع الراكعين", false]]), ["speech", "2:43"]);
  assert.deepEqual(show([["يا أيها الذين آمنوا اذكروا نعمة الله عليكم", true]]), ["ai-verse"]);
  assert.deepEqual(show([["له الملك وله الحمد وهو على كل شيء قدير", false]]), ["speech"]);
});
// Pieces of the Quran, cut and misheard: QuranIndex.swift is tested with the same file.
test("quran: the browser and the app answer the same", () => {
  const cases = JSON.parse(fs.readFileSync(new URL("../../Packages/KhutbaCore/Tests/KhutbaCoreTests/search-cases.json", import.meta.url), "utf8"));
  for (const c of cases) { const r = index.find(c.text, c.before, c.last === undefined ? null : { q: c.last, ago: 1 }, c.flagged); assert.deepEqual([r.verses.map((v: any) => `${v.surah}:${v.ayah}`), Math.round(r.share * 100)], [c.verses, c.share], c.text); }
});
test("quran: verses with their number need no search", () => {
  const a = new K.Assembler(index), at = (seg: any) => a.add(seg).map((x: any) => (x.type === "verses" ? x.verses.map((v: any) => `${v.surah}:${v.ayah}`).join() : x.type));
  assert.deepEqual(at({ arabic: "x", english: "y", isQuran: true, verse: "26:161" }), ["26:161"]);
  assert.deepEqual(at({ arabic: "x", english: "y", isQuran: true, verse: "26:161-163" }), ["26:162,26:163"]);
  assert.deepEqual(at({ arabic: "Aziz", english: "Dear", isQuran: false }), ["speech"]);
  assert.deepEqual(new K.Assembler(null).add({ arabic: "x", english: "y", isQuran: true, verse: "2:1" })[0].type, "ai-verse");
});
