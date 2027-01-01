import { DurableObject } from "cloudflare:workers";
import { json, type Env } from "./providers";
import { notify, sendHeld, dashboardURL, type Note } from "./notify";
import { localDay, NEW_UNTIL } from "./days";
import { Pairing } from "./pairing";
import { Passes, KNOWN_WEEKS } from "./pass";
import { HINTS, hintFor, validBuild, type Release } from "./updates";

/**
 * Knows where live khutbahs are happening. A phone that reads sends only a
 * cell of about 1 km and picks the khutbah itself (SessionClient.swift); a
 * phone that records sends its position and gets the session within reach or
 * a new one. App versions before 25 Dec 2026 send the position in both cases.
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
  name?: string;       // the mosque's name from the phone that records, for the readers
  city?: string;       // and its town, for their archive
  /** Opened by a phone that is paired with these screens (pairing.ts): only
   *  their phones may record here. */
  screens?: string[];
  /** Phones here that have often translated in this mosque (pass.ts). Forgotten
   *  with the khutbah, told to nobody. */
  knownBy?: string[];
  /** One of them records right now. */
  known?: boolean;
}

/** What one internet address did (only in memory, never stored). */
interface Visitor { opened: number[]; usd: number; screens: number; cells: Map<string, number>; reports: number[]; pairs: number; misses: number[] }

/** Somebody reported a khutbah (app or browser). Nothing about who it was. */
interface Report {
  at: number; reason: string; note: string; lang: string; session: string; mosque: string;
  /** The last sentences. "phone": the server had forgotten them, so they are
   *  what the phone of the person sent and may be invented. */
  text: string[]; from: "server" | "phone";
}
export const REASONS = ["wrong", "abuse", "consent", "other"];
/** Reports and the numbers of blocked phones are forgotten after 30 days. */
const KEEP_MS = 30 * 86_400_000;
const MAX_REPORTS = 300;

/** Home networks get a whole block of IPv6 addresses: count the block (the
 *  first four groups, its /64). Cloudflare can write the same address short
 *  ("2a01::1") or long, so "::" is expanded first; otherwise two addresses of
 *  one block could look like two blocks and slip past the per-address limits. */
export function network(ip: string | null): string {
  if (!ip) return "?";
  if (!ip.includes(":")) return ip; // IPv4
  const low = ip.toLowerCase().replace(/%.*$/, ""); // drop any zone id
  const [head, tail] = low.split("::");
  const h = head ? head.split(":") : [];
  let groups: string[];
  if (tail === undefined) {
    groups = h; // no "::"
  } else {
    const t = tail ? tail.split(":") : [];
    groups = [...h, ...Array(Math.max(0, 8 - h.length - t.length)).fill("0"), ...t];
  }
  return groups.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, "") || "0").join(":");
}

/** The screen of a mosque: a fixed code that leads to whatever khutbah runs
 *  there, so the TV is set up once and not every Friday. */
interface Screen { lat: number; lon: number; last: number; acc: number; home?: [number, number];
  /** A phone wants to connect with the TV here: opened within this time, the
   *  page shows the code by itself. */
  asked?: number }
const ASKED_MS = 15 * 60_000;
/** A better position moves a screen at most this far from where it was made. */
const SCREEN_MOVE_M = 60;
/** The TV and the recording phone are each a little off, so a screen looks
 *  further than a phone does. */
const SCREEN_RADIUS_M = 300;
/** A paired phone is trusted, so its position may be further off. Beyond this
 *  it is in another mosque, and its khutbah does not belong on this screen. */
const PAIRED_RADIUS_M = 1000;
/** A screen nobody has opened for this long is forgotten. */
const SCREEN_KEEP_MS = 400 * 86_400_000;

/** Phones within this distance share one session (GPS indoors is imprecise). */
export const JOIN_RADIUS_M = 150;
/** Readers name a cell of this many degrees (at most 1.1 km), never a finer one. */
const CELL_DEG = 0.01;
/** From the middle of a cell: half its diagonal (790 m at the equator) and the
 *  join radius, so a phone at the very edge still gets its khutbah. */
