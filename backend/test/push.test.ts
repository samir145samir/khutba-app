import test from "node:test";
import assert from "node:assert/strict";
import { blockedNow, fits, validToken, verdict, type Phone } from "../src/push-rules.ts";

const p = (build: number, model: boolean | null): Phone => ({ token: "a".repeat(64), lang: "de", build, model, at: 0 });

test("who gets it", () => {
  assert.equal(fits(p(43, true), "old", 44), true);
  assert.equal(fits(p(44, true), "old", 44), false);
  assert.equal(fits(p(45, true), "old", 44), false);   // the owner's own test version
  assert.equal(fits(p(44, true), "old", 0), false);    // no version known: nobody
  assert.equal(fits(p(44, false), "model", 44), true);
  assert.equal(fits(p(44, true), "model", 44), false);
  assert.equal(fits(p(44, null), "model", 44), false); // a phone that cannot load it is not asked to
  assert.equal(fits(p(44, null), "all", 44), true);
});

test("one a day, and never on Fridays from 11 to 15 in Berlin", () => {
  const at = (s: string) => Date.parse(s);
  assert.equal(blockedNow(at("2027-01-08T09:59:00Z"), null, false), "");         // 10:59 in winter
  assert.equal(blockedNow(at("2027-01-08T10:00:00Z"), null, false), "friday");
  assert.equal(blockedNow(at("2027-01-08T13:59:00Z"), null, false), "friday");
  assert.equal(blockedNow(at("2027-01-08T14:00:00Z"), null, false), "");
  assert.equal(blockedNow(at("2027-07-09T09:00:00Z"), null, false), "friday");   // summer time
  assert.equal(blockedNow(at("2027-01-07T12:00:00Z"), null, false), "");         // Thursday
  assert.equal(blockedNow(at("2027-01-07T22:59:00Z"), "2027-01-07", false), "today");
  assert.equal(blockedNow(at("2027-01-07T23:01:00Z"), "2027-01-07", false), ""); // after midnight in Berlin
  assert.equal(blockedNow(at("2027-01-07T12:00:00Z"), null, true), "running");
});

test("push addresses cannot change where we send to", () => {
  for (const x of ["", "a".repeat(63), "A".repeat(64), "../".repeat(30), "a".repeat(64) + "/", 5, null, "a".repeat(201)]) assert.equal(validToken(x), false);
  assert.equal(validToken("0f".repeat(32)), true);
  assert.equal(validToken("0f".repeat(80)), true);
});

test("Apple's answers", () => {
  assert.equal(verdict(200, "").what, "ok");
  assert.deepEqual(verdict(410, "Unregistered", 5), { what: "gone", why: "Unregistered", since: 5 });
  assert.equal(verdict(403, "InvalidProviderToken").what, "key");
  for (const s of [0, 429, 500, 503]) assert.equal(verdict(s, "").what, "later");
  assert.equal(verdict(400, "BadDeviceToken").what, "failed");
});
