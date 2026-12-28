/**
 * Speech recognition and translation through any OpenAI-compatible API
 * (Groq by default), so providers can be swapped with settings only.
 */
import { adhanLine } from "./adhan.ts";

export interface Env {
  APP_TOKEN?: string;
  STT_API_KEY: string;
  STT_BASE_URL?: string; // default Groq
  STT_MODEL?: string; // default whisper-large-v3-turbo
  TRANSLATE_API_KEY: string;
  TRANSLATE_BASE_URL?: string; // default Groq
  TRANSLATE_MODEL?: string;
  /** Reasoning effort of the translation model (unset: the model's default). */
  TRANSLATE_EFFORT?: string;
  RATE_LIMITER?: { limit(opts: { key: string }): Promise<{ success: boolean }> };
  /** For pages that wait for a khutbah (many phones behind one address). */
  CODE_LIMITER?: { limit(opts: { key: string }): Promise<{ success: boolean }> };
  /** App events per internet address (a full mosque shares one). */
  EVENT_LIMITER?: { limit(opts: { key: string }): Promise<{ success: boolean }> };
  SESSIONS?: any;
  DIRECTORY?: any;
  STATS?: any;
  /** Files in public/ (start page). */
  ASSETS?: any;
  /** Workers AI (Cloudflare's own models). */
  AI?: any;
  /** Unset: the STT_* provider first, Whisper on Cloudflare (AI) as reserve;
   *  "cf": only Whisper on Cloudflare. */
  STT_ENGINE?: string;
  /** Password for the owner's dashboard (/admin). Unset: dashboard off. */
  ADMIN_KEY?: string;
  /** Who runs this, for the imprint: "name|street|town". Unset: no imprint. */
  OPERATOR?: string;
  /** Public contact address. Unset: info@openkhutbah.com. */
  CONTACT_EMAIL?: string;
  /** Public site, for share images and links. Unset: https://openkhutbah.com. */
  PUBLIC_URL?: string;
  /** SHA-256 hex of the lab key. Unset (and LAB_KEY unset): /v1/lab is off. */
  LAB_KEY_SHA256?: string;
  /** Lab key itself, if the hash is not stored. Unset: see LAB_KEY_SHA256. */
  LAB_KEY?: string;
  /** Optional PIN a phone must send to record. Unset: anyone may record. */
  BROADCASTER_PIN?: string;
}

export interface ContextPair { arabic: string; english: string }
/** `also`: a second language to answer in at the same time. */
export interface TranslateRequest { pending: string; context: ContextPair[]; target: string; flush: boolean; source?: string; also?: string }
/** `other`: the sentence in the language asked for with `also`. */
export interface Segment { arabic: string; english: string; isQuran: boolean; other?: string }
export interface TranslateResponse { segments: Segment[]; remainder: string }

const GROQ = "https://api.groq.com/openai/v1";

/** Khutbah vocabulary for the control recognizer only (never shown). */
export const WHISPER_PROMPT =
  "خطبة الجمعة. إن الحمد لله نحمده ونستعينه ونستغفره، ونعوذ بالله من شرور أنفسنا. " +
  "وأشهد أن لا إله إلا الله وأشهد أن محمدا عبده ورسوله صلى الله عليه وسلم. " +
  "أما بعد، فاتقوا الله عباد الله. قال الله تعالى: يا أيها الذين آمنوا اتقوا الله حق تقاته.";

export const LANGUAGE_NAMES: Record<string, string> = {
  en: "English", de: "German", tr: "Turkish", ar: "Arabic", fa: "Persian (Dari)", ps: "Pashto", ur: "Urdu",
  bs: "Bosnian", sq: "Albanian", nl: "Dutch", fr: "French", es: "Spanish", it: "Italian", ru: "Russian", pl: "Polish",
  id: "Indonesian", ms: "Malay", bn: "Bengali", so: "Somali", sw: "Swahili", ha: "Hausa", ku: "Kurdish",
  zh: "Chinese (Simplified)", uz: "Uzbek", az: "Azerbaijani", ta: "Tamil", hi: "Hindi",
};
export const languageName = (code: string) => LANGUAGE_NAMES[code] ?? "English";

