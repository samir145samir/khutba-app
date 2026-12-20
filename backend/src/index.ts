/**
 * Khutba Live backend (Cloudflare Worker).
 * Holds the provider API keys so the app never contains them.
 *
 *   POST /v1/transcribe   body: audio/wav (16 kHz mono)   -> { text }
 *   POST /v1/translate    body: TranslateRequest (JSON)    -> TranslateResponse
 *
 * Speech and translation providers are any OpenAI-compatible API (Groq by
 * default), so they can be swapped with settings only.
 */

export interface Env {
  APP_TOKEN: string;
  STT_API_KEY: string;
  STT_BASE_URL?: string; // default Groq
  STT_MODEL?: string; // default whisper-large-v3-turbo
  TRANSLATE_API_KEY: string;
  TRANSLATE_BASE_URL?: string; // default Groq
  TRANSLATE_MODEL?: string;
  RATE_LIMITER?: { limit(opts: { key: string }): Promise<{ success: boolean }> };
}

export interface ContextPair { arabic: string; english: string }
export interface TranslateRequest { pending: string; context: ContextPair[]; target: string; flush: boolean }
export interface Segment { arabic: string; english: string; isQuran: boolean }
export interface TranslateResponse { segments: Segment[]; remainder: string }

const GROQ = "https://api.groq.com/openai/v1";

/** Biases the recognizer toward khutbah vocabulary and punctuated output. */
export const WHISPER_PROMPT =
  "خطبة الجمعة. إن الحمد لله نحمده ونستعينه ونستغفره، ونعوذ بالله من شرور أنفسنا. " +
  "وأشهد أن لا إله إلا الله وأشهد أن محمدا عبده ورسوله صلى الله عليه وسلم. " +
  "أما بعد، فاتقوا الله عباد الله. قال الله تعالى: يا أيها الذين آمنوا اتقوا الله حق تقاته.";

const LANGUAGE_NAMES: Record<string, string> = { en: "English", de: "German", fr: "French", tr: "Turkish", ur: "Urdu" };

export function systemPrompt(target: string): string {
  const lang = LANGUAGE_NAMES[target] ?? "English";
  return `You translate a live Arabic Friday sermon (khutbah) into ${lang} for the congregation, sentence by sentence.

Input (JSON): "pending" is newly transcribed Arabic from speech recognition. It can contain recognition errors and has little punctuation. "context" holds the last translated sentences. "flush" says whether to finish everything now.

Do this:
1. Split "pending" into complete sentences or complete thoughts. Translate only complete ones. Return the trailing unfinished words unchanged in "remainder". If "flush" is true, translate everything and return an empty "remainder".
2. Translate faithfully into natural, fluent ${lang} that ordinary listeners understand. Do not add commentary, explanations or anything the imam did not say. Use the context to fix obvious recognition errors and to keep the flow.
3. Islamic terms: write "Allah" (never "God"). Keep well-known terms in transliteration with a short meaning in brackets the first time they appear, e.g. "taqwa (God-consciousness)", "dunya (this world)", "akhirah (the Hereafter)", "sunnah", "jannah (Paradise)". After the Prophet's name or "the Messenger of Allah" write "ﷺ" for صلى الله عليه وسلم. Translate "أما بعد" as "To proceed:". Use common English spellings for names of prophets and companions.
4. Quran: when the imam recites Quran verses, put the recited verses in their own segment with "isQuran": true ("arabic" = the recited words, "english" = your translation). An introduction such as "قال الله تعالى" stays in the preceding speech segment. Hadith and supplications are not Quran.
5. "arabic" of each segment must be the exact Arabic span you translated, copied from "pending" (you may fix obvious recognition errors).

Reply with JSON only:
{"segments":[{"arabic":"...","english":"...","isQuran":false}],"remainder":"..."}`;
}

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8" } });
}

