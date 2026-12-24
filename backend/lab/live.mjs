// Plays a folder of WAV chunks (from lab.py's chunks) to the live server like
// a recording phone, with one German reader, and measures the delay.
//   node lab/live.mjs FOLDER [sentences to print]        costs about 0.01 $ per minute
import fs from "node:fs";
import { ProxyAgent, WebSocket, fetch, setGlobalDispatcher } from "undici";
const proxy = process.env.HTTPS_PROXY || process.env.https_proxy, dispatcher = proxy ? new ProxyAgent({ uri: proxy }) : undefined;
if (dispatcher) setGlobalDispatcher(dispatcher);
const [dir, show = "8"] = process.argv.slice(2), sid = `lab-${Date.now()}`, B = `https://openkhutbah.com/v1/session/${sid}`;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const join = (id, lang, host) => new Promise((ok, no) => {
  const w = new WebSocket(`${B.replace("https", "wss")}/ws?device=${id}&lang=${lang}&canHost=${host ? 1 : 0}&stats=0`, { dispatcher });
  w.segs = []; w.onopen = () => ok(w); w.onerror = () => no(new Error("no connection"));
  w.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "segments") w.segs.push(...m.segments); if (m.type === "sound" && id === "lab-host") console.log("sound:", m.ok ? "good again" : "too poor"); };
});
const host = await join("lab-host", "en", true), german = await join("lab-de", "de", false), ms = []; let stopped = 0;
await sleep(800);
for (const f of fs.readdirSync(dir).sort()) {
  // name.txt: what a phone wrote itself, name.wav: sound for the server.
  const text = f.endsWith(".txt"), raw = fs.readFileSync(`${dir}/${f}`), t = Date.now();
  const r = await fetch(`${B}/${text ? "text" : "audio"}`, { method: "POST", headers: { "x-device-id": "lab-host", "x-chunk-id": sid + f, ...(text && { "content-type": "application/json" }) }, body: text ? JSON.stringify({ text: String(raw), sec: 12, poor: false }) : raw }), o = await r.json();
  ms.push(Date.now() - t); if (o.badSound) stopped++; if (r.status !== 200) console.log(f, r.status, o.error);
  await sleep(Math.max(0, 4000 - (Date.now() - t)));
}
host.send('{"type":"canHost","value":false}'); await sleep(8000);
ms.sort((a, b) => a - b);
console.log(`chunks ${ms.length}, answer after ${ms[ms.length >> 1]} ms (median), slowest ${ms.at(-1)} ms, not translated ${stopped}, sentences ${host.segs.length} English, ${german.segs.length} German`);
for (const s of german.segs.slice(0, Number(show))) console.log((s.isQuran ? "[Quran] " : "") + s.english);
process.exit(0);
