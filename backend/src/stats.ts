import { DurableObject } from "cloudflare:workers";
import { json, type Env } from "./providers";
import { distanceMeters, JOIN_RADIUS_M } from "./directory";
import { notify, sendHeld, dashboardURL } from "./notify";
import { creditLeft, dollars, levelOf, refusedFor, type Credit, type Refused } from "./credit";
import { addFault, keepFaults, type Fault } from "./faults";

/** Counted under errors, but nothing is broken. */
const NO_FAULT = new Set(["stt_fallback", "bad_sound", "sound_ok", "unclear_sound", "no_verses"]);

/**
 * Anonymous usage statistics. Counts what happens, never who does it:
 *
 *  - A device ID is never stored. To count unique devices it is hashed with a
 *    random salt that exists only for one day (week, month) and is then
 *    deleted, so nothing can be linked across periods or traced back.
 *  - No hash is ever stored together with a mosque: a reader counts for the
 *    mosque of the day's first khutbah, which needs only the hash of the day.
 *  - Times are kept per hour, places per city and per mosque (public places),
 *    never where a phone is.
 *  - "Does a person come back?" is worked out on the phone itself, which only
 *    reports a rough category (new / last week / ...).
 *  - Mosques with fewer than MIN_READERS readers are not shown individually.
 */

const TOP_UP = "https://platform.openai.com/settings/organization/billing/overview";
const LIMITS = "https://platform.openai.com/settings/organization/limits";

export const MIN_READERS = 5;
const MOSQUE_KEEP_DAYS = 400;

type Counts = Record<string, number>;

interface DayAgg {
  active: number;   // unique devices (any use)
  readers: number;  // unique devices that read a live khutbah
  hosts: number;    // unique devices that recorded
  joins: number;
  sessions: number; // khutbahs started
  audioSec: number;
  latSum: number; latN: number;
  ch: Counts; lang: Counts; src: Counts; hour: Counts; country: Counts; city: Counts;
  ret: Counts; plat: Counts; ver: Counts; ui: Counts; ev: Counts; err: Counts; lat: Counts;
  rw?: Counts;      // readers' weekly come-back category, first read of the week only
}

interface Mosque {
  id: string; lat: number; lon: number; name: string; city: string; country: string; created: number; last: number;
  /** Apple Maps knows a mosque here. Older entries can hold a street: never shown. */
  sure?: boolean;
}

const shownName = (m: Mosque) => (m.sure ? m.name : "");

interface TraceMeta { session: string; code: string; started: number; last: number; n: number }

/** readers: phones whose first khutbah of the day was here. peak: most
 *  readers at the same time, also in browsers (no TVs, not the recording phone). */
interface MosqueDay { readers: number; peak: number; audioSec: number; sessions?: number; lang: Counts; ch: Counts; }

const emptyDay = (): DayAgg => ({
  active: 0, readers: 0, hosts: 0, joins: 0, sessions: 0, audioSec: 0, latSum: 0, latN: 0,
  ch: {}, lang: {}, src: {}, hour: {}, country: {}, city: {}, ret: {}, plat: {}, ver: {}, ui: {}, ev: {}, err: {}, lat: {},
});

export const dayKey = (t = Date.now()) => new Date(t).toISOString().slice(0, 10);
export const monthKey = (t = Date.now()) => new Date(t).toISOString().slice(0, 7);
/** ISO week, e.g. 2026-W51. */
export function weekKey(t = Date.now()): string {
  const d = new Date(t);
  const day = (d.getUTCDay() + 6) % 7;
  d.setUTCDate(d.getUTCDate() - day + 3);
  const firstThu = new Date(Date.UTC(d.getUTCFullYear(), 0, 4));
  const week = 1 + Math.round(((d.getTime() - firstThu.getTime()) / 86_400_000 - 3 + ((firstThu.getUTCDay() + 6) % 7)) / 7);
  return `${d.getUTCFullYear()}-W${String(week).padStart(2, "0")}`;
}

