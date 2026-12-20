import { test } from "node:test";
import assert from "node:assert/strict";
import worker, { cleanTranscript, parseTranslation, WHISPER_PROMPT, type Env } from "../src/index.ts";

const req = { pending: "a b", context: [], target: "en", flush: false };

test("parses model JSON, keeps remainder", () => {
  const out = parseTranslation('{"segments":[{"arabic":"أ","english":"A.","isQuran":false}],"remainder":"ب"}', req);
  assert.equal(out.segments.length, 1);
  assert.equal(out.remainder, "ب");
});

test("flush drops remainder", () => {
  const out = parseTranslation('{"segments":[],"remainder":"ب"}', { ...req, flush: true });
  assert.equal(out.remainder, "");
});

test("tolerates text around the JSON", () => {
  const out = parseTranslation('Sure:\n{"segments":[{"arabic":"x","english":"y","isQuran":true}],"remainder":""}', req);
  assert.equal(out.segments[0].isQuran, true);
});

test("drops a hallucinated copy of the prompt", () => {
  assert.equal(cleanTranscript(WHISPER_PROMPT.slice(0, 40)), "");
});

test("collapses repetition loops", () => {
  assert.equal(cleanTranscript("سبحان الله سبحان الله سبحان الله سبحان الله"), "سبحان الله");
});

const env: Env = { APP_TOKEN: "t", STT_API_KEY: "k", TRANSLATE_API_KEY: "k" };

test("rejects requests without the app token", async () => {
  const res = await worker.fetch(new Request("https://x/v1/translate", { method: "POST", body: "{}" }), env);
  assert.equal(res.status, 401);
});

test("translate end to end with a mocked provider", async () => {
  const orig = globalThis.fetch;
  let sent: any;
  globalThis.fetch = (async (_url: string, init: any) => {
    sent = JSON.parse(init.body);
    return new Response(JSON.stringify({ choices: [{ message: { content: '{"segments":[{"arabic":"اتقوا الله","english":"Fear Allah.","isQuran":false}],"remainder":"و"}' } }] }));
  }) as any;
  try {
    const res = await worker.fetch(new Request("https://x/v1/translate", {
      method: "POST", headers: { "x-app-token": "t" },
      body: JSON.stringify({ pending: "اتقوا الله و", context: [], target: "en", flush: false }),
    }), env);
    const body: any = await res.json();
    assert.equal(res.status, 200);
    assert.equal(body.segments[0].english, "Fear Allah.");
    assert.equal(sent.reasoning_effort, "low");
  } finally {
    globalThis.fetch = orig;
  }
});
