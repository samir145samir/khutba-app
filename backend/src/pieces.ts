import { cleanTranscript } from "./providers.ts";

/** A piece of the khutbah that the phone recognized itself. `poor`: there was
 *  speech, but the phone could not understand it (then the text is empty).
 *  `unclear`: for some time the phone has not been sure of what it hears.
 *  `verses`: recited after this text, looked up by the phone ("16:90").
 *  `noVerses`: why it does not look for them any more, one word, said once. */
export interface PhonePiece { text: string; sec: number; poor: boolean; unclear?: true; stop?: true; verses?: string[]; noVerses?: string }

/** 4000 characters, even when every one is written as \uXXXX. */
export const MAX_TEXT_BODY = 32_000;

/** In one piece of at most half a minute (the shortest surahs have three or four). */
const MAX_VERSES = 30;

/** Reads the body of POST /text; null: not what the app sends. The text gets
 *  the same cleaning as text recognized here, and loses characters that no
 *  recognizer writes (control, text direction, invisible ones). */
export function readPhonePiece(body: string): PhonePiece | null {
  if (body.length > MAX_TEXT_BODY) return null;
  let o: any;
  try { o = JSON.parse(body); } catch { return null; }
  if (typeof o?.text !== "string" || o.text.length > 4000) return null;
  if (typeof o.sec !== "number" || !(o.sec >= 0 && o.sec <= 60)) return null;
  if (o.poor !== undefined && typeof o.poor !== "boolean") return null;
  if (o.unclear !== undefined && typeof o.unclear !== "boolean") return null;
  if (o.stop !== undefined && typeof o.stop !== "boolean") return null;
  if (o.verses !== undefined && !(Array.isArray(o.verses) && o.verses.length <= MAX_VERSES && o.verses.every((v: unknown) => typeof v === "string" && /^\d{1,3}:\d{1,3}$/.test(v)))) return null;
  const poor = o.poor === true;
  const text = o.text.replace(/\p{Cc}/gu, " ").replace(/[\p{Cs}\u200B\u200E\u200F\u202A-\u202E\u2060-\u2069\uFEFF\u{E0000}-\u{E007F}]/gu, "");
  return { text: poor ? "" : cleanTranscript(text), sec: o.sec, poor, ...(o.verses?.length ? { verses: o.verses as string[] } : {}), ...(typeof o.noVerses === "string" && /^[A-Za-z]{1,20}$/.test(o.noVerses) ? { noVerses: o.noVerses } : {}), ...(o.unclear === true ? { unclear: true as const } : {}), ...(poor && o.stop === true ? { stop: true as const } : {}) };
}

/** Cuts long text after a sentence (or a word) so that one request stays
 *  short enough to be answered in time. */
export function firstPiece(text: string, max: number): [string, string] {
  if (text.length <= max * 1.3) return [text, ""];
  const head = text.slice(0, max);
  const stop = Math.max(head.lastIndexOf(". "), head.lastIndexOf("؟ "), head.lastIndexOf("! "));
  const at = stop > max * 0.4 ? stop + 1 : head.lastIndexOf(" ") > 0 ? head.lastIndexOf(" ") : max;
  return [text.slice(0, at).trim(), text.slice(at).trim()];
}

/** Only the first sentence: finds the one the AI cannot answer, so that the
 *  sentences around it are not lost with it. */
export function firstSentence(text: string): [string, string] {
  const at = text.search(/[.؟?!]\s/);
  return at < 0 ? [text, ""] : [text.slice(0, at + 1).trim(), text.slice(at + 1).trim()];
}
