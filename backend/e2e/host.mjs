// Acts as the host phone: joins the session and uploads audio chunks.
// usage: node host.mjs <baseURL> <session> <wavfile> [chunks] [gapMs]
import fs from "node:fs";
const [base = "http://127.0.0.1:8787", sessionArg = "ci", file = "chunk.wav", count = "3", gap = "1500", delay = "0"] = process.argv.slice(2);
// "@lat,lon" instead of a session id: find or open the session at that place.
let session = sessionArg;
if (sessionArg.startsWith("@")) {
  const [lat, lon] = sessionArg.slice(1).split(",").map(Number);
  const r = await fetch(`${base}/v1/locate`, { method: "POST", headers: { "x-device-id": "ci-host" }, body: JSON.stringify({ lat, lon, create: true, place: process.env.PLACE ?? "", mosque: !!process.env.PLACE }) });
  session = (await r.json()).session;
  console.log("session at", lat, lon, "=", session);
}
// Several files can be given comma-separated; they are sent in turn.
const B = `${base}/v1/session/${session}`;
function synthWav(seconds = 11, rate = 16000) {
  const n = seconds * rate, buf = Buffer.alloc(44 + n * 2);
  buf.write("RIFF", 0); buf.writeUInt32LE(36 + n * 2, 4); buf.write("WAVEfmt ", 8);
  buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(1, 22);
  buf.writeUInt32LE(rate, 24); buf.writeUInt32LE(rate * 2, 28); buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34);
  buf.write("data", 36); buf.writeUInt32LE(n * 2, 40);
  for (let i = 0; i < n; i++) buf.writeInt16LE(Math.round(8000 * Math.sin(i * 0.12)), 44 + i * 2);
  return buf;
}
const files = file === "synth" ? null : file.split(",");
const wavAt = (i) => (files ? fs.readFileSync(files[i % files.length]) : synthWav());
const ws = new WebSocket(`${B.replace(/^http/, "ws")}/ws?token=dev&device=ci-host&lang=en&canHost=1`);
let role = null;
ws.onmessage = (e) => {
  const m = JSON.parse(e.data);
  if (m.type === "role") role = m.role;
  if (m.type === "segments") for (const s of m.segments) console.log(`  ${s.isQuran ? "[QURAN] " : ""}${s.arabic}\n    -> ${s.english}`);
  if (m.type === "pending" && m.arabic) console.log("  (pending)", m.arabic);
};
await new Promise((r) => (ws.onopen = r));
await new Promise((r) => setTimeout(r, 800));
console.log("host role:", role);
if (Number(delay)) await new Promise((r) => setTimeout(r, Number(delay)));
for (let i = 0; i < Number(count); i++) {
  const headers = { "x-app-token": "dev", "x-device-id": "ci-host" };
  // TEST=1: behave like the app's test run (sends its own measurements).
  if (process.env.TEST) headers["x-test-trace"] = JSON.stringify({ seq: i + 1, sec: 15, level: 0.4, queuedMs: 120, net: "wifi", battery: 0.8, charging: true, thermal: 0 });
  const res = await fetch(`${B}/audio`, { method: "POST", headers, body: wavAt(i) });
  const t0 = Date.now();
  const out = await res.json().catch(() => ({}));
  console.log("chunk", i, res.status, `${Date.now() - t0}ms`, "transcript:", out.text ?? JSON.stringify(out));
  await new Promise((r) => setTimeout(r, Number(gap)));
}
const end = await fetch(`${B}/end`, { method: "POST", headers: { "x-app-token": "dev", "x-device-id": "ci-host" } });
console.log("end", end.status);
setTimeout(() => process.exit(0), 1500);
