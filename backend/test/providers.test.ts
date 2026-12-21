import { test } from "node:test";
import assert from "node:assert/strict";
import { cleanTranscript, parseTranslation, translate, transcribe, newMeter, removeArabicScript, removeOverlap, WHISPER_PROMPT, type Env } from "../src/providers.ts";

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

test("rewrites English that still contains Arabic script", async () => {
  const orig = globalThis.fetch;
  let calls = 0;
  globalThis.fetch = (async () => {
    calls++;
    return new Response(JSON.stringify({ choices: [{ message: { content: '{"sentences":["And He, the Exalted, said:"]}' } }] }));
  }) as any;
  try {
    const segs = [{ arabic: "a", english: "And He تعالى said:", isQuran: false }, { arabic: "b", english: "Fine.", isQuran: false }];
    await removeArabicScript(env, "gpt-5.4-mini", segs);
    assert.equal(segs[0].english, "And He, the Exalted, said:");
    assert.equal(segs[1].english, "Fine.");
    assert.equal(calls, 1);
  } finally {
    globalThis.fetch = orig;
  }
});

test("drops the repeated start after a host change", () => {
  const prev = "أيها الناس اتقوا الله في السر والعلن واعلموا أن الدنيا دار ممر";
  const next = "اتقوا الله في السر والعلن واعلموا أن الدنيا دار ممر والآخرة دار مقر";
  assert.equal(removeOverlap(prev, next), "والآخرة دار مقر");
});

test("keeps text that does not repeat", () => {
  const next = "والآخرة دار مقر فخذوا من ممركم لمقركم";
  assert.equal(removeOverlap("أيها الناس اتقوا الله", next), next);
});

test("overlap tolerates small recognition differences", () => {
  const prev = "قال رسول الله صلى الله عليه وسلم إنما الأعمال بالنيات وإنما لكل امرئ ما نوى";
  const next = "صلى الله عليه وسلم انما الاعمال بالنية وإنما لكل امرئ ما نوى فمن كانت هجرته";
  assert.equal(removeOverlap(prev, next), "فمن كانت هجرته");
});

const wav = new ArrayBuffer(44 + 32000 * 10); // 10 s of silence

test("speech: Cloudflare Whisper is used first", async () => {
  const orig = globalThis.fetch;
  let called = false;
  globalThis.fetch = (async () => { called = true; return new Response("{}"); }) as any;
  try {
    const env = { AI: { run: async (_m: string, input: any) => ({ text: input.language === "ar" ? " نص " : "?" }) } } as unknown as Env;
    const m = newMeter();
    assert.equal(await transcribe(env, wav, "ar", m), "نص");
    assert.equal(called, false);
    assert.ok(m.usd > 0 && m.usd < 0.0001);
    assert.equal(m.sttFallback, undefined);
  } finally { globalThis.fetch = orig; }
});

test("speech: falls back to the provider when Cloudflare fails", async () => {
  const orig = globalThis.fetch;
  globalThis.fetch = (async () => new Response(JSON.stringify({ text: "بديل" }))) as any;
  try {
    const env = { AI: { run: async () => { throw new Error("4006: daily free allocation exceeded"); } }, STT_API_KEY: "k", TRANSLATE_API_KEY: "k" } as unknown as Env;
    const m = newMeter();
    assert.equal(await transcribe(env, wav, "ar", m), "بديل");
    assert.equal(m.sttFallback, true);
  } finally { globalThis.fetch = orig; }
});

test("drops subtitle phrases Whisper invents on music and the adhan", () => {
  assert.equal(cleanTranscript("اشتركوا في القناة"), "");
  assert.equal(cleanTranscript("Altyazı M.K."), "");
  assert.equal(cleanTranscript("Altyazı M.K. الله أكبر"), "الله أكبر");
  assert.equal(cleanTranscript("ترجمة نانسي قنقر"), "");
  assert.equal(cleanTranscript("أشهد أن محمدا رسول الله"), "أشهد أن محمدا رسول الله");
});