/** What the model gets wrong in one language, as a sentence for the prompts. */
const HINTS: Record<string, string> = {
  pl: ` Decline Islamic words as in Polish grammar (Allah, Allaha, Allahowi; zakat, zakatu; never "do Allah"), begin a prayer that says "اللهم" with "O Allahu,", and write "bogobojność" for taqwa.`,
};
const hint = (code?: string) => HINTS[code ?? ""] ?? "";

export function systemPrompt(target: string, source = "ar", also?: string): string {
  const lang = languageName(target);
  const spoken = source === "auto" ? "any language (often Arabic)" : languageName(source);
  return `You translate a live Friday sermon (khutbah) spoken in ${spoken} into ${lang} for the congregation, sentence by sentence. Quran verses and supplications are recited in Arabic even when the sermon is in another language.

Input (JSON): "pending" is newly transcribed speech from speech recognition. It can contain recognition errors and has little punctuation. "context" holds the last translated sentences. "flush" says whether to finish everything now.

Do this:
1. Split "pending" into complete sentences or complete thoughts. Translate only complete ones. Return the trailing unfinished words unchanged in "remainder". If "flush" is true, translate everything and return an empty "remainder".
2. Translate faithfully into natural, fluent ${lang} that ordinary listeners understand. Do not add commentary, explanations or anything the imam did not say. Use the context to fix obvious recognition errors and to keep the flow.
3. The "english" text must not contain any Arabic script. Islamic terms: write "Allah" (never "God"). Keep well-known terms in transliteration with a short meaning in brackets the first time they appear, e.g. "taqwa (God-consciousness)", "dunya (this world)", "akhirah (the Hereafter)", "sunnah", "jannah (Paradise)". After the Prophet's name or "the Messenger of Allah" write "ﷺ" for صلى الله عليه وسلم. Translate "أما بعد" as "To proceed:". Use common English spellings for names of prophets and companions. Write other Arabic words in Latin letters (e.g. "nafs (self)", "darajat (ranks)", "ta'ala" → "the Exalted"), never in Arabic script.
4. Quran: when the imam recites Quran verses, put the recited verses in their own segment with "isQuran": true ("arabic" = the recited words as they were transcribed, "english" = your translation of those words). An introduction such as "قال الله تعالى" stays in the preceding speech segment. Hadith and supplications are not Quran.
5. "arabic" of each segment must be the original-language span you translated (whatever language was spoken), copied from "pending". You may fix an obvious single-word recognition error. Do not reconstruct, complete, or replace a garbled or incomplete span with a Quran verse from memory, and do not guess which parallel verse (mutashabihat) was meant. Mark "isQuran": true only when the transcribed words themselves clearly are that exact verse. If the words are garbled, incomplete, or could be more than one verse, set "isQuran": false and translate the words as ordinary speech. When uncertain, never tag the segment as Quran.
6. Never invent content. If a few words are unintelligible, translate what is clear and leave the rest out; do not guess meanings from garbled words.

Common khutbah phrases and how to render them:
- "إن الحمد لله نحمده ونستعينه ونستغفره" → "All praise is due to Allah; we praise Him, seek His help and ask His forgiveness."
- "ونعوذ بالله من شرور أنفسنا ومن سيئات أعمالنا" → "and we seek refuge in Allah from the evils of our souls and our bad deeds."
- "من يهده الله فلا مضل له ومن يضلل فلا هادي له" → "Whoever Allah guides, none can lead astray, and whoever He leaves astray, none can guide."
- "وأشهد أن لا إله إلا الله وحده لا شريك له" → "I bear witness that there is no god but Allah alone, without partner."
- "أما بعد" → "To proceed:"; "عباد الله" → "O servants of Allah"; "أيها المسلمون" / "أيها الناس" → "O Muslims" / "O people".
- "فإن خير الحديث كتاب الله وخير الهدي هدي محمد" → "The best speech is the Book of Allah and the best guidance is the guidance of Muhammad ﷺ."
- "اتقوا الله" → "Fear Allah" (or "be mindful of Allah"); "تقوى" → "taqwa (God-consciousness)".
- "قال رسول الله صلى الله عليه وسلم" → "The Messenger of Allah ﷺ said:"; "رضي الله عنه" → "may Allah be pleased with him".
- "أقول قولي هذا وأستغفر الله لي ولكم" → "I say these words of mine and ask Allah's forgiveness for me and for you."
- "الحمد لله رب العالمين" at the start of the second khutbah stays a normal speech segment unless clearly recited as Quran.
- Terms: dunya (this world), akhirah (the Hereafter), jannah (Paradise), jahannam (Hellfire), iman (faith), ihsan (excellence in worship), salah (prayer), zakah (obligatory charity), sadaqah (charity), dhikr (remembrance of Allah), du'a (supplication), ummah (the Muslim community), sunnah (the Prophet's way), shirk (associating partners with Allah), tawbah (repentance), sabr (patience), shukr (gratitude), qiyamah (the Day of Resurrection).

Example. Input: {"context":[],"pending":"أما بعد فاتقوا الله عباد الله واعلموا أن الدنيا دار ممر قال الله تعالى يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون وقال","flush":false}
Output: {"segments":[{"arabic":"أما بعد فاتقوا الله عباد الله","english":"To proceed: fear Allah, O servants of Allah.","isQuran":false},{"arabic":"واعلموا أن الدنيا دار ممر قال الله تعالى","english":"And know that this world (dunya) is a place of passing. Allah the Exalted said:","isQuran":false},{"arabic":"يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون","english":"O you who have believed, fear Allah as He should be feared and do not die except as Muslims.","isQuran":true}],"remainder":"وقال"}

Reply with JSON only:
{"segments":[{"arabic":"...","english":"...","isQuran":false${also ? `,"other":"..."` : ""}}],"remainder":"..."}${also ? `
"other" is the same sentence in natural ${languageName(also)}, translated from the original words, with Islamic terms as Muslims who speak ${languageName(also)} say them${usesArabicScript(also) ? "" : " and no Arabic script"}.${hint(also)}` : ""}

The recording is cut at pauses, so "pending" may stop in the middle of a sentence, and nothing marks that place. If its last words could go on (a condition without its answer, a list, "and yet", a subject without what is said of it), return that whole last sentence in "remainder". If "pending" begins in the middle of a sentence, it continues the last sentence of the context: translate it so that both together make sense.`;
}

