import { adhan } from "./adhan.ts";
import { removeOverlap, translate, translateBatch, usesArabicScript, type Env, type Meter, type Segment } from "./providers.ts";
import { firstPiece, readPhonePiece, type PhonePiece } from "./pieces.ts";
import { covers, ranges, verseSegment, verseText } from "./verses.ts";
import { LANGS } from "./web.ts";

/**
 * A khutbah that a phone wrote down without internet and hands in afterwards
 * (Late.swift), perhaps days later. It is translated a few pieces at a time and
 * only for that phone's archive: nothing of it is stored here, and no live
 * khutbah is touched.
 */
export interface LateRequest {
  src: string;
  lang: string;
  /** The last sentences the phone has already: what it repeats is left out. */
  before: { arabic: string; verse?: string }[];
  pieces: PhonePiece[];
  /** Nothing follows: an unfinished sentence is translated too. */
  final: boolean;
}

/** Three pieces from the phone and the rest of the last ones. */
const MAX_PIECES = 6;
const MAX_BODY = 64_000;

/** null: not what the app sends. */
export function readLate(body: string): LateRequest | null {
  if (body.length > MAX_BODY) return null;
  let o: any;
  try { o = JSON.parse(body); } catch { return null; }
  if (typeof o?.src !== "string" || !/^[a-z]{2}$/.test(o.src) || typeof o.final !== "boolean") return null;
  if (!Array.isArray(o.pieces) || !o.pieces.length || o.pieces.length > MAX_PIECES || !Array.isArray(o.before)) return null;
  const pieces = o.pieces.map((p: unknown) => readPhonePiece(JSON.stringify(p) ?? ""));
  if (pieces.some((p: PhonePiece | null) => !p)) return null;
  const before = o.before.slice(-15).filter((b: any) => typeof b?.arabic === "string" && b.arabic.length < 4000)
    .map((b: any) => ({ arabic: b.arabic, ...(typeof b.verse === "string" ? { verse: b.verse } : {}) }));
  return { src: o.src, lang: LANGS.some((l) => l[0] === o.lang) ? o.lang : "en", before, pieces, final: o.final };
}

/** `rest`: an unfinished sentence, to be sent again in front of the next pieces. */
export async function translateLate(env: Env, req: LateRequest, meter: Meter): Promise<{ segments: Segment[]; rest: string }> {
  const done: Segment[] = [], also = req.lang === "en" ? undefined : req.lang;
  let pending = "", first = true;
  const say = async (flush: boolean) => {
    while (pending) {
      const [piece, rest] = firstPiece(pending, 1000);
      const all = flush && !rest, call = adhan(piece, done.at(-1)?.arabic) as Segment[] | null;
      const context = done.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english }));
      const res = call ? { segments: call, remainder: "" } : await answer(env, { pending: piece, context, target: "en", flush: all, source: req.src, also }, meter);
      done.push(...res.segments);
      pending = [res.remainder, rest].filter(Boolean).join(" ");
      if (!rest) return;
    }
  };
  for (const p of req.pieces) {
    let text = p.text;
    if (first && text) { text = removeOverlap(req.before.map((b) => b.arabic).join(" "), text); first = false; }
    if (text) pending = pending ? `${pending} ${text}` : text;
    const last = done.at(-1)?.verse ?? (done.length ? undefined : req.before.at(-1)?.verse);
    const verses = (p.verses ?? []).filter((v) => pending || !last || !covers(last, v));
    if (!verses.length) continue;
    await say(true);   // a verse stands in its place
    for (const r of ranges(verses)) { const s = await verseSegment(env, r); if (s) done.push(s); }
  }
  await say(req.final);
  return { segments: also ? await inLanguage(env, done, also, meter) : done.map(({ other, ...s }) => s), rest: pending };
}

/** Text the AI cannot handle must not hold up the rest forever: then only the
 *  original shows. An outage is an error, and the phone comes back later. */
async function answer(env: Env, q: Parameters<typeof translate>[1], meter: Meter): Promise<{ segments: Segment[]; remainder: string }> {
  for (let i = 0; i < 2; i++) {
    try {
      const r = await translate(env, q, meter);
      if (r.segments.length || (!q.flush && r.remainder)) return r;
    } catch (e) {
      if (!/^Error: (chat 4(00|13|22):|translation was not valid JSON)/.test(String(e))) throw e;
    }
  }
  return { segments: [{ arabic: q.pending, english: "…", isQuran: false }], remainder: "" };
}

async function inLanguage(env: Env, segments: Segment[], lang: string, meter: Meter): Promise<Segment[]> {
  const open = segments.filter((s) => !s.verse && !(s.other && (usesArabicScript(lang) || !/[\u0600-\u06FF]/.test(s.other))));
  const said = open.length ? await translateBatch(env, open, lang, meter) : [];
  return Promise.all(segments.map(async ({ other, ...s }) => {
    const i = open.findIndex((o) => o.arabic === s.arabic && o.english === s.english);
    return { ...s, english: s.verse ? await verseText(env, s.verse, lang) : i >= 0 ? said[i] : other! };
  }));
}
