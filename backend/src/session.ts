import { DurableObject } from "cloudflare:workers";
import { transcribe, translate, summarize, removeOverlap, json, type Env, type Segment, type ContextPair, type Summary } from "./providers";

/**
 * One live khutbah at one place. Exactly one connected phone is the host and
 * uploads audio; everyone connected (host included) receives the translated
 * text over a WebSocket. Speech recognition and translation run once here,
 * no matter how many people read along.
 */

interface Attachment {
  device: string;
  lang: string;
  canHost: boolean;
  level: number;
  joined: number;
}

interface State {
  pending: string;
  pendingSince: number;
  history: Segment[]; // primary language (English) for now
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
    if (action === "ws") return this.join(url);
    if (action === "audio" && request.method === "POST") return this.audio(request);
    if (action === "end" && request.method === "POST") return this.end(request);
    if (action === "summary" && request.method === "POST") return this.summary();
    if (action === "state") return json({ host: await this.hostDevice(), listeners: this.ctx.getWebSockets().length });
    return json({ error: "not found" }, 404);
  }

  // MARK: Connections

  private async join(url: URL): Promise<Response> {
    const device = url.searchParams.get("device") ?? crypto.randomUUID();
    const att: Attachment = {
      device,
      lang: url.searchParams.get("lang") ?? "en",
      canHost: url.searchParams.get("canHost") === "1",
      level: 0,
      joined: Date.now(),
    };
    // A phone that reconnects replaces its old connection.
    for (const ws of this.ctx.getWebSockets()) {
      if (this.att(ws)?.device === device) ws.close(1000, "replaced");
    }
    const pair = new WebSocketPair();
    const server = pair[1];
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(att);

    const st = await this.state();
    server.send(JSON.stringify({ type: "backlog", segments: st.history, pending: st.pending }));
    await this.electHost();
    this.broadcastStats();
    await this.touchDirectory(true);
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
      host = candidates[0]?.device ?? null;
      if (host) await this.ctx.storage.put("host", host);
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
    await this.ctx.storage.put("lastAudio", Date.now());
    await this.touchDirectory(false);
    await this.ctx.storage.setAlarm(Date.now() + IDLE_FLUSH_MS);
    let text = await transcribe(this.env, wav);
    // After a host change the new phone resends its last seconds: drop the repeat.
    const device = request.headers.get("x-device-id") ?? "";
    const lastUploader = await this.ctx.storage.get<string>("lastUploader");
    if (lastUploader && lastUploader !== device) {
      const st = await this.state();
      const tail = [...st.history.slice(-3).map((s) => s.arabic), st.pending].join(" ");
      text = removeOverlap(tail, text);
    }
    await this.ctx.storage.put("lastUploader", device);
    const added = await this.process(text, false);
    return json({ text, segments: added });
  }

  private async end(request: Request): Promise<Response> {
    const denied = await this.requireHost(request);
    if (denied) return denied;
    const added = await this.process("", true);
    return json({ segments: added });
  }

  /** Adds transcribed text; translates whatever forms complete sentences. */
  private async process(text: string, final: boolean): Promise<Segment[]> {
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
    const res = await translate(this.env, { pending: st.pending, context, target: "en", flush });

    const remainder = flush ? "" : res.remainder;
    // If the model returned nothing usable, keep everything pending (unless forced).
    if (res.segments.length === 0 && !flush) {
      await this.save(st);
      this.broadcast({ type: "pending", arabic: st.pending });
      return [];
    }
    st.history.push(...res.segments);
    if (st.history.length > MAX_HISTORY) st.history = st.history.slice(-MAX_HISTORY);
    st.pending = remainder;
    st.pendingSince = remainder ? now : 0;
    st.updated = now;
    await this.save(st);
    if (res.segments.length) this.broadcast({ type: "segments", segments: res.segments });
    this.broadcast({ type: "pending", arabic: st.pending });
    return res.segments;
  }

  /** One AI summary per khutbah, shared by everyone who was there.
   *  Regenerated only when the text has grown noticeably since. */
  private async summary(): Promise<Response> {
    const st = await this.state();
    if (st.history.length < 3) return json({ error: "too short" }, 404);
    const cached = await this.ctx.storage.get<{ count: number; data: Summary }>("summary");
    if (cached && st.history.length - cached.count < 5) return json(cached.data);
    const data = await summarize(this.env, st.history);
    await this.ctx.storage.put("summary", { count: st.history.length, data });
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
      await this.ctx.storage.delete(["state", "lastAudio", "summary", "lastUploader"]);
      this.broadcast({ type: "reset" });
      return;
    }
    const st = await this.state();
    if (st.pending) {
      try { await this.process("", true); } catch { /* retried at expiry */ }
    }
    await this.ctx.storage.setAlarm(last + EXPIRE_MS);
  }
}