const clean = (v: unknown, max = 40) =>
  typeof v === "string" && v.trim() ? v.trim().slice(0, max).replace(/[^\p{L}\p{N} .\-_'()]/gu, "") : "";
const bump = (c: Counts, k: string, n = 1) => { if (k) c[k] = (c[k] ?? 0) + n; };

const EVENTS = new Set(["open", "manuscript_saved", "shared_pdf", "shared_text", "shared_link", "tv_link", "summary_viewed",
  "feedback_up", "feedback_down", "mosque_report"]);
const WEB_EVENTS = new Set(["view", "engaged", "audio", "audio_end", "phone", "bottom", "cta", "mosque", "mail", "vitals"]);
const WEB_SOURCES = new Set(["w", "i", "qr", "t", "f", "y", "google", "search", "instagram", "facebook", "tiktok", "youtube", "x", "direct", "other"]);
interface WebDay { ev: Counts; src: Counts; dev: Counts; os: Counts; country: Counts; cta: Counts; ctaSrc: Counts; engSrc: Counts; lcp: Counts; inp: Counts }
const emptyWeb = (): WebDay => ({ ev: {}, src: {}, dev: {}, os: {}, country: {}, cta: {}, ctaSrc: {}, engSrc: {}, lcp: {}, inp: {} });
const RETENTION = new Set(["new", "same_week", "last_week", "2_4_weeks", "lapsed"]);
const READ_WEEK = new Set(["first", "last_week", "earlier", "same_week"]);

export class Stats extends DurableObject<Env> {

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const action = url.pathname.split("/").pop();
    const body = request.method === "POST" ? await request.json().catch(() => ({})) : {};
    switch (action) {
      case "event": return this.event(body);
      case "web": return this.web(body);
      case "session": return this.sessionStart(body);
      case "join": return this.join(body);
      case "host": return this.host(body);
      case "audio": return this.audio(body);
      case "error": return this.error(body);
      case "fault": await this.fault(clean((body as any)?.what, 20) || "other", (body as any)?.why); return json({ ok: true });
      case "public": return json(await this.publicStats());
      case "admin": return json(await this.admin());
      case "mosque": return json(await this.mosqueReport(url.searchParams.get("id") ?? ""));
      case "trace": return this.addTrace(body);
      case "trace-get": return json(await this.getTrace(url.searchParams.get("code") ?? ""));
      case "summary": return json(await this.daySummary(Number(url.searchParams.get("usd")) || 0));
      case "check": return this.checked(body);
      case "credit": return this.credit(body);
      case "held": await sendHeld(this.env, this.ctx.storage); return json({ ok: true });
      case "mosque-of": {
        const m = await this.ctx.storage.get<{ m: string }>(`sm:${url.searchParams.get("session") ?? ""}`);
        return json({ mosque: m?.m ?? null });
      }
    }
    return json({ error: "not found" }, 404);
  }

  // MARK: Unique counting with short-lived salts

  private async salt(period: string): Promise<string> {
    const key = `salt:${period}`;
    let s = await this.ctx.storage.get<string>(key);
    if (!s) { s = crypto.randomUUID() + crypto.randomUUID(); await this.ctx.storage.put(key, s); }
    return s;
  }

  private async hash(device: string, period: string): Promise<string> {
    const data = new TextEncoder().encode((await this.salt(period)) + "|" + device);
    const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", data));
    return [...digest.slice(0, 10)].map((b) => b.toString(16).padStart(2, "0")).join("");
  }

  /** True the first time this device is seen in `scope` during `period`. */
  private async firstTime(device: string, scope: string, period: string): Promise<boolean> {
    if (!device) return false;
    const key = `u:${period}:${scope}:${await this.hash(device, period)}`;
    if (await this.ctx.storage.get(key)) return false;
    await this.ctx.storage.put(key, 1);
    return true;
  }

  private async day(fn: (a: DayAgg) => void) {
    const key = `a:${dayKey()}`;
    const a = { ...emptyDay(), ...((await this.ctx.storage.get<DayAgg>(key)) ?? {}) };
    fn(a);
    await this.ctx.storage.put(key, a);
    await this.scheduleCleanup();
  }

  private async period(key: string, fn: (c: Counts) => void) {
    const c = (await this.ctx.storage.get<Counts>(key)) ?? {};
    fn(c);
    await this.ctx.storage.put(key, c);
  }

  /** A device was active (any use): counts day, week and month. */
  private async active(device: string, a: DayAgg, scope = "active") {
    const d = dayKey(), w = weekKey(), m = monthKey();
    if (await this.firstTime(device, scope, d)) (a as any)[scope] += 1;
    if (await this.firstTime(device, scope, w)) await this.period(`w:${w}`, (c) => bump(c, scope));
    if (await this.firstTime(device, scope, m)) await this.period(`mo:${m}`, (c) => bump(c, scope));
  }

  // MARK: What gets counted

  /** From the app: opened today (with the phone's own come-back category), or a feature used. */
  private async event(b: any): Promise<Response> {
    const type = clean(b?.type);
    if (!EVENTS.has(type)) return json({ error: "unknown event" }, 400);
    const device = clean(b?.device, 80);
    let isNewDevice = false;
    const key = `a:${dayKey()}`;
    const a = { ...emptyDay(), ...((await this.ctx.storage.get<DayAgg>(key)) ?? {}) };
    if (type === "open") {
      isNewDevice = await this.firstTime(device, "open", dayKey());
      if (isNewDevice) {
        const ret = clean(b?.retention);
        if (RETENTION.has(ret)) bump(a.ret, ret);
        bump(a.plat, clean(b?.platform) || "ios");
        bump(a.ver, clean(b?.version, 16));
        bump(a.ui, clean(b?.ui, 8));
      }
      await this.active(device, a);
    } else {
      bump(a.ev, type);
    }
    await this.ctx.storage.put(key, a);
    await this.scheduleCleanup();
    return json({ ok: true });
  }

  /** One event from the website. Counts only; nothing identifies a visitor. */
  private async web(b: any): Promise<Response> {
    const e = clean(b?.e, 16);
    if (!WEB_EVENTS.has(e)) return json({ ok: false }, 400);
    const key = `web:${dayKey()}`;
    const w: WebDay = { ...emptyWeb(), ...((await this.ctx.storage.get<WebDay>(key)) ?? {}) };
    bump(w.ev, e);
    if (e === "view") {
      bump(w.src, WEB_SOURCES.has(clean(b?.src, 12)) ? clean(b?.src, 12) : "other");
      bump(w.dev, clean(b?.dev, 10)); bump(w.os, clean(b?.os, 10)); bump(w.country, clean(b?.country, 4));
    }
    if (e === "cta") { bump(w.cta, clean(b?.state, 10) || "soon"); bump(w.ctaSrc, WEB_SOURCES.has(clean(b?.src, 12)) ? clean(b?.src, 12) : "other"); }
    if (e === "engaged") bump(w.engSrc, WEB_SOURCES.has(clean(b?.src, 12)) ? clean(b?.src, 12) : "other");
    if (e === "vitals") {
      const lcp = Number(b?.lcp), inp = Number(b?.inp);
      if (lcp > 0 && lcp < 60000) bump(w.lcp, lcp <= 2500 ? "good" : lcp <= 4000 ? "ni" : "poor");
      if (inp > 0 && inp < 60000) bump(w.inp, inp <= 200 ? "good" : inp <= 500 ? "ni" : "poor");
    }
    await this.ctx.storage.put(key, w);
    return json({ ok: true });
  }

  /** A new khutbah started (recording) somewhere: attach it to a mosque. */
  private async sessionStart(b: any): Promise<Response> {
    const { session, lat, lon } = b ?? {};
    if (typeof session !== "string" || typeof lat !== "number" || typeof lon !== "number") return json({ ok: false });
    const mosques = await this.ctx.storage.list<Mosque>({ prefix: "m:" });
    let best: Mosque | null = null, bestD = Infinity;
    for (const m of mosques.values()) {
      const d = distanceMeters(lat, lon, m.lat, m.lon);
      if (d <= JOIN_RADIUS_M && d < bestD) { best = m; bestD = d; }
    }
    const now = Date.now();
    const name = clean(b?.place, 80);
    let isNew = false;
    if (!best) {
      isNew = true;
      best = { id: crypto.randomUUID().replace(/-/g, "").slice(0, 10), lat: Math.round(lat * 1000) / 1000,
               lon: Math.round(lon * 1000) / 1000, name, sure: !!name, city: clean(b?.city), country: clean(b?.country, 4), created: now, last: now };
    }
    if (name && !shownName(best)) { best.name = name; best.sure = true; }
    if (!best.city) best.city = clean(b?.city);
    if (!best.country) best.country = clean(b?.country, 4);
    best.last = now;
    await this.ctx.storage.put(`m:${best.id}`, best);
    await this.ctx.storage.put(`sm:${session}`, { m: best.id, t: now });
    await this.mosqueDay(best.id, (d) => { d.sessions = (d.sessions ?? 0) + 1; });
    await this.day((a) => { a.sessions += 1; });
    if (isNew) {
      await notify(this.env, this.ctx.storage, {
        key: "newmosque", cooldownMin: 60, priority: 3, tags: ["tada"],
        title: "Neue Moschee",
        message: `Erste Khutba: ${shownName(best) || "neuer Ort"}${best.city ? ` (${best.city})` : ""}`,
        click: dashboardURL(this.env),
      });
    }
    return json({ mosque: best.id });
  }

  private async mosqueOf(session: unknown): Promise<string | null> {
    if (typeof session !== "string") return null;
    return (await this.ctx.storage.get<{ m: string }>(`sm:${session}`))?.m ?? null;
  }

  private async mosqueDay(id: string, fn: (d: MosqueDay) => void) {
    const key = `md:${id}:${dayKey()}`;
    const d = (await this.ctx.storage.get<MosqueDay>(key)) ?? { readers: 0, peak: 0, audioSec: 0, lang: {}, ch: {} };
    fn(d);
    await this.ctx.storage.put(key, d);
  }

  /** Someone opened a live khutbah (app, browser or TV screen). */
  private async join(b: any): Promise<Response> {
    const device = clean(b?.device, 80);
    const ch = ["app", "web", "tv"].includes(b?.ch) ? b.ch : "app";
    const lang = clean(b?.lang, 8), src = clean(b?.src, 8);
    const firstToday = await this.firstTime(device, "reader-day", dayKey());
    const key = `a:${dayKey()}`;
    const a = { ...emptyDay(), ...((await this.ctx.storage.get<DayAgg>(key)) ?? {}) };
    a.joins += 1;
    if (firstToday) {
      bump(a.ch, ch);
      bump(a.lang, lang);
      bump(a.hour, String(new Date().getUTCHours()));
      bump(a.country, clean(b?.country, 4));
      bump(a.city, clean(b?.city));
    }
    if (ch !== "tv") {
      const rw = clean(b?.rw, 12);
      if (READ_WEEK.has(rw) && (await this.firstTime(device, "reader-week", weekKey()))) { a.rw = a.rw ?? {}; bump(a.rw, rw); }
      await this.active(device, a, "readers");
      await this.milestone();
    }
    if (ch === "app") await this.active(device, a);
    await this.ctx.storage.put(key, a);
    await this.scheduleCleanup();

    const mosque = await this.mosqueOf(b?.session);
    if (mosque) {
      // Whoever reads in a second mosque on the same day is not counted again
      // there: noticing it would mean storing which phone was where.
      const newHere = ch !== "tv" && firstToday;
      await this.mosqueDay(mosque, (d) => {
        if (newHere) { d.readers += 1; bump(d.lang, lang); bump(d.ch, ch); }
        if (typeof b?.listeners === "number") d.peak = Math.max(d.peak, b.listeners);
      });
      if (await this.firstTime(mosque, "mosque", weekKey())) await this.period(`w:${weekKey()}`, (c) => bump(c, "mosques"));
      if (await this.firstTime(mosque, "mosque", dayKey())) await this.day((a2) => bump(a2.ev, "mosques_active"));
    }
    if (src && src !== "auto") await this.day((a2) => bump(a2.src, src));
    return json({ ok: true });
  }

  private async host(b: any): Promise<Response> {
    const device = clean(b?.device, 80);
    const key = `a:${dayKey()}`;
    const a = { ...emptyDay(), ...((await this.ctx.storage.get<DayAgg>(key)) ?? {}) };
    if (await this.firstTime(device, "hosts", dayKey())) a.hosts += 1;
    if (b?.takeover === true) bump(a.ev, "host_takeover");
    await this.ctx.storage.put(key, a);
    return json({ ok: true });
  }

  /** One processed audio chunk: length and how long until the text was out. */
  private async audio(b: any): Promise<Response> {
    const sec = Math.max(0, Math.min(Number(b?.sec) || 0, 60));
    const ms = Math.max(0, Math.min(Number(b?.ms) || 0, 120_000));
    await this.day((a) => {
      a.audioSec += sec;
      if (ms) {
        a.latSum += ms; a.latN += 1;
        bump(a.lat, ms < 2000 ? "<2s" : ms < 4000 ? "2-4s" : ms < 8000 ? "4-8s" : ">8s");
      }
    });
    const mosque = await this.mosqueOf(b?.session);
    if (mosque) await this.mosqueDay(mosque, (d) => { d.audioSec += sec; });
    if (ms > 10_000) {
      const now = Date.now();
      const slow = ((await this.ctx.storage.get<number[]>("slow")) ?? []).filter((t) => now - t < 10 * 60_000);
      slow.push(now);
      await this.ctx.storage.put("slow", slow);
      if (slow.length >= 3) {
        await notify(this.env, this.ctx.storage, {
          key: "slow", cooldownMin: 60, priority: 4, tags: ["hourglass"],
          title: "Übersetzung langsam",
          message: `${slow.length}× über 10 Sekunden bis zum Text in den letzten 10 Minuten.`,
          click: dashboardURL(this.env),
        });
      }
    }
    return json({ ok: true });
  }

  private async error(b: any): Promise<Response> {
    const what = clean(b?.what, 20) || "other";
    await this.day((a) => bump(a.err, what));
    if (what === "stt_fallback" || what === "no_verses" || !NO_FAULT.has(what)) await this.fault(what, b?.why);
    const refused = refusedFor(b?.why);
    if (refused) { await this.refused(refused); if (what !== "stt_fallback") return json({ ok: true }); }
    if (what === "control_off") {
      await notify(this.env, this.ctx.storage, {
        key: `control_off:${dayKey()}`, cooldownMin: Infinity, priority: 4, tags: ["warning"],
        title: "Tonprüfung heute aus",
        message: "Die Gratis-Menge der Cloudflare-KI ist wohl verbraucht. Es wird weiter übersetzt, aber ohne Warnung bei schlechtem Ton und ohne Ersatz, falls OpenAI ausfällt. Abhilfe: Bezahltarif bei Cloudflare.",
        click: dashboardURL(this.env),
      });
      return json({ ok: true });
    }
    if (what === "stt_fallback") {
      await notify(this.env, this.ctx.storage, {
        key: `stt_fallback:${dayKey()}`, cooldownMin: Infinity, priority: 3, tags: ["arrows_counterclockwise"],
        title: "Spracherkennung über Ersatz (Whisper)",
        message: "OpenAI hat nicht geantwortet. Solange übernimmt Whisper auf Cloudflare: Es geht weiter, in halligen Räumen aber mit mehr Fehlern.",
        click: dashboardURL(this.env),
      });
      return json({ ok: true });
    }
    if (what === "bad_sound" || what === "sound_ok" || what === "unclear_sound" || what === "no_verses") return json({ ok: true }); // counted, not a fault
    // Several real errors within 10 minutes: tell the owner (at most every 30 min).
    const now = Date.now();
    const recent = ((await this.ctx.storage.get<number[]>("ew")) ?? []).filter((t) => now - t < 10 * 60_000);
    recent.push(now);
    await this.ctx.storage.put("ew", recent);
    if (recent.length >= 3) {
      await notify(this.env, this.ctx.storage, {
        key: "errors", cooldownMin: 30, priority: 5, tags: ["rotating_light"],
        title: "Fehler häufen sich",
        message: `${recent.length} Fehler in den letzten 10 Minuten (zuletzt: ${what === "speech" ? "Spracherkennung" : what === "translation" ? "Übersetzung" : what}).`,
        click: dashboardURL(this.env),
      });
    }
    return json({ ok: true });
  }

  /** The error log: time, what, a short code for why (faults.ts). */
  private async fault(what: string, why: unknown) {
    await this.ctx.storage.put("faults", addFault((await this.ctx.storage.get<Fault[]>("faults")) ?? [], what, why));
    await this.scheduleCleanup();
  }

  /** Readers this week passing 10, 50, 100 ... : one message per milestone. */
  private async milestone() {
    const week = (await this.ctx.storage.get<Counts>(`w:${weekKey()}`)) ?? {};
    const readers = week.readers ?? 0;
    for (const m of [10, 50, 100, 250, 500, 1000, 2500, 5000, 10000]) {
      if (readers === m) {
        await notify(this.env, this.ctx.storage, {
          key: `milestone:${weekKey()}:${m}`, cooldownMin: Infinity, priority: 3, tags: ["tada"],
          title: `${m} Leser diese Woche`, message: `Open Khutbah hat diese Woche ${m} verschiedene Leser erreicht.`,
          click: dashboardURL(this.env),
        });
      }
    }
  }

  // MARK: Housekeeping: delete salts and hashes once their period is over

  private async scheduleCleanup() {
    if ((await this.ctx.storage.getAlarm()) == null) await this.ctx.storage.setAlarm(Date.now() + 6 * 3600_000);
  }

  async alarm(): Promise<void> {
    const now = Date.now();
    const keep = new Set([dayKey(now), dayKey(now - 86_400_000), weekKey(now), monthKey(now)]);
    for (const prefix of ["u:", "salt:"]) {
      let cursor: string | undefined;
      for (;;) {
        const batch = await this.ctx.storage.list({ prefix, limit: 500, startAfter: cursor });
        if (!batch.size) break;
        const drop: string[] = [];
        for (const k of batch.keys()) {
          cursor = k;
          const period = k.split(":")[1];
          // Up to 24 Dec 2026 there were also hashes per mosque.
          if (!keep.has(period) || k.split(":")[2]?.startsWith("mosque-")) drop.push(k);
        }
        for (let i = 0; i < drop.length; i += 128) await this.ctx.storage.delete(drop.slice(i, i + 128));
        if (batch.size < 500) break;
      }
    }
    const faults = await this.ctx.storage.get<Fault[]>("faults");
    if (faults?.length) await this.ctx.storage.put("faults", keepFaults(faults, now));
    // Session -> mosque links are only needed for a few weeks.
    const links = await this.ctx.storage.list<{ t: number }>({ prefix: "sm:" });
    const oldLinks = [...links].filter(([, v]) => now - v.t > 60 * 86_400_000).map(([k]) => k);
    for (let i = 0; i < oldLinks.length; i += 128) await this.ctx.storage.delete(oldLinks.slice(i, i + 128));
    // Test-run records are kept 7 days.
    const metas = await this.ctx.storage.list<TraceMeta>({ prefix: "tm:" });
    for (const [k, m] of metas) {
      if (now - m.last < 7 * 86_400_000) continue;
      const lines = await this.ctx.storage.list({ prefix: `tr:${m.session}:` });
      const keys = [...lines.keys(), k, `tc:${m.code}`];
      for (let i = 0; i < keys.length; i += 128) await this.ctx.storage.delete(keys.slice(i, i + 128));
    }
    // Daily counts per mosque as long as the mosques themselves.
    const oldest = new Date(now - MOSQUE_KEEP_DAYS * 86_400_000).toISOString().slice(0, 10);
    const oldDays = [...(await this.ctx.storage.list({ prefix: "md:" })).keys()].filter((k) => k.slice(-10) < oldest);
    for (let i = 0; i < oldDays.length; i += 128) await this.ctx.storage.delete(oldDays.slice(i, i + 128));
    // Mosques not used for over a year are forgotten.
    const ms = await this.ctx.storage.list<Mosque>({ prefix: "m:" });
    for (const [k, m] of ms) if (now - m.last > MOSQUE_KEEP_DAYS * 86_400_000) await this.ctx.storage.delete(k);
    await this.ctx.storage.setAlarm(now + 6 * 3600_000);
  }

  // MARK: Test runs

  private async addTrace(b: any): Promise<Response> {
    const session = typeof b?.session === "string" ? b.session : "";
    if (!session || typeof b?.entry !== "object") return json({ ok: false });
    let meta = await this.ctx.storage.get<TraceMeta>(`tm:${session}`);
    if (!meta) {
      const code = session.replace(/-/g, "").slice(0, 6).toUpperCase();
      meta = { session, code, started: Date.now(), last: Date.now(), n: 0 };
      await this.ctx.storage.put(`tc:${code}`, session);
      await notify(this.env, this.ctx.storage, {
        key: "test", cooldownMin: 10, priority: 3, tags: ["test_tube"],
        title: `Testlauf gestartet · ${code}`,
        message: "Live mitverfolgen auf dem Laptop (Link antippen).",
        click: dashboardURL(this.env, `/admin/test/${code}`),
      });
    }
    if (meta.n >= 3000) return json({ ok: false });
    meta.n += 1;
    meta.last = Date.now();
    await this.ctx.storage.put(`tr:${session}:${String(meta.n).padStart(5, "0")}`, { seq: meta.n, ...b.entry });
    await this.ctx.storage.put(`tm:${session}`, meta);
    await this.scheduleCleanup();
    return json({ ok: true });
  }

  private async getTrace(code: string) {
    const c = code.replace(/[^0-9a-fA-F-]/g, "");
    const session = c.length > 8 ? c.toLowerCase() : await this.ctx.storage.get<string>(`tc:${c.toUpperCase()}`);
    if (!session) return { found: false };
    const meta = await this.ctx.storage.get<TraceMeta>(`tm:${session}`);
    if (!meta) return { found: false };
    const lines = await this.ctx.storage.list({ prefix: `tr:${session}:` });
    return { found: true, meta, entries: [...lines.values()] };
  }

  /** In the evening: one message with the day's numbers, if there was a
   *  khutbah. On Fridays also if there was none. */
  private async daySummary(usd: number) {
    const d = dayKey(), friday = new Date().getUTCDay() === 5;
    const a = { ...emptyDay(), ...((await this.ctx.storage.get<DayAgg>(`a:${d}`)) ?? {}) };
    const used = a.readers > 0 || a.sessions > 0;
    if (!used && !friday) return { sent: false };
    const mosques = a.ev.mosques_active ?? 0;
    const errors = Object.entries(a.err).filter(([k]) => !NO_FAULT.has(k)).reduce((x, [, n]) => x + n, 0);
    const langs = Object.entries(a.lang).sort((x, y) => y[1] - x[1]).slice(0, 4).map(([k]) => k).join(", ");
    const lat = a.latN ? (a.latSum / a.latN / 1000).toFixed(1).replace(".", ",") : "–";
    const text = used
      ? `${a.readers} Leser in ${mosques} Moschee${mosques === 1 ? "" : "n"} · ${a.sessions} Khutba${a.sessions === 1 ? "" : "s"} · ${Math.round(a.audioSec / 60)} Min. übersetzt\n`
        + `Sprachen: ${langs || "–"} · Ø ${lat} s bis zum Text\n`
        + `Fehler: ${errors} · Kosten: ${usd.toFixed(2).replace(".", ",")} $`
        + (a.err.stt_fallback ? ` · ${a.err.stt_fallback}× Whisper-Ersatz` : "") + (a.err.bad_sound ? ` · ${a.err.bad_sound}× Ton zu schlecht` : "")
      : "Heute keine Khutba über Open Khutbah.";
    const sent = await notify(this.env, this.ctx.storage, {
      key: `summary:${d}`, cooldownMin: Infinity, priority: 2, tags: ["bar_chart"],
      title: friday ? "Freitagsbericht" : "Tagesbericht", message: text, click: dashboardURL(this.env),
    });
    return { sent };
  }

  /** The self-check's result (index.ts): tells the owner once when something
   *  breaks, again every 3 hours while it stays broken, and when it is over. */
  private async checked(b: any): Promise<Response> {
    const broken: string[] = Array.isArray(b?.broken) ? b.broken.filter((x: unknown) => typeof x === "string") : [];
    const since = await this.ctx.storage.get<number>("broken-since");
    if (broken.length) {
      const start = since ?? Date.now();
      if (!since) await this.ctx.storage.put("broken-since", start);
      await notify(this.env, this.ctx.storage, {
        key: `selfcheck:${start}`, cooldownMin: 180, priority: 5, tags: ["rotating_light"], title: "Störung",
        message: `Funktioniert gerade nicht: ${broken.join(", ")}.`, click: dashboardURL(this.env),
      });
    } else if (since) {
      await this.ctx.storage.delete("broken-since");
      await notify(this.env, this.ctx.storage, {
        key: `selfcheck-over:${since}`, cooldownMin: Infinity, priority: 4, tags: ["white_check_mark"], title: "Störung vorbei",
        message: `Alles läuft wieder. Dauer: etwa ${Math.max(15, Math.round((Date.now() - since) / 60_000))} Minuten.`, click: dashboardURL(this.env),
      });
    }
    return json({ ok: true });
  }

  /** The credit at OpenAI (credit.ts): what the owner told, what was spent
   *  since, and whether requests are refused. Warns once per level. */
  private async credit(b: any): Promise<Response> {
    const app = Number(b?.app) || 0, org = typeof b?.org === "number" ? b.org : null;
    if (typeof b?.set === "number") await this.ctx.storage.put("credit", { usd: b.set, at: Date.now(), day: String(b.day), app0: app, org0: org } satisfies Credit);
    if (b?.refused === "no") { await this.refused(null); await this.ctx.storage.put("answered", Date.now()); } else if (b?.refused === "credit" || b?.refused === "limit") await this.refused(b.refused);
    const c = (await this.ctx.storage.get<Credit>("credit")) ?? null, left = c && b?.app !== undefined ? creditLeft(c, app, org) : null;
    const level = c && left !== null ? levelOf(c, left) : null;
    if (c && level !== null) {
      await notify(this.env, this.ctx.storage, {
        key: `credit:${c.at}:${level}`, cooldownMin: Infinity, priority: 4, tags: ["money_with_wings"], title: "OpenAI-Guthaben fast leer",
        message: `Noch etwa ${dollars(Math.max(0, left!))}. Ist es leer, wird nichts mehr übersetzt. Nach dem Aufladen schick mir den neuen Stand, zum Beispiel: /guthaben 20`, click: TOP_UP,
      });
    }
    return json({ credit: c, left, refused: (await this.ctx.storage.get<{ for: Refused }>("refused"))?.for ?? null, answered: (await this.ctx.storage.get<number>("answered")) ?? 0 });
  }

  /** OpenAI refuses every request (no credit, or a limit for the month): at
   *  once, again every 3 hours, and when it is over. */
  private async refused(why: Refused | null) {
    const was = await this.ctx.storage.get<{ for: Refused; at: number }>("refused");
    if (why) {
      const now = was?.for === why ? was : { for: why, at: Date.now() }, credit = why === "credit";
      if (now !== was) await this.ctx.storage.put("refused", now);
      await notify(this.env, this.ctx.storage, {
        key: `refused:${now.at}`, cooldownMin: 180, priority: 5, tags: ["rotating_light"], title: credit ? "OpenAI-Guthaben leer" : "OpenAI-Monatslimit erreicht",
        message: `Es wird gerade nichts übersetzt. ${credit ? "Bitte aufladen" : "Bitte das Limit bei OpenAI erhöhen"}, danach geht es von selbst weiter.`, click: credit ? TOP_UP : LIMITS,
      });
    } else if (was) {
      await this.ctx.storage.delete("refused");
      await notify(this.env, this.ctx.storage, {
        key: `refused-over:${was.at}`, cooldownMin: Infinity, priority: 4, tags: ["white_check_mark"], title: "OpenAI antwortet wieder",
        message: "Es wird wieder übersetzt." + (was.for === "credit" ? " Schick mir bitte den neuen Stand, zum Beispiel: /guthaben 20" : ""), click: dashboardURL(this.env),
      });
    }
  }

  // MARK: Reading

  private async days(n: number): Promise<{ day: string; a: DayAgg }[]> {
    const out = [];
    for (let i = n - 1; i >= 0; i--) {
      const d = dayKey(Date.now() - i * 86_400_000);
      out.push({ day: d, a: { ...emptyDay(), ...((await this.ctx.storage.get<DayAgg>(`a:${d}`)) ?? {}) } });
    }
    return out;
  }

  private async periods(prefix: "w" | "mo", keys: string[]) {
    const out: ({ key: string } & Counts)[] = [];
    for (const k of keys) out.push({ ...((await this.ctx.storage.get<Counts>(`${prefix}:${k}`)) ?? {}), key: k } as any);
    return out;
  }

  private weekKeys(n: number) {
    const set: string[] = [];
    for (let i = 0; set.length < n && i < n * 7 + 7; i++) {
      const k = weekKey(Date.now() - i * 86_400_000);
      if (!set.includes(k)) set.push(k);
    }
    return set.reverse();
  }

  private monthKeys(n: number) {
    const out: string[] = [];
    const d = new Date();
    for (let i = 0; i < n; i++) {
      out.push(new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - i, 1)).toISOString().slice(0, 7));
    }
    return out.reverse();
  }

  private async mosqueSummaries(sinceDays: number) {
    const ms = await this.ctx.storage.list<Mosque>({ prefix: "m:" });
    const since = dayKey(Date.now() - sinceDays * 86_400_000);
    const out = [];
    for (const m of ms.values()) {
      const days = await this.ctx.storage.list<MosqueDay>({ prefix: `md:${m.id}:` });
      let readers = 0, khutbahs = 0, audioSec = 0, peak = 0;
      const lang: Counts = {};
      for (const [k, d] of days) {
        if (k.slice(-10) < since) continue;
        readers += d.readers; audioSec += d.audioSec; peak = Math.max(peak, d.peak);
        khutbahs += d.sessions ?? 0;
        for (const [l, n] of Object.entries(d.lang)) bump(lang, l, n);
      }
      out.push({ ...m, readers, khutbahs, minutes: Math.round(audioSec / 60), peak, lang });
    }
    return out.sort((a, b) => b.readers - a.readers);
  }

  private sum(days: { a: DayAgg }[], f: (a: DayAgg) => number) {
    return days.reduce((s, d) => s + f(d.a), 0);
  }

  private merge(days: { a: DayAgg }[], f: (a: DayAgg) => Counts): Counts {
    const c: Counts = {};
    for (const d of days) for (const [k, n] of Object.entries(f(d.a))) bump(c, k, n);
    return c;
  }

  /** Numbers anyone may see (website). */
  private async publicStats() {
    const last7 = await this.days(7);
    const weeks = await this.periods("w", this.weekKeys(8));
    const mosques = (await this.mosqueSummaries(7)).filter((m) => m.readers > 0);
    const langs = this.merge(last7, (a) => a.lang);
    const countries = this.merge(last7, (a) => a.country);
    return {
      week: {
        readers: weeks[weeks.length - 1]?.readers ?? 0,
        mosques: mosques.length,
        languages: Object.keys(langs).length,
        countries: Object.keys(countries).length,
        minutes: Math.round(this.sum(last7, (a) => a.audioSec) / 60),
      },
      weeks: weeks.map((w) => ({ week: w.key, readers: w.readers ?? 0, mosques: w.mosques ?? 0 })),
      topLanguages: Object.entries(langs).sort((a, b) => b[1] - a[1]).slice(0, 8).map(([k]) => k),
    };
  }

  /** Everything, for the owner's dashboard. Small mosques stay aggregated. */
  private async admin() {
    const days = await this.days(30);
    const long = await this.days(91);
    const fridays = long.filter(({ day }) => new Date(day + "T12:00:00Z").getUTCDay() === 5).slice(-12)
      .map(({ day, a }) => ({ day, readers: a.readers, sessions: a.sessions, minutes: Math.round(a.audioSec / 60),
        mosques: a.ev?.mosques_active ?? 0, lat: a.lat, latAvgMs: a.latN ? Math.round(a.latSum / a.latN) : 0,
        errors: Object.entries(a.err).filter(([k]) => !NO_FAULT.has(k)).reduce((n, [, v]) => n + v, 0),
        fallback: a.err.stt_fallback ?? 0, rw: a.rw ?? {}, ch: a.ch, lang: a.lang }));
    const fr = fridays.map((f) => f.day);
    const mosqueFridays = await this.mosqueFridays(fr.slice(-2));
    const web: ({ day: string } & WebDay)[] = [];
    for (let i = 55; i >= 0; i--) { const d = dayKey(Date.now() - i * 86_400_000); web.push({ day: d, ...emptyWeb(), ...((await this.ctx.storage.get<WebDay>(`web:${d}`)) ?? {}) }); }
    const weeks = await this.periods("w", this.weekKeys(12));
    const months = await this.periods("mo", this.monthKeys(6));
    const all = await this.mosqueSummaries(30);
    const shown = all.filter((m) => m.readers >= MIN_READERS);
    const small = all.filter((m) => m.readers < MIN_READERS);
    return {
      days: days.map(({ day, a }) => ({ day, ...a })),
      weeks, months,
      mosques: shown.map(({ created, ...m }) => m),
      fridays, mosqueFridays, web,
      faults: keepFaults((await this.ctx.storage.get<Fault[]>("faults")) ?? []).reverse(),
      today: (() => { const t = days[days.length - 1]; return { day: t.day, readers: t.a.readers, sessions: t.a.sessions,
        latAvgMs: t.a.latN ? Math.round(t.a.latSum / t.a.latN) : 0, lat: t.a.lat,
        errors: Object.entries(t.a.err).filter(([k]) => !NO_FAULT.has(k)).reduce((n, [, v]) => n + v, 0), fallback: t.a.err.stt_fallback ?? 0 }; })(),
      smallMosques: { count: small.length, readers: small.reduce((s, m) => s + m.readers, 0) },
      totals30: {
        readers: this.sum(days, (a) => a.readers), hosts: this.sum(days, (a) => a.hosts),
        sessions: this.sum(days, (a) => a.sessions), minutes: Math.round(this.sum(days, (a) => a.audioSec) / 60),
        ch: this.merge(days, (a) => a.ch), lang: this.merge(days, (a) => a.lang), src: this.merge(days, (a) => a.src),
        hour: this.merge(days, (a) => a.hour), country: this.merge(days, (a) => a.country), city: this.merge(days, (a) => a.city),
        ret: this.merge(days, (a) => a.ret), ver: this.merge(days, (a) => a.ver), ui: this.merge(days, (a) => a.ui),
        ev: this.merge(days, (a) => a.ev), err: this.merge(days, (a) => a.err), lat: this.merge(days, (a) => a.lat),
        latAvgMs: (() => { const n = this.sum(days, (a) => a.latN); return n ? Math.round(this.sum(days, (a) => a.latSum) / n) : 0; })(),
      },
    };
  }

  /** Readers per mosque on the given Fridays (last one and the one before), for the dashboard table. */
  private async mosqueFridays(days: string[]) {
    const ms = await this.ctx.storage.list<Mosque>({ prefix: "m:" });
    const out = [];
    for (const m of ms.values()) {
      const per = [];
      for (const d of days) per.push((await this.ctx.storage.get<MosqueDay>(`md:${m.id}:${d}`)) ?? null);
      const last = per[per.length - 1], prev = per.length > 1 ? per[0] : null;
      if (!last && !prev) continue;
      const total = (last?.readers ?? 0) + (prev?.readers ?? 0);
      if (total < MIN_READERS) continue;
      const langs = Object.entries(last?.lang ?? {}).sort((a, b) => b[1] - a[1]).slice(0, 3).map(([l]) => l);
      out.push({ name: shownName(m), city: m.city, last: last?.readers ?? 0, prev: prev?.readers ?? 0, peak: last?.peak ?? 0,
                 minutes: Math.round((last?.audioSec ?? 0) / 60), langs });
    }
    return out.sort((a, b) => b.last - a.last || b.prev - a.prev);
  }

  /** Report for one mosque (link from the app); hidden while it has very few readers. */
  private async mosqueReport(id: string) {
    const m = await this.ctx.storage.get<Mosque>(`m:${id}`);
    if (!m) return { found: false };
    const days = await this.ctx.storage.list<MosqueDay>({ prefix: `md:${id}:` });
    const list = [...days].map(([k, d]) => ({ day: k.slice(-10), readers: d.readers, peak: d.peak, minutes: Math.round(d.audioSec / 60), khutbahs: d.sessions ?? 0, lang: d.lang, ch: d.ch }))
      .filter((d) => d.readers > 0 || d.minutes > 0)
      .sort((a, b) => (a.day < b.day ? 1 : -1))
      .slice(0, 26);
    const total = list.reduce((s, d) => s + d.readers, 0);
    if (total < MIN_READERS) return { found: true, hidden: true, minReaders: MIN_READERS };
    return { found: true, hidden: false, name: shownName(m), city: m.city, country: m.country, days: list, total };
  }
}
