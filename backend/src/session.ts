import { DurableObject } from "cloudflare:workers";
import { transcribe, controlTranscript, translate, translateBatch, usesArabicScript, summarize, removeOverlap, newMeter, json, type Meter, type Env, type Segment, type ContextPair, type Summary } from "./providers";
import { judgeSound, judgePhone, needsControl, RESUME_WINDOW, type Heard } from "./quality";
import { adhan } from "./adhan";
import { reason } from "./faults";
import { covers, ranges, verseSegment, verseText } from "./verses";
import { MAX_KHUTBAH_MS } from "./days";
import { LANGS } from "./web";
import { firstPiece, firstSentence, readPhonePiece, MAX_TEXT_BODY, type PhonePiece } from "./pieces";

/**
 * One live khutbah at one place. Exactly one connected phone is the host and
 * uploads audio, or the text if it recognizes the speech itself; everyone
 * connected (host included) receives the translated text over a WebSocket.
 * Speech recognition and translation run once here, no matter how many people
 * read along.
 */

/** One chunk from the host. The phone may switch between sound and text at any
 *  time (it does when it gets too hot), also when it sends a chunk again. */
type Piece = { sec: number; spoken: number } & ({ wav: ArrayBuffer } | PhonePiece);

interface Attachment {
  device: string;
  lang: string;      // language this phone reads in
  second?: string;   // a mosque's screen can show another one below it
  src: string;       // language of the khutbah, as set on this phone (for when it records)
  canHost: boolean;
  /** This khutbah belongs to paired phones, and this is none of them. */
  barred?: boolean;
  /** Has often translated in this mosque (pass.ts). */
  known?: boolean;
  level: number;
  joined: number;
  stats: boolean;    // false: the person turned off anonymous statistics
  seen?: number;     // last heartbeat
  tv?: boolean;      // the screen of a mosque, not a person
  away?: boolean;    // a browser page nobody looks at (other tab, phone locked)
}

/** What one connection reads. */
type Reads = Pick<Attachment, "lang" | "second">;
const languages = (r: Reads) => (r.second ? [r.lang, r.second] : [r.lang]);
/** Only a mosque's screen shows two: every further language is paid work. */
const secondLang = (att: Attachment, l: unknown) => {
  const second = att.tv && typeof l === "string" && l ? readingLang(l) : undefined;
  return second === att.lang ? undefined : second;
};

interface State {
  pending: string;
  pendingSince: number;
  history: Segment[]; // English (the pivot language)
  tr?: Record<string, string[]>; // other languages, same order as history
  updated: number;
  /** Ids of the last chunks taken in: a phone that got no answer sends the
   *  same chunk again (as sound or as text), and it must not count twice.
   *  "poor:<id>": the phone could not understand it. No words came in, so the
   *  sound of that chunk is still welcome. */
  chunks?: string[];
  /** The last chunks as two recognizers (or the phone) heard them (see quality.ts). */
  heard?: Heard[];
  badSound?: boolean; // hopeless sound: nothing is translated until it is better
  /** The phone that writes is unsure: the text goes on, with a warning. */
  unclear?: boolean;
  trimmed?: number; // sentences dropped at the start (very long sessions)
  /** Which khutbah this is: a later one at the same place gets a new id, so
   *  phones keep both in the archive. */
  khutbah?: string;
  /** Verses the phone found, shown as soon as the text before them is translated. */
  recited?: string[];
  /** The AI returned nothing for the waiting text (tried again once). */
  empty?: boolean;
  /** How often the AI answered this waiting text with something unusable. */
  refused?: number;
}

/** Only languages people can choose: every other word would be paid work. */
const READING = new Set(LANGS.map((l) => l[0]));
const readingLang = (l: unknown) => (typeof l === "string" && READING.has(l) ? l : "en");
const speechLang = (l: unknown) => (typeof l === "string" && /^[a-z]{2}$/.test(l) ? l : "auto");
/** One khutbah may cost this much (half an hour is about 0.20 $). */
const SESSION_BUDGET_USD = 0.75;

const MAX_HISTORY = 1500;
const MAX_PENDING_AGE_MS = 30_000;
const MAX_PENDING_CHARS = 600;
/** Unfinished text is translated anyway once audio stops this long. */
const IDLE_FLUSH_MS = 40_000;
/** A session is forgotten this long after the last audio. */
const EXPIRE_MS = 90 * 60_000;
/** Speech after a silence this long is a new khutbah, not the same one. */
const NEW_KHUTBAH_MS = 20 * 60_000;
/** A recording phone that lost the connection may come back this long. */
const HOST_GRACE_MS = 10_000;
/** Long waiting text (after an AI outage) is translated in pieces. */
const PIECE_CHARS = 1000;
/** Nobody records any more: finish the last sentence after this long. */
const END_FLUSH_MS = 3_000;
/** A recording phone that is silent this long is replaced by a backup phone
 *  (its connection can look open for minutes after the network is gone). */
const HOST_SILENT_MS = 20_000;
/** After this much speech a khutbah belongs to the phone that brought it. */
const OWNER_SEC = 60;
/** Who sent no sign of life this long does not read any more. Apps send one
 *  every 5 s, pages every 15 s; a dead line can look open for minutes. */
const READER_GONE_MS = 40_000;
/** A khutbah that was taken down stays down this long. */
const REMOVED_MS = 30 * 86_400_000;
const STOPPED = "The translation is paused right now.";
/** The last recorder may still hand in its final audio this long. */
const LAST_AUDIO_GRACE_MS = 10 * 60_000;

export class Session extends DurableObject<Env> {

  /** The one copy of the state while this object is awake. Everything reads
   *  and changes this same copy, so nobody can write back an old one. */
  private mem?: State;
  private queue: Promise<unknown> = Promise.resolve();
  /** Somebody records right now (told to everyone: "the khutbah is running"). */
  private recording = false;