const CELL_REACH_M = 1000;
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

  private pairing = new Pairing(this.ctx.storage);
  private passes = new Passes(this.ctx.storage, Number((this.env as any).PASS_WEEK_MS) || undefined);

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const action = url.pathname.split("/").pop();
    if (action === "locate" && request.method === "POST") return this.locate(await request.json(), request.headers);
    if (action === "touch" && request.method === "POST") return this.touch(await request.json());
    if (action === "usage" && request.method === "POST") return this.usage(await request.json());
    if (action === "budget") return this.budget(url.searchParams);
    if (action === "open" && request.method === "POST") return this.setOpen(await request.json().catch(() => null));
    if (action === "stop" && request.method === "POST") return this.setStop(await request.json().catch(() => null));
    if (action === "remove" && request.method === "POST") return this.remove(await request.json().catch(() => null));
    if (action === "report" && request.method === "POST") return this.report(await request.json().catch(() => null), request.headers);
    if (action === "report-done" && request.method === "POST") return this.reportDone(await request.json().catch(() => null));
    if (action === "held") { await sendHeld(this.env, this.ctx.storage); return json({ ok: true }); }
    if (action === "release" && request.method === "POST") return this.addRelease(await request.json().catch(() => null));
    if (action === "update" && request.method === "POST") return this.setHint(await request.json().catch(() => null));
    if (action === "app") return json(hintFor(Number(url.searchParams.get("build")), await this.releases()));
    if (action === "guard") return json(await this.guard());
    if (action === "stats") return this.stats(Number(url.searchParams.get("days") ?? "7"));
    if (action === "code") return this.code(url.searchParams);
    if (action === "pass" && request.method === "POST") return this.pass(await request.json().catch(() => null), request.headers.get("x-device-id"));
    if (action === "may") return this.may(url.searchParams);
    if (action === "tv" && request.method === "POST") return this.tv(url.searchParams.get("do") ?? "", await request.json().catch(() => null), request.headers);
    if (action === "screen" && request.method === "POST") {
      const b = (await request.json().catch(() => ({}))) as any;
      // Without a position: the place of the khutbah that is open on the phone.
      if (typeof b?.session === "string") {
        const e = await this.ctx.storage.get<Entry>(`s:${b.session}`);
        if (e && b.pair === true) return json({ code: await this.askedAt(await this.screenAt(e.lat, e.lon)) });
        return e ? json({ code: (await this.screensHere(request.headers.get("x-device-id"), e.lat, e.lon))[0]?.toUpperCase() ?? (await this.screenAt(e.lat, e.lon)) }) : json({ error: "not found" }, 404);
      }
      if (!validCoord(b?.lat, b?.lon)) return json({ error: "bad position" }, 400);
      const who = this.visitor(request.headers.get("cf-connecting-ip"));
      const code = await this.screenAt(b.lat, b.lon, Math.min(1000, Math.max(5, Number(b.acc) || 100)), who);
      if (!code) return json({ error: "too many" }, 429);
      if (b.pair === true) return json({ code: await this.askedAt(code) });
      // A paired phone gets the address of its own TV, which is protected.
      return json({ code: (await this.screensHere(request.headers.get("x-device-id"), b.lat, b.lon))[0]?.toUpperCase() ?? code });
    }
    return json({ error: "not found" }, 404);
  }

  private visitors = new Map<string, Visitor>();
  private visitorDay = "";

  private visitor(ip: string | null): Visitor {
    // A new day starts with an empty memory (as the privacy page promises).
    if (this.visitorDay !== this.day()) { this.visitorDay = this.day(); this.visitors.clear(); }
    const key = network(ip);
    let v = this.visitors.get(key);
    if (!v) this.visitors.set(key, (v = { opened: [], usd: 0, screens: 0, cells: new Map(), reports: [], pairs: 0, misses: [] }));
    return v;
  }

  private setting(key: string, normal: number): number {
    const v = Number((this.env as any)[key]);
    return Number.isFinite(v) && v > 0 ? v : normal;
  }

  // MARK: Which days

  private async isOpen(zone: string | null): Promise<boolean> {
    if (await this.stopped()) return false;
    if ((this.env as any).OPEN_ALWAYS) return true;
    if (!(await this.fridaysOnly())) return true;
    const d = localDay(Date.now(), zone);
    return d.friday || !!(await this.ctx.storage.get(`o:${d.date}`));
  }

  /** The owner's choice in the dashboard; every day until they choose otherwise. */
  private async fridaysOnly(): Promise<boolean> { return !!(await this.ctx.storage.get("fridays-only")); }

  // MARK: The owner's stop switch, reports, taking a khutbah down

  private async stopped(): Promise<boolean> { return !!(await this.ctx.storage.get("stop")); }
  private async banned(device: string | null): Promise<boolean> {
    const at = device ? await this.ctx.storage.get<number>(`ban:${device}`) : undefined;
    return !!at && Date.now() - at < KEEP_MS;
  }

  private session(id: string, path: string): Promise<Response> {
    return this.env.SESSIONS!.get(this.env.SESSIONS!.idFromName(id)).fetch(`https://session/${path}`, { method: "POST" });
  }

  /** On: nothing is translated any more, anywhere, until it is switched off.
   *  What is already on the phones stays. */
  private async setStop(b: any): Promise<Response> {
    if (typeof b?.on !== "boolean") return json({ error: "bad switch" }, 400);
    if (b.on) await this.ctx.storage.put("stop", Date.now()); else await this.ctx.storage.delete("stop");
    // Told at once; whoever misses it is refused with the next sentence.
    if (b.on) await Promise.all((await this.entries()).map((e) => this.session(e.id, "halt").catch(() => undefined)));
    return json(await this.guard());
  }

  /** Takes one khutbah down: its text is deleted everywhere but in the
   *  archives on the phones, and the phone that recorded it can send nothing
   *  for 30 days. The mosque can start a new one at once. */
  private async remove(b: any): Promise<Response> {
    const id = b?.session;
    if (typeof id !== "string" || !/^[A-Za-z0-9-]{6,64}$/.test(id)) return json({ error: "bad id" }, 400);
    await this.ctx.storage.delete(`s:${id}`);
    // Whoever wrote what was reported, not who happens to record by now.
    const at = Math.max(0, ...[...(await this.ctx.storage.list<Report>({ prefix: "rep:" })).values()].filter((r) => r.session === id).map((r) => r.at));
    const { host } = (await (await this.session(id, `remove?at=${at || Date.now()}`)).json()) as { host: string | null };
    if (host) { await this.ctx.storage.put(`ban:${host}`, Date.now()); await this.wakeIn(86_400_000); }
    return json(await this.guard());
  }

  private async report(b: any, headers: Headers): Promise<Response> {
    const id = b?.session;
    if (typeof id !== "string" || !/^[A-Za-z0-9-]{6,64}$/.test(id) || !REASONS.includes(b?.reason)) return json({ error: "bad report" }, 400);
    const who = this.visitor(headers.get("cf-connecting-ip")), now = Date.now();
    who.reports = who.reports.filter((t) => now - t < 3_600_000);
    if (who.reports.length >= this.setting("IP_REPORTS_PER_HOUR", 20)) return json({ error: "too many" }, 429);
    who.reports.push(now);
    const short = (x: unknown, n: number) => (typeof x === "string" ? x.replace(/\s+/g, " ").trim().slice(0, n) : "");
    const lang = short(b.lang, 2), e = await this.ctx.storage.get<Entry>(`s:${id}`);
    let text: string[] = [], from: Report["from"] = "server";
    if (e) { try { text = ((await (await this.session(id, `excerpt?lang=${encodeURIComponent(lang)}`)).json()) as { text: string[] }).text; } catch { /* then without */ } }
    if (!text.length && Array.isArray(b.text)) { from = "phone"; text = b.text.slice(-6).map((t: unknown) => short(t, 600)).filter(Boolean); }
    const r: Report = { at: now, reason: b.reason, note: short(b.note, 500), lang, session: id, mosque: e?.name ?? "", text, from };
    const old = [...(await this.ctx.storage.list({ prefix: "rep:" })).keys()];
    if (old.length >= MAX_REPORTS) await this.ctx.storage.delete(old.slice(0, old.length - MAX_REPORTS + 1).slice(0, 128));
    await this.ctx.storage.put(`rep:${now}-${crypto.randomUUID().slice(0, 8)}`, r);
    await this.wakeIn(86_400_000);
    // Only that there is one: what it says stays on the server.
    this.tell({ key: "report", cooldownMin: 15, priority: b.reason === "abuse" ? 5 : 4, tags: ["triangular_flag_on_post"], title: "Eine Khutba wurde gemeldet", message: "Bitte im Dashboard ansehen.", click: dashboardURL(this.env) });
    return json({ ok: true });
  }

  private async reportDone(b: any): Promise<Response> {
    if (typeof b?.id !== "string" || !b.id.startsWith("rep:")) return json({ error: "bad id" }, 400);
    await this.ctx.storage.delete(b.id);
    return json(await this.guard());
  }

  /** For the dashboard. */
  private async guard() {
    await this.forgetOld();
    const running = await this.entries();
    return {
      stopped: await this.stopped(),
      everyDay: !(await this.fridaysOnly()),
      releases: (await this.releases()).slice(0, 5),
      running: running.map((e) => ({ session: e.id, mosque: e.name ?? "", live: e.live, listeners: e.listeners, since: e.created })),
      reports: [...(await this.ctx.storage.list<Report>({ prefix: "rep:" }))].reverse().map(([id, r]) => ({ id, ...r, running: running.some((e) => e.id === r.session) })),
    };
  }

  /** True while there is something that has to be forgotten one day. */
  private async forgetOld(): Promise<boolean> {
    const reports = await this.ctx.storage.list<Report>({ prefix: "rep:" }), bans = await this.ctx.storage.list<number>({ prefix: "ban:" });
    const old = [...[...reports].filter(([, r]) => Date.now() - r.at > KEEP_MS), ...[...bans].filter(([, t]) => Date.now() - t > KEEP_MS)].map(([k]) => k);
    for (let i = 0; i < old.length; i += 128) await this.ctx.storage.delete(old.slice(i, i + 128));
    return reports.size + bans.size > old.length;
  }

  // MARK: Versions of the app (updates.ts)

  /** Newest first. */
  private async releases(): Promise<Release[]> {
    return [...(await this.ctx.storage.list<Release>({ prefix: "rel:" })).values()].sort((a, b) => b.build - a.build);
  }

  /** A version everyone can load now (.github/workflows/app-versions.yml). Known ones keep the owner's choice. */
  private async addRelease(b: any): Promise<Response> {
    if (!validBuild(b?.build)) return json({ error: "bad build" }, 400);
    const key = `rel:${b.build}`;
    if (!(await this.ctx.storage.get(key))) await this.ctx.storage.put(key, { build: b.build, since: Date.now(), hint: "must" } satisfies Release);
    return json({ ok: true });
  }

  private async setHint(b: any): Promise<Response> {
    if (!validBuild(b?.build) || !HINTS.includes(b?.hint)) return json({ error: "bad choice" }, 400);
    const key = `rel:${b.build}`, r = await this.ctx.storage.get<Release>(key);
    if (!r) return json({ error: "unknown version" }, 404);
    await this.ctx.storage.put(key, { ...r, hint: b.hint });
    return json(await this.guard());
  }

  private async wakeIn(ms: number) {
    if (!(await this.ctx.storage.getAlarm())) await this.ctx.storage.setAlarm(Date.now() + ms);
  }

  private async setOpen(b: any): Promise<Response> {
    if (typeof b?.everyDay === "boolean") {
      if (b.everyDay) await this.ctx.storage.delete("fridays-only"); else await this.ctx.storage.put("fridays-only", true);
      return json(await this.guard());
    }
    if (typeof b?.day !== "string" || !/^20\d\d-\d\d-\d\d$/.test(b.day)) return json({ error: "bad day" }, 400);
    if (b.on === true) await this.ctx.storage.put(`o:${b.day}`, true); else await this.ctx.storage.delete(`o:${b.day}`);
    return json({ openDays: await this.openDays() });
  }

  private async openDays(): Promise<string[]> {
    const past = this.day(2), keys = [...(await this.ctx.storage.list({ prefix: "o:" })).keys()].map((k) => k.slice(2));
    const old = keys.filter((d) => d < past);
    if (old.length) await this.ctx.storage.delete(old.map((d) => `o:${d}`));
    return keys.filter((d) => d >= past);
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

  /** The nearest khutbah. One that runs right now comes before one that is over. */
  private nearest(list: Entry[], lat: number, lon: number, radius = JOIN_RADIUS_M): Entry | null {
    const near = list.map((e) => ({ e, d: distanceMeters(lat, lon, e.lat, e.lon) })).filter((x) => x.d <= radius);
    near.sort((a, b) => Number(b.e.live) - Number(a.e.live) || a.d - b.d);
    return near[0]?.e ?? null;
  }

  // MARK: Phones paired with a screen (pairing.ts)

  /** Wrong codes of everyone together, within an hour. */
  private misses: number[] = [];
  /** And of one phone. */
  private phoneMisses = new Map<string, number[]>();

  private async tv(what: string, b: any, headers: Headers): Promise<Response> {
    const who = this.visitor(headers.get("cf-connecting-ip")), now = Date.now();
    // The phone. A million codes: nobody gets to try many.
    if (what === "pair") {
      const device = headers.get("x-device-id") ?? "", digits = String(b?.code ?? "");
      if (device.length < 16 || !/^\d{6}$/.test(digits)) return json({ error: "bad code" }, 400);
      const recent = (l: number[]) => l.filter((t) => now - t < 3_600_000);
      if (this.phoneMisses.size > 5000) this.phoneMisses.clear();
      const own = recent(this.phoneMisses.get(device) ?? []);
      who.misses = recent(who.misses); this.misses = recent(this.misses);
      if (own.length >= 10 || who.misses.length >= this.setting("IP_PAIR_MISSES_PER_HOUR", 100) || this.misses.length >= 5000) return json({ error: "too many" }, 429);
      const got = await this.pairing.join(digits, device);
      if (got === "wrong") { this.phoneMisses.set(device, [...own, now]); who.misses.push(now); this.misses.push(now); return json({ error: "wrong code" }, 404); }
      if (got === "full") return json({ error: "too many phones" }, 409);
      // It records already: the TV takes over this khutbah, and nobody who reads loses it.
      return json({ ok: true, taken: typeof b.session === "string" && (await this.takeOver(got.id, b.session, device)) });
    }
    // The phone asks how its screens look, or changes it. All of them: whoever
    // has two in one mosque wants the same on both.
    if (what === "look") {
      const device = headers.get("x-device-id") ?? "", screens = device.length < 16 ? [] : await this.pairing.screensOf(device);
      // Not 404: that is also what a server says that does not know this yet.
      if (!screens.length) return json({ error: "not connected", code: "unpaired" }, 410);
      if (!b?.look) return json({ look: screens.map(([, p]) => p.look).filter((l) => !!l).sort((x, y) => y!.at - x!.at)[0] ?? null });
      const ids = screens.map(([id]) => id), look = await this.pairing.setLook(ids, b.look);
      if (!look) return json({ error: "bad look" }, 400);
      // While a khutbah runs the screen does not ask: it is told.
      const running = (await this.entries()).filter((e) => e.screens?.some((s) => ids.includes(s)));
      await Promise.all(running.map((e) => this.session(e.id, `look?look=${encodeURIComponent(JSON.stringify(look))}`).catch(() => undefined)));
      return json({ look });
    }
    // The screen.
    let mine = await this.pairing.own(b?.id, b?.key), key: string | undefined;
    if (what === "code") {
      if (!mine) {
        const code = String(b?.code ?? "").toLowerCase();
        const at = /^[0-9a-f]{6}$/.test(code) ? ((await this.ctx.storage.get(`p:${code}`)) ? code : (await this.pairing.get(code))?.at) : undefined;
        if (!at) return json({ error: "not found" }, 404);
        if (++who.pairs > this.setting("IP_PAIRS_PER_DAY", 100)) return json({ error: "too many" }, 429);
        const running = await this.entries();
        const made = await this.pairing.create(at, async (id) => !!(await this.ctx.storage.get(`p:${id}`)) || running.some((e) => e.id.startsWith(id)));
        key = made.key;
        mine = [made.id, (await this.pairing.get(made.id))!];
        await this.wakeIn(86_400_000);
      }
      const [id, p] = mine;
      return json({ id: id.toUpperCase(), at: p.at.toUpperCase(), phones: p.phones.length, ...(key ? { key } : {}), ...(await this.pairing.offer(id)) });
    }
    if (!mine) return json({ error: "not found" }, 404);
    if (what === "state") return json({ phones: mine[1].phones.length, open: !!mine[1].digits });
    if (what === "done") { await this.pairing.withdraw(mine[0]); return json({ phones: mine[1].phones.length }); }
    if (what === "show") { const look = await this.pairing.setLook([mine[0]], b.look); return look ? json({ look }) : json({ error: "bad look" }, 400); }
    if (what === "clear") { await this.pairing.clear(mine[0]); return json({ ok: true }); }
    return json({ error: "not found" }, 404);
  }

  private async takeOver(id: string, session: string, device: string): Promise<boolean> {
    const e = await this.ctx.storage.get<Entry>(`s:${session}`), p = await this.pairing.get(id), place = p && (await this.ctx.storage.get<Screen>(`p:${p.at}`));
    if (!e || !place || distanceMeters(e.lat, e.lon, place.lat, place.lon) > PAIRED_RADIUS_M) return false;
    if (e.screens && !(await this.pairing.screensOf(device)).some(([s]) => e.screens!.includes(s))) return false;
    try {
      const r = (await (await this.env.SESSIONS.get(this.env.SESSIONS.idFromName(session)).fetch(`https://session/guard?device=${encodeURIComponent(device)}${e.screens ? "&spare=1" : ""}`)).json()) as { ok: boolean };
      if (!r.ok) return false;
    } catch { return false; }
    const now = await this.ctx.storage.get<Entry>(`s:${session}`);   // may have changed meanwhile
    if (!now) return false;
    await this.ctx.storage.put(`s:${session}`, { ...now, screens: [...new Set([...(now.screens ?? []), id])] });
    return true;
  }

  /** The screens of this phone in the mosque that is nearest. */
  private async screensHere(device: string | null, lat: number, lon: number): Promise<string[]> {
    const near: { id: string; place: Screen; d: number }[] = [];
    for (const [id, p] of await this.pairing.screensOf(device)) {
      const place = await this.ctx.storage.get<Screen>(`p:${p.at}`);
      const d = place ? distanceMeters(lat, lon, place.lat, place.lon) : Infinity;
      if (place && d <= PAIRED_RADIUS_M) near.push({ id, place, d });
    }
    const first = near.sort((a, b) => a.d - b.d)[0]?.place;
    return near.filter((n) => distanceMeters(n.place.lat, n.place.lon, first.lat, first.lon) <= JOIN_RADIUS_M).map((n) => n.id);
  }

  /** May this phone record in this khutbah? */
  private async may(q: URLSearchParams): Promise<Response> {
    const e = await this.ctx.storage.get<Entry>(`s:${q.get("session")}`);
    const known = !!e?.knownBy?.includes(q.get("device") ?? "");
    if (!e?.screens) return json({ guarded: false, ok: true, known });
    return json({ guarded: true, known, ok: (await this.pairing.screensOf(q.get("device"))).some(([id]) => e.screens!.includes(id)) });
  }

  /** The phone has translated for a while: a pass for this place, or one more
   *  week in the one it has. */
  private async pass(b: any, device: string | null): Promise<Response> {
    const e = typeof b?.session === "string" ? await this.ctx.storage.get<Entry>(`s:${b.session}`) : undefined;
    if (!e || !device || device.length < 16 || (await this.banned(device))) return json({ error: "not found" }, 404);
    const { sec, alone } = (await (await this.session(e.id, `worked?device=${encodeURIComponent(device)}`)).json()) as { sec: number; alone: boolean };
    if (sec < this.setting("PASS_SEC", 600)) return json({ error: "too early" }, 409);
    const old = (await this.passes.read(b.passes, device)).find((p) => distanceMeters(p.lat, p.lon, e.lat, e.lon) <= JOIN_RADIUS_M);
    const { pass, known } = await this.passes.renew(old, e.lat, e.lon, device);
    const now = await this.ctx.storage.get<Entry>(`s:${e.id}`);
    if (known && alone && now && !now.knownBy) await this.ctx.storage.put(`s:${e.id}`, { ...now, knownBy: [device], known: true });
    return json({ pass, lat: old?.lat ?? e.lat, lon: old?.lon ?? e.lon });
  }

  private asks(p?: Screen): { ask?: true } { return p?.asked && Date.now() - p.asked < ASKED_MS ? { ask: true } : {}; }

  /** What a paired screen shows: only khutbahs of its own phones. */
  private async codeOfScreen(id: string, list: Entry[]): Promise<Response | null> {
    const p = await this.pairing.get(id);
    if (!p?.phones.length) return null;
    await this.pairing.used(id, p);
    const key = `p:${p.at}`, place = await this.ctx.storage.get<Screen>(key);
    if (place && Date.now() - place.last > 86_400_000) await this.ctx.storage.put(key, { ...place, last: Date.now() });
    const e = list.filter((e) => e.screens?.includes(id)).sort((a, b) => Number(b.live) - Number(a.live) || b.last - a.last)[0];
    // Somebody else translates here: the TV says why it stays empty.
    const other = !e?.live && !!place && list.some((o) => o.live && !o.screens?.includes(id) && distanceMeters(o.lat, o.lon, place.lat, place.lon) <= SCREEN_RADIUS_M);
    return json({ session: e?.id ?? null, live: !!e?.live, code: id.toUpperCase(), phones: p.phones.length, ...(p.look ? { look: p.look } : {}), ...this.asks(place), ...(other ? { other } : {}) });
  }

  /** For people who find a khutbah by location: a paired phone can open one
   *  next to another, and anybody can pair a screen of their own. So it does
   *  not draw readers away from the one that was there first. */
  private forReaders(all: Entry[]): Entry[] {
    // A phone that is known in this mosque goes before all others.
    const list = all.filter((e) => e.known || !all.some((o) => o.known && o.live && distanceMeters(o.lat, o.lon, e.lat, e.lon) <= JOIN_RADIUS_M));
    return list.filter((e) => !e.screens || e.known || !list.some((o) => o !== e && o.live && o.created < e.created && distanceMeters(o.lat, o.lon, e.lat, e.lon) <= JOIN_RADIUS_M));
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
        const mine = this.forReaders(list).filter((e) => { const d = distanceMeters(p.lat, p.lon, e.lat, e.lon); return d <= JOIN_RADIUS_M / 2 || !others.some((o) => distanceMeters(o.lat, o.lon, e.lat, e.lon) < d); });
        const e = this.nearest(mine, p.lat, p.lon, SCREEN_RADIUS_M);
        return json({ session: e?.id ?? null, live: !!e?.live, code: code.toUpperCase(), ...this.asks(p) });
      }
      const paired = await this.codeOfScreen(code, list);
      if (paired) return paired;
    }
    // Only the whole code: with less of it, all running khutbahs could be listed.
    const hit = list.find((e) => (code ? code.length === 6 && e.id.replace(/-/g, "").startsWith(code) : e.id === id));
    if (!hit) return json({ session: null, live: false, code: null });
    return json({ session: hit.id, live: hit.live, code: q.get("screen") ? await this.screenAt(hit.lat, hit.lon) : null });
  }

  /** From this address the TV goes straight to the code for the phone. */
  private async askedAt(code: string): Promise<string> {
    const key = `p:${code.toLowerCase()}`, p = await this.ctx.storage.get<Screen>(key);
    if (p) await this.ctx.storage.put(key, { ...p, asked: Date.now() } satisfies Screen);
    return code;
  }

  /** The fixed code of this place; the first person who asks creates it. */
  private async screenAt(lat: number, lon: number, acc = 100, who?: Visitor): Promise<string> {
    const all = await this.ctx.storage.list<Screen>({ prefix: "p:" });
    let best = "", bestDist = Infinity;
    for (const [key, p] of all) {
      const d = distanceMeters(lat, lon, p.lat, p.lon);
      if (d <= JOIN_RADIUS_M && d < bestDist) { best = key.slice(2); bestDist = d; }
    }
    if (best) {
      // Asked again with a better position: keep that one.
      const p = all.get(`p:${best}`)!;
      const home = p.home ?? [p.lat, p.lon];
      if (acc < (p.acc ?? 100) && distanceMeters(lat, lon, home[0], home[1]) <= SCREEN_MOVE_M) await this.ctx.storage.put(`p:${best}`, { lat: coarse(lat), lon: coarse(lon), last: Date.now(), acc, home } satisfies Screen);
    } else {
      if (who && ++who.screens > this.setting("IP_SCREENS_PER_DAY", 20)) return "";
      const taken = (await this.entries()).map((e) => e.id.replace(/-/g, "").slice(0, 6));
      do best = crypto.randomUUID().slice(0, 6); while (all.has(`p:${best}`) || taken.includes(best) || (await this.pairing.get(best)));
      await this.ctx.storage.put(`p:${best}`, { lat: coarse(lat), lon: coarse(lon), last: Date.now(), acc } satisfies Screen);
      if (!(await this.ctx.storage.getAlarm())) await this.ctx.storage.setAlarm(Date.now() + STALE_MS);
    }
    return best.toUpperCase();
  }

  /** For readers: the khutbahs around a cell with their places. The phone
   *  applies the rule of nearest() with its exact position, which stays there.
   *  One connection can ask for a limited number of different cells, so nobody
   *  walks over the map with this (asking again for the same one is free). */
  private async near(cell: any, headers: Headers): Promise<Response> {
    if (!Array.isArray(cell) || !validCoord(cell[0], cell[1])) return json({ error: "bad cell" }, 422); // 400 means "unknown format" to the app
    const [lat, lon] = [cell[0], cell[1] as number].map((x) => Math.round(x / CELL_DEG) * CELL_DEG);
    if (!this.mayLook(lat, lon, headers)) return json({ error: "too many" }, 429);
    const list = this.forReaders(await this.entries()).filter((e) => distanceMeters(lat, lon, e.lat, e.lon) <= CELL_REACH_M);
    return json({ open: await this.isOpen(headers.get("x-cf-zone")), stopped: await this.stopped(), near: list.map((e) => ({ session: e.id, live: e.live, lat: e.lat, lon: e.lon, name: e.name, city: e.city })) });
  }

  private mayLook(lat: number, lon: number, headers: Headers): boolean {
    const now = Date.now(), key = `${lat.toFixed(2)},${lon.toFixed(2)}`, cells = this.visitor(headers.get("cf-connecting-ip")).cells;
    for (const [k, t] of cells) if (now - t > 3_600_000) cells.delete(k);
    if (!cells.has(key) && cells.size >= this.setting("IP_CELLS_PER_HOUR", 100)) return false;
    if (!cells.has(key)) cells.set(key, now);
    return true;
  }

  /** Nearest active session within reach; with create=true a new one is
   *  opened when there is none. */
  private async locate(body: any, headers: Headers): Promise<Response> {
    if (body?.cell !== undefined) return this.near(body.cell, headers);
    let { lat, lon, create, place, city, mosque } = body ?? {};
    const device = headers.get("x-device-id");
    // A paired phone that already reads along knows its place from there.
    if (create === true && typeof body.session === "string") {
      const e = await this.ctx.storage.get<Entry>(`s:${body.session}`);
      if (!e) return json({ error: "not found" }, 404);
      ({ lat, lon } = e);
      if (e.name) { place = e.name; city = e.city; mosque = true; }
    }
    if (!validCoord(lat, lon)) return json({ error: "bad position" }, 400);
    if (create !== true && !this.mayLook(lat, lon, headers)) return json({ error: "too many" }, 429);
    const all = await this.entries(), screens = create === true ? await this.screensHere(device, lat, lon) : [];
    const known = create === true && (await this.passes.read(body.passes, device)).some((p) => p.weeks.length >= KNOWN_WEEKS && distanceMeters(lat, lon, p.lat, p.lon) <= JOIN_RADIUS_M);
    // A paired or known phone opens a khutbah of its own, whoever else records here.
    // Everyone else cannot record in such a khutbah once its phones are gone.
    let best = screens.length ? this.nearest(all.filter((e) => e.screens?.some((s) => screens.includes(s))), lat, lon, PAIRED_RADIUS_M)
      : this.nearest(known ? all.filter((e) => e.knownBy && (!e.screens || e.live)) : create === true ? this.forReaders(all).filter((e) => e.live || !(e.screens || e.knownBy)) : this.forReaders(all), lat, lon);
    if (best && screens.some((s) => !best!.screens!.includes(s))) {
      best.screens = [...new Set([...best.screens!, ...screens])];
      await this.ctx.storage.put(`s:${best.id}`, best);
    }
    if (best && known && device && !best.knownBy?.includes(device)) { best.knownBy = [...(best.knownBy ?? []), device].slice(-20); await this.ctx.storage.put(`s:${best.id}`, best); }
    const stopped = await this.stopped(), open = await this.isOpen(headers.get("x-cf-zone")) && !(create === true && await this.banned(device));
    if (!open && create === true) return json({ session: null, open, stopped });
    if (!best && create === true) {
      const now = Date.now(), who = this.visitor(headers.get("cf-connecting-ip"));
      who.opened = who.opened.filter((t) => now - t < 3_600_000);
      if (!screens.length && !known && who.opened.length >= this.setting("IP_SESSIONS_PER_HOUR", 20)) return json({ error: "too many" }, 429);
      who.opened.push(now);
      best = { id: crypto.randomUUID(), lat: coarse(lat), lon: coarse(lon), created: now, last: now, listeners: 0, live: false, ...(screens.length ? { screens } : {}), ...(known && device ? { knownBy: [device] } : {}) };
      const plain = (v: unknown) => (typeof v === "string" ? v.replace(/[^\p{L}\p{M}\p{N} .,&’\-_'()]/gu, " ").replace(/\s+/g, " ").trim().slice(0, 80) || undefined : undefined);
      if (mosque === true) { best.name = plain(place); if (best.name) best.city = plain(city); }
      await this.ctx.storage.put(`s:${best.id}`, best);
      const next = await this.ctx.storage.getAlarm();
      if (!next || next > now + STALE_MS) await this.ctx.storage.setAlarm(now + STALE_MS);
      // Statistics: which mosque this khutbah belongs to (city level, no person).
      // Nothing at all when the person turned statistics off; a name only if
      // Apple Maps knows a mosque there, never a street.
      if (this.env.STATS && body?.stats === true) {
        try {
          await this.env.STATS.get(this.env.STATS.idFromName("global")).fetch("https://stats/session", {
            method: "POST",
            body: JSON.stringify({ session: best.id, lat, lon, place: mosque === true ? place ?? "" : "",
                                   city: headers.get("x-cf-city") ?? "", country: headers.get("x-cf-country") ?? "" }),
          });
        } catch { /* not critical */ }
      }
    }
    return json(best ? { session: best.id, live: best.live, listeners: best.listeners, open, stopped }
                     : { session: null, open, stopped });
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
    if (e.knownBy) e.known = !!body.host && e.knownBy.includes(body.host);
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
    const usd = Number(m?.usd) || 0;
    this.visitor(m?.ip ?? null).usd += usd;
    if (m?.session && !(await this.ctx.storage.get(`s:${m.session}`))) {
      const x = `x:${this.day()}`;
      await this.ctx.storage.put(x, ((await this.ctx.storage.get<number>(x)) ?? 0) + usd);
    }
    // Turning sound into text is the expensive part and has a limit of its own.
    const heard = ((Number(m?.audioSec) || 0) / 60) * this.setting("PRICE_STT_PER_MIN", 0.0045);
    if (heard) { const h = `h:${this.day()}`; await this.ctx.storage.put(h, ((await this.ctx.storage.get<number>(h)) ?? 0) + heard); }
    // Summaries for archives have a small pot of their own: nobody needs a
    // khutbah for them, so they must not stop the live ones.
    if (m?.pot === "summary") {
      const y = `y:${this.day()}`;
      await this.ctx.storage.put(y, ((await this.ctx.storage.get<number>(y)) ?? 0) + usd);
    }
    // So have khutbahs that come in afterwards (late.ts): they can wait a day.
    if (m?.pot === "late") {
      const l = `l:${this.day()}`;
      await this.ctx.storage.put(l, ((await this.ctx.storage.get<number>(l)) ?? 0) + usd);
    }
    const limit = this.limit();
    for (const [share, prio] of [[0.8, 4], [1, 5]] as const) {
      if (u.usd >= limit * share) {
        this.tell({
          key: `budget${share}:${this.day()}`, cooldownMin: Infinity, priority: prio, tags: ["money_with_wings"],
          title: share === 1 ? "Tagesbudget erreicht: Übersetzung pausiert" : "Tagesbudget zu 80 % verbraucht: keine neuen Khutbas",
          message: `Heute ${u.usd.toFixed(2)} $ von ${limit} $.` + (share === 1 ? " Bis Mitternacht (UTC) wird nicht mehr übersetzt. Budget anpassen: DAILY_BUDGET_USD." : ""),
          click: dashboardURL(this.env),
        });
      }
    }
    return json({ ok: true });
  }

  private limit(): number {
    const v = Number((this.env as any).DAILY_BUDGET_USD);
    return Number.isFinite(v) && v > 0 ? v : 5;
  }

  /** A slow message to the owner never holds up a khutbah. */
  private tell(n: Note) { this.ctx.waitUntil(notify(this.env, this.ctx.storage, n)); }

  /** May this khutbah cost anything more today? Nobody can use up the money
   *  of all mosques: one internet address and khutbahs that were never opened
   *  at a place have their own small limits (one khutbah: session.ts). */
  private async budget(q: URLSearchParams): Promise<Response> {
    const session = q.get("session"), ip = q.get("ip"), pot = q.get("pot");
    if (await this.stopped()) return json({ ok: false, why: "stopped" });
    if (await this.banned(q.get("device"))) return json({ ok: false, why: "banned" });
    // Summaries of old khutbahs are allowed on every day, from their small pot.
    if (pot === null && q.has("zone") && !(await this.isOpen(q.get("zone")))) return json({ ok: false, why: "closed" });
    const u = await this.ctx.storage.get<any>(`u:${this.day()}`);
    const usd = u?.usd ?? 0;
    // The last fifth belongs to khutbahs that already run: none breaks off
    // because others have just begun.
    const share = q.get("running") === "0" ? NEW_UNTIL : 1;
    let why = usd < this.limit() * share ? "" : "day";
    if (!why && q.get("sound") && ((await this.ctx.storage.get<number>(`h:${this.day()}`)) ?? 0) >= this.setting("SOUND_BUDGET_USD", 3) * share) why = "day";
    if (!why && ip && this.visitor(ip).usd >= this.setting("IP_BUDGET_USD", 4)) why = "network";
    if (!why && session && !(await this.ctx.storage.get(`s:${session}`))
      && ((await this.ctx.storage.get<number>(`x:${this.day()}`)) ?? 0) >= this.setting("UNLISTED_BUDGET_USD", 0.5)) why = "unlisted";
    if (!why && pot === "summary" && ((await this.ctx.storage.get<number>(`y:${this.day()}`)) ?? 0) >= this.setting("SUMMARY_BUDGET_USD", 1)) return json({ ok: false, usd, limit: this.limit() });
    if (!why && pot === "late" && ((await this.ctx.storage.get<number>(`l:${this.day()}`)) ?? 0) >= this.setting("LATE_BUDGET_USD", 1)) return json({ ok: false, usd, limit: this.limit() });
    if (why && why !== "day") {
      this.tell({
        key: `limit:${why}`, cooldownMin: 360, priority: 4, tags: ["warning"],
        title: "Auffällige Nutzung gebremst",
        message: why === "network" ? "Ein einzelner Internetanschluss hat heute seine Grenze erreicht. Alle anderen Moscheen laufen weiter." : "Jemand hat den Server ohne die App benutzt. Alle Moscheen laufen weiter.",
        click: dashboardURL(this.env),
      });
    }
    return json({ ok: !why, why: why ? "limit" : "", usd, limit: this.limit() });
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
    return json({ openDays: await this.openDays(), dailyBudgetUsd: this.limit(), liveNow: liveEntries.length,
                  readersNow: liveEntries.reduce((n, e) => n + (e.listeners || 0), 0), usdToday: Math.round((today?.usd ?? 0) * 1000) / 1000, days });
  }

  /** Positions are forgotten once a khutbah is over, also when nobody asks. */
  async alarm(): Promise<void> {
    const live = (await this.entries()).length;
    const screens = await this.ctx.storage.list<Screen>({ prefix: "p:" });
    const old = [...screens].filter(([, p]) => Date.now() - p.last > SCREEN_KEEP_MS).map(([k]) => k);
    for (let i = 0; i < old.length; i += 128) await this.ctx.storage.delete(old.slice(i, i + 128));
    const pairs = await this.pairing.forgetOld(), later = (await this.forgetOld()) || pairs;
    if (live) await this.ctx.storage.setAlarm(Date.now() + STALE_MS);
    else if (later || screens.size > old.length) await this.ctx.storage.setAlarm(Date.now() + 86_400_000);
  }
}
