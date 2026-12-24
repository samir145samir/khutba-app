// Audio lab, part 3: the server's real translation against translators that
// run on a phone, on the same sentences, into German. A stronger model judges
// without knowing who wrote what (new random order for every sentence).
//   node --experimental-strip-types compare.mjs in.json out.json     stops at LAB_BUDGET_USD
import fs from "node:fs";
import { translate, translateBatch, newMeter } from "../src/providers.ts";

const key = process.env.OPENAI_API_KEY, LIMIT = Number(process.env.LAB_BUDGET_USD || 1), JUDGE = "gpt-6.2-sol"; let spent = 0;
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: key, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const budget = () => { if (spent >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`); };
const metered = async (job) => { budget(); const m = newMeter(); try { return await job(m); } finally { spent += m.usd; } };
const again = async (job) => { for (let i = 0; ; i++) try { return await job(); } catch (e) { if (i > 2 || /budget/.test(e)) throw e; await new Promise((r) => setTimeout(r, 3000)); } };

const [input, output] = process.argv.slice(2), sermons = JSON.parse(fs.readFileSync(input, "utf8")), WHO = ["server", "hy3", "hy3s"];
const RULES = `You check German translations of a Friday sermon for a mosque. You get the ORIGINAL Arabic text of the sermon (the imam read it out, sometimes adding words), the OFFICIAL English translation, and ITEMS. Each item has "heard" (Arabic from speech recognition, may contain mistakes) and several German translations of it, labelled with letters. The letters mean nothing and change from item to item.
Judge what a listener who knows no Arabic would understand. Other wording than the official translation is fine. Do not count style. An item may begin or end in the middle of a sentence; that is no error. Judge every translation on its own and all by the same measure:
- "critical": says something false about Allah, the Prophet, the religion or its rulings, reverses the meaning, or invents content the imam did not say.
- "major": an important part of the meaning is wrong or lost.
- "minor": small inaccuracy or clumsy German, the message still arrives.
- "none": right.
"cause": "heard" if the Arabic was already recognized wrongly, otherwise "translated".
Reply with JSON only: {"items":[{"n":1,"verdicts":{"A":{"severity":"none"},"B":{"severity":"major","cause":"translated","why":"short"},"C":{"severity":"minor","cause":"translated","why":"short"}}}]}`;

async function judge(s, pass) {
  const en = s.en.join("\n"), total = s.ref.split(/\s+/).length;
  const ORIGINAL = s.ref.split(/\s+/).slice(0, s.words + 40).join(" "), OFFICIAL = en.slice(0, Math.round(en.length * Math.min(1, (s.words + 90) / total)));
  for (let i = 0; i < s.units.length; i += 6) {
    const orders = [], ITEMS = s.units.slice(i, i + 6).map((heard, j) => {
      const o = [...WHO].map((w) => [Math.random(), w]).sort((a, b) => a[0] - b[0]).map((x) => x[1]); orders.push(o);
      return { n: j + 1, heard, ...Object.fromEntries(o.map((w, k) => ["ABC"[k], s[w][i + j]])) };
    });
    const got = await again(async () => {
      budget();
      const r = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", signal: AbortSignal.timeout(240_000), headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
        body: JSON.stringify({ model: JUDGE, store: false, reasoning_effort: "low", response_format: { type: "json_object" }, messages: [{ role: "system", content: RULES }, { role: "user", content: JSON.stringify({ ORIGINAL, OFFICIAL, ITEMS }) }] }) });
      if (!r.ok) throw new Error(`judge ${r.status}: ${(await r.text()).slice(0, 200)}`);
      const o = await r.json(); spent += (o.usage.prompt_tokens * 2 + o.usage.completion_tokens * 10) / 1e6;
      const items = JSON.parse(o.choices[0].message.content).items;
      if (items.length !== ITEMS.length || items.some((x) => "ABC".split("").some((l) => !x.verdicts?.[l]?.severity))) throw new Error("incomplete verdict");
      return items;
    });
    got.forEach((x, j) => orders[j].forEach((w, k) => { ((s.verdicts ??= {})[w] ??= [])[pass] ??= []; s.verdicts[w][pass][i + j] = x.verdicts["ABC"[k]]; }));
  }
}

const count = (w, pass, ok) => sermons.reduce((a, s) => a + (s.verdicts?.[w]?.[pass]?.filter(ok).length ?? 0), 0);
try {
  await Promise.all(sermons.map(async (s) => {
    const before = []; s.server = [];
    for (const u of s.units) {
      const r = await again(() => metered((m) => translate(env, { pending: u, context: before.slice(-3), target: "en", flush: true, source: "ar" }, m)));
      before.push(...r.segments); s.server.push((await again(() => metered((m) => translateBatch(env, r.segments, "de", m)))).join(" "));
    }
  }));
  console.log(`server done, ${sermons.reduce((a, s) => a + s.units.length, 0)} sentences, spent ${spent.toFixed(3)} $`);
  for (const pass of [0, 1]) {
    await Promise.all(sermons.map((s) => judge(s, pass)));
    for (const w of WHO) console.log(`pass ${pass + 1} ${w}: judged ${count(w, pass, () => true)}, critical ${count(w, pass, (v) => v.severity === "critical")}, major ${count(w, pass, (v) => v.severity === "major")}, minor ${count(w, pass, (v) => v.severity === "minor")}, misheard ${count(w, pass, (v) => /critical|major/.test(v.severity) && v.cause === "heard")}`);
  }
} catch (e) { console.log("STOPPED:", e.message); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(sermons)); console.log(`spent ${spent.toFixed(3)} $ of ${LIMIT} $`); }
