import { test } from "node:test";
import assert from "node:assert/strict";
import { cleanTranscript, parseTranslation, translate, WHISPER_PROMPT, type Env } from "../src/providers.ts";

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

test("translate with a mocked provider", async () => {
  const orig = globalThis.fetch;
  let sent: any;
  globalThis.fetch = (async (_url: string, init: any) => {
    sent = JSON.parse(init.body);
    return new Response(JSON.stringify({ choices: [{ message: { content: '{"segments":[{"arabic":"اتقوا الله","english":"Fear Allah.","isQuran":false}],"remainder":"و"}' } }] }));
  }) as any;
  try {
    const out = await translate(env, { pending: "اتقوا الله و", context: [], target: "en", flush: false });
    assert.equal(out.segments[0].english, "Fear Allah.");
    assert.equal(out.remainder, "و");
    assert.equal(sent.reasoning_effort, "low");
  } finally {
    globalThis.fetch = orig;
  }
});
