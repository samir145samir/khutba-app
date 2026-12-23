import { DurableObject } from "cloudflare:workers";
import { json, type Env } from "./providers";
import { notify, dashboardURL } from "./notify";

/**
 * Knows where live khutbahs are happening. A phone sends its position and
 * gets the session within reach (or a new one when it starts recording).
 * Sessions come only from proximity, never from a mosque database.
 */

interface Entry {
  id: string;
  lat: number;
  lon: number;
  created: number;
  last: number;        // last activity (join, audio)
  listeners: number;
  live: boolean;       // someone is recording right now
}

/** The screen of a mosque: a fixed code that leads to whatever khutbah runs
 *  there, so the TV is set up once and not every Friday. */
interface Screen { lat: number; lon: number; last: number; acc: number }
/** The TV and the recording phone are each a little off, so a screen looks
 *  further than a phone does. */
const SCREEN_RADIUS_M = 300;
/** A screen nobody has opened for this long is forgotten. */
const SCREEN_KEEP_MS = 400 * 86_400_000;

/** Phones within this distance share one session (GPS indoors is imprecise). */
export const JOIN_RADIUS_M = 150;
/** A session without activity for this long no longer counts. */
const STALE_MS = 3 * 60 * 60_000;

export function distanceMeters(aLat: number, aLon: number, bLat: number, bLon: number): number {
  const R = 6_371_000;
  const toRad = (d: number) => (d * Math.PI) / 180;
  const dLat = toRad(bLat - aLat);
  const dLon = toRad(bLon - aLon);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(aLat)) * Math.cos(toRad(bLat)) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

function validCoord(lat: unknown, lon: unknown): lat is number {
  return typeof lat === "number" && typeof lon === "number" && Math.abs(lat) <= 90 && Math.abs(lon) <= 180;
}

/** About 10 m: enough to tell mosques apart, no more is stored. */
const coarse = (x: number) => Math.round(x * 1e4) / 1e4;

