// Audio lab, part 2: what lab.py heard goes through the server's real
// translation code; then a stronger model compares it with the original
// Arabic text and the official English translation. Costs money and stops
// at LAB_BUDGET_USD.
//
//   node --experimental-strip-types translate.mjs OUT heard1.json@model ...
import fs from "node:fs";
import { translate, translateBatch, newMeter } from "../src/providers.ts";

const PRICE = { "gpt-5.4-mini": [0.75, 0.075, 4.5], "gpt-6-luna": [0.1, 0.01, 0.5], "gpt-6.1-terra": [1, 0.05, 5], "gpt-6.2-sol": [2, 0.1, 10] };
const JUDGE = "gpt-6.2-sol", LIMIT = Number(process.env.LAB_BUDGET_USD || 0.5);
let spent = 0;
const budget = () => { if (spent >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`); };
// "gpt-6-luna:low" = that model with reasoning effort "low"
const env = (name, [model, effort] = name.split(":")) => ({ TRANSLATE_EFFORT: effort, TRANSLATE_API_KEY: process.env.OPENAI_API_KEY, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: model,
  PRICE_IN: PRICE[model][0], PRICE_CACHED: PRICE[model][1], PRICE_OUT: PRICE[model][2] });
const metered = async (job) => { budget(); const m = newMeter(); try { return await job(m); } finally { spent += m.usd; } };

/** Same steps as Session.process(): collect, translate finished sentences. */
async function run(model, heard, withGerman) {
  const e = env(model), segs = []; let pending = "", since = 0, slow = [], failed = 0;
  const step = async (final, now) => {
    if (!pending) return;
    const flush = final || now - since > 30 || pending.length > 600, t = Date.now();
    let r;
    try { r = await metered((m) => translate(e, { pending, context: segs.slice(-3), target: "en", flush, source: "ar" }, m)); }
    catch (x) { if (/budget/.test(x)) throw x; failed++; return; }
    slow.push(Date.now() - t);
    if (!r.segments.length && !flush) return;
    segs.push(...r.segments); pending = flush ? "" : r.remainder; since = pending ? now : 0;
  };
  for (const h of heard) { if (!h.text) continue; pending = pending ? `${pending} ${h.text}` : h.text; since ||= h.end; await step(false, h.end); }
  await step(true, 1e9);
  const german = [];
  if (withGerman) for (let i = 0; i < segs.length; i += 8) german.push(...await metered((m) => translateBatch(e, segs.slice(i, i + 8), "de", m)));
  slow.sort((a, b) => a - b);
  return { segs, german, failed, p50: slow[Math.floor(slow.length / 2)], p95: slow[Math.floor(slow.length * 0.95)] };
}

const RULES = `You check a live translation of a Friday sermon for a mosque. You get the ORIGINAL Arabic text of the sermon (the imam read it out), the OFFICIAL English translation, and the LIVE sentences the app showed: "heard" (Arabic from speech recognition), "en" and maybe "de".
The live part covers only the first minutes of the sermon. Judge what a listener who knows no Arabic would understand. The official translation is free; other wording is fine. Do not count style, missing footnotes, or how Quran verses are translated (the app replaces them by a verified translation), but do count invented or wrong religious content.
List every sentence whose MEANING is wrong or missing:
- "critical": says something false about Allah, the Prophet, the religion or its rulings, reverses the meaning, or invents content the imam did not say.
- "major": an important part of the meaning is wrong or lost.
- "minor": small inaccuracy, the message still arrives.
cause: "heard" if the Arabic was already recognized wrongly, "translated" if the Arabic was right.
Also "lost": how many sentences of the original within the covered part are missing completely.
Reply with JSON only: {"errors":[{"n":sentence number,"severity":"critical|major|minor","cause":"heard|translated","lang":"en|de|both","why":"short"}],"lost":0}`;

async function ask(system, user) {
  budget();
  const r = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(240_000),
    headers: { authorization: `Bearer ${process.env.OPENAI_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ model: JUDGE, reasoning_effort: "low", response_format: { type: "json_object" }, messages: [{ role: "system", content: system }, { role: "user", content: JSON.stringify(user) }] }) });
  if (!r.ok) throw new Error(`judge ${r.status}: ${(await r.text()).slice(0, 300)}`);
  const o = await r.json(), p = PRICE[JUDGE];
  spent += (o.usage.prompt_tokens * p[0] + o.usage.completion_tokens * p[2]) / 1e6;
  return JSON.parse(o.choices[0].message.content);
}

async function judge(k, t) {
  const words = k.words, ref = k.ref.split(/\s+/).slice(0, words + 25).join(" ");
  const live = t.segs.map((s, i) => ({ n: i + 1, heard: s.arabic, en: s.english, ...(t.german[i] ? { de: t.german[i] } : {}), ...(s.isQuran ? { quran: true } : {}) }));
  const en = k.en.join("\n"), input = { ORIGINAL: ref, OFFICIAL: en.slice(0, Math.round(en.length * Math.min(1, (words + 60) / k.ref.split(/\s+/).length))), LIVE: live };
  const first = await ask(RULES, input);
  // A single verdict wavers: "critical" only counts when two of three agree.
  const crit = first.errors.filter((e) => e.severity === "critical");
  if (crit.length) {
    const q = { ...input, QUESTION: "Another checker calls these sentences critical errors. Decide independently for each: {\"verdicts\":[{\"n\":1,\"severity\":\"critical|major|minor|none\"}]}", SENTENCES: crit.map((e) => ({ n: e.n, why: e.why })) };
    const votes = await Promise.all([ask(RULES + "\nAnswer QUESTION only.", q), ask(RULES + "\nAnswer QUESTION only.", q)]);
    for (const e of crit) {
      const v = votes.map((x) => x.verdicts?.find((y) => y.n === e.n)?.severity ?? "none");
      if (v.filter((x) => x === "critical").length === 0) e.severity = v.includes("major") ? "major" : "minor";
    }
  }
  return first;
}

const [out, ...jobs] = process.argv.slice(2), results = [];
try {
  for (const job of jobs) {
    const [file, model, de] = job.split("@"), ks = JSON.parse(fs.readFileSync(file, "utf8")), before = spent;
    const rs = await Promise.all(ks.map(async (k) => { const t = await run(model, k.heard, de === "de"); return { date: k.date, room: k.room, mode: k.mode, model, wer: k.wer, ...t, verdict: await judge(k, t) }; }));
    results.push(...rs);
    const n = rs.reduce((a, r) => a + r.segs.length, 0), c = (s) => rs.reduce((a, r) => a + r.verdict.errors.filter((e) => e.severity === s).length, 0);
    const heard = rs.reduce((a, r) => a + r.verdict.errors.filter((e) => e.severity !== "minor" && e.cause === "heard").length, 0);
    console.log(`${rs[0].room}/${rs[0].mode} with ${model}: ${n} sentences, critical ${c("critical")}, major ${c("major")} (misheard: ${heard} of both), minor ${c("minor")}, lost ${rs.reduce((a, r) => a + (r.verdict.lost || 0), 0)}, failed requests ${rs.reduce((a, r) => a + r.failed, 0)}, translation ${rs[0].p50} ms (95%: ${rs[0].p95}), cost ${(spent - before).toFixed(3)} $`);
  }
} catch (e) { console.log("STOPPED:", e.message); process.exitCode = 1; }
finally { fs.writeFileSync(out, JSON.stringify(results)); console.log(`spent ${spent.toFixed(3)} $ of ${LIMIT} $`); }
