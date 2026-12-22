// Which speech and language models do the accounts allow? (free)
const o = await fetch("https://api.openai.com/v1/models", { headers: { authorization: `Bearer ${process.env.OPENAI_API_KEY}` } });
const ids = o.ok ? (await o.json()).data.map((m) => m.id).sort() : [];
console.log("OpenAI", o.status, ids.filter((x) => /transcribe|whisper|^gpt-[5-9]|^o\d|live/.test(x)).join("\n  "));
const cf = (path, init = {}) => fetch(`https://api.cloudflare.com/client/v4/accounts/${process.env.CLOUDFLARE_ACCOUNT_ID}/ai/${path}`, { ...init, headers: { authorization: `Bearer ${process.env.CLOUDFLARE_API_TOKEN}`, "content-type": "application/json" } });
const m = await cf("models/search?task=Automatic%20Speech%20Recognition&per_page=50");
console.log("Cloudflare speech models", m.status, m.ok ? (await m.json()).result.map((x) => x.name).join(", ") : (await m.text()).slice(0, 200));
// One second of silence: may this token run the model at all?
const wav = Buffer.alloc(44 + 32000); wav.write("RIFF", 0); wav.writeUInt32LE(32036, 4); wav.write("WAVEfmt ", 8); wav.writeUInt32LE(16, 16); wav.writeUInt16LE(1, 20); wav.writeUInt16LE(1, 22); wav.writeUInt32LE(16000, 24); wav.writeUInt32LE(32000, 28); wav.writeUInt16LE(2, 32); wav.writeUInt16LE(16, 34); wav.write("data", 36); wav.writeUInt32LE(32000, 40);
const r = await cf("run/@cf/openai/whisper-large-v3-turbo", { method: "POST", body: JSON.stringify({ audio: wav.toString("base64"), language: "ar" }) });
console.log("Cloudflare Whisper", r.status, (await r.text()).slice(0, 300));
