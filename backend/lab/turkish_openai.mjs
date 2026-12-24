// Audio lab, part 5: Turkish sermons in simulated rooms through the speech
// recognition the server uses. Pieces cut and echoed by turkish_run.py.
//   node turkish_openai.mjs in.json out.json
import fs from "node:fs";
const key = process.env.OPENAI_API_KEY, LIMIT = Number(process.env.LAB_BUDGET_USD || 0.5), [input, output] = process.argv.slice(2);
const list = JSON.parse(fs.readFileSync(input, "utf8")), queue = [...list]; let spent = 0, failed = 0;
async function hear(o) {
  for (let i = 0; i < 3; i++) {
    const cost = (o.sec / 60) * 0.0045; if (spent + cost > LIMIT) return null; spent += cost;
    const f = new FormData(); f.append("file", new Blob([Buffer.from(o.ogg, "base64")], { type: "audio/ogg" }), "a.ogg");
    f.append("model", "gpt-transcribe"); f.append("language", o.lang); f.append("response_format", "json");
    try {
      const r = await fetch("https://api.openai.com/v1/audio/transcriptions", { method: "POST", headers: { authorization: `Bearer ${key}` }, body: f, signal: AbortSignal.timeout(60_000) });
      if (r.ok) return (await r.json()).text;
      console.log(r.status, (await r.text()).slice(0, 150)); if (r.status < 429) { spent -= cost; if (++failed > 5) throw new Error("stop"); return null; }
    } catch (e) { if (e.message === "stop") throw e; console.log(e.name); }
    await new Promise((x) => setTimeout(x, 4000));
  }
  return null;
}
try { await Promise.all(Array.from({ length: 6 }, async () => { for (let o; (o = queue.shift()); ) o.text = await hear(o); })); }
finally { fs.writeFileSync(output, JSON.stringify(list.map(({ ogg, ...o }) => o))); console.log(`${list.filter((o) => o.text != null).length} of ${list.length}, about ${spent.toFixed(3)} $`); }
