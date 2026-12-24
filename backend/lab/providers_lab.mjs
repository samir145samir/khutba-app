// Audio lab, part 6: other speech and translation providers on the same pieces.
//   node --experimental-strip-types providers_lab.mjs check
//   ... hear in.json out.json        pieces [{id, lang, sec, ogg}]  -> texts per provider
//   ... translate in.json out.json   talks  [{id, lang, units}]     -> German per translator
// Every provider has its own limit in dollars (LAB_BUDGET_USD). Nothing heard or translated is printed.
import fs from "node:fs";
const K = process.env, LIMIT = Number(K.LAB_BUDGET_USD || 1), [mode, input, output] = process.argv.slice(2);
const BASE = (name, url) => K[`BASE_${name}`] || url; // tests use a stand-in server
const M = BASE("MISTRAL", "https://api.mistral.ai"), G = BASE("GLADIA", "https://api.gladia.io"), S = BASE("SPEECHMATICS", "https://eu1.asr.api.speechmatics.com"), B = BASE("BERGET", "https://api.berget.ai"), O = BASE("OPENAI", "https://api.openai.com");
const wait = (s) => new Promise((r) => setTimeout(r, s * 1000 * Number(K.LAB_SPEED || 1)));
const bearer = (k) => ({ authorization: `Bearer ${k}` }), blob = (o) => new Blob([Buffer.from(o.ogg, "base64")], { type: "audio/ogg" });
class Stop extends Error {}
async function call(url, init, json = true) {
  for (let i = 0; ; i++) {
    let r; try { r = await fetch(url, { ...init, signal: AbortSignal.timeout(90_000) }); } catch (e) { if (i > 3) throw e; await wait(5); continue; }
    if (r.ok) return json ? r.json() : r.text();
    const t = (await r.text()).slice(0, 160).replace(/\s+/g, " ");
    if ([401, 402, 403].includes(r.status)) throw new Stop(`${r.status} ${t}`);
    if ((r.status !== 429 && r.status < 500) || i > 6) throw new Error(`${r.status} ${t}`);
    await wait(Math.min(60, 4 * 2 ** i));
  }
}
const form = (o, fields) => { const f = new FormData(); f.append("file", blob(o), "a.ogg"); for (const [k, v] of Object.entries(fields)) f.append(k, v); return f; };
async function done(ask) { for (let i = 0; i < 90; i++) { await wait(2); const r = await ask(); if (r) return r; } throw new Error("took too long"); }
const HEAR = {
  openai: { key: "OPENAI_API_KEY", usd: 0.0045, n: 6, run: async (o, k) => (await call(`${O}/v1/audio/transcriptions`, { method: "POST", headers: bearer(k), body: form(o, { model: "gpt-transcribe", language: o.lang, response_format: "json" }) })).text },
  voxtral_small: { key: "MISTRAL_API_KEY", usd: 0.004, n: 2, run: (o, k) => voxtral(o, k, "voxtral-small-transcribe-3-1") },
  voxtral_mini: { key: "MISTRAL_API_KEY", usd: 0.0035, n: 2, run: (o, k) => voxtral(o, k, "voxtral-mini-transcribe-3-1") },
  gladia: { key: "GLADIA_API_KEY", usd: 0.007, n: 3, run: async (o, k) => {
    const h = { "x-gladia-key": k }, f = new FormData(); f.append("audio", blob(o), "a.ogg");
    const up = await call(`${G}/v2/upload`, { method: "POST", headers: h, body: f });
    const j = await call(`${G}/v2/pre-recorded`, { method: "POST", headers: { ...h, "content-type": "application/json" }, body: JSON.stringify({ audio_url: up.audio_url, model: "solaria-1", language_config: { languages: [o.lang], code_switching: false } }) });
    const t = await done(async () => { const r = await call(`${G}/v2/pre-recorded/${j.id}`, { headers: h }); if (r.status === "error") throw new Error("job failed"); return r.status === "done" && { t: r.result?.transcription?.full_transcript ?? "" }; });
    await call(`${G}/v2/pre-recorded/${j.id}`, { method: "DELETE", headers: h }, false).catch(() => {}); return t.t;
  } },
  speechmatics: { key: "SPEECHMATICS_API_KEY", usd: 0.0067, n: 4, run: async (o, k) => {
    const f = new FormData(); f.append("data_file", blob(o), "a.ogg"); f.append("config", JSON.stringify({ type: "transcription", transcription_config: { language: o.lang, model: "enhanced" } }));
    const j = await call(`${S}/v2/jobs/`, { method: "POST", headers: bearer(k), body: f });
    await done(async () => { const s = (await call(`${S}/v2/jobs/${j.id}`, { headers: bearer(k) })).job.status; if (s === "rejected") throw new Error("job rejected"); return s === "done"; });
    const t = await call(`${S}/v2/jobs/${j.id}/transcript?format=txt`, { headers: bearer(k) }, false);
    await call(`${S}/v2/jobs/${j.id}`, { method: "DELETE", headers: bearer(k) }, false).catch(() => {}); return t.trim();
  } },
};
const voxtral = async (o, k, model) => (await call(`${M}/v1/audio/transcriptions`, { method: "POST", headers: bearer(k), body: form(o, { model, language: o.lang }) })).text;

