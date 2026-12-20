/**
 * Speech recognition and translation through any OpenAI-compatible API
 * (Groq by default), so providers can be swapped with settings only.
 */

export interface Env {
  APP_TOKEN?: string;
  STT_API_KEY: string;
  STT_BASE_URL?: string; // default Groq
  STT_MODEL?: string; // default whisper-large-v3-turbo
  TRANSLATE_API_KEY: string;
  TRANSLATE_BASE_URL?: string; // default Groq
  TRANSLATE_MODEL?: string;
  RATE_LIMITER?: { limit(opts: { key: string }): Promise<{ success: boolean }> };
  SESSIONS?: any;
  DIRECTORY?: any;
}

export interface ContextPair { arabic: string; english: string }
export interface TranslateRequest { pending: string; context: ContextPair[]; target: string; flush: boolean; source?: string }
export interface Segment { arabic: string; english: string; isQuran: boolean }
export interface TranslateResponse { segments: Segment[]; remainder: string }

const GROQ = "https://api.groq.com/openai/v1";

/** Biases the recognizer toward khutbah vocabulary and punctuated output. */
export const WHISPER_PROMPT =
  "خطبة الجمعة. إن الحمد لله نحمده ونستعينه ونستغفره، ونعوذ بالله من شرور أنفسنا. " +
  "وأشهد أن لا إله إلا الله وأشهد أن محمدا عبده ورسوله صلى الله عليه وسلم. " +
  "أما بعد، فاتقوا الله عباد الله. قال الله تعالى: يا أيها الذين آمنوا اتقوا الله حق تقاته.";

export const LANGUAGE_NAMES: Record<string, string> = {
  en: "English", de: "German", tr: "Turkish", ar: "Arabic", fa: "Persian (Dari)", ps: "Pashto", ur: "Urdu",
  bs: "Bosnian", sq: "Albanian", nl: "Dutch", fr: "French", es: "Spanish", it: "Italian", ru: "Russian",
  id: "Indonesian", ms: "Malay", bn: "Bengali", so: "Somali", sw: "Swahili", ha: "Hausa", ku: "Kurdish",
  zh: "Chinese (Simplified)", uz: "Uzbek", az: "Azerbaijani", ta: "Tamil", hi: "Hindi",
};
export const languageName = (code: string) => LANGUAGE_NAMES[code] ?? "English";

export function systemPrompt(target: string, source = "ar"): string {
  const lang = languageName(target);
  const spoken = source === "auto" ? "any language (often Arabic)" : languageName(source);
  return `You translate a live Friday sermon (khutbah) spoken in ${spoken} into ${lang} for the congregation, sentence by sentence. Quran verses and supplications are recited in Arabic even when the sermon is in another language.

Input (JSON): "pending" is newly transcribed speech from speech recognition. It can contain recognition errors and has little punctuation. "context" holds the last translated sentences. "flush" says whether to finish everything now.

Do this:
1. Split "pending" into complete sentences or complete thoughts. Translate only complete ones. Return the trailing unfinished words unchanged in "remainder". If "flush" is true, translate everything and return an empty "remainder".
2. Translate faithfully into natural, fluent ${lang} that ordinary listeners understand. Do not add commentary, explanations or anything the imam did not say. Use the context to fix obvious recognition errors and to keep the flow.
3. The "english" text must not contain any Arabic script. Islamic terms: write "Allah" (never "God"). Keep well-known terms in transliteration with a short meaning in brackets the first time they appear, e.g. "taqwa (God-consciousness)", "dunya (this world)", "akhirah (the Hereafter)", "sunnah", "jannah (Paradise)". After the Prophet's name or "the Messenger of Allah" write "ﷺ" for صلى الله عليه وسلم. Translate "أما بعد" as "To proceed:". Use common English spellings for names of prophets and companions. Write other Arabic words in Latin letters (e.g. "nafs (self)", "darajat (ranks)", "ta'ala" → "the Exalted"), never in Arabic script.
4. Quran: when the imam recites Quran verses, put the recited verses in their own segment with "isQuran": true ("arabic" = the recited words, "english" = your translation). An introduction such as "قال الله تعالى" stays in the preceding speech segment. Hadith and supplications are not Quran.
5. "arabic" of each segment must be the original-language span you translated (whatever language was spoken), copied from "pending". Fix obvious recognition errors. Recognition often garbles recited Quran verses: if a span is clearly a known verse (or the continuation of the verse in the context), write the correct verse text in "arabic", mark it "isQuran": true and translate the correct verse.
6. Never invent content. If a few words are unintelligible, translate what is clear and leave the rest out; do not guess meanings from garbled words.

Reply with JSON only:
{"segments":[{"arabic":"...","english":"...","isQuran":false}],"remainder":"..."}`;
}