export async function transcribe(env: Env, wav: ArrayBuffer): Promise<string> {
  const form = new FormData();
  form.append("file", new Blob([wav], { type: "audio/wav" }), "chunk.wav");
  form.append("model", env.STT_MODEL ?? "whisper-large-v3-turbo");
  form.append("language", "ar");
  form.append("temperature", "0");
  form.append("response_format", "json");
  form.append("prompt", WHISPER_PROMPT);
  const res = await fetch(`${env.STT_BASE_URL ?? GROQ}/audio/transcriptions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.STT_API_KEY}` },
    body: form,
  });
  if (!res.ok) throw new Error(`stt ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as { text?: string };
  return cleanTranscript(out.text ?? "");
}

/** Whisper sometimes repeats its prompt or loops on silence; drop that. */
export function cleanTranscript(text: string): string {
  let t = text.trim();
  if (t && WHISPER_PROMPT.includes(t)) return "";
  // Collapse a phrase repeated 3+ times in a row (a known Whisper failure).
  t = t.replace(/(.{6,}?)(?:\s*\1){2,}/gu, "$1");
  return t;
}

export function parseTranslation(raw: string, req: TranslateRequest): TranslateResponse {
  let obj: any;
  try {
    const start = raw.indexOf("{");
    const end = raw.lastIndexOf("}");
    obj = JSON.parse(raw.slice(start, end + 1));
  } catch {
    throw new Error("translation was not valid JSON");
  }
  const segments: Segment[] = Array.isArray(obj?.segments)
    ? obj.segments
        .filter((s: any) => typeof s?.english === "string" && typeof s?.arabic === "string")
        .map((s: any) => ({ arabic: s.arabic.trim(), english: s.english.trim(), isQuran: s.isQuran === true }))
        .filter((s: Segment) => s.arabic.length > 0)
    : [];
  const remainder = req.flush ? "" : typeof obj?.remainder === "string" ? obj.remainder.trim() : "";
  return { segments, remainder };
}

export async function translate(env: Env, req: TranslateRequest): Promise<TranslateResponse> {
  const model = env.TRANSLATE_MODEL ?? "openai/gpt-oss-120b";
  const body: Record<string, unknown> = {
    model,
    temperature: 0.2,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: systemPrompt(req.target) },
      { role: "user", content: JSON.stringify({ context: req.context.slice(-3), pending: req.pending, flush: req.flush }) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  const res = await fetch(`${env.TRANSLATE_BASE_URL ?? GROQ}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.TRANSLATE_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`translate ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as { choices?: { message?: { content?: string } }[] };
  return parseTranslation(out.choices?.[0]?.message?.content ?? "", req);
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health") return json({ ok: true });
    if (request.method !== "POST") return json({ error: "not found" }, 404);
    if (!env.APP_TOKEN || request.headers.get("x-app-token") !== env.APP_TOKEN) {
      return json({ error: "unauthorized" }, 401);
    }
    const device = request.headers.get("x-device-id") ?? "unknown";
    if (env.RATE_LIMITER) {
      const { success } = await env.RATE_LIMITER.limit({ key: device });
      if (!success) return json({ error: "rate limited" }, 429);
    }
    try {
      if (url.pathname === "/v1/transcribe") {
        const wav = await request.arrayBuffer();
        if (wav.byteLength > 2_000_000) return json({ error: "audio too long" }, 413);
        return json({ text: await transcribe(env, wav) });
      }
      if (url.pathname === "/v1/translate") {
        const req = (await request.json()) as TranslateRequest;
        if (typeof req?.pending !== "string" || req.pending.length > 4000) return json({ error: "bad request" }, 400);
        req.context = Array.isArray(req.context) ? req.context : [];
        req.target = req.target || "en";
        return json(await translate(env, req));
      }
      return json({ error: "not found" }, 404);
    } catch (e) {
      return json({ error: String((e as Error).message ?? e) }, 502);
    }
  },
};
