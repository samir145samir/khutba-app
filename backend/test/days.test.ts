import { test } from "node:test";
import assert from "node:assert/strict";
import { localDay } from "../src/days.ts";
const at = (s: string) => Date.parse(s);

test("Friday is Friday where the phone is", () => {
  assert.deepEqual(localDay(at("2026-12-25T12:00:00Z"), "Europe/Berlin"), { date: "2026-12-25", friday: true });
  assert.equal(localDay(at("2026-12-24T23:30:00Z"), "Europe/Berlin").friday, true);
  assert.equal(localDay(at("2026-12-25T23:30:00Z"), "Europe/Berlin").friday, false);
  assert.equal(localDay(at("2026-12-25T23:30:00Z"), "America/New_York").friday, true);
  assert.equal(localDay(at("2026-12-24T22:00:00Z"), "Asia/Jakarta").friday, true);
});
test("an unknown place counts as Germany", () => {
  for (const z of ["", null, undefined, "Nowhere/City"]) assert.equal(localDay(at("2026-12-24T23:30:00Z"), z).friday, true);
});
