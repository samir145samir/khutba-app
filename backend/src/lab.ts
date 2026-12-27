/**
 * Test bench for comparing providers on real khutbah audio and text, used
 * from the development machine. Locked with a key whose SHA-256 is below
 * (the key itself is not in the repository). Nothing here is used by the app.
 *
 *   POST /v1/lab/stt?engine=openai|cf          body: WAV 16 kHz mono
 *   POST /v1/lab/translate                     {engine, ar, context, target}
 *        engine: "openai" (the live setup) or "cf:<Workers AI model id>"
 */
import { notify } from "./notify";
import { json, transcribe, translate, systemPrompt, parseTranslation, WHISPER_PROMPT, newMeter, type Meter, type Env, type ContextPair } from "./providers";

const LAB_KEY_SHA256 = "e0cb7433926c27e5a38105f5b75494d8973c5a3846fac11a9393f891e3dc84fa";

async function sha256(text: string): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
  return [...d].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function base64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}

export async function labKeyOk(request: Request): Promise<boolean> {
  const k = request.headers.get("x-lab-key");
  return !!k && (await sha256(k)) === LAB_KEY_SHA256;
}

export async function lab(request: Request, env: Env & { AI?: any }, action: string): Promise<Response> {
  if (!(await labKeyOk(request))) return json({ error: "not found" }, 404);
  const url = new URL(request.url);
  const t0 = Date.now();
  // The test bench spends from the same daily budget.
  const dir = env.DIRECTORY?.get(env.DIRECTORY.idFromName("global"));
  const paid = async (m: Meter) => { await dir?.fetch("https://directory/usage", { method: "POST", body: JSON.stringify(m) }); };
  if ((action === "stt" || action === "translate") && dir && !((await (await dir.fetch("https://directory/budget")).json()) as { ok: boolean }).ok) return json({ error: "daily limit reached" }, 503);

  if (action === "stt" && request.method === "POST") {
    const wav = await request.arrayBuffer();
    const engine = url.searchParams.get("engine") ?? "openai";
    try {
      if (engine === "cf") {
        const r = await env.AI.run("@cf/openai/whisper-large-v3-turbo", {
          audio: base64(wav), language: "ar", initial_prompt: WHISPER_PROMPT,
        });
        return json({ text: (r?.text ?? "").trim(), ms: Date.now() - t0 });
      }
      const m = newMeter();
      const text = await transcribe({ ...env, STT_ENGINE: "openai" }, wav, "ar", m);
      await paid(m);
      return json({ text, ms: Date.now() - t0, usd: m.usd });
    } catch (e) { return json({ error: String(e) }, 502); }
  }

  if (action === "translate" && request.method === "POST") {
    const b = (await request.json()) as { engine: string; ar: string; context?: ContextPair[]; target?: string };
    const req = { pending: b.ar, context: b.context ?? [], target: b.target ?? "de", flush: true, source: "ar" };
    try {
      if (b.engine === "openai") {
        const m = newMeter();
        const out = await translate(env, req, m);
        await paid(m);
        return json({ text: out.segments.map((s) => s.english).join(" "), ms: Date.now() - t0, usage: m });
      }
      const model = b.engine.replace(/^cf:/, "");
      const r = await env.AI.run(model, {
        messages: [
          { role: "system", content: systemPrompt(req.target, "ar") },
          { role: "user", content: JSON.stringify({ context: req.context.slice(-3), pending: req.pending, flush: true }) },
        ],
        max_tokens: 2500,
        temperature: 0.2,
        response_format: { type: "json_object" },
      });
      const raw = typeof r?.response === "string" ? r.response
        : r?.response ? JSON.stringify(r.response)
        : r?.choices?.[0]?.message?.content ?? "";
      let out;
      try { out = parseTranslation(raw.replace(/^[\s\S]*?<\/think>/, ""), req); }
      catch { return json({ error: "not JSON", raw: raw.slice(0, 600), ms: Date.now() - t0 }, 200); }
      return json({ text: out.segments.map((s) => s.english).join(" "), ms: Date.now() - t0, usage: r?.usage ?? null, raw: out.segments.length ? undefined : raw.slice(0, 400) });
    } catch (e) { return json({ error: String(e) }, 502); }
  }
  // Which Telegram chat wrote to the bot (to pin it as TELEGRAM_CHAT_ID).
  if (action === "chat" && request.method === "POST") {
    const r = (await (await fetch(`https://api.telegram.org/bot${(env as any).TELEGRAM_BOT_TOKEN}/getUpdates`)).json()) as any;
    const chats = (r?.result ?? []).map((u: any) => u.message?.chat).filter((c: any) => c?.type === "private").map((c: any) => c.id);
    return json({ chats: [...new Set(chats)] });
  }
  // Test message through the owner's configured channel (Telegram or ntfy).
  if (action === "ping" && request.method === "POST") {
    const mem = new Map<string, unknown>();
    const ok = await notify(env, { get: async (k: string) => mem.get(k) as any, put: async (k: string, v: unknown) => { mem.set(k, v); } },
      { key: "ping", title: "Open Khutbah ist verbunden", message: "Ab jetzt bekommst du hier Fehler, Budget-Warnungen, neue Moscheen, Testläufe und abends die Zahlen des Tages. Mit /heute, /woche, /kosten und /stand kannst du selbst nachsehen.", priority: 5, cooldownMin: 0, tags: ["tada"], click: "https://openkhutbah.com/admin" });
    return json({ ok });
  }
  // Sends one push message to a given topic (checks the path to ntfy from the server).
  if (action === "notify" && request.method === "POST") {
    const b = (await request.json()) as { topic: string; title?: string; message?: string };
    const mem = new Map<string, unknown>();
    const ok = await notify({ ...env, NTFY_TOPIC: b.topic } as any, { get: async (k: string) => mem.get(k) as any, put: async (k: string, v: unknown) => { mem.set(k, v); } },
      { key: "lab", title: b.title ?? "Test", message: b.message ?? "Test", priority: 5, cooldownMin: 0 });
    let probe = "";
    if (!ok) {
      try {
        const r = await fetch("https://ntfy.sh/", { method: "POST", headers: { "content-type": "application/json" },
          body: JSON.stringify({ topic: b.topic, title: "probe", message: "probe" }) });
        probe = `${r.status} ${(await r.text()).slice(0, 300)}`;
      } catch (e) { probe = String(e); }
    }
    return json({ ok, probe });
  }
  return json({ error: "not found" }, 404);
}