async function check() {
  const T = { OPENAI_API_KEY: [`${O}/v1/models`, bearer], MISTRAL_API_KEY: [`${M}/v1/models`, bearer], GLADIA_API_KEY: [`${G}/v2/pre-recorded?limit=1`, (k) => ({ "x-gladia-key": k })], SPEECHMATICS_API_KEY: [`${S}/v2/jobs/`, bearer], BERGET_API_KEY: [`${B}/v1/models`, bearer] };
  for (const [name, [url, head]] of Object.entries(T)) {
    if (!K[name]) { console.log(`${name}: missing`); continue; }
    const r = await fetch(url, { headers: head(K[name].trim()), signal: AbortSignal.timeout(30_000) }).catch((e) => ({ status: e.name })); console.log(`${name}: ${r.ok ? "works" : `answer ${r.status}`}`);
    if (r.ok && /MISTRAL|BERGET/.test(name)) console.log("   models:", ((await r.json()).data ?? []).map((m) => m.id).filter((x) => /voxtral|gemma/i.test(x)).join(", "));
  }
}
async function hear() {
  const L = JSON.parse(fs.readFileSync(input, "utf8")), out = {};
  const who = Object.entries(HEAR).filter(([n, p]) => K[p.key] && (!K.LAB_WHO || K.LAB_WHO.split(",").includes(n)));
  await Promise.all(who.map(async ([name, p]) => {
    const q = [...L], res = (out[name] = {}); let spent = 0, bad = 0, stop = null, first = null;
    await Promise.all(Array.from({ length: p.n }, async () => { for (let o; !stop && (o = q.shift()); ) {
      const c = (o.sec / 60) * p.usd; if (spent + c > LIMIT) { stop = "budget"; break; } spent += c;
      try { res[o.id] = await p.run(o, K[p.key].trim()); } catch (e) { first ??= e.message; if (e instanceof Stop || ++bad > 15) stop = e.message; }
    } }));
    console.log(`${name}: ${Object.keys(res).length} of ${L.length}, about ${spent.toFixed(2)} $${stop ? `, STOPPED: ${stop}` : ""}${first ? `, first problem: ${first}` : ""}`);
    fs.writeFileSync(output, JSON.stringify(out));
  }));
}
async function translate() {
  const { translate, translateBatch, newMeter } = await import("../src/providers.ts");
  const L = JSON.parse(fs.readFileSync(input, "utf8")), out = {};
  const W = { luna: { key: "OPENAI_API_KEY", n: 6, env: { TRANSLATE_EFFORT: "none", TRANSLATE_BASE_URL: `${O}/v1`, TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 } },
    mistral_small: { key: "MISTRAL_API_KEY", n: 2, env: { TRANSLATE_BASE_URL: `${M}/v1`, TRANSLATE_MODEL: "mistral-small-latest", PRICE_IN: 0.15, PRICE_CACHED: 0.015, PRICE_OUT: 0.6 } },
    mistral_large: { key: "MISTRAL_API_KEY", n: 1, env: { TRANSLATE_BASE_URL: `${M}/v1`, TRANSLATE_MODEL: "mistral-large-latest", PRICE_IN: 1.36, PRICE_CACHED: 0.14, PRICE_OUT: 4.18 } },
    gemma: { key: "BERGET_API_KEY", n: 1, env: { TRANSLATE_BASE_URL: `${B}/v1`, TRANSLATE_MODEL: "google/gemma-4-31B-it", PRICE_IN: 0.28, PRICE_CACHED: 0.28, PRICE_OUT: 0.56 } } };
  await Promise.all(Object.entries(W).filter(([, w]) => K[w.key]).map(async ([name, w]) => {
    const q = [...L], env = { ...w.env, TRANSLATE_API_KEY: K[w.key].trim() }, m = newMeter(); out[name] = {}; let first = null, bad = 0;
    const again = async (job) => { for (let i = 0; ; i++) { if (m.usd > LIMIT) throw new Stop("budget"); try { return await job(); } catch (e) { first ??= String(e.message).slice(0, 160); if (i > 5) throw e; await wait(8 * (i + 1)); } } };
    await Promise.all(Array.from({ length: w.n }, async () => { for (let t; bad < 5 && (t = q.shift()); ) try {
      const before = [], de = [];
      for (const u of t.units) { const r = await again(() => translate(env, { pending: u, context: before.slice(-3), target: "en", flush: true, source: t.lang }, m)); before.push(...r.segments); de.push((await again(() => translateBatch(env, r.segments, "de", m))).join(" ")); }
      out[name][t.id] = de; fs.writeFileSync(output, JSON.stringify(out));
    } catch (e) { bad++; if (e instanceof Stop) break; } }));
    console.log(`${name}: ${Object.keys(out[name]).length} of ${L.length} talks, about ${m.usd.toFixed(2)} $${first ? `, first problem: ${first}` : ""}`);
  }));
  fs.writeFileSync(output, JSON.stringify(out));
}
await { check, hear, translate }[mode]();
