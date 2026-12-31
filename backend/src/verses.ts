import type { Env, Segment } from "./providers.ts";

/**
 * Verses the phone recognized itself in a khutbah in another language (Turkish)
 * and looked up in the Quran. It only sends their numbers; the text and its
 * verified translation come from the files the browsers use too, never from an AI.
 */
const files = new Map<string, Promise<any>>();

function file(env: Env, name: string): Promise<any> {
  let f = files.get(name);
  if (!f) {
    f = env.ASSETS.fetch(new Request(`https://openkhutbah.com/assets/quran/${name}.json`)).then((r: Response) => { if (!r.ok) throw new Error(`quran ${name}: ${r.status}`); return r.json(); });
    files.set(name, f!);
    f!.catch(() => files.delete(name));   // the next verse tries again
  }
  return f!;
}

/** "94:1", "94:2", "94:3", "16:90" -> "94:1-3", "16:90" (in the order they were recited). */
export function ranges(refs: string[]): string[] {
  const out: [number, number, number][] = [];
  for (const r of refs) {
    const [s, a] = r.split(":").map(Number), l = out[out.length - 1];
    if (l && l[0] === s && a >= l[1] && a <= l[2]) continue;
    if (l && l[0] === s && a === l[2] + 1) l[2] = a; else out.push([s, a, a]);
  }
  return out.map(([s, a, b]) => (a === b ? `${s}:${a}` : `${s}:${a}-${b}`));
}

function parse(range: string): [number, number, number] {
  const m = /^(\d{1,3}):(\d{1,3})(?:-(\d{1,3}))?$/.exec(range);
  return m ? [+m[1], +m[2], +(m[3] ?? m[2])] : [0, 0, 0];
}

/** The verses of one range that a list of verses, one after another, contains. */
export const covers = (range: string, ref: string): boolean => {
  const [s, a, b] = parse(range), [t, x] = parse(ref);
  return s > 0 && s === t && x >= a && x <= b;
};

/** null: there is no such verse. */
export async function verseSegment(env: Env, range: string): Promise<Segment | null> {
  const [s, a, b] = parse(range), { ar } = (await file(env, "ar")) as { ar: string[][] };
  if (!ar[s - 1] || a < 1 || b < a || b > ar[s - 1].length) return null;
  return { arabic: ar[s - 1].slice(a - 1, b).join(" "), english: await verseText(env, range, "en"), isQuran: true, verse: range };
}

/** The verified translation; English where there is none in this language. */
export async function verseText(env: Env, range: string, lang: string): Promise<string> {
  const [s, a, b] = parse(range), { ar } = (await file(env, "ar")) as { ar: string[][] };
  const first = ar.slice(0, s - 1).reduce((n, l) => n + l.length, 0) + a - 1;
  if (lang === "ar") return ar[s - 1].slice(a - 1, b).join(" ");
  const text = (await file(env, lang).catch(() => file(env, "en"))) as string[];
  return text.slice(first, first + b - a + 1).join(" ");
}
