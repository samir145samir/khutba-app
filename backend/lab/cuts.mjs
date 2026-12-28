// Audio lab: which rule for cutting the sound gives the best translation?
// Plays pieces a phone wrote through the server's own translate() and lets an
// AI that does not know the rule look for sentences with a wrong meaning.
//   node --experimental-strip-types cuts.mjs in.json out.json     stops at LAB_BUDGET_USD
import fs from "node:fs";
import { translate, translateBatch, newMeter } from "../src/providers.ts";

const key = process.env.OPENAI_API_KEY, LIMIT = Number(process.env.LAB_BUDGET_USD || 0.3), MODEL = "gpt-6-luna";
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: key, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: MODEL, PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const [input, output] = process.argv.slice(2), { ref, runs } = JSON.parse(fs.readFileSync(input, "utf8")), total = newMeter(), out = [];
const guard = () => { if (total.usd >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`); };
const again = async (job) => { for (let i = 0; ; i++) { guard(); try { return await job(); } catch (e) { if (i > 2) throw e; await new Promise((r) => setTimeout(r, 2000)); } } };

/** The same steps as session.ts, with the clock of the recording. */
async function play(run) {
  let pending = "", since = 0, free = 0; const history = [], shown = [];
  for (const [i, p] of run.pieces.entries()) {
    if (!p.text.trim()) continue;
    const arrives = Math.max(free, p.end + p.need);
    if (!pending) since = arrives;
    pending = [pending, p.text.trim()].filter(Boolean).join(" ");
    const flush = i === run.pieces.length - 1 || arrives - since > 30 || pending.length > 600, t = Date.now();
    const context = history.slice(-3).map((h) => ({ arabic: h.arabic, english: h.english }));
    const res = await again(() => translate(env, { pending, context, target: "en", flush, source: "ar", also: "de" }, total));
    if (res.segments.some((s) => !s.other)) { const de = await again(() => translateBatch(env, res.segments, "de", total)); res.segments.forEach((s, j) => (s.other = de[j])); }
    free = arrives + (Date.now() - t) / 1000;
    if (!res.segments.length && !flush) continue;
    for (const s of res.segments) history.push({ arabic: s.arabic, english: s.english, de: s.other, piece: i });
    shown.push({ at: free, words: res.segments.flatMap((s) => s.arabic.split(/\s+/)).length });
    pending = res.remainder; since = pending ? arrives : 0;
  }
  return { cond: run.cond, rule: run.rule, history, shown };
}

const RULES = `You check the live translation of a Friday sermon. You get the ORIGINAL Arabic text and the numbered SENTENCES that a listener read one after the other (German). They were made from speech recognition of sound that was cut into short pieces.
Report only sentences that would mislead a listener or make no sense where they stand: a reversed or false meaning, something the imam did not say, a sentence torn in two so that a part is meaningless or says something else. Other wording, style, small inaccuracies, and text missing at the very beginning or end are fine.
Reply with JSON only: {"bad":[{"n":3,"cause":"torn"|"misheard"|"translated","why":"short"}],"missing":2}. "torn": the reason is the cut between pieces. "missing": how many statements of the original appear in no sentence.`;
async function judge(r) {
  r.bad = []; r.missing = [];
  for (let pass = 0; pass < 3; pass++) {
    const o = await again(async () => {
      const res = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(240_000), headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
        body: JSON.stringify({ model: MODEL, store: false, reasoning_effort: "medium", response_format: { type: "json_object" }, messages: [{ role: "system", content: RULES }, { role: "user", content: JSON.stringify({ ORIGINAL: ref, SENTENCES: r.history.map((h, i) => ({ n: i + 1, text: h.de })) }) }] }) });
      if (!res.ok) throw new Error(`chat ${res.status}: ${(await res.text()).slice(0, 200)}`);
      const j = await res.json(), u = j.usage, c = u.prompt_tokens_details?.cached_tokens ?? 0;
      total.usd += ((u.prompt_tokens - c) * 0.1 + c * 0.01 + u.completion_tokens * 0.5) / 1e6;
      return JSON.parse(j.choices[0].message.content);
    });
    r.bad.push(o.bad.filter((b) => b.n >= 1 && b.n <= r.history.length)); r.missing.push(o.missing);
  }
}

try {
  // One kind of sound after the other: if the money ends, all rules of the finished ones are there.
  for (const cond of [...new Set(runs.map((r) => r.cond))]) {
    const rs = await Promise.all(runs.filter((r) => r.cond === cond).map(play)); out.push(...rs);
    await Promise.all(rs.map(judge));
    for (const r of rs) {
      const c = (w) => (r.bad.flat().filter((b) => !w || b.cause === w).length / 3).toFixed(1), at = r.shown.map((s) => s.at), gaps = at.slice(1).map((t, i) => t - at[i]).sort((a, b) => a - b);
      console.log(`${cond} | ${r.rule}: sentences ${r.history.length}, bad ${c()} (torn ${c("torn")}, misheard ${c("misheard")}, translated ${c("translated")}), missing ${r.missing}, wait between texts ${gaps[gaps.length >> 1]?.toFixed(1)} / 90 % ${gaps[Math.floor(gaps.length * 0.9)]?.toFixed(1)} / max ${gaps.at(-1)?.toFixed(1)} s, spent ${total.usd.toFixed(3)} $`);
    }
  }
} catch (e) { console.log("STOPPED:", e.message); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(out)); }
