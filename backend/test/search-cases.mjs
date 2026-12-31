// Writes Packages/KhutbaCore/Tests/KhutbaCoreTests/search-cases.json: pieces of
// the Quran, whole, cut and with words misheard, and what the search answers.
// Both copies of the rules (quran.js and QuranIndex.swift) must agree with it.
//   node test/search-cases.mjs     (after a wanted change of the rules)
import fs from "node:fs";
import "../public/assets/quran.js";
const K = globalThis.KhutbaQuran, ix = new K.Index(JSON.parse(fs.readFileSync(new URL("../public/assets/quran/ar.json", import.meta.url), "utf8")));
const before = ["", "قال الله تعالى", "قال رسول الله صلى الله عليه وسلم", "أيها المؤمنون"], other = ["كتاب", "عباد", "يوم", "فيه"], out = [];
for (let i = 0; i < 400; i++) {
  const at = (i * 7919 + 13) % (ix.raw.length - 20), w = ix.raw.slice(at, at + 3 + i % 11);
  if (i % 3 === 1) w[2 + i % (w.length - 2)] = other[i % 4]; else if (i % 5 === 2) w.splice(1 + i % (w.length - 1), 1);
  if (i % 7 === 3) w.push("أيها", "الناس", "اتقوا", "ربكم"); if (i % 4 === 1) w[0] = w[0].slice(0, -1) || w[0];
  const b = before[i % 5] || "", f = i % 6 === 0, t = w.join(" "), last = i % 8 === 4 ? { q: at, ago: 1 } : null, r = ix.find(t, b, last, f);
  out.push({ text: t, before: b, flagged: f, ...(last && { last: last.q }), verses: r.verses.map((v) => `${v.surah}:${v.ayah}`), share: Math.round(r.share * 100) });
}
// A verse after "In the name of Allah", as every recitation begins.
for (let i = 0; i < 60; i++) {
  const v = ix.verses[(i * 1777 + 11) % ix.verses.length], t = "أعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم " + ix.raw.slice(ix.begins[v.number], ix.begins[v.number + 1]).slice(0, 25).join(" "), r = ix.find(t, "", null, false);
  out.push({ text: t, before: "", flagged: false, verses: r.verses.map((v) => `${v.surah}:${v.ayah}`), share: Math.round(r.share * 100) });
}
fs.writeFileSync(new URL("../../Packages/KhutbaCore/Tests/KhutbaCoreTests/search-cases.json", import.meta.url), "[\n" + out.map((x) => JSON.stringify(x)).join(",\n") + "\n]\n");
console.log(out.length, "cases,", out.filter((x) => x.verses.length).length, "with verses");