  /** The owner took this khutbah down: no text comes in or goes out any more. */
  private gone = false;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    // Answered by Cloudflare itself: a page notices a dead connection.
    void ctx.blockConcurrencyWhile(async () => { this.gone = !!(await ctx.storage.get("removed")); });
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('{"type":"ping"}', '{"type":"pong"}'));
  }

  /** Runs jobs that add to the text strictly one after another (they wait for
   *  the AI in between, and other requests would otherwise slip in). */
  private inOrder<T>(job: () => Promise<T>): Promise<T> {
    const run = this.queue.then(job, job);
    this.queue = run.catch(() => undefined);
    return run;
  }

  /** Waiting times can be shortened for the simulator (sim/sim.mjs). */
  private ms(key: string, normal: number): number {
    const v = Number((this.env as any)[key]);
    return Number.isFinite(v) && v > 0 ? v : normal;
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const sid = request.headers.get("x-session-id");
    const action = url.pathname.split("/").pop();
    // Only from the directory: requests from outside always carry the id.
    if (!sid && action === "halt") { this.broadcast({ type: "notice", code: "closed", stopped: true, text: STOPPED }); return json({ ok: true }); }
    if (!sid && action === "remove") return this.remove(Number(url.searchParams.get("at")) || Date.now());
    if (!sid && action === "worked") {
      const device = url.searchParams.get("device") ?? "";
      return json({ sec: (await this.work())[device] ?? 0, alone: device === (await this.hostDevice()) && !(await this.ctx.storage.get("mixed")) });
    }
    if (!sid && action === "guard") return this.guard(url.searchParams.get("device") ?? "", url.searchParams.has("spare"));
    // A paired phone changed how its screens look.
    if (!sid && action === "look") {
      for (const w of this.openSockets()) if (this.att(w)?.tv) this.safeSend(w, { type: "look", look: JSON.parse(url.searchParams.get("look") ?? "null") });
      return json({ ok: true });
    }
    if (!sid && action === "excerpt") return json({ text: this.segmentsIn(await this.state(), readingLang(url.searchParams.get("lang"))).slice(-6).map((s) => s.english.slice(0, 600)) });
    if (this.gone && action === "ws") {
      const pair = new WebSocketPair();
      this.ctx.acceptWebSocket(pair[1]);
      this.sayRemoved(pair[1]);
      return new Response(null, { status: 101, webSocket: pair[0] });
    }
    if (this.gone) return json({ error: "This khutbah was removed.", code: "closed" }, action === "text" || action === "audio" ? 503 : 404);
    if (sid && (action === "ws" || action === "audio" || action === "text") && !(await this.ctx.storage.get("id"))) {
      await this.ctx.storage.put({ id: sid, openedAt: Date.now() });
      // Also a khutbah in which nobody ever speaks is forgotten.
      if (!(await this.ctx.storage.getAlarm())) await this.ctx.storage.setAlarm(Date.now() + EXPIRE_MS);
    }
    // Which day it is where the recording phone is (see days.ts).
    if (sid && (action === "text" || action === "audio")) { const zone = request.headers.get("x-cf-zone") ?? ""; if (zone !== (await this.ctx.storage.get("zone"))) await this.ctx.storage.put("zone", zone); }
    if (action === "ws") return this.join(url, request);
    if (action === "audio" && request.method === "POST") return this.audio(request);
    if (action === "text" && request.method === "POST") return this.text(request);
    if (action === "end" && request.method === "POST") return this.end(request);
    if (action === "testmark" && request.method === "POST") {
      // Test run started or stopped on the recording phone (before any speech arrives).
      const b = (await request.json().catch(() => ({}))) as { event?: string };
      const dev = request.headers.get("x-device-id");
      if (!dev || !this.ctx.getWebSockets().some((w) => { const a = this.att(w); return a?.device === dev && a.canHost; })) return json({ error: "not recording" }, 403);
      const ev = b.event === "stop" ? "stop" : "start";
      await this.trace({ at: Date.now(), event: ev, client: parseTrace(request.headers.get("x-test-trace")) ?? {} });
      return json({ ok: true });
    }
    if (action === "summary" && request.method === "POST") return this.summary(readingLang(url.searchParams.get("lang")), url.searchParams.get("khutbah"));
    // Never who records: a phone's id is what lets it send audio.
    if (action === "state") return json({ recording: !!(await this.hostDevice()), listeners: await this.readers() });
    return json({ error: "not found" }, 404);
  }

  /** The recording phone was paired with a TV just now: the khutbah belongs to
   *  its paired phones from here on. Not when others have written in it too. */
  private async guard(device: string, spare: boolean): Promise<Response> {
    if (spare) {   // it was listening already: from now on it may take over
      for (const w of this.openSockets()) { const a = this.att(w); if (a?.device === device) { a.barred = false; w.serializeAttachment(a); } }
      await this.electHost();
      return json({ ok: true });
    }
    if (this.gone || !device || device !== (await this.hostDevice()) || (await this.ctx.storage.get("mixed"))) return json({ ok: false });
    await this.ctx.storage.put("guarded", true);
    for (const w of this.openSockets()) {
      const a = this.att(w);
      if (a && a.device !== device) { a.barred = true; w.serializeAttachment(a); }
    }
    return json({ ok: true });
  }

  // MARK: Taken down by the owner

  /** Who has written here, and since when. */
  private async writers(): Promise<{ d: string; at: number }[]> { return (await this.ctx.storage.get<{ d: string; at: number }[]>("writers")) ?? []; }

  /** The phone behind the text of these two minutes. If two have written in
   *  them, not the one this khutbah belongs to. */
  private async author(at: number): Promise<string | null> {
    const list = await this.writers(), owner = await this.ctx.storage.get<string>("owner");
    const then = list.filter((w, i) => w.at <= at && (list[i + 1]?.at ?? Infinity) > at - 120_000).map((w) => w.d);
    return then.filter((d) => d !== owner).at(-1) ?? then.at(-1) ?? null;
  }

  /** Seconds of speech each phone has brought in. */
  private async work(): Promise<Record<string, number>> { return (await this.ctx.storage.get<Record<string, number>>("work")) ?? {}; }

  private async worked(device: string, sec: number) {
    const list = await this.writers();
    if (list.at(-1)?.d !== device) await this.ctx.storage.put("writers", [...list, { d: device, at: Date.now() }].slice(-30));
    const work = await this.work();
    if (!(device in work) && Object.keys(work).length >= 20) return;
    work[device] = (work[device] ?? 0) + sec;
    await this.ctx.storage.put("work", work);
    // The khutbah belongs to the first phone that has translated for a while.
    if (work[device] >= this.ms("OWNER_SEC", OWNER_SEC) && !(await this.ctx.storage.get("owner"))) await this.ctx.storage.put("owner", device);
  }

  /** The phone this khutbah belongs to is back: whoever took over meanwhile
   *  steps aside, so nobody can keep it after a short drop. */
  private async reclaim(a: Attachment) {
    const host = await this.hostDevice(), owner = await this.ctx.storage.get<string>("owner");
    if (!a.canHost || a.barred || !host || host === a.device) return;
    const other = this.openSockets().map((w) => this.att(w)).find((x) => x?.device === host);
    if (a.device !== owner && !(a.known && host !== owner && !other?.known)) return;
    await this.ctx.storage.put({ host: a.device, lastHost: a.device, lastHostAt: Date.now(), src: a.src ?? "auto" });
  }

  private async remove(at: number): Promise<Response> {
    const host = (await this.author(at)) ?? (await this.hostDevice()) ?? (await this.ctx.storage.get<string>("lastUploader")) ?? null;
    this.gone = true;           // from here on nothing is saved or sent (save, step)
    this.recording = false;
    this.mem = freshState();
    await this.ctx.storage.deleteAll();
    await this.ctx.storage.put("removed", true);
    await this.ctx.storage.setAlarm(Date.now() + REMOVED_MS);
    for (const w of this.openSockets()) this.sayRemoved(w);
    return json({ host });
  }

  /** New apps and pages know "removed". For the others: an empty page, the
   *  recording ends, and they look for a khutbah here again. */
  private sayRemoved(ws: WebSocket) {
    this.safeSend(ws, { type: "removed" });
    this.safeSend(ws, { type: "backlog", idleMs: 0, segments: [], pending: "" });
    this.safeSend(ws, { type: "notice", code: "closed", removed: true, text: "This khutbah was removed." });
    this.safeSend(ws, { type: "stats", listeners: 0, live: false });
    this.safeSend(ws, { type: "gone" });
  }

  // MARK: Connections

  private async join(url: URL, request: Request): Promise<Response> {
    const device = url.searchParams.get("device") ?? crypto.randomUUID();
    const att: Attachment = {
      device,
      lang: readingLang(url.searchParams.get("lang")),
      src: speechLang(url.searchParams.get("src")),
      canHost: url.searchParams.get("canHost") === "1",
      level: 0,
      joined: Date.now(),
      stats: url.searchParams.get("stats") === "1",
      seen: Date.now(),
      tv: url.searchParams.get("ch") === "tv",
    };
    att.second = secondLang(att, url.searchParams.get("second"));
    if (att.canHost) Object.assign(att, await this.rights(device));
    // A phone that reconnects replaces its old connection.
    for (const ws of this.ctx.getWebSockets()) {
      if (this.att(ws)?.device === device) ws.close(1000, "replaced");
    }
    const pair = new WebSocketPair();
    const server = pair[1];
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(att);
    if (device === (await this.hostDevice())) await this.ctx.storage.delete("hostLeft");

    await this.sendBacklog(server, att);
    const sound = await this.state();
    if (sound.badSound || sound.unclear) this.safeSend(server, soundNotice(!!sound.badSound, sound.unclear));
    await this.reclaim(att);
    await this.electHost();
    await this.broadcastStats();
    // Forgotten in the directory (hours later): nobody else can find this
    // session any more, so the app looks for the khutbah here again.
    if (!(await this.touchDirectory(true))) this.safeSend(server, { type: "gone" });
    if (att.stats) {
      const ch = url.searchParams.get("ch");
      await this.count("join", {
        device, ch: ch === "web" || ch === "tv" ? ch : "app", lang: att.lang, src: att.src,
        rw: url.searchParams.get("rw") ?? "",
        listeners: await this.readers(),
        country: request.headers.get("x-cf-country") ?? "", city: request.headers.get("x-cf-city") ?? "",
      });
    }
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== "string" || this.gone) return;
    let msg: any;
    try { msg = JSON.parse(message); } catch { return; }
    const att = this.att(ws);
    if (!att) return;
    if (msg.type === "canHost") {
      this.wishes.set(ws, msg);
      const rights = msg.value === true ? await this.rights(att.device) : {};
      // "Stop" came while the rights were looked up: it must not be overtaken,
      // or this phone counts as recording and the last sentence waits.
      if (this.wishes.get(ws) !== msg) return;
      Object.assign(att, this.att(ws));   // may have changed meanwhile
      if (msg.value === true) {
        const times = (this.volunteers.get(ws) ?? []).filter((t) => Date.now() - t < 60_000);
        if (times.length >= 20) return;
        this.volunteers.set(ws, [...times, Date.now()]);
      }
      // The person tapped "Start recording" (true) or "Stop" (false).
      att.canHost = msg.value === true;
      Object.assign(att, rights);
      if (att.canHost) att.joined = Date.now(); // newest volunteer
      ws.serializeAttachment(att);
      if (!att.canHost && att.device === (await this.hostDevice())) {
        await this.ctx.storage.delete("host");
      }
      await this.reclaim(att);
      await this.electHost();
      if (att.canHost && (await this.state()).badSound) this.safeSend(ws, soundNotice(true));
      await this.finishSoon();
      await this.touchDirectory(true);
      return;
    }
    if (msg.type === "lang" && typeof msg.value === "string") {
      const times = (this.switches.get(ws) ?? []).filter((t) => Date.now() - t < 60_000);
      if (times.length >= 20) return;   // nobody chooses that fast
      this.switches.set(ws, [...times, Date.now()]);
      att.lang = readingLang(msg.value);
      att.second = secondLang(att, msg.second);
      ws.serializeAttachment(att);
      await this.sendBacklog(ws, att);
      return;
    }
    if (msg.type === "src" && typeof msg.value === "string") {
      att.src = speechLang(msg.value);
      ws.serializeAttachment(att);
      if (att.device === (await this.hostDevice())) await this.ctx.storage.put("src", att.src);
      return;
    }
    if (msg.type === "away") {
      att.away = msg.value === true;
      att.seen = Date.now();
      ws.serializeAttachment(att);
      await this.recount();
      return;
    }
    if (msg.type === "heartbeat") {
      att.level = typeof msg.level === "number" ? Math.min(1, Math.max(0, msg.level)) : att.level;
      att.seen = Date.now();
      ws.serializeAttachment(att);
      const host = await this.hostDevice();
      if (!host || (host !== att.device && att.canHost && (await this.hostLost(host)))) await this.electHost();
      await this.recount();
    }
  }

  async webSocketClose(ws: WebSocket): Promise<void> { await this.dropped(ws); }
  async webSocketError(ws: WebSocket): Promise<void> { await this.dropped(ws); }

  private async dropped(ws: WebSocket) {
    if (this.gone) return;
    const device = this.att(ws)?.device;
    if (device && device === (await this.hostDevice()) && !this.openSockets(ws).some((w) => this.att(w)?.device === device)) {
      // A short network drop: the phone goes on recording and comes back. Only
      // then nothing is lost, so the others wait a moment before taking over.
      await this.ctx.storage.put("hostLeft", Date.now());
      const grace = Date.now() + this.ms("HOST_GRACE_MS", HOST_GRACE_MS);
      const alarm = await this.ctx.storage.getAlarm();
      if (!alarm || alarm > grace) await this.ctx.storage.setAlarm(grace + 50);
    }
    await this.electHost(ws);
    await this.finishSoon();
    await this.broadcastStats(ws);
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

  /** Reports what this request cost (for the daily total and the budget).
   *  `pot` "summary": paid from the small archive-summary pot, so a reader (or
   *  a stranger with the public code) asking for summaries cannot eat the
   *  translation budget of a live khutbah. */
  private async report(m: Meter, pot?: "summary") {
    if (!m.usd && !m.audioSec) return;
    if (!pot) await this.ctx.storage.put("spent", ((await this.ctx.storage.get<number>("spent")) ?? 0) + m.usd);
    try { await this.directory()?.fetch("https://directory/usage", { method: "POST", body: JSON.stringify({ ...m, session: await this.ctx.storage.get("id"), ip: this.ip, ...(pot ? { pot } : {}) }) }); } catch { /* not critical */ }
  }

  /** Is the small daily summary pot used up (or everything stopped)? */
  private async overSummaryBudget(): Promise<boolean> {
    const dir = this.directory();
    if (!dir) return false;
    try { return !((await (await dir.fetch("https://directory/budget?pot=summary")).json()) as { ok: boolean }).ok; } catch { return false; }
  }

  /** Internet address of the recording phone (in memory only). */
  private ip = "";

  /** Emergency stop: no more AI requests once this khutbah or today's budget
   *  for everyone is used up. Asked before every request that costs money. */
  private async overBudget(sound = false, device = ""): Promise<"" | "limit" | "closed" | "stopped" | "banned"> {
    const spent = (await this.ctx.storage.get<number>("spent")) ?? 0;
    if (spent >= this.ms("SESSION_BUDGET_USD", SESSION_BUDGET_USD)) return "limit";
    try {
      const q = new URLSearchParams({ session: (await this.ctx.storage.get<string>("id")) ?? "", ip: this.ip, running: spent > 0 ? "1" : "0", ...(sound ? { sound: "1" } : {}), ...(device ? { device } : {}),
                                      zone: (await this.ctx.storage.get<string>("zone")) ?? "" });
      const r = (await (await this.directory()!.fetch(`https://directory/budget?${q}`)).json()) as { ok: boolean; why?: string };
      return r.ok ? "" : r.why === "closed" || r.why === "stopped" || r.why === "banned" ? r.why : "limit";
    } catch { return ""; }
  }

  /** One khutbah lasts 90 minutes at most. After a long silence the next one
   *  begins (takeIn), with its own 90 minutes. */
  private async overTime(begin: number, before: number): Promise<boolean> {
    const began = await this.ctx.storage.get<number>("began");
    if (!began || (before && begin - before > this.ms("NEW_KHUTBAH_MS", NEW_KHUTBAH_MS))) return false;
    return Date.now() - began > this.ms("MAX_KHUTBAH_MS", MAX_KHUTBAH_MS);
  }

  /** Keeps this session findable in the directory (at most every 30 s,
   *  unless something important changed). */
  private async touchDirectory(force: boolean, except?: WebSocket): Promise<boolean> {
    if (!this.env.DIRECTORY) return true;
    const id = await this.ctx.storage.get<string>("id");
    if (!id) return true;
    const now = Date.now();
    const last = (await this.ctx.storage.get<number>("lastTouch")) ?? 0;
    if (!force && now - last < 30_000) return true;
    await this.ctx.storage.put("lastTouch", now);
    const live = !!(await this.hostDevice());
    const dir = this.env.DIRECTORY.get(this.env.DIRECTORY.idFromName("global"));
    try {
      const r = await dir.fetch("https://directory/touch", {
        method: "POST",
        body: JSON.stringify({ id, listeners: await this.readers(except), live, host: await this.hostDevice() }),
      });
      return ((await r.json()) as { ok?: boolean }).ok !== false;
    } catch { return true; /* not critical */ }
  }

  /** In a khutbah of paired phones nobody else records (directory.ts, "may"). */
  private async rights(device: string): Promise<{ barred: boolean; known: boolean }> {
    const id = await this.ctx.storage.get<string>("id"), lost = async () => !!(await this.ctx.storage.get("guarded")) && device !== (await this.ctx.storage.get("lastHost"));
    try {
      const r = (await (await this.directory()!.fetch(`https://directory/may?${new URLSearchParams({ session: id ?? "", device })}`)).json()) as { guarded: boolean; ok: boolean; known: boolean };
      if (r.guarded) await this.ctx.storage.put("guarded", true);
      if (r.known && !(await this.ctx.storage.get("owner"))) await this.ctx.storage.put("owner", device);
      // Forgotten in the directory: it still belongs to its phones.
      return { known: r.known, barred: r.guarded ? !r.ok : await lost() };
    } catch { return { known: false, barred: await lost() }; }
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

  /** The recording phone neither reports nor sends audio any more. */
  private async hostSilent(host: string): Promise<boolean> {
    const seen = this.openSockets().map((w) => this.att(w)).filter((a) => a?.device === host).map((a) => a!.seen ?? a!.joined);
    const audio = (await this.ctx.storage.get<string>("lastUploader")) === host ? (await this.ctx.storage.get<number>("lastAudio")) ?? 0 : 0;
    return Date.now() - Math.max(0, audio, ...seen) > this.ms("HOST_SILENT_MS", HOST_SILENT_MS);
  }

  /** The recording phone is gone for good, or connected but silent. */
  private async hostLost(host: string, except?: WebSocket): Promise<boolean> {
    if (this.openSockets(except).some((w) => this.att(w)?.device === host)) return this.hostSilent(host);
    const left = (await this.ctx.storage.get<number>("hostLeft")) ?? 0;
    return Date.now() - left > this.ms("HOST_GRACE_MS", HOST_GRACE_MS);
  }

  /** Nobody records any more: translate the unfinished rest soon. */
  private async finishSoon() {
    if (await this.hostDevice()) return;
    if ((await this.state()).pending) await this.ctx.storage.setAlarm(Date.now() + this.ms("END_FLUSH_MS", END_FLUSH_MS));
  }

  /** Keeps the current host while it is connected, otherwise picks the
   *  connected phone with the loudest audio (ties: the one that came first). */
  private async electHost(except?: WebSocket) {
    const sockets = this.openSockets(except);
    let host = await this.hostDevice();
    const wasHost = host;
    const here = !!host && sockets.some((w) => this.att(w)?.device === host);
    const lost = !!host && (await this.hostLost(host, except));
    const awake = (a: Attachment) => Date.now() - (a.seen ?? Date.now()) <= this.ms("HOST_SILENT_MS", HOST_SILENT_MS);
    const others = sockets.map((w) => this.att(w)).filter((a): a is Attachment => !!a && a.canHost && !a.barred && awake(a) && a.device !== host);
    if (!host || (lost && (!here || others.length))) {
      const gone = lost ? host : null;
      const previous = await this.ctx.storage.get<string>("lastUploader");
      // A phone set to another language would write nonsense from here on.
      const src = previous ? await this.ctx.storage.get<string>("src") : undefined;
      const candidates = sockets
        .map((w) => this.att(w))
        .filter((a): a is Attachment => !!a && a.canHost && !a.barred && awake(a) && a.device !== gone)
        // The phone that recorded before comes first when it is back.
        .sort((a, b) => Number(b.device === previous) - Number(a.device === previous) || Number(b.src === src) - Number(a.src === src) || b.level - a.level || a.joined - b.joined);
      host = candidates[0]?.device ?? null;
      if (host) {
        await this.ctx.storage.put("host", host);
        await this.ctx.storage.put("lastHost", host);
        await this.ctx.storage.put("lastHostAt", Date.now());
        await this.ctx.storage.put("src", candidates[0].src ?? "auto");
        if (candidates[0].stats) await this.count("host", { device: host, takeover: !!previous && previous !== host });
      }
      else await this.ctx.storage.delete("host");
    }
    const changed = this.recording !== !!host || wasHost !== host;
    this.recording = !!host;
    if (changed) await this.broadcastStats(except);
    for (const w of sockets) {
      const role = this.att(w)?.device === host ? "host" : "reader";
      // "gapMs": how long ago the last sound that arrived was spoken. A phone
      // that takes over sends exactly what is missing from its own buffer.
      const covered = role === "host" ? await this.ctx.storage.get<number>("coveredAt") : undefined;
      this.safeSend(w, { type: "role", role, ...(covered ? { gapMs: Date.now() - covered } : {}) });
      // Its own phones are gone: whoever wants to translate opens another khutbah.
      const a = this.att(w);
      if (!host && a?.canHost && a.barred) this.safeSend(w, { type: "elsewhere" });
    }
  }

  /** How many people read along: not the phone that records (or did until just
   *  now), no TV, and nobody who left without saying so. */
  private async readers(except?: WebSocket): Promise<number> {
    const recorder = (await this.hostDevice()) ?? (await this.ctx.storage.get<string>("lastHost"));
    const devices = new Set<string>();
    for (const w of this.openSockets(except)) {
      const a = this.att(w);
      if (!a || a.tv || a.away || a.device === recorder) continue;
      // Pings of pages are answered by Cloudflare; only their time is known here.
      const ping = this.ctx.getWebSocketAutoResponseTimestamp(w)?.getTime() ?? 0;
      if (Date.now() - Math.max(a.seen ?? a.joined, ping) <= this.ms("READER_GONE_MS", READER_GONE_MS)) devices.add(a.device);
    }
    return devices.size;
  }

  /** The number everyone was told last, and when it was last checked. */
  private told = -1;
  private counted = 0;

  /** Somebody may have left without a word: tells everyone if the number changed. */
  private async recount() {
    if (Date.now() - this.counted < 1000) return;
    this.counted = Date.now();
    if ((await this.readers()) !== this.told) await this.broadcastStats();
  }

  private async broadcastStats(except?: WebSocket) {
    const listeners = (this.told = await this.readers(except));
    for (const w of this.openSockets(except)) this.safeSend(w, { type: "stats", listeners, live: this.recording });
  }

  private broadcast(data: unknown) {
    for (const w of this.openSockets()) this.safeSend(w, data);
  }

  private safeSend(ws: WebSocket, data: unknown) {
    try { ws.send(JSON.stringify(data)); } catch { /* closed meanwhile */ }
  }

  // MARK: Audio or text from the host

  private async requireHost(request: Request): Promise<Response | null> {
    const device = request.headers.get("x-device-id");
    const host = await this.hostDevice();
    if (device && device === host) return null;
    // Stopped or lost the connection for a moment, and nobody else records:
    // the last audio of this phone still belongs to the khutbah.
    // (Also when the line broke before its first piece arrived.)
    if (device && !host && (device === (await this.ctx.storage.get<string>("lastUploader")) || device === (await this.ctx.storage.get<string>("lastHost")))) {
      const times = await this.ctx.storage.get<number>(["lastAudio", "lastHostAt", "hostLeft"]);
      const last = Math.max(0, ...times.values());
      if (Date.now() - last < LAST_AUDIO_GRACE_MS) return null;
    }
    return json({ error: "not host", role: "reader" }, 409);
  }

  private async audio(request: Request): Promise<Response> {
    const denied = await this.requireHost(request);
    if (denied) return denied;
    const wav = await request.arrayBuffer();
    if (!plainWav(wav)) return json({ error: "not a 16 kHz mono wav" }, 400);
    if (wav.byteLength > 3_000_000) return json({ error: "audio too long" }, 413);
    const src = (await this.ctx.storage.get<string>("src")) ?? "auto";
    // An old app. It would try again and again, and nobody else could translate here.
    if ((src === "ar" || src === "auto") && (this.env as any).SOUND_ON !== "all") {
      await this.dismiss(request);
      return json({ error: "Please update the app.", code: "update" }, 410);
    }
    const spoken = this.arrived(request);
    const sec = Math.max(0, wav.byteLength - 44) / 32000; // 16 kHz mono 16 bit
    return this.inOrder(() => this.takeIn(request, { wav, sec, spoken }));
  }

  /** This phone cannot translate: another one that waits takes over. */
  private async dismiss(request: Request) {
    for (const w of this.openSockets()) { const a = this.att(w); if (a?.device === request.headers.get("x-device-id")) { a.canHost = false; w.serializeAttachment(a); } }
    await this.ctx.storage.delete("host");
    await this.electHost();
  }

  /** The phone recognized the speech itself: the same way as audio(), only
   *  without speech recognition. Text costs no upload, so it is easier to fake
   *  than sound; who may send it, how often and what it may cost is the same. */
  private async text(request: Request): Promise<Response> {
    const denied = await this.requireHost(request);
    if (denied) return denied;
    const piece = Number(request.headers.get("content-length") ?? 0) > MAX_TEXT_BODY ? null : readPhonePiece(await request.text());
    if (!piece) return json({ error: "bad text" }, 400);
    const spoken = this.arrived(request);
    return this.inOrder(() => this.takeIn(request, { ...piece, spoken }));
  }

  /** Notes where a piece comes from and says when the last word in it was
   *  spoken: phones say how long it waited. */
  private arrived(request: Request): number {
    this.ip = request.headers.get("cf-connecting-ip") ?? "";
    const age = Number(request.headers.get("x-audio-age-ms") ?? NaN);
    return Date.now() - (age >= 0 && age < 2 * 3_600_000 ? age : 2_000);
  }

  /** The one way into the khutbah for sound and text. Only through inOrder(). */
  private async takeIn(request: Request, piece: Piece): Promise<Response> {
    const { sec: audioSec, spoken } = piece, poor = "poor" in piece && piece.poor;
    let verses = ("verses" in piece && piece.verses) || [];
    const id = request.headers.get("x-chunk-id")?.slice(0, 64), chunk = id && poor ? `poor:${id}` : id;
    const known = (await this.state()).chunks ?? [];
    if (id && chunk && (known.includes(id) || known.includes(chunk))) return json({ text: "", segments: [], duplicate: true });
    // Test runs: the phone sends its own measurements; everything is recorded.
    const clientTrace = parseTrace(request.headers.get("x-test-trace"));
    const trace: Record<string, unknown> = { at: Date.now(), audioSec: round(audioSec, 1), client: clientTrace };
    const before = (await this.ctx.storage.get<number>("coveredAt")) ?? 0;
    const why = (await this.overTime(spoken - audioSec * 1000, before)) ? "time" : await this.overBudget("wav" in piece, request.headers.get("x-device-id") ?? "");
    // The khutbah goes on with another phone.
    if (why === "banned") {
      await this.dismiss(request);
      return json({ error: "This phone cannot translate.", code: "closed" }, 503);
    }
    if (why) {
      const text = why === "limit" ? "Translation is paused: today's limit for the free service is reached." : why === "time" ? "A khutbah is translated for 90 minutes at most." : why === "stopped" ? STOPPED : "Khutbahs are translated on Fridays.";
      const code = why === "stopped" ? "closed" : why;   // the word all apps know
      this.broadcast({ type: "notice", code, ...(why === "stopped" ? { stopped: true } : {}), text });
      if (clientTrace) await this.trace({ ...trace, error: why });
      return json({ error: text, code }, 503);
    }
    const meter = newMeter();
    const started = Date.now();
    await this.ctx.storage.put("lastAudio", Date.now());
    await this.touchDirectory(false);
    await this.ctx.storage.setAlarm(Date.now() + IDLE_FLUSH_MS);
    const src = (await this.ctx.storage.get<string>("src")) ?? "auto";
    let text: string;
    try { text = "wav" in piece ? await transcribe(this.env, piece.wav, src, meter) : piece.text; }
    catch (e) {
      // Nothing is stored yet: the phone sends this chunk again.
      await this.count("error", { what: "speech", why: reason(e) });
      if (clientTrace) await this.trace({ ...trace, sttMs: Date.now() - started, error: `speech: ${String(e).slice(0, 200)}` });
      return json({ error: "speech recognition failed" }, 502);
    }
    const sttMs = Date.now() - started, spoke = !!text || poor || verses.length > 0;
    if (spoke && before && spoken - audioSec * 1000 - before > this.ms("NEW_KHUTBAH_MS", NEW_KHUTBAH_MS)) await this.newKhutbah(meter);
    if (spoke && !(await this.ctx.storage.get("began"))) await this.ctx.storage.put("began", Date.now());
    // When the last words that arrived were spoken (failed attempts don't count).
    await this.ctx.storage.put("coveredAt", Math.max(before, spoken)); // late pieces never turn it back
    if (meter.sttFallback) await this.count("error", { what: "stt_fallback", why: meter.sttWhy });
    trace.sttMs = sttMs;
    trace.engine = "text" in piece ? "phone" : meter.sttFallback ? "whisper-fallback" : this.env.STT_ENGINE === "cf" ? "cloudflare" : "openai";
    const unclear = "text" in piece && !!piece.unclear;
    if (unclear !== !!(await this.state()).unclear) {
      const st = await this.state();
      st.unclear = unclear;
      await this.save(st);
      if (!st.badSound) this.broadcast(soundNotice(false, unclear));
      if (unclear) await this.count("error", { what: "unclear_sound" });
    }
    if ("text" in piece) {
      if (piece.noVerses) await this.count("error", { what: "no_verses", why: piece.noVerses });
      if (poor) trace.poor = true;
      if (unclear) trace.unclear = true;
      const st = await this.state();
      await this.setSound(st, judgePhone(st.heard ?? [], !!st.badSound, text, audioSec, poor, !!piece.stop));
    } else if (!meter.sttFallback && needsControl((await this.state()).heard ?? [], !!(await this.state()).badSound, ++this.pieces)) this.ctx.waitUntil(this.checkSound(piece.wav, src, text));
    trace.heard = text;
    if (verses.length) trace.verses = verses.join(" ");
    if ((await this.state()).badSound) {
      if (!poor) await this.ctx.storage.put("lastUploader", request.headers.get("x-device-id") ?? "");
      await this.addPending("", chunk);
      await this.report(meter);
      if (clientTrace) await this.trace({ ...trace, badSound: true, totalMs: Date.now() - started });
      return json({ text, segments: [], badSound: true });
    }
    // After a host change the new phone resends its last seconds: drop the repeat.
    const device = request.headers.get("x-device-id") ?? "";
    const lastUploader = await this.ctx.storage.get<string>("lastUploader");
    if (lastUploader && lastUploader !== device) {
      const st = await this.state();
      const tail = [...st.history.slice(-15).map((s) => s.arabic), st.pending].join(" ");
      const cut = removeOverlap(tail, text);
      if (cut !== text) trace.overlapRemoved = text.length - cut.length;
      text = cut;
      verses = verses.filter((v) => !st.recited?.includes(v) && !st.history.slice(-15).some((s) => s.verse && covers(s.verse, v)));
      trace.hostChange = true;
      if (!(await this.ctx.storage.get("guarded"))) await this.ctx.storage.put("mixed", true);
    }
    // Nothing understood: the next words of this phone can still repeat.
    if (!poor) await this.ctx.storage.put("lastUploader", device);
    // From here on the words are safe, whatever happens to the translation.
    await this.addPending(text, chunk, verses);
    if (!(await this.hostDevice())) await this.finishSoon();
    try {
      const t1 = Date.now();
      const added = await this.process(false, meter);
      const total = Date.now() - started;
      // The length of text is only a claim: never more than the time that passed.
      const sec = "text" in piece && before ? Math.max(0, Math.min(audioSec, (spoken - before) / 1000)) : audioSec;
      await this.worked(device, sec);
      await this.count("audio", { sec, ms: added.length ? total : 0 });
      if (clientTrace) {
        const st = await this.state();
        await this.trace({ ...trace, translateMs: Date.now() - t1, totalMs: total, out: added, pending: st.pending,
                           readers: await this.readers(), usd: round(meter.usd, 5) });
      }
      return json({ text, segments: added });
    } catch (e) {
      await this.count("error", { what: "translation", why: reason(e) });
      if (clientTrace) await this.trace({ ...trace, totalMs: Date.now() - started, error: `translation: ${String(e).slice(0, 200)}` });
      // The text waits and is translated with the next chunk, or by the alarm.
      this.broadcast({ type: "pending", arabic: (await this.state()).pending });
      return json({ text, segments: [], delayed: true });
    } finally {
      await this.report(meter);
    }
  }

  private pieces = 0;
  /** The last request to the AI failed and is being tried once more. */
  private again = false;
  private noControl = 0;

  /** Compares with a second recognizer, after the answer went out. On hopeless
   *  sound the app asks for a better place instead of showing inventions. */
  private async checkSound(wav: ArrayBuffer, src: string, text: string) {
    const m = newMeter();
    const control = await controlTranscript(this.env, wav, src, text, m);
    m.audioSec = 0; // the same audio, already counted
    if (m.usd) await this.report(m);
    if (control === null) {
      // Three times in a row: the free amount of Cloudflare's AI is used up.
      if (++this.noControl === 3 && this.env.AI) await this.count("error", { what: "control_off" });
      // The phone stopped the text, then changed to sending sound, and nobody
      // here can say that it is good again: trust the better recognizer.
      const st = await this.state();
      if (this.noControl >= RESUME_WINDOW && st.badSound && st.heard?.some((h) => h.phone)) await this.setSound(st, { last: [], bad: false });
      return;
    }
    this.noControl = 0;
    const st = await this.state();
    await this.setSound(st, judgeSound(st.heard ?? [], !!st.badSound, text, control));
  }

  /** Keeps the new verdict on the sound and tells everyone when it changed. */
  private async setSound(st: State, now: { last: Heard[]; bad: boolean }) {
    const was = !!st.badSound;
    st.heard = now.last;
    st.badSound = now.bad;
    if (now.bad && !was) { st.pending = ""; st.pendingSince = 0; }
    const saved = this.save(st);
    if (now.bad !== was) {
      this.broadcast(soundNotice(now.bad, st.unclear));
      if (now.bad) this.broadcast({ type: "pending", arabic: "" });
      await this.count("error", { what: now.bad ? "bad_sound" : "sound_ok" });
    }
    await saved;
  }

  /** Someone speaks again after a long silence (second Friday prayer, a
   *  lesson later that day): empty page, new id, same place. */
  private async newKhutbah(meter: Meter) {
    await this.ctx.storage.put("spent", 0);
    await this.ctx.storage.delete("began");
    if (!(await this.state()).history.length) return;
    try { await this.process(true, meter); } catch { /* the old rest stays untranslated */ }
    const chunks = this.mem?.chunks;
    if (this.mem?.badSound || this.mem?.unclear) this.broadcast(soundNotice(false));
    this.mem = { ...freshState(), chunks };
    await this.save(this.mem);
    const old = [...(await this.ctx.storage.list({ prefix: "summary:" })).keys()];
    if (old.length) await this.ctx.storage.delete(old);
    await this.ctx.storage.delete(["lastUploader", "owner", "work", "mixed"]);
    this.broadcast({ type: "reset", khutbah: this.mem.khutbah });
  }

  /** One line of a test run's record (kept 7 days, see stats.ts). */
  private async trace(entry: Record<string, unknown>) {
    await this.count("trace", { entry });
  }

  private async end(request: Request): Promise<Response> {
    const denied = await this.requireHost(request);
    if (denied) return denied;
    return this.inOrder(async () => {
      const meter = newMeter();
      const added = await this.process(true, meter);
      await this.report(meter);
      return json({ segments: added });
    });
  }

  /** Keeps newly recognized words until they form complete sentences. */
  private async addPending(text: string, chunk?: string, verses: string[] = []) {
    const st = await this.state();
    const t = text.trim();
    if (t) {
      st.pending = st.pending ? `${st.pending} ${t}` : t;
      if (!st.pendingSince) st.pendingSince = Date.now();
    }
    if (verses.length) st.recited = [...(st.recited ?? []), ...verses];
    if (chunk) st.chunks = [...(st.chunks ?? []), chunk].slice(-40);
    await this.save(st);
  }

  /** Translates whatever forms complete sentences (`final`: everything).
   *  Before a verse everything is, so that it stands in its place.
   *  Only called through inOrder(). */
  private async process(final: boolean, meter: Meter = newMeter()): Promise<Segment[]> {
    const added: Segment[] = [], verses = !!(await this.state()).recited?.length;
    for (let i = 0; i < 40; i++) {
      const more = await this.step(final || verses, meter, added);
      if (!more) break;
    }
    if (verses) await this.recite(added);
    return added;
  }

  /** Shows the verses the phone found, without any AI. */
  private async recite(added: Segment[]): Promise<void> {
    const st = await this.state();
    const refs = (st.recited ?? []).filter((v) => { const l = st.history.at(-1)?.verse; return !l || !covers(l, v); });
    const langs = this.readerLanguages();
    let segments: Segment[] = [], results: string[][] = [];
    try {
      segments = (await Promise.all(ranges(refs).map((r) => verseSegment(this.env, r)))).filter((s) => s !== null);
      results = await Promise.all(langs.map((lang) => Promise.all(segments.map((s) => verseText(this.env, s.verse!, lang)))));
    } catch (e) {
      await this.count("error", { what: "verses", why: reason(e) });
      return;   // they come with the next piece
    }
    if (this.gone) return;
    st.recited = [];
    this.keep(st, segments, langs, results);
    st.updated = Date.now();
    const saved = this.save(st);
    const waiting = this.show(st, segments.length, langs);
    await saved;
    for (const [w, reads] of waiting) this.ctx.waitUntil(this.sendBacklog(w, reads));
    added.push(...segments);
  }

  /** New sentences at the end of the khutbah, with their translations. */
  private keep(st: State, segments: Segment[], langs: string[], results: string[][]) {
    const start = st.history.length;
    st.history.push(...segments);
    const tr = (st.tr ??= {});
    langs.forEach((lang, i) => {
      const arr = (tr[lang] ??= []);
      while (arr.length < start) arr.push(""); // gaps are filled on demand
      results[i].forEach((t, j) => (arr[start + j] = t));
    });
    if (st.history.length > MAX_HISTORY) {
      const cut = st.history.length - MAX_HISTORY;
      st.history.splice(0, cut);
      st.trimmed = (st.trimmed ?? 0) + cut;
      for (const k of Object.keys(tr)) tr[k].splice(0, cut);
    }
  }

  /** Sends the last `count` sentences to everyone. Returns who joined or
   *  changed language while they were being translated. */
  private show(st: State, count: number, langs: string[]): [WebSocket, Reads][] {
    const waiting: [WebSocket, Reads][] = [];
    if (!count) return waiting;
    const from = st.history.length - count;
    for (const w of this.openSockets()) {
      const reads: Reads = this.att(w) ?? { lang: "en" };
      this.safeSend(w, { type: "segments", segments: this.segmentsIn(st, reads.lang, reads.second).slice(from) });
      if (languages(reads).some((l) => l !== "en" && !langs.includes(l))) waiting.push([w, reads]);
    }
    return waiting;
  }

  /** One request to the AI. True: there is more waiting text to do now. */
  private async step(final: boolean, meter: Meter, added: Segment[]): Promise<boolean> {
    const st = await this.state();
    const now = Date.now();
    if (!st.pending) return false;

    const [piece, rest] = st.refused ? firstSentence(st.pending) : firstPiece(st.pending, this.ms("PIECE_CHARS", PIECE_CHARS));
    const flush = rest ? !!st.empty : final || now - st.pendingSince > MAX_PENDING_AGE_MS || st.pending.length > MAX_PENDING_CHARS;
    const context: ContextPair[] = st.history.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english }));
    const src = (await this.ctx.storage.get<string>("src")) ?? "auto";
    // Everybody reads the same language (nearly always): one request for both
    // English, which the rest is built on, and theirs. A third faster than two.
    const readers = this.readerLanguages(), also = readers.length === 1 ? readers[0] : undefined;
    const call = rest ? null : adhan(piece, st.history.at(-1)?.arabic);
    let res;
    try {
      res = call ? { segments: call as Segment[], remainder: "" } : await translate(this.env, { pending: piece, context, target: "en", flush, source: src, also }, meter);
      st.refused = 0; this.again = false;
    } catch (e) {
      // Outages are tried again without end. But when the AI answers and
      // cannot handle this very text, it must not hold up the rest forever.
      if (!/^Error: (chat 4(00|13|22):|translation was not valid JSON)/.test(String(e))) {
        // Once more right away: the next piece, which would try again, only
        // comes after 20 seconds. Not after a timeout, that took long enough.
        if (this.again || /Timeout/.test(String(e))) { this.again = false; throw e; }
        this.again = true;
        await new Promise((r) => setTimeout(r, this.ms("AI_RETRY_MS", 1_000)));
        return true;
      }
      st.refused = (st.refused ?? 0) + 1;
      if (st.refused < 3) { await this.save(st); return true; }
      st.refused = 0;
      await this.count("error", { what: "empty", why: reason(e) });
      res = { segments: [{ arabic: piece, english: "…", isQuran: false }], remainder: "" };
    }

    // If the model returned nothing usable, keep everything pending. When the
    // text is due it gets one more try; after that at least the original shows.
    if (res.segments.length === 0) {
      if (!flush && !rest) {
        this.broadcast({ type: "pending", arabic: st.pending });
        return false;
      }
      if (!st.empty) {
        st.empty = true;
        await this.save(st);
        return true;
      }
      await this.count("error", { what: "empty", why: "no_answer" });
      if (piece.split(/\s+/).length >= 3) res.segments.push({ arabic: piece, english: "…", isQuran: false });
    }
    st.empty = false;
    const remainder = [flush ? "" : res.remainder, rest].filter(Boolean).join(" ");
    // Every other language someone here reads: translate the new sentences once.
    // All languages at the same time, so more languages add no delay.
    const langs = this.readerLanguages();
    const results = await Promise.all(langs.map((lang) =>
      lang === also && res.segments.every((s) => s.other && (usesArabicScript(lang) || !/[\u0600-\u06FF]/.test(s.other))) ? res.segments.map((s) => s.other!)
        : translateBatch(this.env, res.segments, lang, meter).catch(() => res.segments.map(() => ""))));
    for (const s of res.segments) delete s.other;

    if (this.gone) return false;   // taken down while the AI was writing
    // No waiting from here to the broadcast: everyone sees the same text.
    this.keep(st, res.segments, langs, results);
    st.pending = remainder;
    st.pendingSince = rest ? st.pendingSince : remainder ? now : 0;
    st.updated = now;
    const saved = this.save(st);
    const waiting = this.show(st, res.segments.length, langs);
    this.broadcast({ type: "pending", arabic: st.pending });
    await saved;
    for (const [w, reads] of waiting) this.ctx.waitUntil(this.sendBacklog(w, reads));
    added.push(...res.segments);
    return !!rest;
  }

  /** Languages (other than English) that connected phones read in. */
  private readerLanguages(): string[] {
    const set = new Set<string>();
    for (const w of this.openSockets()) {
      const att = this.att(w);
      if (att) for (const l of languages(att)) if (l !== "en") set.add(l);
    }
    return [...set];
  }

  /** History in one language (English text replaced by the translation), for
   *  some screens with a second one next to it. */
  private segmentsIn(st: State, lang: string, second?: string): (Segment & { second?: string })[] {
    if (lang === "en" && !second) return st.history;
    const say = (l: string, s: Segment, i: number) => (l !== "en" && st.tr?.[l]?.[i]) || s.english;
    return st.history.map((s, i) => ({ ...s, english: say(lang, s, i), ...(second ? { second: say(second, s, i) } : {}) }));
  }

  /** Sends everything so far in the phone's language, translating what is
   *  missing first (someone joins late or switches language). New sentences
   *  can arrive meanwhile, so positions count from the start of the khutbah
   *  and only the translations are written, never the text itself. */
  private async sendBacklog(ws: WebSocket, { lang, second }: Reads) {
    await Promise.all(languages({ lang, second }).map((l) => this.filled(l)));
    const st = await this.state();
    // The phone changed its language again meanwhile: that request answers.
    const now = this.att(ws);
    if (now && (now.lang !== lang || now.second !== second)) return;
    // "idleMs": how long ago the last words were spoken.
    const covered = await this.ctx.storage.get<number>("coveredAt");
    this.safeSend(ws, { type: "backlog", khutbah: st.khutbah, idleMs: covered ? Math.max(0, Date.now() - covered) : 0, segments: this.segmentsIn(st, lang, second), pending: st.pending });
  }

  /** Forty people who open French at once share one translation. */
  private filled(lang: string): Promise<unknown> {
    let job = this.filling.get(lang);
    if (!job) {
      job = this.fill(lang).finally(() => this.filling.delete(lang));
      this.filling.set(lang, job);
    }
    return job.catch(() => undefined);
  }

  private filling = new Map<string, Promise<void>>();
  private switches = new WeakMap<WebSocket, number[]>();
  /** The newest "canHost" message of each phone. */
  private wishes = new WeakMap<WebSocket, object>();
  private volunteers = new WeakMap<WebSocket, number[]>();

  /** Translates what is missing in one language. */
  private async fill(lang: string) {
    const st = await this.state();
    for (let round = 0; lang !== "en" && round < 100; round++) {
      // Asked first: while waiting, sentences can move to other positions.
      if (st.history.some((_, i) => !st.tr?.[lang]?.[i]) && (await this.overBudget())) break;
      const arr = ((st.tr ??= {})[lang] ??= []);
      while (arr.length < st.history.length) arr.push("");
      const idx = arr.map((t, i) => (t ? -1 : i)).filter((i) => i >= 0).slice(0, 40);
      if (!idx.length) break;
      const base = st.trimmed ?? 0;
      const m = newMeter();
      try {
        // Verses have their own verified text, only the rest is translated.
        const todo = idx.map((k) => st.history[k]), speech = todo.filter((s) => !s.verse);
        const said = speech.length ? await translateBatch(this.env, speech, lang, m) : [];
        const out = await Promise.all(todo.map((s) => (s.verse ? verseText(this.env, s.verse, lang) : said.shift()!)));
        const moved = (st.trimmed ?? 0) - base;
        idx.forEach((k, j) => { if (k - moved >= 0) arr[k - moved] = out[j]; });
      } catch { await this.report(m); break; }
      await this.report(m);
      if (this.mem !== st) break;   // a new khutbah began: never bring the old text back
      await this.save(st);
    }
  }

  /** One AI summary per khutbah, shared by everyone who was there.
   *  Regenerated only when the text has grown noticeably since. */
  private async summary(lang: string, khutbah: string | null): Promise<Response> {
    let job = this.summing.get(lang);
    if (!job) {
      job = this.makeSummary(lang, khutbah).finally(() => this.summing.delete(lang));
      this.summing.set(lang, job);
    }
    try { return (await job).clone(); } catch { return json({ error: "summary failed" }, 502); }
  }

  private summing = new Map<string, Promise<Response>>();

  private async makeSummary(lang: string, khutbah: string | null): Promise<Response> {
    const st = await this.state();
    if (khutbah && khutbah !== st.khutbah) return json({ error: "another khutbah" }, 404);
    if (st.history.length < 3) return json({ error: "too short" }, 404);
    const key = `summary:${lang}`;
    const cached = await this.ctx.storage.get<{ count: number; data: Summary }>(key);
    if (cached && st.history.length - cached.count < 5) return json(cached.data);
    if (await this.overSummaryBudget()) return json({ error: "limit reached", code: "limit" }, 503);
    const m = newMeter();
    const data = await summarize(this.env, st.history, lang, m);
    await this.report(m, "summary");
    if (this.gone) return json({ error: "removed" }, 404);
    if (this.mem === st) await this.ctx.storage.put(key, { count: st.history.length, data });
    return json(data);
  }

  private async state(): Promise<State> {
    if (!this.mem) {
      const stored = await this.ctx.storage.get<State>("state");
      this.mem ??= stored ?? freshState();
      this.mem.khutbah ??= crypto.randomUUID().slice(0, 8);
    }
    return this.mem;
  }

  private async save(st: State) {
    if (this.gone) return;
    await this.ctx.storage.put("state", st);
  }

  /** Audio stopped: finish the last sentence; much later, start fresh. */
  async alarm(): Promise<void> {
    if (this.gone) { this.gone = false; this.mem = undefined; await this.ctx.storage.deleteAll(); return; }
    const last = (await this.ctx.storage.get<number>("lastAudio")) ?? 0;
    const idle = Date.now() - last;
    if (!last && !this.openSockets().length && Date.now() - ((await this.ctx.storage.get<number>("openedAt")) ?? 0) >= this.ms("EXPIRE_MS", EXPIRE_MS)) {
      this.mem = undefined;
      await this.ctx.storage.deleteAll();
      return;
    }
    const host = await this.hostDevice();
    if (host && (await this.hostLost(host))) {
      await this.electHost();
      await this.touchDirectory(true);
    }
    if (last && idle >= this.ms("EXPIRE_MS", EXPIRE_MS)) {
      this.mem = undefined;
      // Who is still connected stays in this khutbah: it must not forget
      // whose it is, or a stranger could record on the paired TV.
      const keep = this.openSockets().length ? await this.ctx.storage.get(["id", "guarded"]) : new Map();
      await this.ctx.storage.deleteAll();
      if (keep.size) {
        await this.ctx.storage.put({ ...Object.fromEntries(keep), openedAt: Date.now() });
        await this.ctx.storage.setAlarm(Date.now() + this.ms("EXPIRE_MS", EXPIRE_MS));
      }
      this.broadcast({ type: "reset", khutbah: (await this.state()).khutbah });
      return;
    }
    if (last && idle < IDLE_FLUSH_MS && (await this.hostDevice())) {
      // Still being recorded: the sentence goes on.
      await this.ctx.storage.setAlarm(last + IDLE_FLUSH_MS);
      return;
    }
    let again = false;
    if (((await this.state()).pending || (await this.state()).recited?.length) && !(await this.overBudget())) {
      await this.inOrder(async () => {
        const m = newMeter();
        try { await this.process(true, m); } catch { again = true; }
        await this.report(m);
      });
    }
    if (!last) { await this.ctx.storage.setAlarm(Date.now() + EXPIRE_MS); return; }
    // Did audio arrive meanwhile? Then its own alarm is already set.
    if (await this.ctx.storage.getAlarm()) return;
    await this.ctx.storage.setAlarm(again ? Date.now() + this.ms("END_FLUSH_MS", END_FLUSH_MS) * 5 : last + this.ms("EXPIRE_MS", EXPIRE_MS));
  }
}

const freshState = (): State => ({ pending: "", pendingSince: 0, history: [], updated: 0, khutbah: crypto.randomUUID().slice(0, 8) });

/** Shown in the reader's language by the app and the web page ("code"). */
function soundNotice(bad: boolean, unclear = false) {
  return { type: "sound", ok: !bad, ...(unclear ? { unclear } : {}), text: bad ? "The sound is not clear enough to translate. Please move the phone closer to a loudspeaker." : "" };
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


/** 16 kHz, 16 bit, mono, uncompressed, as the app sends it. The cost is
 *  counted from the length, so nothing with hidden hours of sound gets in. */
function plainWav(b: ArrayBuffer): boolean {
  if (b.byteLength < 44) return false;
  const v = new DataView(b), tag = (at: number) => String.fromCharCode(v.getUint8(at), v.getUint8(at + 1), v.getUint8(at + 2), v.getUint8(at + 3));
  return tag(0) === "RIFF" && tag(8) === "WAVE" && tag(12) === "fmt " && v.getUint16(20, true) === 1
    && v.getUint16(22, true) === 1 && v.getUint32(24, true) === 16_000 && v.getUint16(34, true) === 16;
}
