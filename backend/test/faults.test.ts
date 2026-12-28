import test from "node:test";
import assert from "node:assert/strict";
import { addFault, keepFaults, reason } from "../src/faults.ts";

test("the reason is a code, never what the service or the imam said", () => {
  assert.equal(reason(new Error('chat 429: {"error":{"message":"You said: fear Allah","code":"insufficient_quota"}}')), "429 insufficient_quota");
  assert.equal(reason(new Error("stt 500: fear Allah")), "500");
  assert.equal(reason(new DOMException("x", "TimeoutError")), "timeout");
  assert.equal(reason(new Error("timeout")), "timeout");
  assert.equal(reason(new Error("translation was not valid JSON")), "not_json");
  assert.equal(reason(new Error("fear Allah")), "Error");
  assert.equal(reason("fear Allah"), "unknown");
});

test("the log counts repeats, stays short and forgets after 14 days", () => {
  let l = addFault([], "speech", "500", 0);
  l = addFault(l, "speech", "500", 60_000);
  l = addFault(l, "speech", "timeout", 60_000);
  l = addFault(l, "speech", "500", 11 * 60_000);
  assert.deepEqual(l.map((f) => [f.why, f.n]), [["500", 2], ["timeout", 1], ["500", 1]]);
  assert.equal(addFault([], "speech", "اتقوا الله", 0)[0].why, "");
  for (let i = 0; i < 300; i++) l = addFault(l, "x", String(i), 20 * 60_000);
  assert.equal(l.length, 100);
  assert.equal(keepFaults(l, 15 * 86_400_000).length, 0);
});
