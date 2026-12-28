import { test } from "node:test";
import assert from "node:assert/strict";
import { cleanTranscript, translateBatch, parseTranslation, translate, transcribe, newMeter, removeArabicScript, removeOverlap, WHISPER_PROMPT, type Env } from "../src/providers.ts";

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
  // "x" was not in the transcribed words, so the Quran flag is dropped.
  assert.equal(out.segments[0].isQuran, false);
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

test("drops subtitle phrases Whisper invents on music and the adhan", () => {
  assert.equal(cleanTranscript("اشتركوا في القناة"), "");
  assert.equal(cleanTranscript("Altyazı M.K."), "");
  assert.equal(cleanTranscript("Altyazı M.K. الله أكبر"), "الله أكبر");
  assert.equal(cleanTranscript("ترجمة نانسي قنقر"), "");
  assert.equal(cleanTranscript("أشهد أن محمدا رسول الله"), "أشهد أن محمدا رسول الله");
});

test("real openings of a khutbah are never thrown away", () => {
  for (const t of ["الحمد لله", "أما بعد", "فاتقوا الله عباد الله", "إن الحمد لله نحمده ونستعينه ونستغفره، ونعوذ بالله من شرور أنفسنا.",
    "الله أكبر الله أكبر الله أكبر الله أكبر", "يا رب يا رب يا رب يا رب"]) assert.equal(cleanTranscript(t).replace(/[.،]$/, ""), t.replace(/[.،]$/, ""));
});

test("collapses a recognizer stuck in a loop", () => {
  assert.equal(cleanTranscript(Array(8).fill("سبحان الله").join(" ")), "سبحان الله");
});

const withFetch = async (reply: (body: any) => Response, job: () => Promise<void>) => {
  const orig = globalThis.fetch;
  globalThis.fetch = (async (_u: string, init: any) => reply(init.body)) as any;
  try { await job(); } finally { globalThis.fetch = orig; }
};

test("speech: the provider hears first, without a hint it could repeat", () => withFetch((form: FormData) => {
  assert.equal(form.get("prompt"), null);
  return new Response(JSON.stringify({ text: "نص" }));
}, async () => {
  const env = { AI: { run: async () => assert.fail("not needed") }, STT_API_KEY: "k", TRANSLATE_API_KEY: "k" } as unknown as Env;
  const m = newMeter();
  assert.equal(await transcribe(env, wav, "ar", m), "نص");
  assert.equal(m.sttFallback, undefined);
}));

test("speech: Whisper takes over when the provider fails", () => withFetch(() => new Response("down", { status: 500 }), async () => {
  const env = { AI: { run: async (_m: string, i: any) => { assert.equal(i.initial_prompt, undefined); return { text: "بديل" }; } }, STT_API_KEY: "k", TRANSLATE_API_KEY: "k" } as unknown as Env;
  const m = newMeter();
  assert.equal(await transcribe(env, wav, "ar", m), "بديل");
  assert.equal(m.sttFallback, true);
}));

test("no Arabic script is left in other languages either", async () => {
  let n = 0;
  await withFetch(() => new Response(JSON.stringify({ choices: [{ message: { content: n++ ? '{"sentences":["Die beste Anbetung."]}' : '{"t":["Die beste عبادت."]}' } }] })), async () => {
    assert.deepEqual(await translateBatch({ TRANSLATE_API_KEY: "k", STT_API_KEY: "k" } as Env, [{ arabic: "أ", english: "The best worship.", isQuran: false }], "de"), ["Die beste Anbetung."]);
  });
});