export class Directory extends DurableObject<Env> {

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const action = url.pathname.split("/").pop();
    if (action === "locate" && request.method === "POST") return this.locate(await request.json(), request.headers);
    if (action === "touch" && request.method === "POST") return this.touch(await request.json());
    if (action === "usage" && request.method === "POST") return this.usage(await request.json());
    if (action === "budget") return this.budget();
    if (action === "stats") return this.stats(Number(url.searchParams.get("days") ?? "7"));
    if (action === "code") return this.code(url.searchParams);
    if (action === "screen" && request.method === "POST") {
      const b = (await request.json().catch(() => ({}))) as any;
      // Without a position: the place of the khutbah that is open on the phone.
      if (typeof b?.session === "string") {
        const e = await this.ctx.storage.get<Entry>(`s:${b.session}`);
        return e ? json({ code: await this.screenAt(e.lat, e.lon) }) : json({ error: "not found" }, 404);
      }
      if (!validCoord(b?.lat, b?.lon)) return json({ error: "bad position" }, 400);
      return json({ code: await this.screenAt(b.lat, b.lon, Number(b.acc) || 100) });
    }
    return json({ error: "not found" }, 404);
  }

  private async entries(): Promise<Entry[]> {
    const now = Date.now();
    const map = await this.ctx.storage.list<Entry>({ prefix: "s:" });
    const out: Entry[] = [];
    const stale: string[] = [];
    for (const [key, e] of map) {
      if (now - e.last > STALE_MS) stale.push(key);
      else out.push(e);
    }
    if (stale.length) await this.ctx.storage.delete(stale);
    return out;
  }

  /** The nearest khutbah; one that runs right now comes before one that is over. */
  private nearest(list: Entry[], lat: number, lon: number, radius = JOIN_RADIUS_M): Entry | null {
    let best: Entry | null = null, bestDist = Infinity;
    for (const e of list) {
      const d = distanceMeters(lat, lon, e.lat, e.lon);
      if (d <= radius && (!best || (e.live && !best.live) || (e.live === best.live && d < bestDist))) { best = e; bestDist = d; }
    }
    return best;
  }

  /** What an address leads to: a mosque's fixed code, the short code of one
   *  khutbah (first 6 characters of its id), or the id itself. With "screen"
   *  a khutbah's address also gets the fixed code of its place. */
  private async code(q: URLSearchParams): Promise<Response> {
    const code = (q.get("c") ?? "").toLowerCase(), id = q.get("id") ?? "";
    const list = await this.entries();
    if (/^[0-9a-f]{6}$/.test(code)) {
      const key = `p:${code}`, p = await this.ctx.storage.get<Screen>(key);
      if (p) {
        if (Date.now() - p.last > 86_400_000) await this.ctx.storage.put(key, { ...p, last: Date.now() });
        // Not the khutbah of a neighbouring mosque that has its own screen.
        const others = [...(await this.ctx.storage.list<Screen>({ prefix: "p:" }))].filter(([k]) => k !== key).map(([, o]) => o);
        const mine = list.filter((e) => { const d = distanceMeters(p.lat, p.lon, e.lat, e.lon); return d <= JOIN_RADIUS_M / 2 || !others.some((o) => distanceMeters(o.lat, o.lon, e.lat, e.lon) < d); });
        const e = this.nearest(mine, p.lat, p.lon, SCREEN_RADIUS_M);
        return json({ session: e?.id ?? null, live: !!e?.live, code: code.toUpperCase() });
      }
    }
    const hit = list.find((e) => (code ? e.id.replace(/-/g, "").startsWith(code) : e.id === id));
    if (!hit) return json({ session: null, live: false, code: null });
    return json({ session: hit.id, live: hit.live, code: q.get("screen") ? await this.screenAt(hit.lat, hit.lon) : null });
  }

  /** The fixed code of this place; the first person who asks creates it. */
  private async screenAt(lat: number, lon: number, acc = 100): Promise<string> {
    const all = await this.ctx.storage.list<Screen>({ prefix: "p:" });
    let best = "", bestDist = Infinity;
    for (const [key, p] of all) {
      const d = distanceMeters(lat, lon, p.lat, p.lon);
      if (d <= JOIN_RADIUS_M && d < bestDist) { best = key.slice(2); bestDist = d; }
    }
    if (best) {
      // Asked again with a better position: keep that one.
      const p = all.get(`p:${best}`)!;
      if (acc < (p.acc ?? 100)) await this.ctx.storage.put(`p:${best}`, { lat: coarse(lat), lon: coarse(lon), last: Date.now(), acc } satisfies Screen);
    } else {
      const taken = (await this.entries()).map((e) => e.id.replace(/-/g, "").slice(0, 6));
      do best = crypto.randomUUID().slice(0, 6); while (all.has(`p:${best}`) || taken.includes(best));
      await this.ctx.storage.put(`p:${best}`, { lat: coarse(lat), lon: coarse(lon), last: Date.now(), acc } satisfies Screen);
      if (!(await this.ctx.storage.getAlarm())) await this.ctx.storage.setAlarm(Date.now() + STALE_MS);
    }
    return best.toUpperCase();
  }

  /** Nearest active session within reach; with create=true a new one is
   *  opened when there is none. */
  private async locate(body: any, headers: Headers): Promise<Response> {
    const { lat, lon, create } = body ?? {};
    if (!validCoord(lat, lon)) return json({ error: "bad position" }, 400);
    let best = this.nearest(await this.entries(), lat, lon);
    if (!best && create === true) {
      const now = Date.now();
      best = { id: crypto.randomUUID(), lat: coarse(lat), lon: coarse(lon), created: now, last: now, listeners: 0, live: false };
      await this.ctx.storage.put(`s:${best.id}`, best);
      const next = await this.ctx.storage.getAlarm();
      if (!next || next > now + STALE_MS) await this.ctx.storage.setAlarm(now + STALE_MS);
      // Statistics: which mosque this khutbah belongs to (city level, no person).
      // Nothing at all when the person turned statistics off; a name only if
      // Apple Maps knows a mosque there, never a street.
      if (this.env.STATS && body?.stats !== false) {
        try {
          await this.env.STATS.get(this.env.STATS.idFromName("global")).fetch("https://stats/session", {
            method: "POST",
            body: JSON.stringify({ session: best.id, lat, lon, place: body?.mosque === true ? body?.place ?? "" : "",
                                   city: headers.get("x-cf-city") ?? "", country: headers.get("x-cf-country") ?? "" }),
          });
        } catch { /* not critical */ }
      }
    }
    return json(best ? { session: best.id, live: best.live, listeners: best.listeners }
                     : { session: null });
  }

  /** Sessions report activity so they stay findable. */
  private async touch(body: any): Promise<Response> {
    const id = body?.id;
    if (typeof id !== "string") return json({ error: "bad id" }, 400);
    const e = await this.ctx.storage.get<Entry>(`s:${id}`);
    if (!e) return json({ ok: false });
    e.last = Date.now();
    if (typeof body.listeners === "number") e.listeners = body.listeners;
    if (typeof body.live === "boolean") e.live = body.live;
    await this.ctx.storage.put(`s:${id}`, e);
    return json({ ok: true });
  }

  // MARK: Costs: counted per day, with a daily budget as emergency stop.

  private day(offset = 0): string {
    return new Date(Date.now() - offset * 86_400_000).toISOString().slice(0, 10);
  }

  private async usage(m: any): Promise<Response> {
    const key = `u:${this.day()}`;
    const u = (await this.ctx.storage.get<any>(key)) ?? { usd: 0, inTok: 0, cachedTok: 0, outTok: 0, audioSec: 0, calls: 0 };
    for (const k of ["usd", "inTok", "cachedTok", "outTok", "audioSec"]) u[k] += Number(m?.[k]) || 0;
    u.calls += 1;
    await this.ctx.storage.put(key, u);
    const limit = this.limit();
    for (const [share, prio] of [[0.8, 4], [1, 5]] as const) {
      if (u.usd >= limit * share) {
        await notify(this.env, this.ctx.storage, {
          key: `budget${share}:${this.day()}`, cooldownMin: Infinity, priority: prio, tags: ["money_with_wings"],
          title: share === 1 ? "Tagesbudget erreicht: Übersetzung pausiert" : "Tagesbudget zu 80 % verbraucht",
          message: `Heute ${u.usd.toFixed(2)} $ von ${limit} $.` + (share === 1 ? " Bis Mitternacht (UTC) wird nicht mehr übersetzt. Budget anpassen: DAILY_BUDGET_USD." : ""),
          click: dashboardURL(this.env),
        });
      }
    }
    return json({ ok: true });
  }

  private limit(): number {
    const v = Number((this.env as any).DAILY_BUDGET_USD);
    return Number.isFinite(v) && v > 0 ? v : 10;
  }

  private async budget(): Promise<Response> {
    const u = await this.ctx.storage.get<any>(`u:${this.day()}`);
    const usd = u?.usd ?? 0;
    return json({ ok: usd < this.limit(), usd, limit: this.limit() });
  }

  /** Costs of the last 7 days and how many khutbahs are live (no personal data). */
  private async stats(n = 7): Promise<Response> {
    const days = [];
    for (let i = 0; i < Math.min(Math.max(n, 1), 91); i++) {
      const d = this.day(i);
      const u = await this.ctx.storage.get<any>(`u:${d}`);
      if (u) days.push({ day: d, usd: Math.round(u.usd * 1000) / 1000, audioMinutes: Math.round(u.audioSec / 60),
                         cachedShare: u.inTok ? Math.round((u.cachedTok / u.inTok) * 100) / 100 : 0, calls: u.calls });
    }
    const liveEntries = (await this.entries()).filter((e) => e.live);
    const today = await this.ctx.storage.get<any>(`u:${this.day()}`);
    return json({ dailyBudgetUsd: this.limit(), liveNow: liveEntries.length,
                  readersNow: liveEntries.reduce((n, e) => n + (e.listeners || 0), 0), usdToday: Math.round((today?.usd ?? 0) * 1000) / 1000, days });
  }

  /** Positions are forgotten once a khutbah is over, also when nobody asks. */
  async alarm(): Promise<void> {
    const live = (await this.entries()).length;
    const screens = await this.ctx.storage.list<Screen>({ prefix: "p:" });
    const old = [...screens].filter(([, p]) => Date.now() - p.last > SCREEN_KEEP_MS).map(([k]) => k);
    for (let i = 0; i < old.length; i += 128) await this.ctx.storage.delete(old.slice(i, i + 128));
    if (live) await this.ctx.storage.setAlarm(Date.now() + STALE_MS);
    else if (screens.size > old.length) await this.ctx.storage.setAlarm(Date.now() + 86_400_000);
  }
}
