// Audio lab, fixed test version 1: the server's real translation (English and
// German in one request) of sermons as a recognizer wrote them down, then a
// fixed judge says for a fixed list of key statements which ones arrive.
//   node --experimental-strip-types fixed_test.mjs in.json out.json     stops at LAB_BUDGET_USD
// in.json: [{id, lang, ref, statements: [text], chunks: [{text, end}] or live: [{de}]}]
// Nothing heard or translated is printed.
import fs from "node:fs";
import { translate, newMeter } from "../src/providers.ts";

const LIMIT = Number(process.env.LAB_BUDGET_USD || 0.2), [input, output] = process.argv.slice(2); let spent = 0;
const KEY = process.env.OPENAI_API_KEY, JUDGE = "gpt-6.2-sol", RESERVE = 0.04; // more than one judge request
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: KEY, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const jobs = JSON.parse(fs.readFileSync(input, "utf8")), cost = { luna: 0, judge: 0 };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function ask(lang, pending, before, flush) {
  for (let i = 0; ; i++) {
    if (spent + RESERVE >= LIMIT) throw new Error("budget reached");
    const m = newMeter();
    try { return await translate(env, { pending, context: before.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english })), target: "en", also: "de", flush, source: lang }, m); }
    catch (e) { if (i > 2) throw e; await wait(3000); }
    finally { spent += m.usd; cost.luna += m.usd; }
  }
}
// Pieces put together by the rules of session.ts.
async function live(s) {
  let pending = "", since = 0; const out = [];
  const step = async (final, now) => {
    if (!pending) return;
    const flush = final || now - since > 30 || pending.length > 600, r = await ask(s.lang, pending, out, flush);
    if (!r.segments.length && !flush) return;
    out.push(...r.segments); pending = flush ? "" : r.remainder; since = pending ? now : 0;
  };
  for (const c of s.chunks) { if (!c.text) continue; pending = pending ? `${pending} ${c.text}` : c.text; since ||= c.end; await step(false, c.end); }
  await step(true, 1e9); s.live = out.map((x) => ({ heard: x.arabic, en: x.english, de: x.other || x.english, quran: x.isQuran }));
}

const RULES = `You check a live German translation of a Friday sermon for a mosque. You get STATEMENTS (what the imam really said, in order, in German), the ORIGINAL text he read out, and LIVE, the German sentences the app showed.
For every statement decide what a listener who only reads LIVE would take away:
- "r": the statement arrives. Free wording, another name for the same thing and small losses of detail are fine as long as the core meaning is right.
- "f": LIVE contains something at this point, but it gives a wrong or reversed meaning.
- "m": it is missing, or so garbled that the core cannot be understood.
Judge only from LIVE. Do not fill gaps from ORIGINAL or from your own knowledge of the verse or the saying.
Also list "invented": live sentences that state something false or senseless that the imam did not say at all (not sentences at the very start that render an Arabic opening prayer, and not sentences already judged "f").
Reply with JSON only: {"s":[{"n":statement number,"v":"r|f|m","l":[numbers of the live sentences used],"w":"only for f and m: at most 10 words why"}],"invented":[{"l":live sentence number,"w":"at most 10 words"}]}`;
async function judge(s) {
  if (spent + RESERVE > LIMIT) return;
  spent += RESERVE; // held back while it runs
  try {
    const user = { STATEMENTS: s.statements.map((t, i) => ({ n: i + 1, t })), ORIGINAL: s.ref, LIVE: s.live.map((x, i) => ({ n: i + 1, de: x.de })) };
    const r = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(240_000), headers: { authorization: `Bearer ${KEY}`, "content-type": "application/json" },
      body: JSON.stringify({ model: JUDGE, reasoning_effort: "low", response_format: { type: "json_object" }, messages: [{ role: "system", content: RULES }, { role: "user", content: JSON.stringify(user) }] }) });
    if (!r.ok) { const e = await r.json().catch(() => ({})); console.log("judge", r.status, e.error?.code, e.error?.type, r.headers.get("retry-after")); await wait(r.status === 429 && e.error?.code !== "insufficient_quota" ? 20000 : 0); return; }
    const o = await r.json(), usd = (o.usage.prompt_tokens * 2 + o.usage.completion_tokens * 10) / 1e6; spent += usd; cost.judge += usd;
    const v = JSON.parse(o.choices[0].message.content);
    if (new Set(v.s.map((x) => x.n)).size !== s.statements.length) { console.log("judge incomplete"); return; }
    s.verdict = v; s.judge = o.model;
  } catch (e) { console.log("judge", e.name); } finally { spent -= RESERVE; }
}
try {
  let q = jobs.filter((s) => !s.live); await Promise.all(Array.from({ length: 24 }, async () => { for (let s; (s = q.shift()); ) await live(s); }));
  console.log(`translated, ${spent.toFixed(4)} $`);
  for (let i = 0; i < 2; i++) { q = jobs.filter((s) => !s.verdict); await Promise.all(Array.from({ length: 12 }, async () => { for (let s; (s = q.shift()); ) await judge(s); })); }
  console.log(`${jobs.filter((s) => s.live).length} translated, ${jobs.filter((s) => s.verdict).length} judged of ${jobs.length}`);
} catch (e) { console.log("STOPPED:", String(e.message).slice(0, 80)); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(jobs)); console.log(`spent ${spent.toFixed(4)} $ of ${LIMIT} $ (Luna ${cost.luna.toFixed(4)}, judge ${cost.judge.toFixed(4)})`); }
