// Audio lab: does a sentence survive the cut between two pieces, and how long
// does the text take? Plays the pieces a phone wrote through the server's own
// loop (session.ts step) with different rules; a model that does not know the
// rules looks for sentences with a wrong meaning.
//   node --experimental-strip-types joins.mjs in.json out.json     stops at LAB_BUDGET_USD
import fs from "node:fs";
import { systemPrompt, parseTranslation, translateBatch, newMeter } from "../src/providers.ts";

const key = process.env.OPENAI_API_KEY, LIMIT = Number(process.env.LAB_BUDGET_USD || 0.3), MODEL = "gpt-6-luna"; let spent = 0;
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: key, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: MODEL, PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const [input, output] = process.argv.slice(2), sermons = JSON.parse(fs.readFileSync(input, "utf8")), out = [];
const again = async (job) => { for (let i = 0; ; i++) try { return await job(); } catch (e) { if (i > 2 || /budget/.test(e)) throw e; await new Promise((r) => setTimeout(r, 2000)); } };

async function ask(system, user, effort) {
  if (spent >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`);
  const t = Date.now(), r = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(180_000), headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
    body: JSON.stringify({ model: MODEL, store: false, reasoning_effort: effort, response_format: { type: "json_object" }, messages: [{ role: "system", content: system }, { role: "user", content: JSON.stringify(user) }] }) });
  if (!r.ok) throw new Error(`chat ${r.status}: ${(await r.text()).slice(0, 200)}`);
  const o = await r.json(), u = o.usage, c = u.prompt_tokens_details?.cached_tokens ?? 0;
  spent += ((u.prompt_tokens - c) * 0.1 + c * 0.01 + u.completion_tokens * 0.5) / 1e6;
  return [o.choices[0].message.content, Date.now() - t];
}

const NOTE = `\n\nThe recording is cut at pauses, so "pending" may stop in the middle of a sentence, and nothing marks that place. If its last words could go on (a condition without its answer, a list, "and yet", a subject without what is said of it), return that whole last sentence in "remainder". If "pending" begins in the middle of a sentence, it continues the last sentence of the context: translate it so that both together make sense.`;
const TWO = (p) => p.replace(/"isQuran":false\}\],"remainder":"\.\.\."\}$/, `"isQuran":false,"de":"..."}],"remainder":"..."}\n"de" is the same sentence in natural German, translated from the original words, with the usual German forms of Islamic terms and no Arabic script.`);

async function play(s, arm) {
  const pieces = s.cuts[arm.cut]; if (!pieces) return;
  let system = systemPrompt("en", "ar"); if (arm.two) system = TWO(system); if (arm.two && !system.includes('"de"')) throw new Error("prompt not changed"); if (arm.note) system += NOTE;
  let pending = "", since = 0, clock = 0; const history = [], ms = [], calls = [], held = [];
  for (let i = 0; i < pieces.length; i++) {
    clock += pieces[i].sec; if (!pieces[i].text.trim()) continue;
    if (!pending) since = clock;
    pending = [pending, pieces[i].text.trim()].filter(Boolean).join(" ");
    const flush = i === pieces.length - 1 || clock - since > 30 || pending.length > 600;
    const sentIn = arm.note && !flush ? pending.replace(/[\s.،؛…]+$/u, "") : pending;
    const started = Date.now();
    const [raw, t] = await again(() => ask(system, { context: history.slice(-3).map((h) => ({ arabic: h.arabic, english: h.english })), pending: sentIn, flush }, "none"));
    calls.push(t);
    const res = parseTranslation(raw, { flush });
    if (arm.two) { const o = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1)); res.segments.forEach((x, j) => (x.de = o.segments[j]?.de ?? "")); }
    else if (res.segments.length) { const t2 = Date.now(), m = newMeter(), de = await again(() => translateBatch(env, res.segments, "de", m)); spent += m.usd; calls.push(Date.now() - t2); res.segments.forEach((x, j) => (x.de = de[j])); }
    ms.push(Date.now() - started);
    if (!res.segments.length && !flush) { held.push(pending.length); continue; }
    res.segments.forEach((x) => history.push({ ...x, piece: i })); pending = res.remainder; since = pending ? clock : 0; held.push(pending.length);
  }
  return { id: s.id, arm: arm.name, history, ms, calls, held };
}

const RULES = `You check the live translation of a Friday sermon. You get the ORIGINAL Arabic text, the OFFICIAL English translation, and the numbered SENTENCES that a listener read one after the other (German). They were made from speech recognition that was cut into pieces of about ten seconds.
Report only sentences that would mislead a listener or make no sense where they stand: a reversed or false meaning, something the imam did not say, a sentence torn in two so that a part is meaningless or says something else. Other wording, style, small inaccuracies, and text missing at the very beginning or end are fine.
Reply with JSON only: {"bad":[{"n":3,"cause":"torn"|"misheard"|"translated","why":"short"}]}. "torn": the reason is the cut between pieces.`;
async function judge(s, r) {
  if (!s.en) return;
  const n = r.history.length; r.bad = [];
  if (r.history.filter((h) => !h.de).length > n / 20) throw new Error(`${r.arm}: German missing`);
  for (let pass = 0; pass < 2; pass++) {
    const [raw] = await again(() => ask(RULES, { ORIGINAL: s.ref, OFFICIAL: s.en, SENTENCES: r.history.map((h, i) => ({ n: i + 1, text: h.de })) }, "medium"));
    r.bad.push(JSON.parse(raw).bad.filter((b) => b.n >= 1 && b.n <= n));
  }
}

const ARMS = [{ name: "now", cut: "old" }, { name: "note", cut: "old", note: true }, { name: "note+one", cut: "old", note: true, two: true }, { name: "note+cut+one", cut: "B", note: true, two: true }];
const med = (a, q = 0.5) => [...a].sort((x, y) => x - y)[Math.floor(a.length * q)];
try {
  for (const arm of ARMS) {
    const rs = (await Promise.all(sermons.map((s) => play(s, arm)))).filter(Boolean); out.push(...rs);
    await Promise.all(rs.map((r) => judge(sermons.find((s) => s.id === r.id), r)));
    const all = (f) => rs.flatMap(f), c = (w) => all((r) => (r.bad ?? []).flat()).filter((b) => !w || b.cause === w).length / 2;
    console.log(`${arm.name}: sentences ${all((r) => r.history).length}, bad ${c()} (torn ${c("torn")}, misheard ${c("misheard")}, translated ${c("translated")}), time ${med(all((r) => r.ms))} / 90 % ${med(all((r) => r.ms), 0.9)} / max ${Math.max(...all((r) => r.ms))} ms, one call ${med(all((r) => r.calls))} / ${med(all((r) => r.calls), 0.95)} / ${Math.max(...all((r) => r.calls))}, held ${med(all((r) => r.held), 0.75)}, spent ${spent.toFixed(3)} $`);
  }
} catch (e) { console.log("STOPPED:", e.message); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(out)); }
