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

export class Directory extends DurableObject<Env> {

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const action = url.pathname.split("/").pop();
    if (action === "locate" && request.method === "POST") return this.locate(await request.json(), request.headers);
    if (action === "touch" && request.method === "POST") return this.touch(await request.json());
    if (action === "usage" && request.method === "POST") return this.usage(await request.json());
    if (action === "budget") return this.budget();
    if (action === "stats") return this.stats(Number(url.searchParams.get("days") ?? "7"));
    if (action === "code") {
      // Short code (first 6 characters of the id) -> full session id.
      const code = (url.searchParams.get("c") ?? "").toLowerCase();
      if (!/^[0-9a-f]{6}$/.test(code)) return json({ session: null });
      const hit = (await this.entries()).find((e) => e.id.replace(/-/g, "").startsWith(code));
      return json({ session: hit?.id ?? null });
    }
    if (action === "nearby") {
      return this.nearby(Number(url.searchParams.get("lat")), Number(url.searchParams.get("lon")),
                         Number(url.searchParams.get("km") ?? "50"));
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

  /** Nearest active session within reach; with create=true a new one is
   *  opened when there is none. */
  private async locate(body: any, headers: Headers): Promise<Response> {
    const { lat, lon, create } = body ?? {};
    if (!validCoord(lat, lon)) return json({ error: "bad position" }, 400);
    let best: Entry | null = null;
    let bestDist = Infinity;
    for (const e of await this.entries()) {
      const d = distanceMeters(lat, lon, e.lat, e.lon);
      if (d <= JOIN_RADIUS_M && d < bestDist) { best = e; bestDist = d; }
    }
    if (!best && create === true) {
      const now = Date.now();
      best = { id: crypto.randomUUID(), lat, lon, created: now, last: now, listeners: 0, live: false };
      await this.ctx.storage.put(`s:${best.id}`, best);
      bestDist = 0;
      // Statistics: which mosque this khutbah belongs to (city level, no person).
      if (this.env.STATS) {
        try {
          await this.env.STATS.get(this.env.STATS.idFromName("global")).fetch("https://stats/session", {
            method: "POST",
            body: JSON.stringify({ session: best.id, lat, lon, place: body?.place ?? "",
                                   city: headers.get("x-cf-city") ?? "", country: headers.get("x-cf-country") ?? "" }),
          });
        } catch { /* not critical */ }
      }
    }
    return json(best ? { session: best.id, distance: Math.round(bestDist), live: best.live, listeners: best.listeners }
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

  /** Live sessions around a point, for the map. */
  private async nearby(lat: number, lon: number, km: number): Promise<Response> {
    if (!validCoord(lat, lon)) return json({ error: "bad position" }, 400);
    const limit = Math.min(Math.max(km, 1), 500) * 1000;
    const sessions = (await this.entries())
      .map((e) => ({ e, d: distanceMeters(lat, lon, e.lat, e.lon) }))
      .filter((x) => x.d <= limit && Date.now() - x.e.last < 60 * 60_000)
      .sort((a, b) => a.d - b.d)
      .slice(0, 200)
      .map(({ e, d }) => ({ id: e.id, lat: e.lat, lon: e.lon, live: e.live, listeners: e.listeners, distance: Math.round(d) }));
    return json({ sessions });
  }
}