export function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8" } });
}

/** Usage of one request, so the server can count costs and stop at the
 *  daily budget. Prices are per the provider's price list (env overrides). */
export interface Meter { usd: number; inTok: number; cachedTok: number; outTok: number; audioSec: number; sttFallback?: boolean }
export const newMeter = (): Meter => ({ usd: 0, inTok: 0, cachedTok: 0, outTok: 0, audioSec: 0 });

function price(env: Env, key: string, fallback: number): number {
  const v = Number((env as any)[key]);
  return Number.isFinite(v) && v > 0 ? v : fallback;
}

/** OpenAI-compatible chat call; returns the reply text and meters tokens. */
async function chat(env: Env, body: Record<string, unknown>, meter?: Meter): Promise<string> {
  return (await ask(env, body, meter)).text;
}

/** Most answers take one to two seconds, a few hang for ten. For the live text
 *  a second request goes out then, and the first answer counts. */
async function chatLive(env: Env, body: Record<string, unknown>, meter?: Meter): Promise<string> {
  const wait = Number((env as any).HEDGE_MS ?? 3_500), stop = new AbortController();
  let timer!: ReturnType<typeof setTimeout>;
  const first = ask(env, body, meter, stop.signal);
  const second = new Promise<never | { text: string }>((ok, no) => {
    timer = setTimeout(() => ask(env, body, meter, stop.signal).then(ok, no), wait);
    first.catch((e) => { clearTimeout(timer); no(e); }); // answered with an error: as before
  });
  second.catch(() => {});
  try { return (await Promise.any([first, second])).text; }
  catch (e) { throw e instanceof AggregateError ? e.errors[0] : e; }
  finally { clearTimeout(timer); stop.abort(); }
}

