/**
 * The call to prayer always has the same few lines. They are recognized here
 * and get a fixed translation, instead of whatever the AI makes of them.
 * (First real test, 25 Dec 2026: "hayya 'ala l-falah" was heard as
 * "هيا على البلاء" and translated as "Come to the trial".)
 */
interface Line { arabic: string; en: string; de: string; tr: string; pl: string }

const LINES: Line[] = [
  { arabic: "الله أكبر", en: "Allah is the Greatest.", de: "Allah ist der Größte.", tr: "Allah en büyüktür.", pl: "Allah jest największy." },
  { arabic: "أشهد أن لا إله إلا الله", en: "I bear witness that there is no god but Allah.", de: "Ich bezeuge, dass es keinen Gott gibt außer Allah.", tr: "Şahitlik ederim ki Allah’tan başka ilah yoktur.", pl: "Świadczę, że nie ma boga oprócz Allaha." },
  { arabic: "أشهد أن محمدا رسول الله", en: "I bear witness that Muhammad is the Messenger of Allah.", de: "Ich bezeuge, dass Muhammad der Gesandte Allahs ist.", tr: "Şahitlik ederim ki Muhammed Allah’ın elçisidir.", pl: "Świadczę, że Muhammad jest Wysłannikiem Allaha." },
  { arabic: "حي على الصلاة", en: "Come to prayer.", de: "Kommt zum Gebet.", tr: "Haydi namaza.", pl: "Przybądźcie na modlitwę." },
  { arabic: "حي على الفلاح", en: "Come to success.", de: "Kommt zum Erfolg.", tr: "Haydi kurtuluşa.", pl: "Przybądźcie po sukces." },
  { arabic: "قد قامت الصلاة", en: "The prayer is about to begin.", de: "Das Gebet beginnt.", tr: "Namaz başlıyor.", pl: "Modlitwa się rozpoczyna." },
  { arabic: "لا إله إلا الله", en: "There is no god but Allah.", de: "Es gibt keinen Gott außer Allah.", tr: "Allah’tan başka ilah yoktur.", pl: "Nie ma boga oprócz Allaha." },
];
const PRAYER = 3, SUCCESS = 4;
/** Said nowhere else: these show that it is the call to prayer. */
const SURE = new Set([PRAYER, SUCCESS, 5]);

// As normWords in providers.ts, but the hamza goes too ("البلاء").
const words = (t: string) => t.replace(/[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]/g, "").replace(/[أإآٱ]/g, "ا").replace(/ى/g, "ي").replace(/ة/g, "ه").replace(/ء/g, "")
  .replace(/[^\p{L}\s]/gu, " ").split(/\s+/).filter(Boolean);
const LINE_WORDS = LINES.map((l) => words(l.arabic));

function distance(a: string, b: string): number {
  let row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const next = [i];
    for (let j = 1; j <= b.length; j++) next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    row = next;
  }
  return row[b.length];
}

/** "Come to …" with a misheard word. */
function nearly(w: string[]): number {
  if (w.length < 3 || w[1] !== "علي" || !["حي", "حيا", "هي", "هيا"].includes(w[0])) return -1;
  const p = distance(w[2], LINE_WORDS[PRAYER][2]), s = distance(w[2], LINE_WORDS[SUCCESS][2]);
  return Math.min(p, s) > 2 ? -1 : p < s ? PRAYER : SUCCESS;
}

/** The lines when the text is nothing but the call to prayer, otherwise null.
 *  `loose`: misheard lines count too (only right after a clear line). */
function split(text: string, loose: boolean): number[] | null {
  let w = words(text);
  const out: number[] = [];
  while (w.length) {
    let at = LINE_WORDS.findIndex((l) => l.every((x, i) => w[i] === x));
    let used = at < 0 ? 0 : LINE_WORDS[at].length;
    if (at < 0 && loose) { at = nearly(w); used = 3; }
    if (at < 0) return null;
    out.push(at);
    w = w.slice(used);
  }
  return out.length ? out : null;
}

/** `text`: the waiting words; `before`: the last sentence shown. Null when
 *  this is not (surely) the call to prayer: then the AI translates as usual. */
export function adhan(text: string, before = ""): { arabic: string; english: string; isQuran: false }[] | null {
  const inside = split(before, false) !== null;
  const heard = split(text, inside) ?? (words(text).some((_, i, all) => SURE.has(LINE_WORDS.findIndex((l) => l.every((x, k) => all[i + k] === x)))) ? split(text, true) : null);
  if (!heard) return null;
  // The same words are part of many sermons: alone, only the takbir is clear.
  if (!inside && !heard.some((l) => SURE.has(l)) && !heard.every((l) => l === 0)) return null;
  const out: { arabic: string; english: string; isQuran: false }[] = [];
  for (let i = 0; i < heard.length; i++) {
    if (i && heard[i] === heard[i - 1]) continue; // said twice, shown once
    out.push({ arabic: LINES[heard[i]].arabic, english: LINES[heard[i]].en, isQuran: false });
  }
  return out;
}

/** Fixed translation of one line, or null. */
export function adhanLine(arabic: string, lang: string): string | null {
  const at = split(arabic, false);
  if (at?.length !== 1 || (lang !== "en" && lang !== "de" && lang !== "tr" && lang !== "pl")) return null;
  return LINES[at[0]][lang];
}
