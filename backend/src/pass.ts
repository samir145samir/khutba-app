/**
 * Which phones have often translated in a mosque. The server keeps no list of
 * people and places: the phone itself carries a signed pass for the place, and
 * the server only checks its own signature. A known phone goes before one that
 * nobody has seen there, because anybody can claim a position.
 */
export interface Pass { lat: number; lon: number; weeks: number[]; last: number }

const WEEK_MS = 7 * 86_400_000, KEEP_MS = 180 * 86_400_000;
/** Translated here in this many different weeks. */
export const KNOWN_WEEKS = 3;

const b64 = (b: Uint8Array) => btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const un64 = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));

export class Passes {
  constructor(private store: DurableObjectStorage, private weekMs = WEEK_MS) {}
  private key?: CryptoKey;

  /** Made once, never leaves the server. */
  private async secret(): Promise<CryptoKey> {
    if (this.key) return this.key;
    let raw = await this.store.get<string>("pass-key");
    if (!raw) { raw = b64(crypto.getRandomValues(new Uint8Array(32))); await this.store.put("pass-key", raw); }
    return (this.key = await crypto.subtle.importKey("raw", un64(raw), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]));
  }

  private bytes(body: string, device: string) { return new TextEncoder().encode(`${body}|${device}`); }

  private async sign(p: Pass, device: string): Promise<string> {
    const body = b64(new TextEncoder().encode(JSON.stringify(p)));
    return `${body}.${b64(new Uint8Array(await crypto.subtle.sign("HMAC", await this.secret(), this.bytes(body, device))))}`;
  }

  /** The passes among these that are real, of this phone and not too old. */
  async read(list: unknown, device: string | null): Promise<Pass[]> {
    const out: Pass[] = [];
    if (!device || !Array.isArray(list)) return out;
    for (const t of list.slice(0, 5)) {
      if (typeof t !== "string" || t.length > 1000) continue;
      try {
        const [body, sig] = t.split(".");
        if (!(await crypto.subtle.verify("HMAC", await this.secret(), un64(sig), this.bytes(body, device)))) continue;
        const p = JSON.parse(new TextDecoder().decode(un64(body))) as Pass;
        if (Date.now() - p.last < KEEP_MS) out.push(p);
      } catch { /* not a pass */ }
    }
    return out;
  }

  /** One more week at this place. */
  async renew(old: Pass | undefined, lat: number, lon: number, device: string): Promise<{ pass: string; known: boolean }> {
    const week = Math.floor(Date.now() / this.weekMs), weeks = [...new Set([...(old?.weeks ?? []), week])].slice(-KNOWN_WEEKS);
    return { pass: await this.sign({ lat: old?.lat ?? lat, lon: old?.lon ?? lon, weeks, last: Date.now() }, device), known: weeks.length >= KNOWN_WEEKS };
  }
}
