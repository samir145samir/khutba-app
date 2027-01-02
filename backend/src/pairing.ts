/**
 * Phones paired with the screen of a mosque. A paired screen shows only what
 * its own phones translate; a position proves nothing, because anyone can claim
 * one. The screen shows a code once, the phone types it in, and the server
 * keeps a hash of the phone's id with that screen.
 *
 * Each screen has a number of its own (not the mosque's fixed code, which many
 * people know). Its key stays in the browser of the TV.
 */
import { LANGS } from "./web";

/** How a paired screen looks. Set on the screen or on one of its phones; the
 *  later one counts. Sizes in % of the height, for one and for two languages;
 *  0: the page finds it by itself. */
export interface Look { lang: string; second: string; one: number; two: number; at: number }

interface Pair {
  at: string;          // the fixed code of the place (directory.ts, "p:")
  key: string;         // hash of the key in the TV's browser
  phones: string[];    // hashes of the phones' ids
  last: number;
  digits?: string;     // the code on the screen right now
  look?: Look;
}
interface Offer { id: string; until: number }

const CODE_MS = 10 * 60_000;
/** The code for a spare phone comes by itself, so it hangs there for less time. */
const SPARE_MS = 5 * 60_000;
/** A screen without phones is forgotten after a day, others when nobody has
 *  opened them for this long. */
const EMPTY_MS = 86_400_000, KEEP_MS = 400 * 86_400_000;
const MAX_PHONES = 20;

const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
const hash = async (s: string) => hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`pair:${s}`)));
/** Six digits, each number equally likely. */
function sixDigits(): string {
  const n = new Uint32Array(1);
  do crypto.getRandomValues(n); while (n[0] >= 4_294_000_000);
  return String(n[0] % 1_000_000).padStart(6, "0");
}

/** Null: not something a screen can show. */
function readLook(l: any): Omit<Look, "at"> | null {
  const known = (x: unknown): x is string => typeof x === "string" && LANGS.some((k) => k[0] === x);
  const size = (x: unknown): x is number => x === 0 || (typeof x === "number" && x >= 2 && x <= 10);
  if (!l || !known(l.lang) || !(l.second === "" || known(l.second)) || !size(l.one) || !size(l.two)) return null;
  return { lang: l.lang, second: l.second === l.lang ? "" : l.second, one: l.one, two: l.two };
}

export class Pairing {
  constructor(private store: DurableObjectStorage) {}

  get(id: string): Promise<Pair | undefined> { return this.store.get<Pair>(`pk:${id.toLowerCase()}`); }

  /** The screens this phone is paired with. */
  async screensOf(device: string | null): Promise<[string, Pair][]> {
    if (!device) return [];
    const h = await hash(device);
    return [...(await this.store.list<Pair>({ prefix: "pk:" }))].filter(([, p]) => p.phones.includes(h)).map(([k, p]) => [k.slice(3), p]);
  }

  /** The screen itself: only its browser knows the key. */
  async own(id: unknown, key: unknown): Promise<[string, Pair] | null> {
    if (typeof id !== "string" || typeof key !== "string" || !/^[0-9a-f]{6}$/i.test(id)) return null;
    const p = await this.get(id);
    return p && p.key === (await hash(key)) ? [id.toLowerCase(), p] : null;
  }

  async create(at: string, taken: (id: string) => Promise<boolean>): Promise<{ id: string; key: string }> {
    const key = crypto.randomUUID() + crypto.randomUUID();
    let id = "";
    do id = crypto.randomUUID().slice(0, 6); while ((await this.get(id)) || (await taken(id)));
    await this.store.put(`pk:${id}`, { at, key: await hash(key), phones: [], last: Date.now() } satisfies Pair);
    return { id, key };
  }

  /** A new code for this screen; the one before stops working. */
  async offer(id: string): Promise<{ digits: string; leftMs: number }> {
    const p = (await this.get(id))!;
    const ms = p.phones.length ? SPARE_MS : CODE_MS;
    let digits = "";
    do digits = sixDigits(); while (await this.store.get(`pc:${digits}`));
    if (p.digits) await this.store.delete(`pc:${p.digits}`);
    await this.store.put({ [`pc:${digits}`]: { id, until: Date.now() + ms } satisfies Offer, [`pk:${id}`]: { ...p, digits, last: Date.now() } satisfies Pair });
    return { digits, leftMs: ms };
  }

  /** The screen left the page with the code. */
  async withdraw(id: string): Promise<void> {
    const p = await this.get(id);
    if (!p?.digits) return;
    await this.store.delete(`pc:${p.digits}`);
    await this.store.put(`pk:${id}`, { ...p, digits: undefined } satisfies Pair);
  }

  /** A phone typed in a code. Each code works once. */
  async join(digits: string, device: string): Promise<{ id: string } | "wrong" | "full"> {
    const h = await hash(device);   // first: from here on only storage, nobody slips in between
    const o = await this.store.get<Offer>(`pc:${digits}`);
    const p = o && Date.now() < o.until ? await this.get(o.id) : undefined;
    if (!o || !p) return "wrong";
    if (!p.phones.includes(h) && p.phones.length >= MAX_PHONES) return "full";
    await this.store.delete(`pc:${digits}`);
    await this.store.put(`pk:${o.id}`, { ...p, digits: undefined, phones: [...p.phones.filter((x) => x !== h), h], last: Date.now() } satisfies Pair);
    return { id: o.id };
  }

  /** The look of these screens from now on. */
  async setLook(ids: string[], wish: unknown): Promise<Look | null> {
    const l = readLook(wish);
    if (!l) return null;
    const pairs = (await Promise.all(ids.map(async (id) => [id, await this.get(id)] as const))).filter((x): x is [string, Pair] => !!x[1]);
    // Every change gets a later number, also within one millisecond.
    const look: Look = { ...l, at: Math.max(Date.now(), ...pairs.map(([, p]) => (p.look?.at ?? 0) + 1)) };
    for (const [id, p] of pairs) await this.store.put(`pk:${id}`, { ...p, look } satisfies Pair);
    return look;
  }

  /** The screen forgets all its phones. */
  async clear(id: string): Promise<void> { await this.withdraw(id); await this.store.delete(`pk:${id}`); }

  async used(id: string, p: Pair): Promise<void> {
    if (Date.now() - p.last > 86_400_000) await this.store.put(`pk:${id}`, { ...p, last: Date.now() });
  }

  /** True while something is left that has to be forgotten one day. */
  async forgetOld(): Promise<boolean> {
    const pairs = await this.store.list<Pair>({ prefix: "pk:" }), offers = await this.store.list<Offer>({ prefix: "pc:" }), now = Date.now();
    const old = [...[...pairs].filter(([, p]) => now - p.last > (p.phones.length ? KEEP_MS : EMPTY_MS)), ...[...offers].filter(([, o]) => now > o.until)].map(([k]) => k);
    for (let i = 0; i < old.length; i += 128) await this.store.delete(old.slice(i, i + 128));
    return pairs.size + offers.size > old.length;
  }
}