export function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8" } });
}

/** Speech-recognition language codes (Dari is Persian for the recognizer). */
const STT_LANG: Record<string, string> = { fa: "fa", ps: "ps", ku: "ku" };

export async function transcribe(env: Env, wav: ArrayBuffer, source = "ar"): Promise<string> {
  const form = new FormData();
  form.append("file", new Blob([wav], { type: "audio/wav" }), "chunk.wav");
  form.append("model", env.STT_MODEL ?? "whisper-large-v3-turbo");
  if (source !== "auto") form.append("language", STT_LANG[source] ?? source);
  form.append("temperature", "0");
  form.append("response_format", "json");
  if (source === "ar") form.append("prompt", WHISPER_PROMPT);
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
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: systemPrompt(req.target, req.source ?? "ar") },
      { role: "user", content: JSON.stringify({ context: req.context.slice(-3), pending: req.pending, flush: req.flush }) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  // Newer reasoning models (gpt-5.x, o-series) reject a custom temperature.
  if (!/^(gpt-5|o\d)/.test(model)) body.temperature = 0.2;
  const res = await fetch(`${env.TRANSLATE_BASE_URL ?? GROQ}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.TRANSLATE_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`translate ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as { choices?: { message?: { content?: string } }[] };
  const parsed = parseTranslation(out.choices?.[0]?.message?.content ?? "", req);
  await removeArabicScript(env, model, parsed.segments);
  return parsed;
}

const ARABIC = /[\u0600-\u06FF]/;

/** The model sometimes leaves Arabic words in the English text (about 1 in
 *  20 sentences). Those few sentences get one small follow-up request. */
export async function removeArabicScript(env: Env, model: string, segments: Segment[]): Promise<void> {
  const bad = segments.filter((s) => ARABIC.test(s.english));
  if (bad.length === 0) return;
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: 'Rewrite each English sentence so it contains no Arabic script: replace every Arabic word with its common English form or a Latin transliteration (e.g. "تعالى" -> "the Exalted", "درجات" -> "ranks"). Change nothing else. Reply as JSON: {"sentences":["..."]} in the same order.' },
      { role: "user", content: JSON.stringify({ sentences: bad.map((s) => s.english) }) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  try {
    const res = await fetch(`${env.TRANSLATE_BASE_URL ?? GROQ}/chat/completions`, {
      method: "POST",
      headers: { authorization: `Bearer ${env.TRANSLATE_API_KEY}`, "content-type": "application/json" },
      body: JSON.stringify(body),
    });
    if (!res.ok) return;
    const out = (await res.json()) as { choices?: { message?: { content?: string } }[] };
    const raw = out.choices?.[0]?.message?.content ?? "";
    const fixed = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1)).sentences;
    if (!Array.isArray(fixed) || fixed.length !== bad.length) return;
    bad.forEach((s, i) => { if (typeof fixed[i] === "string" && !ARABIC.test(fixed[i])) s.english = fixed[i].trim(); });
  } catch { /* keep the original text */ }
}


// MARK: Host changes: the new host sends its last ~10 s again, so the start
// of its first chunk repeats what was already transcribed.

function normWords(text: string): string[] {
  return text
    .replace(/[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]/g, "")
    .replace(/[أإآٱ]/g, "ا").replace(/ى/g, "ي").replace(/ة/g, "ه")
    .toLowerCase()
    .replace(/[^\p{L}\s]/gu, " ")
    .split(/\s+/).filter(Boolean);
}

