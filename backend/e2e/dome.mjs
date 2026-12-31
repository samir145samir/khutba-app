// Makes a clean recording sound like a huge dome far from the loudspeaker:
// only echo, three seconds long. Many words are still found then, many of
// them wrong. (With five seconds hardly any word comes out: no wrong text, but
// no warning either, because Arabic recitation in a Turkish khutbah looks the same.)
//   node dome.mjs in.wav out.wav      (16 kHz, mono, 16 bit)
import fs from "node:fs";

export function dome(wav) {
  const at = wav.indexOf("data", 12) + 8, n = (wav.length - at) >> 1, out = new Float64Array(n);
  const RATE = 16000, ECHO = Number(process.env.ECHO ?? 3);
  // Combs of different length, each quieter by 60 dB after ECHO seconds.
  for (const d of [1687, 1601, 2053, 2251, 1423, 1777]) {
    const line = new Float64Array(d), keep = 10 ** ((-3 * d) / (ECHO * RATE));
    for (let i = 0; i < n; i++) { const y = line[i % d]; out[i] += y; line[i % d] = wav.readInt16LE(at + i * 2) + y * keep; }
  }
  for (const d of [347, 113, 37]) {
    const line = new Float64Array(d);
    for (let i = 0; i < n; i++) { const y = line[i % d], x = out[i] + 0.7 * y; line[i % d] = x; out[i] = y - 0.7 * x; }
  }
  const loud = out.reduce((m, x) => Math.max(m, Math.abs(x)), 1), done = Buffer.from(wav);
  for (let i = 0; i < n; i++) done.writeInt16LE(Math.round((out[i] / loud) * 26000), at + i * 2);
  return done;
}

if (process.argv[1]?.endsWith("dome.mjs")) fs.writeFileSync(process.argv[3], dome(fs.readFileSync(process.argv[2])));
