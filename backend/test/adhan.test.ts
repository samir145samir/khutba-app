import { test } from "node:test";
import assert from "node:assert/strict";
import { adhan, adhanLine } from "../src/adhan.ts";
const en = (t: string, before = "") => adhan(t, before)?.map((s) => s.english) ?? null;

test("clear lines have a fixed translation", () => {
  assert.deepEqual(en("حي على الصلاة"), ["Come to prayer."]);
  assert.deepEqual(en("حَيَّ عَلَى الْفَلَاحِ، حي على الفلاح."), ["Come to success."]);
  assert.deepEqual(en("الله أكبر الله أكبر"), ["Allah is the Greatest."]);
  assert.deepEqual(en("الله أكبر الله أكبر لا إله إلا ٱلله", "حي على الفلاح"), ["Allah is the Greatest.", "There is no god but Allah."]);
});
test("what the phone misheard on 25 December", () => {
  assert.deepEqual(en("هيا على البلاء", "حي على الصلاة"), ["Come to success."]);
  assert.deepEqual(en("حي على الصلاة هيا على البلاء"), ["Come to prayer.", "Come to success."]);
});
test("the sermon itself is left alone", () => {
  for (const t of ["هيا على البلاء", "لا إله إلا الله", "أشهد أن لا إله إلا الله", "وأشهد أن لا إله إلا الله وأشهد أن محمدا عبده ورسوله", "", "إن الحمد لله نحمده"]) assert.equal(adhan(t), null, t);
  for (const t of ["حي على الجهاد", "هيا على العمل", "الصبر على البلاء", "إن الحمد لله نحمده", "حي على الصلاة يا عباد الله"]) assert.equal(adhan(t, "حي على الصلاة"), null, t);
  assert.equal(adhan("هيا على البلاء", "عباد الله اتقوا الله"), null);
});
test("other languages", () => {
  assert.equal(adhanLine("حي على الفلاح", "de"), "Kommt zum Erfolg.");
  assert.equal(adhanLine("حي على الفلاح", "tr"), "Haydi kurtuluşa.");
  assert.equal(adhanLine("حي على الصلاة", "pl"), "Przybądźcie na modlitwę.");
  assert.equal(adhanLine("حي على الفلاح", "fr"), null);
  assert.equal(adhanLine("عباد الله", "de"), null);
});
