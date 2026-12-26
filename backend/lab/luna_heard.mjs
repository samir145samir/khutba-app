// Audio lab: the server's real translation (one request for English and German)
// on text that the phone's own speech model wrote down in a hall.
//   node --experimental-strip-types luna_heard.mjs in.json out.json     stops at LAB_BUDGET_USD
// in.json: [{id, units: [text], chunks: [{text, end}]}]
//   units:  every piece by itself, as the phone models got it
//   chunks: pieces as they arrive, put together by the rules of session.ts
// Nothing heard or translated is printed.
import fs from "node:fs";
import { translate, newMeter } from "../src/providers.ts";

const LIMIT = Number(process.env.LAB_BUDGET_USD || 0.2), [input, output] = process.argv.slice(2); let spent = 0;
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: process.env.OPENAI_API_KEY, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const sermons = JSON.parse(fs.readFileSync(input, "utf8"));

async function ask(pending, before, flush) {
  for (let i = 0; ; i++) {
    if (spent >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`);
    const m = newMeter();
    try { return await translate(env, { pending, context: before.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english })), target: "en", also: "de", flush, source: "ar" }, m); }
    catch (e) { if (i > 2) throw e; await new Promise((r) => setTimeout(r, 3000)); }
    finally { spent += m.usd; }
  }
}
async function pieces(s) {
  const before = []; s.piece = [];
  for (const u of s.units) { const r = await ask(u, before, true); before.push(...r.segments); s.piece.push(r.segments); }
}
async function live(s) {
  let pending = "", since = 0; s.live = [];
  const step = async (final, now) => {
    if (!pending) return;
    const flush = final || now - since > 30 || pending.length > 600, r = await ask(pending, s.live, flush);
    if (!r.segments.length && !flush) return;
    s.live.push(...r.segments); pending = flush ? "" : r.remainder; since = pending ? now : 0;
  };
  for (const c of s.chunks) { if (!c.text) continue; pending = pending ? `${pending} ${c.text}` : c.text; since ||= c.end; await step(false, c.end); }
  await step(true, 1e9);
}
try { await Promise.all(sermons.flatMap((s) => [pieces(s), live(s)])); console.log("done:", sermons.map((s) => `${s.piece.length}/${s.units.length} pieces, ${s.live.length} live`).join("; ")); }
catch (e) { console.log("STOPPED:", String(e.message).slice(0, 120)); process.exitCode = 1; }
finally { fs.writeFileSync(output, JSON.stringify(sermons)); console.log(`spent ${spent.toFixed(4)} $ of ${LIMIT} $`); }
