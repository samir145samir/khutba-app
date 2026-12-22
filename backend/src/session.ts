import { DurableObject } from "cloudflare:workers";
import { transcribe, translate, translateBatch, summarize, removeOverlap, newMeter, json, type Meter, type Env, type Segment, type ContextPair, type Summary } from "./providers";

/**
 * One live khutbah at one place. Exactly one connected phone is the host and
 * uploads audio; everyone connected (host included) receives the translated
 * text over a WebSocket. Speech recognition and translation run once here,
 * no matter how many people read along.
 */

interface Attachment {
  device: string;
  lang: string;      // language this phone reads in
  src: string;       // language of the khutbah, as set on this phone (for when it records)
  canHost: boolean;
  level: number;
  joined: number;
  stats: boolean;    // false: the person turned off anonymous statistics
}

interface State {
  pending: string;
  pendingSince: number;
  history: Segment[]; // English (the pivot language)
  tr?: Record<string, string[]>; // other languages, same order as history
  updated: number;
}

const MAX_HISTORY = 1500;
const MAX_PENDING_AGE_MS = 30_000;
const MAX_PENDING_CHARS = 600;
/** Unfinished text is translated anyway once audio stops this long. */
const IDLE_FLUSH_MS = 40_000;
/** A session is forgotten this long after the last audio. */
const EXPIRE_MS = 90 * 60_000;

