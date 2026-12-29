import test from "node:test";
import assert from "node:assert/strict";
import { hintFor, validBuild, type Release } from "../src/updates.ts";

const r = (build: number, hint: Release["hint"]): Release => ({ build, hint, since: 0 });

test("nobody sees anything until the owner chooses", () => {
  assert.equal(hintFor(1, []).hint, "none");
  assert.equal(hintFor(38, [r(39, "none"), r(40, "none")]).hint, "none");
});

test("the newest version is never asked to update", () => {
  assert.equal(hintFor(40, [r(40, "must"), r(39, "must")]).hint, "none");
  assert.equal(hintFor(41, [r(40, "must")]).hint, "none");   // Apple's reviewers, own test versions
});

test("a must stays a must when a newer version has only a banner or nothing", () => {
  const list = [r(41, "none"), r(40, "banner"), r(39, "must")];
  assert.deepEqual(hintFor(38, list), { hint: "must", build: 40 });
  assert.deepEqual(hintFor(39, list), { hint: "banner", build: 40 });
  assert.equal(hintFor(40, list).hint, "none");
});

test("build numbers", () => {
  for (const x of [0, -1, 1.5, "39", NaN, null, 1e9]) assert.equal(validBuild(x), false);
  assert.equal(validBuild(39), true);
});
