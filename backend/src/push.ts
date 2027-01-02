/**
 * Notifications the owner writes in the dashboard ("please update"). They go
 * to the phones whose people said yes to "important updates" (Push.swift),
 * straight to Apple's push service (APNs).
 *
 * Of a phone only this is kept: its push address, the language of the app, its
 * version and whether the speech recognition is loaded. No device number, no
 * place. It is deleted when the switch goes off, when Apple says that the
 * address is gone, and after 400 days without a sign of the phone.
 *
 * Without the secrets APNS_KEY and APNS_KEY_ID addresses are kept but nothing
 * can be sent.
 */
import { DurableObject } from "cloudflare:workers";
import { json, newMeter, translateNotice, type Env } from "./providers";
import { notify, dashboardURL } from "./notify";
import { localDay } from "./days";
import { validBuild } from "./updates";
import { APP_LANGS, blockedNow, fits, verdict, validToken, TARGETS, type Phone, type Target, type Texts } from "./push-rules";

interface Draft { id: string; texts: Texts; at: number }
interface Job {
  id: string; title: string; to: Target; newest: number; texts: Texts; at: number; day: string;
  /** Up to here the list of phones is done. */
  cursor?: string; listed: boolean;
  /** Did not work, once more later. */
  again: string[]; next: string[]; round: number;
  ok: number; gone: number; failed: number; done: boolean; error?: string;
}

/** Cloudflare's free plan allows 50 requests to others per run. */
const BATCH = 40;
const AT_ONCE = 6;
const ROUNDS = 3;
const KEEP_MS = 400 * 86_400_000;
const MAX_PHONES = 50_000;
/** A phone that is off gets it for this long; "tomorrow" would be wrong later. */
const VALID_MS = 12 * 3_600_000;
const LINK_MS = 10 * 60_000;
const DRAFT_MS = 60 * 60_000;

