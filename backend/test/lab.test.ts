import { test } from "node:test";
import assert from "node:assert/strict";
import { labKeyHash, labKeyOk } from "../src/labkey.ts";

const sha = async (text: string) => {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
  return [...d].map((b) => b.toString(16).padStart(2, "0")).join("");
};
const req = (key?: string) => new Request("https://example.com/v1/lab/stt", { headers: key ? { "x-lab-key": key } : {} });

test("lab stays off when no key or hash is configured", async () => {
  assert.equal(await labKeyHash({}), null);
  assert.equal(await labKeyOk(req("anything"), {}), false);
  assert.equal(await labKeyHash({ LAB_KEY_SHA256: "not-a-hash" }), null);
});

test("lab accepts the key whose hash is the secret, and rejects any other", async () => {
  const hash = await sha("lab-secret");
  assert.equal(await labKeyOk(req("lab-secret"), { LAB_KEY_SHA256: hash }), true);
  assert.equal(await labKeyOk(req("lab-secret"), { LAB_KEY_SHA256: hash.toUpperCase() }), true);
  assert.equal(await labKeyOk(req("other"), { LAB_KEY_SHA256: hash }), false);
  assert.equal(await labKeyOk(req(), { LAB_KEY_SHA256: hash }), false);
});

test("lab can hash LAB_KEY when only the key itself is stored", async () => {
  assert.equal(await labKeyOk(req("lab-secret"), { LAB_KEY: "lab-secret" }), true);
  assert.equal(await labKeyOk(req("nope"), { LAB_KEY: "lab-secret" }), false);
});
