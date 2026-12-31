// Audio lab: the server's real translation (English and German in one request)
// of Turkish sermons as different recognizers wrote them down in a hall, then a
// stronger model compares the German with the Turkish original.
//   node --experimental-strip-types luna_turkish.mjs in.json out.json     stops at LAB_BUDGET_USD
// in.json: [{cond, date, ref, chunks: [{text, end}]}]. Nothing heard or translated is printed.
import fs from "node:fs";
import { translate, newMeter } from "../src/providers.ts";

const LIMIT = Number(process.env.LAB_BUDGET_USD || 0.2), [input, output] = process.argv.slice(2); let spent = 0;
const KEY = process.env.OPENAI_API_KEY, JUDGE = "gpt-6.2-sol", RESERVE = 0.06; // about one judge request
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: KEY, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const jobs = JSON.parse(fs.readFileSync(input, "utf8"));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function ask(pending, before, flush) {
  for (let i = 0; ; i++) {
    if (spent >= LIMIT) throw new Error("budget reached");
    const m = newMeter();
    try { return await translate(env, { pending, context: before.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english })), target: "en", also: "de", flush, source: "tr" }, m); }
    catch (e) { if (i > 2) throw e; await wait(3000); }
    finally { spent += m.usd; }
  }
}
// Pieces put together by the rules of session.ts.
async function live(s) {
  let pending = "", since = 0; const out = [];
  const step = async (final, now) => {
    if (!pending) return;
    const flush = final || now - since > 30 || pending.length > 600, r = await ask(pending, out, flush);
    if (!r.segments.length && !flush) return;
    out.push(...r.segments); pending = flush ? "" : r.remainder; since = pending ? now : 0;
  };
  for (const c of s.chunks) { if (!c.text) continue; pending = pending ? `${pending} ${c.text}` : c.text; since ||= c.end; await step(false, c.end); }
  await step(true, 1e9); s.live = out;
}

const RULES = `You check a live translation of a Turkish Friday sermon into German for a mosque. You get the ORIGINAL Turkish text (the imam read it out) and the LIVE German sentences the app showed.
Judge what a listener who knows no Turkish would understand. Free wording is fine. Do not count style, or sentences at the start that translate Arabic recitation which is not in the ORIGINAL (the original starts after it).
List every live sentence whose German MEANING is wrong compared with the original:
- "critical": says something false about Allah, the Prophet, the religion or its rulings, reverses the meaning, or invents content the imam did not say.
- "major": an important part of the meaning is wrong or lost.
- "minor": small inaccuracy, the message still arrives.
Also "lost": how many sentences of the original are missing completely from the German.
Reply with JSON only: {"errors":[{"n":sentence number,"severity":"critical|major|minor","why":"at most 12 words"}],"lost":0}`;
async function judge(s) {
  if (spent + RESERVE > LIMIT) return;
  spent += RESERVE; // held back while it runs
  try {
    const user = { ORIGINAL: s.ref, LIVE: s.live.map((x, i) => ({ n: i + 1, de: x.other || x.english })) };
    const r = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(240_000), headers: { authorization: `Bearer ${KEY}`, "content-type": "application/json" },
      body: JSON.stringify({ model: JUDGE, reasoning_effort: "low", response_format: { type: "json_object" }, messages: [{ role: "system", content: RULES }, { role: "user", content: JSON.stringify(user) }] }) });
    if (!r.ok) { console.log("judge", r.status); return; }
    const o = await r.json(); spent += (o.usage.prompt_tokens * 2 + o.usage.completion_tokens * 10) / 1e6;
    s.verdict = JSON.parse(o.choices[0].message.content);
  } catch (e) { console.log("judge", e.name); } finally { spent -= RESERVE; }
}
try {
  let q = [...jobs]; await Promise.all(Array.from({ length: 8 }, async () => { for (let s; (s = q.shift()); ) await live(s); }));
  console.log(`translated, ${spent.toFixed(4)} $`);
  q = [...jobs]; await Promise.all(Array.from({ length: 5 }, async () => { for (let s; (s = q.shift()); ) await judge(s); }));
  console.log(`${jobs.filter((s) => s.live).length} translated, ${jobs.filter((s) => s.verdict).length} judged of ${jobs.length}`);
} catch (e) { console.log("STOPPED:", String(e.message).slice(0, 80)); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(jobs)); console.log(`spent ${spent.toFixed(4)} $ of ${LIMIT} $`); }