/** Removes the beginning of `next` that repeats the end of `prev`
 *  (fuzzy: recognition of the same audio differs a little). */
export function removeOverlap(prev: string, next: string): string {
  const a = normWords(prev);
  // Keep each raw word next to its normalized form (punctuation-only tokens dropped).
  const pairs = next.trim().split(/\s+/).map((w) => ({ raw: w, n: normWords(w).join("") })).filter((p) => p.n);
  const rawNext = pairs.map((p) => p.raw);
  const b = pairs.map((p) => p.n);
  if (a.length < 3 || b.length < 3) return next;
  const maxK = Math.min(60, a.length, b.length);
  for (let k = maxK; k >= 3; k--) {
    let same = 0;
    for (let i = 0; i < k; i++) if (a[a.length - k + i] === b[i]) same++;
    if (same / k >= 0.75) return rawNext.slice(k).join(" ");
  }
  return next;
}

// MARK: Summary of the whole khutbah

export interface Summary { title: string; summary: string; keyPoints: string[] }

export async function summarize(env: Env, segments: Segment[], lang = "en"): Promise<Summary> {
  const model = env.TRANSLATE_MODEL ?? "openai/gpt-oss-120b";
  const lines = segments.map((s) => (s.isQuran ? `[Quran] ${s.english || s.arabic}` : s.english)).filter(Boolean);
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: `You summarize a Friday khutbah (sermon) for the people who heard it, from its translation. Write the summary in ${languageName(lang)}. Be faithful: only what the imam said, no opinions or additions. Use "Allah" and keep the imam's tone respectful.
Reply with JSON only: {"title":"at most 8 words","summary":"3 to 5 sentences","keyPoints":["4 to 7 short points, the main lessons and calls to action"]}` },
      { role: "user", content: lines.join("\n").slice(0, 60_000) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  const res = await fetch(`${env.TRANSLATE_BASE_URL ?? GROQ}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.TRANSLATE_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`summary ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as { choices?: { message?: { content?: string } }[] };
  const raw = out.choices?.[0]?.message?.content ?? "";
  const obj = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1));
  return {
    title: String(obj.title ?? "").trim(),
    summary: String(obj.summary ?? "").trim(),
    keyPoints: Array.isArray(obj.keyPoints) ? obj.keyPoints.map((p: unknown) => String(p).trim()).filter(Boolean) : [],
  };
}

// MARK: More languages: the sentences are split and translated to English
// once; every other language translates those finished sentences.

const RTL_OR_ARABIC_SCRIPT = new Set(["ar", "fa", "ps", "ur", "ku"]);

export async function translateBatch(env: Env, segments: Segment[], lang: string): Promise<string[]> {
  if (segments.length === 0) return [];
  const model = env.TRANSLATE_MODEL ?? "openai/gpt-oss-120b";
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: `You translate sentences of a Friday sermon (khutbah) into ${languageName(lang)} for the congregation. Each item has the original words ("o") and an English translation ("en") for reference. Translate faithfully and naturally, with no additions. Write "Allah" in the usual form of ${languageName(lang)}. Keep well-known Islamic terms as Muslims who speak ${languageName(lang)} say them. Reply with JSON only: {"t":["..."]}, one translation per item, same order.` },
      { role: "user", content: JSON.stringify(segments.map((s) => ({ o: s.arabic, en: s.english }))) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  const res = await fetch(`${env.TRANSLATE_BASE_URL ?? GROQ}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.TRANSLATE_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`batch ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as { choices?: { message?: { content?: string } }[] };
  const raw = out.choices?.[0]?.message?.content ?? "";
  const arr = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1)).t;
  if (!Array.isArray(arr)) throw new Error("batch: bad reply");
  // Fall back to English for any missing line rather than dropping it.
  return segments.map((s, i) => (typeof arr[i] === "string" && arr[i].trim() ? arr[i].trim() : s.english));
}

export const usesArabicScript = (lang: string) => RTL_OR_ARABIC_SCRIPT.has(lang);