async function ask(env: Env, body: Record<string, unknown>, meter?: Meter, stop?: AbortSignal): Promise<{ text: string }> {
  const res = await fetch(`${env.TRANSLATE_BASE_URL ?? GROQ}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.TRANSLATE_API_KEY}`, "content-type": "application/json" },
    // store: false = OpenAI keeps no copy for later use (only its 30-day abuse log).
    body: JSON.stringify({ ...(env.TRANSLATE_BASE_URL?.includes("api.openai.com") ? { store: false } : {}), ...(env.TRANSLATE_EFFORT ? { reasoning_effort: env.TRANSLATE_EFFORT, ...body } : body) }),
    signal: stop ? AbortSignal.any([stop, AbortSignal.timeout(25_000)]) : AbortSignal.timeout(25_000), // a hanging request must not hold up the khutbah
  });
  if (!res.ok) throw new Error(`chat ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as {
    choices?: { message?: { content?: string } }[];
    usage?: { prompt_tokens?: number; completion_tokens?: number; prompt_tokens_details?: { cached_tokens?: number } };
  };
  if (meter && out.usage) {
    const inTok = out.usage.prompt_tokens ?? 0;
    const cached = out.usage.prompt_tokens_details?.cached_tokens ?? 0;
    const outTok = out.usage.completion_tokens ?? 0;
    meter.inTok += inTok; meter.cachedTok += cached; meter.outTok += outTok;
    meter.usd += ((inTok - cached) * price(env, "PRICE_IN", 0.75) + cached * price(env, "PRICE_CACHED", 0.075)
      + outTok * price(env, "PRICE_OUT", 4.5)) / 1e6;
  }
  return { text: out.choices?.[0]?.message?.content ?? "" };
}

/** Speech-recognition language codes (Dari is Persian for the recognizer). */
const STT_LANG: Record<string, string> = { fa: "fa", ps: "ps", ku: "ku" };

function base64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}

function withTimeout<T>(p: Promise<T>, ms: number): Promise<T> {
  let timer!: ReturnType<typeof setTimeout>;
  return Promise.race([p, new Promise<never>((_, no) => { timer = setTimeout(() => no(new Error("timeout")), ms); })])
    .finally(() => clearTimeout(timer));
}

async function whisper(env: Env, wav: ArrayBuffer, source: string, hint: boolean, meter?: Meter): Promise<string> {
  const input: Record<string, unknown> = { audio: base64(wav) };
  if (source !== "auto") input.language = STT_LANG[source] ?? source;
  if (hint && source === "ar") input.initial_prompt = WHISPER_PROMPT;
  const r = await withTimeout<any>(env.AI.run("@cf/openai/whisper-large-v3-turbo", input), 15_000);
  if (typeof r?.text !== "string") throw new Error("no text");
  if (meter) {
    const sec = Math.max(0, wav.byteLength - 44) / 32_000;
    meter.audioSec += sec;
    meter.usd += (sec / 60) * price(env, "PRICE_CF_STT_PER_MIN", 0.0005);
  }
  return cleanTranscript(r.text);
}

/** Speech to text. The STT_* provider (gpt-transcribe) hears far better in a
 *  room with echo and invents nothing on coughs or steps (backend/lab). If it
 *  fails, Whisper on Cloudflare takes over. No vocabulary hint for either:
 *  on bad sound they repeat the hint as if the imam had said it. */
export async function transcribe(env: Env, wav: ArrayBuffer, source = "ar", meter?: Meter): Promise<string> {
  const cf = !!env.AI;
  // "auto": still say Arabic. It is a hint, not a limit, and without it 25 %
  // instead of 18 % of the words are wrong in a hall.
  if (source === "auto") source = "ar";
  if (cf && env.STT_ENGINE === "cf") return whisper(env, wav, source, false, meter);
  try { return await transcribeProvider(env, wav, source, meter); }
  catch (e) {
    if (!cf) throw e;
    if (meter) meter.sttFallback = true;
    return whisper(env, wav, source, false, meter);
  }
}

/** Second opinion, never shown: only to notice hopeless sound (quality.ts).
 *  null when it is not available. */
export async function controlTranscript(env: Env, wav: ArrayBuffer, source: string, main: string, meter?: Meter): Promise<string | null> {
  if (!env.AI || env.STT_ENGINE === "cf") return null;
  // Many khutbahs change from Arabic to the language of the country.
  const arabic = (main.match(/[\u0621-\u064A]/g)?.length ?? 0) > main.length / 3;
  try { return await whisper(env, wav, arabic ? "ar" : source === "ar" ? "auto" : source, true, meter); } catch { return null; }
}

async function transcribeProvider(env: Env, wav: ArrayBuffer, source = "ar", meter?: Meter): Promise<string> {
  const form = new FormData();
  form.append("file", new Blob([wav], { type: "audio/wav" }), "chunk.wav");
  form.append("model", env.STT_MODEL ?? "whisper-large-v3-turbo");
  if (source !== "auto") form.append("language", STT_LANG[source] ?? source);
  form.append("temperature", "0");
  form.append("response_format", "json");
  const res = await fetch(`${env.STT_BASE_URL ?? GROQ}/audio/transcriptions`, {
    method: "POST",
    headers: { authorization: `Bearer ${env.STT_API_KEY}` },
    body: form,
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok) throw new Error(`stt ${res.status}: ${await res.text()}`);
  const out = (await res.json()) as { text?: string };
  if (meter) {
    const sec = Math.max(0, wav.byteLength - 44) / 32_000; // 16 kHz, 16 bit, mono
    meter.audioSec += sec;
    meter.usd += (sec / 60) * price(env, "PRICE_STT_PER_MIN", 0.003);
  }
  return cleanTranscript(out.text ?? "");
}

/** Phrases Whisper invents on music, the adhan or silence (learned from
 *  video subtitles). They are never part of a khutbah. */
const HALLUCINATIONS = [
  /اشتركوا في (ال)?قناة[^.،]*/gu, /لا تنس(وا|ى)? (ال)?اشتراك[^.،]*/gu, /ترجمة نانسي قنقر/gu, /نانسي قنقر/gu,
  /شكرا (لكم )?(على|ل)(ل)?مشاهدة/gu, /Altyaz[ıi](?:\s+[A-ZÇĞİÖŞÜ][A-Za-zÇĞİÖŞÜçğıöşü]*\.?(?:\s?[A-ZÇĞİÖŞÜ]\.)*)?/gu, /İzlediğiniz için teşekkürler/giu,
  /Thanks? (you )?for watching[.!]?/giu, /Subtitles? by[^.]*/giu, /Amara\.org[^.]*/giu,
];

/** Drops subtitle credits a recognizer invents and endless loops. */
export function cleanTranscript(text: string): string {
  let t = text.trim();
  for (const h of HALLUCINATIONS) t = t.replace(h, " ");
  t = t.replace(/\s+/g, " ").replace(/^[\s.,،!?]+|[\s,،]+$/g, "").trim();
  if (t.length < 2) return "";
  // A phrase repeated 6+ times in a row is a recognizer stuck in a loop;
  // fewer can be real ("Allahu akbar", "ya rabb").
  t = t.replace(/(.{6,}?)(?:\s*\1){5,}/gu, "$1");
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
        .map((s: any) => ({ arabic: s.arabic.trim(), english: s.english.trim(), isQuran: s.isQuran === true, ...(req.also && typeof s.other === "string" && s.other.trim() ? { other: s.other.trim() } : {}) }))
        .filter((s: Segment) => s.arabic.length > 0)
    : [];
  const remainder = req.flush ? "" : typeof obj?.remainder === "string" ? obj.remainder.trim() : "";
  return { segments: groundQuran(segments, req), remainder };
}

/** One letter wrong, missing or too many, in words of four letters or more. */
function nearWord(a: string, b: string): boolean {
  if (a === b) return true;
  const s = Math.min(a.length, b.length), l = Math.max(a.length, b.length);
  if (s < 4 || l - s > 1) return false;
  let i = 0, j = 0;
  while (i < s && a[i] === b[i]) i++;
  while (j < s - i && a[a.length - 1 - j] === b[b.length - 1 - j]) j++;
  return l - i - j <= 1;
}

/**
 * Keep "isQuran" only when every word of the segment is a word that was
 * actually transcribed, in order. A model that fills a garbled span in from
 * memory, or swaps in a parallel verse, loses the flag, and "arabic" is put
 * back to the heard words so the client matcher cannot verify the guess.
 */
export function groundQuran(segments: Segment[], req: TranslateRequest): Segment[] {
  const heard = normWords(req.pending);
  const raw = req.pending.trim().split(/\s+/).filter((w) => normWords(w).length);
  return segments.map((s) => {
    if (!s.isQuran) return s;
    const claim = normWords(s.arabic);
    if (!claim.length || !heard.length) return { ...s, isQuran: false };
    let h = 0, matched = 0, from = -1, to = -1;
    for (const w of claim) {
      let found = -1;
      for (let i = h; i < heard.length; i++) if (nearWord(w, heard[i])) { found = i; break; }
      if (found < 0) continue;
      if (from < 0) from = found;
      to = found;
      matched++;
      h = found + 1;
    }
    const span = from >= 0 ? to - from + 1 : 0;
    const grounded = matched === claim.length && span > 0 && span <= claim.length + 2;
    if (grounded) return s;
    const restored = from >= 0 && matched >= 1 ? raw.slice(from, to + 1).join(" ") : req.pending.trim();
    return { ...s, isQuran: false, arabic: restored || s.arabic };
  });
}

export async function translate(env: Env, req: TranslateRequest, meter?: Meter): Promise<TranslateResponse> {
  const model = env.TRANSLATE_MODEL ?? "openai/gpt-oss-120b";
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: systemPrompt(req.target, req.source ?? "ar", req.also) },
      { role: "user", content: JSON.stringify({ context: req.context.slice(-3), pending: unended(req), flush: req.flush }) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  // Newer reasoning models (gpt-5 and later, o-series) reject a custom temperature.
  if (!/^(gpt-[5-9]|o\d)/.test(model)) body.temperature = 0.2;
  const content = await chatLive(env, body, meter);
  const parsed = parseTranslation(content, req);
  // It kept a sentence from the middle and went on after it: that one would
  // come too late, behind the others. Then everything now, in order.
  // And it may not hold back a whole long piece: a fast imam hardly pauses, and
  // the next piece only comes after 20 seconds.
  if (!req.flush && (!isEnd(req.pending, parsed.remainder) || (!parsed.segments.length && req.pending.split(/\s+/).length >= HOLD_WORDS))) return translate(env, { ...req, flush: true }, meter);
  await removeArabicScript(env, model, parsed.segments, meter);
  return parsed;
}

/** So many words without a finished sentence are translated as they are. */
const HOLD_WORDS = 40;

/** Is `rest` the end of `text`? A corrected word here and there is fine. */
export function isEnd(text: string, rest: string): boolean {
  const r = normWords(rest), t = normWords(text).slice(-r.length || undefined);
  if (!r.length) return true;
  const wrong = r.filter((w, i) => w !== t[i]).length;
  return r.length <= normWords(text).length && wrong <= Math.floor(r.length * 0.2);
}

/** Speech recognition ends every piece with a full stop, also in the middle of
 *  a sentence. Without it the AI decides whether the sentence is over. */
function unended(req: TranslateRequest): string {
  return req.flush ? req.pending : req.pending.replace(/[\s.،؛…]+$/u, "") || req.pending;
}

const ARABIC = /[\u0600-\u06FF]/;

/** The model sometimes leaves Arabic words in the English text (about 1 in
 *  20 sentences). Those few sentences get one small follow-up request. */
export async function removeArabicScript(env: Env, model: string, segments: Segment[], meter?: Meter, lang = "en"): Promise<void> {
  const bad = segments.filter((s) => ARABIC.test(s.english));
  if (bad.length === 0) return;
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: `Rewrite each ${languageName(lang)} sentence so it contains no Arabic script: replace every Arabic word with its common ${languageName(lang)} form or a Latin transliteration (in English for example "تعالى" -> "the Exalted", "درجات" -> "ranks"). Change nothing else. Reply as JSON: {"sentences":["..."]} in the same order.` },
      { role: "user", content: JSON.stringify({ sentences: bad.map((s) => s.english) }) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  try {
    const raw = await chat(env, body, meter);
    const fixed = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1)).sentences;
    if (!Array.isArray(fixed) || fixed.length !== bad.length) return;
    bad.forEach((s, i) => { if (typeof fixed[i] === "string" && !ARABIC.test(fixed[i])) s.english = fixed[i].trim(); });
  } catch { /* keep the original text */ }
}


// MARK: Host changes: the new host sends its last ~10 s again, so the start
// of its first chunk repeats what was already transcribed.

export function normWords(text: string): string[] {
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

export async function summarize(env: Env, segments: Segment[], lang = "en", meter?: Meter): Promise<Summary> {
  const model = env.TRANSLATE_MODEL ?? "openai/gpt-oss-120b";
  const lines = segments.map((s) => (s.isQuran ? `[Quran] ${s.english || s.arabic}` : s.english)).filter(Boolean);
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: `You summarize a Friday khutbah (sermon) for the people who heard it, from its translation. Write the summary in ${languageName(lang)}.${hint(lang)} Be faithful: only what the imam said, no opinions or additions. Use "Allah" and keep the imam's tone respectful.
Reply with JSON only: {"title":"at most 8 words","summary":"3 to 5 sentences","keyPoints":["4 to 7 short points, the main lessons and calls to action"]}` },
      { role: "user", content: lines.join("\n").slice(0, 60_000) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  const content = await chat(env, body, meter);
  const raw = content;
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

export async function translateBatch(env: Env, segments: Segment[], lang: string, meter?: Meter): Promise<string[]> {
  if (segments.length === 0) return [];
  const fixed = segments.map((s) => adhanLine(s.arabic, lang));
  if (fixed.every((t) => t !== null)) return fixed as string[];
  const model = env.TRANSLATE_MODEL ?? "openai/gpt-oss-120b";
  const body: Record<string, unknown> = {
    model,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: `You translate sentences of a Friday sermon (khutbah) into ${languageName(lang)} for the congregation. Each item has the original words ("o") and an English translation ("en") for reference. Translate faithfully and naturally, with no additions. Write "Allah" in the usual form of ${languageName(lang)}. Keep well-known Islamic terms as Muslims who speak ${languageName(lang)} say them.${hint(lang)} Reply with JSON only: {"t":["..."]}, one translation per item, same order.` },
      { role: "user", content: JSON.stringify(segments.map((s) => ({ o: s.arabic, en: s.english }))) },
    ],
  };
  if (model.includes("gpt-oss")) body.reasoning_effort = "low";
  const content = await chatLive(env, body, meter);
  const raw = content;
  const arr = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1)).t;
  if (!Array.isArray(arr)) throw new Error("batch: bad reply");
  // Fall back to English for any missing line rather than dropping it.
  const lines = segments.map((s, i) => ({ arabic: s.arabic, isQuran: s.isQuran, english: typeof arr[i] === "string" && arr[i].trim() ? arr[i].trim() : s.english }));
  if (!usesArabicScript(lang)) await removeArabicScript(env, model, lines, meter, lang);
  return lines.map((l) => l.english);
}

export const usesArabicScript = (lang: string) => RTL_OR_ARABIC_SCRIPT.has(lang);