const b64 = (x: Uint8Array | string) => btoa(typeof x === "string" ? x : String.fromCharCode(...x)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

export class Push extends DurableObject<Env> {
  private get e(): any { return this.env as any; }
  private get ready(): boolean { return !!(this.e.APNS_KEY && this.e.APNS_KEY_ID && this.e.APPLE_TEAM_ID); }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url), action = url.pathname.slice(1);
    const newest = Number(url.searchParams.get("newest")) || 0;
    if (action === "state") return json(await this.state(newest));
    const b = (await request.json().catch(() => null)) as any;
    switch (action) {
      case "on": return this.on(b);
      case "off": return this.off(b);
      case "push-draft": return this.draft(b);
      case "push-link": return this.link();
      case "push-test": return this.test(b);
      case "push-send": return this.send(b, newest);
    }
    return json({ error: "not found" }, 404);
  }

  // MARK: The phones

  private async key(token: string): Promise<string> {
    const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(token)));
    return "ph:" + [...d.subarray(0, 16)].map((x) => x.toString(16).padStart(2, "0")).join("");
  }

  private async on(b: any): Promise<Response> {
    if (!validToken(b?.token) || !validBuild(b?.build)) return json({ error: "bad phone" }, 400);
    const key = await this.key(b.token);
    // Apple gave the phone a new address: the old one must not get a second copy.
    const old = validToken(b.old) && b.old !== b.token ? await this.key(b.old) : null;
    let own = (await this.ctx.storage.get<string>("own")) ?? null;
    if (!(await this.ctx.storage.get(key))) {
      this.known ??= await this.count();
      if (this.known >= MAX_PHONES) return json({ error: "full" }, 503);
      this.known++;
    }
    const phone: Phone = { token: b.token, lang: APP_LANGS.includes(b.lang) ? b.lang : "en", build: b.build, model: typeof b.model === "boolean" ? b.model : null, at: Date.now() };
    await this.ctx.storage.put(key, phone);
    if (old) { await this.ctx.storage.delete(old); if (own === old) { await this.ctx.storage.put("own", key); own = key; } }
    // The owner's phone, connected with the link from the dashboard.
    let linked = false;
    if (typeof b.link === "string") {
      const link = await this.ctx.storage.get<{ code: string; until: number }>("link");
      if (link && link.until > Date.now() && link.code === b.link) { await this.ctx.storage.put("own", key); await this.ctx.storage.delete("link"); linked = true; }
    }
    if (!(await this.ctx.storage.getAlarm())) await this.ctx.storage.setAlarm(Date.now() + 86_400_000);
    return json({ ok: true, linked });
  }

  private async off(b: any): Promise<Response> {
    if (!validToken(b?.token)) return json({ error: "bad phone" }, 400);
    await this.forget(await this.key(b.token));
    return json({ ok: true });
  }

  private async forget(key: string) {
    await this.ctx.storage.delete(key);
    if ((await this.ctx.storage.get("own")) === key) await this.ctx.storage.delete("own");
  }

  private async *phones(): AsyncGenerator<[string, Phone]> {
    let startAfter: string | undefined;
    for (;;) {
      const part = await this.ctx.storage.list<Phone>({ prefix: "ph:", limit: 1000, startAfter });
      for (const x of part) { startAfter = x[0]; yield x; }
      if (part.size < 1000) return;
    }
  }
  /** How many phones, counted once and then kept in memory: only for the limit. */
  private known?: number;
  private async count(): Promise<number> { let n = 0; for await (const _ of this.phones()) n++; return n; }

  // MARK: The dashboard

  private async state(newest: number) {
    const counts: Record<Target, number> = { old: 0, model: 0, all: 0 };
    for await (const [, p] of this.phones()) for (const t of TARGETS) if (fits(p, t, newest)) counts[t]++;
    const job = await this.ctx.storage.get<Job>("job");
    return {
      ready: this.ready, own: !!(await this.ctx.storage.get("own")), counts, blocked: await this.blocked(),
      last: job ? { title: job.title, to: job.to, at: job.at, ok: job.ok, gone: job.gone, failed: job.failed, waiting: job.again.length + job.next.length, done: job.done, error: job.error ?? "" } : null,
    };
  }

  private async blocked() {
    const job = await this.ctx.storage.get<Job>("job");
    // Refused by Apple before anyone had it: that was no message.
    return blockedNow(Date.now(), job && !(job.error && !job.ok) ? job.day : null, !!job && !job.done, !!this.e.OPEN_ALWAYS && !this.e.PUSH_RULES);
  }

  /** The text in all languages of the app. Exactly this is sent later. */
  private async draft(b: any): Promise<Response> {
    const short = (x: unknown) => (typeof x === "string" ? x.replace(/\s+/g, " ").trim() : "");
    const title = short(b?.title), body = short(b?.body);
    if (!title || !body || title.length > 60 || body.length > 200) return json({ error: "bad text" }, 400);
    const meter = newMeter();
    let texts: Texts;
    try { texts = await translateNotice(this.env, title, body, APP_LANGS.filter((l) => l !== "de"), meter); }
    catch { return json({ error: "translation failed" }, 502); }
    finally {
      if (meter.usd && this.env.DIRECTORY) await this.env.DIRECTORY.get(this.env.DIRECTORY.idFromName("global")).fetch("https://directory/usage", { method: "POST", body: JSON.stringify(meter) }).catch(() => undefined);
    }
    const draft: Draft = { id: crypto.randomUUID(), texts: { ...texts, de: { title, body } }, at: Date.now() };
    await this.ctx.storage.put("draft", draft);
    return json({ id: draft.id, texts: draft.texts });
  }

  private async drafted(id: unknown): Promise<Draft | null> {
    const d = await this.ctx.storage.get<Draft>("draft");
    return d && d.id === id && Date.now() - d.at < DRAFT_MS ? d : null;
  }

  /** Opened on the owner's iPhone, this link makes it the one for tests. */
  private async link(): Promise<Response> {
    const code = b64(crypto.getRandomValues(new Uint8Array(18)));
    await this.ctx.storage.put("link", { code, until: Date.now() + LINK_MS });
    return json({ url: `openkhutbah://push?link=${code}` });
  }

  private async test(b: any): Promise<Response> {
    const d = await this.drafted(b?.id);
    if (!d) return json({ error: "old draft" }, 409);
    if (!this.ready) return json({ error: "no key" }, 503);
    const own = await this.ctx.storage.get<string>("own"), phone = own ? await this.ctx.storage.get<Phone>(own) : undefined;
    if (!phone) return json({ error: "no phone" }, 409);
    const r = await this.post(phone, d.texts, `test-${d.id}`);
    if (r.what === "gone") await this.forget(own!);
    return r.what === "ok" ? json({ ok: true }) : json({ error: "refused", why: r.why }, 502);
  }

  private async send(b: any, newest: number): Promise<Response> {
    if (!TARGETS.includes(b?.to)) return json({ error: "bad target" }, 400);
    if (!this.ready) return json({ error: "no key" }, 503);
    const why = await this.blocked();
    if (why) return json({ error: "not now", why }, 409);
    const d = await this.drafted(b?.id);
    if (!d) return json({ error: "old draft" }, 409);
    const now = Date.now(), to = b.to as Target;
    let n = 0;
    for await (const [, p] of this.phones()) if (fits(p, to, newest)) n++;
    if (!n) return json({ error: "nobody" }, 409);
    // From here on nothing is awaited but the storage: a second press finds the job.
    await this.ctx.storage.transaction(async (s) => {
      await s.put("job", { id: d.id, title: d.texts.de.title, to, newest, texts: d.texts, at: now, day: localDay(now, null).date, listed: false, again: [], next: [], round: 0, ok: 0, gone: 0, failed: 0, done: false } satisfies Job);
      await s.delete("draft");
      await s.setAlarm(now);
    });
    // At once and also at night: if it was not the owner, they must know.
    this.ctx.waitUntil(notify(this.env, this.ctx.storage, {
      key: `push:${d.id}`, cooldownMin: Infinity, priority: 5, tags: ["bell"], title: "Mitteilung wird gesendet",
      message: `„${d.texts.de.title}“ an ${n} iPhone${n === 1 ? "" : "s"}.`, click: dashboardURL(this.env),
    }));
    return json(await this.state(newest));
  }

  // MARK: Sending

  async alarm(): Promise<void> {
    const job = await this.ctx.storage.get<Job>("job");
    if (job && !job.done) {
      await this.step(job);
      await this.ctx.storage.put("job", job);
      if (!job.done) { await this.ctx.storage.setAlarm(Date.now() + (job.listed ? Number(this.e.PUSH_RETRY_MS) || 60_000 : 0)); return; }
    }
    await this.clean();
  }

  /** One batch. Broken off in the middle it runs again: a phone that already
   *  has the message replaces it (apns-collapse-id) instead of showing two. */
  private async step(job: Job): Promise<void> {
    let keys: string[] = [];
    if (!job.listed) {
      // Phones that do not match are skipped, so a batch is always full.
      let after = job.cursor;
      for (;;) {
        const part = await this.ctx.storage.list<Phone>({ prefix: "ph:", limit: 500, startAfter: after });
        for (const [k, p] of part) { if (keys.length === BATCH) break; after = k; if (fits(p, job.to, job.newest)) keys.push(k); }
        if (keys.length === BATCH) break;
        if (part.size < 500) { job.listed = true; break; }
      }
      job.cursor = after;
    } else {
      keys = job.again.splice(0, BATCH);
    }
    const later: string[] = [];
    for (let i = 0; i < keys.length; i += AT_ONCE) {
      await Promise.all(keys.slice(i, i + AT_ONCE).map(async (k) => {
        const phone = await this.ctx.storage.get<Phone>(k);
        if (!phone) return;   // switched off meanwhile
        const r = await this.post(phone, job.texts, job.id);
        if (r.what === "ok") job.ok++;
        else if (r.what === "gone") {
          // Registered again after Apple noted that it was gone: it is there.
          if (r.since && phone.at > r.since) job.failed++;
          else { job.gone++; await this.forget(k); }
        }
        // An address that never was one. If all others fail too, it is our mistake.
        else if (r.why === "BadDeviceToken" && job.ok) { job.gone++; await this.forget(k); }
        else if (r.what === "key") job.error = r.why;
        else if (r.what === "later") later.push(k);
        else job.failed++;
      }));
      if (job.error) {
        // Nothing gets through with this key: stop instead of trying everyone.
        job.done = true;
        await notify(this.env, this.ctx.storage, { key: `push-key:${job.id}`, cooldownMin: Infinity, priority: 5, tags: ["warning"], title: "Mitteilung nicht gesendet",
          message: `Apple lehnt unseren Schlüssel ab (${job.error}).`, click: dashboardURL(this.env) });
        return;
      }
    }
    // While the list goes on, all that failed wait for the first round.
    (job.listed && job.round ? job.next : job.again).push(...later);
    if (!job.listed || (job.round && job.again.length)) return;
    if (job.round) { job.again = job.next; job.next = []; }
    job.round++;
    if (job.round > ROUNDS) { job.failed += job.again.length; job.again = []; }
    job.done = !job.again.length;
  }

  private async clean() {
    let left = false;
    for await (const [k, p] of this.phones()) if (Date.now() - p.at > KEEP_MS) await this.forget(k); else left = true;
    if (left) await this.ctx.storage.setAlarm(Date.now() + 86_400_000);
  }

  private async post(phone: Phone, texts: Texts, id: string) {
    const text = texts[phone.lang] ?? texts.en;
    try {
      const res = await fetch(`${this.e.APNS_URL ?? "https://api.push.apple.com"}/3/device/${phone.token}`, {
        method: "POST", signal: AbortSignal.timeout(10_000),
        headers: {
          authorization: `bearer ${await this.jwt()}`, "content-type": "application/json",
          "apns-topic": this.e.APNS_TOPIC ?? "com.openkhutbah.app", "apns-push-type": "alert", "apns-priority": "10",
          "apns-collapse-id": id.slice(0, 64), "apns-expiration": String(Math.floor((Date.now() + VALID_MS) / 1000)),
        },
        body: JSON.stringify({ aps: { alert: { title: text.title, body: text.body }, sound: "default" } }),
      });
      const body = (await res.json().catch(() => ({}))) as { reason?: string; timestamp?: number };
      return verdict(res.status, body.reason ?? "", body.timestamp);
    } catch { return verdict(0, "network"); }
  }

  private making?: Promise<string>;
  /** Apple wants the same proof for 20 to 60 minutes, not a new one each time. */
  private async jwt(): Promise<string> {
    const old = await this.ctx.storage.get<{ jwt: string; at: number; kid: string }>("jwt");
    if (old && old.kid === this.e.APNS_KEY_ID && Date.now() - old.at < 45 * 60_000) return old.jwt;
    return (this.making ??= (async () => {
      const now = Date.now(), pem = String(this.e.APNS_KEY).replace(/-----[^-]+-----|\s/g, "");
      const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
      const head = `${b64(JSON.stringify({ alg: "ES256", kid: this.e.APNS_KEY_ID }))}.${b64(JSON.stringify({ iss: this.e.APPLE_TEAM_ID, iat: Math.floor(now / 1000) }))}`;
      const jwt = `${head}.${b64(new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(head))))}`;
      await this.ctx.storage.put("jwt", { jwt, at: now, kid: this.e.APNS_KEY_ID });
      return jwt;
    })().finally(() => { this.making = undefined; }));
  }
}
