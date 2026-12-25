// The server's real translation on the passages of ab_local.py (no judge).
//   node --experimental-strip-types luna46.mjs in.json out.json     stops at LAB_BUDGET_USD
import fs from "node:fs";
import { translate, translateBatch, newMeter } from "../src/providers.ts";
const LIMIT = Number(process.env.LAB_BUDGET_USD || 0.1), [input, output] = process.argv.slice(2); let spent = 0;
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: process.env.OPENAI_API_KEY, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const run = async (job) => { for (let i = 0; ; i++) { if (spent >= LIMIT) throw new Error("budget reached"); const m = newMeter(); try { return await job(m); } catch (e) { if (i > 2) throw e; await new Promise((r) => setTimeout(r, 3000)); } finally { spent += m.usd; } } };
const all = JSON.parse(fs.readFileSync(input, "utf8")), days = [...new Set(all.map((o) => o.id.split("#")[0]))];
try {
  await Promise.all(days.map(async (d) => {
    const before = [];
    for (const o of all.filter((x) => x.id.startsWith(d))) {
      const t = Date.now(), r = await run((m) => translate(env, { pending: o.ar, context: before.slice(-3), target: "en", flush: true, source: "ar" }, m));
      before.push(...r.segments.map((s) => ({ arabic: s.arabic, english: s.english })));
      o.luna = (await run((m) => translateBatch(env, r.segments, "de", m))).join(" "); o.luna_en = r.segments.map((s) => s.english).join(" "); o.ms = Date.now() - t;
    }
  }));
} finally { fs.writeFileSync(output, JSON.stringify(all)); console.log(`${all.filter((o) => o.luna).length} passages, ${spent.toFixed(4)} $`); }
