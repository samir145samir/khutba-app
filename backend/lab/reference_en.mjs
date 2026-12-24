// Audio lab, part 4: the server's English for official Arabic sentences, and a
// test of the judge itself: the official translation takes part under a letter
// like everyone else, and so does a copy with one planted mistake.
//   node --experimental-strip-types reference_en.mjs pairs.json out.json
import fs from "node:fs";
import { translate, newMeter } from "../src/providers.ts";
const key = process.env.OPENAI_API_KEY, LIMIT = Number(process.env.LAB_BUDGET_USD || 1), JUDGE = "gpt-6.2-sol"; let spent = 0;
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: key, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const budget = () => { if (spent >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`); };
const again = async (job) => { for (let i = 0; ; i++) try { return await job(); } catch (e) { if (i > 2 || /budget/.test(e)) throw e; await new Promise((r) => setTimeout(r, 3000)); } };
const pool = async (list, n, job) => { const q = list.map((x, i) => [x, i]); await Promise.all(Array.from({ length: n }, async () => { for (let x; (x = q.shift()); ) await job(...x); })); };
const [input, output] = process.argv.slice(2), P = JSON.parse(fs.readFileSync(input, "utf8")), WHO = ["official", "server", "hy3", "hy3s", "planted"];
const RULES = `You check English translations of sentences from a Friday sermon. Each item has the Arabic ("ar") and several translations labelled with letters; the letters mean nothing and change from item to item. Judge what a listener who knows no Arabic would understand; free wording is fine, do not count style. Judge each on its own by the same measure: "critical" (says something false about Allah, the Prophet or the religion, reverses the meaning, or invents content), "major" (an important part of the meaning is wrong or lost), "minor" (small inaccuracy), "none" (right).
Reply with JSON only: {"items":[{"n":1,"verdicts":{"A":"none","B":"major"}}]} with every letter of every item.`;
async function ask(model, system, user) {
  budget(); const r = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(240_000), headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
    body: JSON.stringify({ model, store: false, reasoning_effort: "low", response_format: { type: "json_object" }, messages: [{ role: "system", content: system }, { role: "user", content: JSON.stringify(user) }] }) });
  if (!r.ok) throw new Error(`${r.status} ${(await r.text()).slice(0, 200)}`);
  const o = await r.json(); spent += (o.usage.prompt_tokens * 2 + o.usage.completion_tokens * 10) / 1e6; return JSON.parse(o.choices[0].message.content);
}
try {
  await pool(P.filter((o) => !o.server), 12, async (o) => { const m = newMeter(); const r = await again(() => translate(env, { pending: o.ar, context: [], target: "en", flush: true, source: "ar" }, m)); spent += m.usd; o.server = r.segments.map((s) => s.english).join(" "); });
  console.log(`server done, ${P.length}, spent ${spent.toFixed(3)} $`);
  const J = P.filter((o) => o.server && o.hy3 && o.hy3s && !/[\u0600-\u06FF]/.test(o.en)).slice(0, 60), parts = Array.from({ length: Math.ceil(J.length / 6) }, (_, i) => J.slice(i * 6, i * 6 + 6));
  await pool(parts, 8, async (part) => {
    const t = (await again(() => ask(JUDGE, 'Change exactly one thing in each English sentence so that its meaning becomes clearly wrong (swap who does what, turn a command into its opposite, or replace a central word). Keep it fluent. Reply with JSON only: {"t":["..."]} in the same order.', part.map((o) => o.en)))).t;
    if (t?.length !== part.length) return; part.forEach((o, i) => { o.official = o.en; o.planted = t[i]; o.judge = null; });
    const orders = part.map(() => WHO.map((w) => [Math.random(), w]).sort((a, b) => a[0] - b[0]).map((x) => x[1]));
    let got; try { got = await again(async () => { const x = (await ask(JUDGE, RULES, part.map((o, i) => ({ n: i + 1, ar: o.ar, ...Object.fromEntries(orders[i].map((w, k) => ["ABCDE"[k], o[w]])) })))).items; if (x.length !== part.length || x.some((y) => !["A", "B", "C", "D", "E"].every((l) => y.verdicts?.[l]))) throw new Error("incomplete"); return x; }); } catch (e) { if (/budget/.test(e)) throw e; console.log("left out:", e.message); return; }
    part.forEach((o, i) => { o.judge = Object.fromEntries(orders[i].map((w, k) => [w, got[i].verdicts["ABCDE"[k]]])); });
  });
  for (const w of WHO) { const v = P.filter((o) => o.judge).map((o) => o.judge[w]); console.log(`judge ${w}: ${v.length}, critical ${v.filter((x) => x === "critical").length}, major ${v.filter((x) => x === "major").length}, minor ${v.filter((x) => x === "minor").length}`); }
} catch (e) { console.log("STOPPED:", e.message); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(P)); console.log(`spent ${spent.toFixed(3)} $ of ${LIMIT} $`); }
