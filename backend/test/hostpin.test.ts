import { test } from "node:test";
import assert from "node:assert/strict";
import { mayHost } from "../src/hostpin.ts";

test("without a broadcaster PIN any phone may record", () => {
  assert.equal(mayHost(undefined, null), true);
  assert.equal(mayHost("", "anything"), true);
  assert.equal(mayHost("   ", null), true);
});

test("with a broadcaster PIN only the same value may record", () => {
  assert.equal(mayHost("2468", "2468"), true);
  assert.equal(mayHost("2468", "0000"), false);
  assert.equal(mayHost("2468", null), false);
  assert.equal(mayHost("2468", ""), false);
  assert.equal(mayHost("2468", "2468 "), false);
});