export class Session extends DurableObject<Env> {

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const sid = request.headers.get("x-session-id");
    if (sid && !(await this.ctx.storage.get("id"))) await this.ctx.storage.put("id", sid);
    const action = url.pathname.split("/").pop();
    if (action === "ws") return this.join(url, request);
    if (action === "audio" && request.method === "POST") return this.audio(request);
    if (action === "end" && request.method === "POST") return this.end(request);
    if (action === "testmark" && request.method === "POST") {
      // Test run started or stopped on the recording phone (before any speech arrives).
      const b = (await request.json().catch(() => ({}))) as { event?: string };
      const ev = b.event === "stop" ? "stop" : "start";
      await this.trace({ at: Date.now(), event: ev, client: parseTrace(request.headers.get("x-test-trace")) ?? {} });
      return json({ ok: true });
    }
    if (action === "summary" && request.method === "POST") return this.summary(url.searchParams.get("lang") ?? "en");
    if (action === "state") return json({ host: await this.hostDevice(), listeners: this.ctx.getWebSockets().length });
    return json({ error: "not found" }, 404);
  }

  // MARK: Connections

  private async join(url: URL, request: Request): Promise<Response> {
    const device = url.searchParams.get("device") ?? crypto.randomUUID();
    const att: Attachment = {
      device,
      lang: url.searchParams.get("lang") ?? "en",
      src: url.searchParams.get("src") ?? "auto",
      canHost: url.searchParams.get("canHost") === "1",
      level: 0,
      joined: Date.now(),
      stats: url.searchParams.get("stats") !== "0",
    };
    // A phone that reconnects replaces its old connection.
    for (const ws of this.ctx.getWebSockets()) {
      if (this.att(ws)?.device === device) ws.close(1000, "replaced");
    }
    const pair = new WebSocketPair();
    const server = pair[1];
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(att);

    await this.sendBacklog(server, att.lang);
    await this.electHost();
    this.broadcastStats();
    await this.touchDirectory(true);
    if (att.stats) {
      const ch = url.searchParams.get("ch");
      await this.count("join", {
        device, ch: ch === "web" || ch === "tv" ? ch : "app", lang: att.lang, src: att.src,
        rw: url.searchParams.get("rw") ?? "",
        listeners: this.openSockets().length,
        country: request.headers.get("x-cf-country") ?? "", city: request.headers.get("x-cf-city") ?? "",
      });
    }
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== "string") return;
    let msg: any;
    try { msg = JSON.parse(message); } catch { return; }
    const att = this.att(ws);
    if (!att) return;
    if (msg.type === "canHost") {
      // The person tapped "Start recording" (true) or "Stop" (false).
      att.canHost = msg.value === true;
      if (att.canHost) att.joined = Date.now(); // newest volunteer
      ws.serializeAttachment(att);
      if (!att.canHost && att.device === (await this.hostDevice())) {
        await this.ctx.storage.delete("host");
      }
      await this.electHost();
      await this.touchDirectory(true);
      return;
    }
    if (msg.type === "lang" && typeof msg.value === "string") {
      att.lang = msg.value;
      ws.serializeAttachment(att);
      await this.sendBacklog(ws, att.lang);
      return;
    }
    if (msg.type === "src" && typeof msg.value === "string") {
      att.src = msg.value;
      ws.serializeAttachment(att);
      if (att.device === (await this.hostDevice())) await this.ctx.storage.put("src", att.src);
      return;
    }
    if (msg.type === "heartbeat") {
      att.level = typeof msg.level === "number" ? msg.level : att.level;
      ws.serializeAttachment(att);
      if (!(await this.hostDevice())) await this.electHost();
    }
  }

  async webSocketClose(ws: WebSocket): Promise<void> { await this.dropped(ws); }
  async webSocketError(ws: WebSocket): Promise<void> { await this.dropped(ws); }

  private async dropped(ws: WebSocket) {
    const device = this.att(ws)?.device;
    if (device && device === (await this.hostDevice())) {
      await this.ctx.storage.delete("host");
    }
    await this.electHost(ws);
    this.broadcastStats(ws);
    await this.touchDirectory(true, ws);
  }

  private directory() {
    return this.env.DIRECTORY?.get(this.env.DIRECTORY.idFromName("global"));
  }

  /** Anonymous statistics (see stats.ts); never blocks the live text. */
  private async count(kind: string, data: Record<string, unknown>) {
    if (!this.env.STATS) return;
    try {
      const session = await this.ctx.storage.get<string>("id");
      const stub = this.env.STATS.get(this.env.STATS.idFromName("global"));
      await stub.fetch(`https://stats/${kind}`, { method: "POST", body: JSON.stringify({ ...data, session }) });
    } catch { /* not critical */ }
  }

  /** Reports what this request cost (for the daily total and the budget). */
  private async report(m: Meter) {
    if (!m.usd && !m.audioSec) return;
    try { await this.directory()?.fetch("https://directory/usage", { method: "POST", body: JSON.stringify(m) }); } catch { /* not critical */ }
  }

  /** Emergency stop: no more AI requests once today's budget is spent. */
  private async overBudget(): Promise<boolean> {
    try {
      const r = (await (await this.directory()!.fetch("https://directory/budget")).json()) as { ok: boolean };
      return !r.ok;
    } catch { return false; }
  }

  /** Keeps this session findable in the directory (at most every 30 s,
   *  unless something important changed). */
  private async touchDirectory(force: boolean, except?: WebSocket) {
    if (!this.env.DIRECTORY) return;
    const id = await this.ctx.storage.get<string>("id");
    if (!id) return;
    const now = Date.now();
    const last = (await this.ctx.storage.get<number>("lastTouch")) ?? 0;
    if (!force && now - last < 30_000) return;
    await this.ctx.storage.put("lastTouch", now);
    const live = !!(await this.hostDevice());
    const dir = this.env.DIRECTORY.get(this.env.DIRECTORY.idFromName("global"));
    try {
      await dir.fetch("https://directory/touch", {
        method: "POST",
        body: JSON.stringify({ id, listeners: this.openSockets(except).length, live }),
      });
    } catch { /* not critical */ }
  }

  private att(ws: WebSocket): Attachment | null {
    try { return ws.deserializeAttachment() as Attachment; } catch { return null; }
  }

  private openSockets(except?: WebSocket): WebSocket[] {
    return this.ctx.getWebSockets().filter((w) => w !== except && w.readyState === WebSocket.OPEN);
  }

  private async hostDevice(): Promise<string | null> {
    return (await this.ctx.storage.get<string>("host")) ?? null;
  }

  /** Keeps the current host while it is connected, otherwise picks the
   *  connected phone with the loudest audio (ties: the one that came first). */
  private async electHost(except?: WebSocket) {
    const sockets = this.openSockets(except);
    let host = await this.hostDevice();
    if (!host || !sockets.some((w) => this.att(w)?.device === host)) {
      const candidates = sockets
        .map((w) => this.att(w))
        .filter((a): a is Attachment => !!a && a.canHost)
        .sort((a, b) => b.level - a.level || a.joined - b.joined);
      const previous = await this.ctx.storage.get<string>("lastUploader");
      host = candidates[0]?.device ?? null;
      if (host) {
        await this.ctx.storage.put("host", host);
        await this.ctx.storage.put("src", candidates[0].src ?? "auto");
        if (candidates[0].stats) await this.count("host", { device: host, takeover: !!previous && previous !== host });
      }
      else await this.ctx.storage.delete("host");
    }
    for (const w of sockets) {
      const role = this.att(w)?.device === host ? "host" : "reader";
      this.safeSend(w, { type: "role", role });
    }
  }

  private broadcastStats(except?: WebSocket) {
    const sockets = this.openSockets(except);
    for (const w of sockets) this.safeSend(w, { type: "stats", listeners: sockets.length });
  }

  private broadcast(data: unknown) {
    for (const w of this.openSockets()) this.safeSend(w, data);
  }

  private safeSend(ws: WebSocket, data: unknown) {
    try { ws.send(JSON.stringify(data)); } catch { /* closed meanwhile */ }
  }

  // MARK: Audio from the host

  private async requireHost(request: Request): Promise<Response | null> {
    const device = request.headers.get("x-device-id");
    const host = await this.hostDevice();
    if (!device || device !== host) return json({ error: "not host", role: "reader" }, 409);
    return null;
  }

  private async audio(request: Request): Promise<Response> {
    const denied = await this.requireHost(request);
    if (denied) return denied;
    const wav = await request.arrayBuffer();
    if (wav.byteLength > 3_000_000) return json({ error: "audio too long" }, 413);
    // Test runs: the phone sends its own measurements; everything is recorded.
    const clientTrace = parseTrace(request.headers.get("x-test-trace"));
    const audioSec = Math.max(0, wav.byteLength - 44) / 32000; // 16 kHz mono 16 bit
    const trace: Record<string, unknown> = { at: Date.now(), audioSec: round(audioSec, 1), client: clientTrace };
    if (await this.overBudget()) {
      this.broadcast({ type: "notice", text: "Translation is paused: today's limit for the free service is reached." });
      if (clientTrace) await this.trace({ ...trace, error: "daily budget reached" });
      return json({ error: "Today's translation limit is reached. Please try again tomorrow." }, 503);
    }
    const meter = newMeter();
    const started = Date.now();
    await this.ctx.storage.put("lastAudio", Date.now());
    await this.touchDirectory(false);
    await this.ctx.storage.setAlarm(Date.now() + IDLE_FLUSH_MS);
    const src = (await this.ctx.storage.get<string>("src")) ?? "auto";
    let text: string;
    try { text = await transcribe(this.env, wav, src, meter); }
    catch (e) {
      await this.count("error", { what: "speech" });
      if (clientTrace) await this.trace({ ...trace, sttMs: Date.now() - started, error: `speech: ${String(e).slice(0, 200)}` });
      throw e;
    }
    const sttMs = Date.now() - started;
    if (meter.sttFallback) await this.count("error", { what: "stt_fallback" });
    trace.sttMs = sttMs;
    trace.engine = meter.sttFallback ? "openai-fallback"
      : this.env.AI && (this.env.STT_ENGINE ?? "cf") === "cf" ? "cloudflare" : "openai";
    trace.heard = text;
    // After a host change the new phone resends its last seconds: drop the repeat.
    const device = request.headers.get("x-device-id") ?? "";
    const lastUploader = await this.ctx.storage.get<string>("lastUploader");
    if (lastUploader && lastUploader !== device) {
      const st = await this.state();
      const tail = [...st.history.slice(-3).map((s) => s.arabic), st.pending].join(" ");
      const cut = removeOverlap(tail, text);
      if (cut !== text) trace.overlapRemoved = text.length - cut.length;
      text = cut;
      trace.hostChange = true;
    }
    await this.ctx.storage.put("lastUploader", device);
    try {
      const t1 = Date.now();
      const added = await this.process(text, false, meter);
      const total = Date.now() - started;
      await this.count("audio", { sec: audioSec, ms: added.length ? total : 0 });
      if (clientTrace) {
        const st = await this.state();
        await this.trace({ ...trace, translateMs: Date.now() - t1, totalMs: total, out: added, pending: st.pending,
                           readers: this.openSockets().length, usd: round(meter.usd, 5) });
      }
      return json({ text, segments: added });
    } catch (e) {
      await this.count("error", { what: "translation" });
      if (clientTrace) await this.trace({ ...trace, totalMs: Date.now() - started, error: `translation: ${String(e).slice(0, 200)}` });
      throw e;
    } finally {
      await this.report(meter);
    }
  }

  /** One line of a test run's record (kept 7 days, see stats.ts). */
  private async trace(entry: Record<string, unknown>) {
    await this.count("trace", { entry });
  }

  private async end(request: Request): Promise<Response> {
    const denied = await this.requireHost(request);
    if (denied) return denied;
    const meter = newMeter();
    const added = await this.process("", true, meter);
    await this.report(meter);
    return json({ segments: added });
  }

  /** Adds transcribed text; translates whatever forms complete sentences. */
  private async process(text: string, final: boolean, meter: Meter = newMeter()): Promise<Segment[]> {
    const st = await this.state();
    const now = Date.now();
    const t = text.trim();
    if (t) {
      st.pending = st.pending ? `${st.pending} ${t}` : t;
      if (!st.pendingSince) st.pendingSince = now;
    }
    if (!st.pending) { await this.save(st); return []; }

    const flush = final || now - st.pendingSince > MAX_PENDING_AGE_MS || st.pending.length > MAX_PENDING_CHARS;
    const context: ContextPair[] = st.history.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english }));
    const src = (await this.ctx.storage.get<string>("src")) ?? "auto";
    const res = await translate(this.env, { pending: st.pending, context, target: "en", flush, source: src }, meter);

    const remainder = flush ? "" : res.remainder;
    // If the model returned nothing usable, keep everything pending (unless forced).
    if (res.segments.length === 0 && !flush) {
      await this.save(st);
      this.broadcast({ type: "pending", arabic: st.pending });
      return [];
    }
    const start = st.history.length;
    st.history.push(...res.segments);
    // Every other language someone here reads: translate the new sentences once.
    st.tr = st.tr ?? {};
    // All languages at the same time, so more languages add no delay.
    const langs = this.readerLanguages();
    const results = await Promise.all(langs.map((lang) =>
      translateBatch(this.env, res.segments, lang, meter).catch(() => res.segments.map((x) => x.english))));
    langs.forEach((lang, i) => {
      const arr = (st.tr![lang] = st.tr![lang] ?? []);
      while (arr.length < start) arr.push(""); // gaps are filled on demand
      arr.push(...results[i]);
    });
    if (st.history.length > MAX_HISTORY) {
      const cut = st.history.length - MAX_HISTORY;
      st.history = st.history.slice(cut);
      for (const k of Object.keys(st.tr)) st.tr[k] = st.tr[k].slice(cut);
    }
    st.pending = remainder;
    st.pendingSince = remainder ? now : 0;
    st.updated = now;
    await this.save(st);
    if (res.segments.length) {
      const from = st.history.length - res.segments.length;
      for (const w of this.openSockets()) {
        const lang = this.att(w)?.lang ?? "en";
        this.safeSend(w, { type: "segments", segments: this.segmentsIn(st, lang).slice(from) });
      }
    }
    this.broadcast({ type: "pending", arabic: st.pending });
    return res.segments;
  }

  /** Languages (other than English) that connected phones read in. */
  private readerLanguages(): string[] {
    const set = new Set<string>();
    for (const w of this.openSockets()) {
      const l = this.att(w)?.lang;
      if (l && l !== "en") set.add(l);
    }
    return [...set];
  }

  /** History in one language (English text replaced by the translation). */
  private segmentsIn(st: State, lang: string): Segment[] {
    if (lang === "en") return st.history;
    const tr = st.tr?.[lang] ?? [];
    return st.history.map((s, i) => ({ ...s, english: tr[i] || s.english }));
  }

  /** Sends everything so far in the phone's language, translating what is
   *  missing first (someone joins late or switches language). */
  private async sendBacklog(ws: WebSocket, lang: string) {
    const st = await this.state();
    if (lang !== "en" && st.history.length) {
      st.tr = st.tr ?? {};
      const arr = (st.tr[lang] = st.tr[lang] ?? []);
      while (arr.length < st.history.length) arr.push("");
      const missing = arr.map((t, i) => (t ? -1 : i)).filter((i) => i >= 0);
      for (let i = 0; i < missing.length; i += 40) {
        const idx = missing.slice(i, i + 40);
        try {
          const m = newMeter();
          const out = await translateBatch(this.env, idx.map((k) => st.history[k]), lang, m);
          await this.report(m);
          idx.forEach((k, j) => (arr[k] = out[j]));
        } catch { break; }
      }
      await this.save(st);
    }
    this.safeSend(ws, { type: "backlog", segments: this.segmentsIn(st, lang), pending: st.pending });
  }

  /** One AI summary per khutbah, shared by everyone who was there.
   *  Regenerated only when the text has grown noticeably since. */
  private async summary(lang: string): Promise<Response> {
    const st = await this.state();
    if (st.history.length < 3) return json({ error: "too short" }, 404);
    const key = `summary:${lang}`;
    const cached = await this.ctx.storage.get<{ count: number; data: Summary }>(key);
    if (cached && st.history.length - cached.count < 5) return json(cached.data);
    const m = newMeter();
    const data = await summarize(this.env, st.history, lang, m);
    await this.report(m);
    await this.ctx.storage.put(key, { count: st.history.length, data });
    return json(data);
  }

  private async state(): Promise<State> {
    return (await this.ctx.storage.get<State>("state")) ?? { pending: "", pendingSince: 0, history: [], updated: 0 };
  }

  private async save(st: State) {
    await this.ctx.storage.put("state", st);
  }

  /** Audio stopped: finish the last sentence; much later, start fresh. */
  async alarm(): Promise<void> {
    const last = (await this.ctx.storage.get<number>("lastAudio")) ?? 0;
    const idle = Date.now() - last;
    if (idle >= EXPIRE_MS) {
      await this.ctx.storage.deleteAll();
      this.broadcast({ type: "reset" });
      return;
    }
    const st = await this.state();
    if (st.pending) {
      const m = newMeter();
      try { await this.process("", true, m); } catch { /* retried at expiry */ }
      await this.report(m);
    }
    await this.ctx.storage.setAlarm(last + EXPIRE_MS);
  }
}

function round(x: number, digits: number): number {
  const f = 10 ** digits;
  return Math.round(x * f) / f;
}

/** Measurements the phone sends during a test run (header X-Test-Trace, JSON). */
function parseTrace(header: string | null): Record<string, unknown> | null {
  if (!header) return null;
  try {
    const o = JSON.parse(header);
    if (!o || typeof o !== "object") return null;
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(o).slice(0, 20)) {
      if (typeof v === "number" || typeof v === "boolean") out[k] = v;
      else if (typeof v === "string") out[k] = v.slice(0, 40);
    }
    return out;
  } catch { return {}; }
}

