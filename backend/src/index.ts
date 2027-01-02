/**
 * Open Khutbah backend (Cloudflare Worker + one Durable Object per live session).
 * Holds the provider API keys so the app never contains them.
 *
 *   POST /v1/locate              { lat, lon, create } -> nearest session (or new one)
 *   POST /v1/summarize           { segments } -> summary (khutbahs whose session expired)
 *   POST /v1/late                { src, lang, before, pieces, final } -> translation of what a
 *                                phone wrote down without internet (late.ts)
 *   GET  /v1/session/:id/ws      WebSocket: live text for everyone
 *   POST /v1/session/:id/text    { text, sec, poor } a piece of the khutbah, recognized
 *                                on the phone
 *   POST /v1/session/:id/audio   the same as sound, for languages the phone cannot
 *                                write: never Arabic
 *   POST /v1/session/:id/end     host stopped: translate what is left
 *   POST /v1/session/:id/summary AI summary of the whole khutbah (cached)
 *   GET  /v1/code?c=ABC123       code on the TV -> session (running now?)
 *   POST /v1/screen              { lat, lon } -> fixed code for the TV of this mosque
 *   POST /v1/tv/code|state|done|clear   the TV: code for pairing a phone (pairing.ts)
 *   POST /v1/tv/show             { look } the TV: its size and languages were changed there
 *   POST /v1/tv/look             { look? } a paired phone reads or changes them
 *   POST /v1/tv/pair             { code } the phone types it in
 *   POST /v1/pass                { session, passes } this phone translates here (pass.ts)
 *   POST /v1/report              { session, reason, note, lang } report a khutbah
 *   POST /v1/admin/...           the owner: open a day, stop, remove a khutbah
 *   POST /v1/push/on|off         { token, lang, build, model } this phone wants "important updates" (push.ts)
 *   GET  /v1/care                numbers and reports, only to read (CARE_KEY)
 *   POST /telegram               the owner's bot: /heute, /woche ... (telegram.ts)
 *   POST /v1/event               anonymous app event (opened, saved, feedback)
 *   GET  /v1/app?build=         is there a newer app, and must it be loaded?
 *   GET  /v1/public, /stats      public numbers; /m/:id mosque report; /admin dashboard
 *
 * Every request carries X-App-Token and X-Device-ID headers.
 */
import { json, summarize, newMeter, type Env, type Segment } from "./providers";

export { Session } from "./session";
export { Directory } from "./directory";
export { Stats } from "./stats";
export { Push } from "./push";
import { livePage, messagePage, siteLang, LANGS } from "./web";
import { publicPage, mosquePage, adminPage, testPage } from "./pages";
import { reason } from "./faults";
import { notify, berlinHour, dashboardURL } from "./notify";
import { onTelegram } from "./telegram";
import { careData } from "./care";
import { accountCosts, amountIn, askOpenAI, creditText, type Credit } from "./credit";
import { validBuild } from "./updates";
import { readLate, translateLate } from "./late";
import { imprintPage, privacyPage, sourcesPage, supportPage, termsPage } from "./legal";

/** Country and city of the request (from Cloudflare), for city-level statistics. */
function withPlace(request: Request, zone?: string): Request {
  const r = new Request(request);
  const cf = (request as any).cf ?? {};
  if (cf.country) r.headers.set("x-cf-country", String(cf.country));
  if (cf.city) r.headers.set("x-cf-city", String(cf.city));
  r.headers.set("x-cf-zone", String(zone ?? cf.timezone ?? "")); // always set: nobody chooses their own day
  return r;
}

/** Same-length comparison that does not leak how much of the password matched. */
function sameSecret(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

const SESSION_PATH = /^\/v1\/session\/([a-z0-9-]{1,64})\/(ws|audio|text|end|state|summary|testmark)$/;

export default {
  /** Every 15 minutes (wrangler.toml): does everything work? In the morning
   *  the messages of the night, in the evening the day's numbers. */
  async scheduled(_event: unknown, env: Env): Promise<void> {
    const checked = selfCheck(env);
    if (!env.STATS || !env.DIRECTORY) return checked;
    const stats = env.STATS.get(env.STATS.idFromName("global")), directory = env.DIRECTORY.get(env.DIRECTORY.idFromName("global"));
    await checked;
    try { await creditCheck(env, stats, directory); } catch { /* the next run tries again */ }
    await Promise.all([stats.fetch("https://stats/held"), directory.fetch("https://directory/held")]);
    if (berlinHour() !== 20) return;
    const { usdToday } = (await (await directory.fetch("https://directory/stats?days=1")).json()) as { usdToday: number };
    await stats.fetch(`https://stats/summary?usd=${usdToday}`);
  },

  async fetch(request: Request, env: Env): Promise<Response> {
    const u = new URL(request.url);
    // Never unencrypted (the dashboard password would be readable in a café).
    if (u.protocol === "http:" && /(^|\.)openkhutbah\.com$/.test(u.hostname)) return Response.redirect(`https://${u.host}${u.pathname}${u.search}`, 308);
    // HEAD (link checkers): the same answer without the page.
    const head = request.method === "HEAD";
    const res = await route(head ? new Request(request, { method: "GET" }) : request, env);
    if (res.status === 101) return res;
    const out = new Response(head ? null : res.body, res);
    for (const [k, v] of Object.entries(SAFE)) out.headers.set(k, v);
    return out;
  },
};

/** For every answer: no foreign page around ours, no guessing of file types. */
const SAFE = {
  "strict-transport-security": "max-age=15552000",
  "x-content-type-options": "nosniff",
  "x-frame-options": "DENY",
  "content-security-policy": "frame-ancestors 'none'; base-uri 'none'; object-src 'none'",
  "referrer-policy": "strict-origin-when-cross-origin",
};

/** Notes a fault for the owner (faults.ts); never in the way of an answer. */
async function logFault(env: Env, what: string, e: unknown): Promise<void> {
  try { await env.STATS?.get(env.STATS.idFromName("global")).fetch("https://stats/fault", { method: "POST", body: JSON.stringify({ what, why: reason(e) }) }); } catch { /* storage itself is what is broken */ }
}

/** Every 15 minutes: do storage and the AI key really work? Costs
 *  nothing (asks only for the names of the models). */
async function selfCheck(env: Env): Promise<void> {
  const broken: string[] = [];
  const works = async (name: string, job: () => Promise<boolean>) => {
    for (let i = 0; i < 2; i++) {
      try { if (await job()) return; } catch { /* once more */ }
      await new Promise((r) => setTimeout(r, 5_000));
    }
    broken.push(name);
  };
  const ai = (base: string | undefined, key: string, model: string | undefined) => async () =>
    !base || (await fetch(`${base}/models/${model}`, { headers: { authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(10_000) })).ok;
  await Promise.all([
    works("Speicher", async () => (await env.DIRECTORY.get(env.DIRECTORY.idFromName("global")).fetch("https://directory/budget")).ok),
    works("Spracherkennung (OpenAI)", ai(env.STT_BASE_URL, env.STT_API_KEY, env.STT_MODEL)),
    works("Übersetzung (OpenAI)", ai(env.TRANSLATE_BASE_URL, env.TRANSLATE_API_KEY, env.TRANSLATE_MODEL)),
  ]);
  try {
    if ((await env.STATS.get(env.STATS.idFromName("global")).fetch("https://stats/check", { method: "POST", body: JSON.stringify({ broken }) })).ok) return;
  } catch { /* storage itself is what is broken */ }
  const mem = new Map<string, unknown>();
  await notify(env, { get: async (k: string) => mem.get(k) as any, put: async (k: string, v: unknown) => { mem.set(k, v); } }, {
    key: "selfcheck", cooldownMin: 0, priority: 5, tags: ["rotating_light"], title: "Störung",
    message: `Funktioniert gerade nicht: ${broken.join(", ") || "Speicher"}.`, click: dashboardURL(env),
  });
}

const pushTo = (env: Env) => env.PUSH?.get(env.PUSH.idFromName("global"));

/** Is there credit left at OpenAI, and how much (credit.ts)? */
async function creditCheck(env: Env, stats: any, directory: any): Promise<void> {
  const [refused, spent] = await Promise.all([askOpenAI(env.TRANSLATE_BASE_URL, env.TRANSLATE_API_KEY, env.TRANSLATE_MODEL, env.TRANSLATE_EFFORT), creditSpent(env, stats, directory)]);
  await stats.fetch("https://stats/credit", { method: "POST", body: JSON.stringify({ refused, ...spent }) });
}

/** Spent since the day the owner told the credit (or since `day`). */
async function creditSpent(env: Env, stats: any, directory: any, day?: string): Promise<{ app: number; org: number | null }> {
  const from = day ?? ((await (await stats.fetch("https://stats/credit")).json()) as { credit: Credit | null }).credit?.day;
  if (!from) return { app: 0, org: null };
  const [org, d] = await Promise.all([accountCosts(env.OPENAI_COSTS_KEY, from), directory.fetch("https://directory/stats?days=91").then((r: Response) => r.json() as any)]);
  return { org, app: d.days.filter((x: any) => x.day >= from).reduce((s: number, x: any) => s + x.usd, 0) };
}

/** The bot: "/guthaben" tells what is left, "/guthaben 20" what is there now. */
async function creditAnswer(text: string, env: Env, stats: any, directory: any): Promise<string> {
  const set = amountIn(text), day = new Date().toISOString().slice(0, 10);
  const spent = await creditSpent(env, stats, directory, set === null ? undefined : day);
  const body = set === null ? spent : { ...spent, set, day };
  const r = (await (await stats.fetch("https://stats/credit", { method: "POST", body: JSON.stringify(body) })).json()) as any;
  return creditText(r.credit, r.left, r.refused, spent.org !== null && r.credit?.org0 !== null);
}

/** Everything the owner may see (dashboard, Telegram, care). */
async function ownerData(stats: any, directory: any, env?: Env): Promise<any> {
  const get = (r: Response) => r.json() as Promise<any>;
  const [s, g, d, c] = await Promise.all([
    stats.fetch("https://stats/admin").then(get), directory.fetch("https://directory/guard").then(get), directory.fetch("https://directory/stats?days=91").then(get), stats.fetch("https://stats/credit").then(get),
  ]);
  return { stats: s, costs: d.days, liveNow: d.liveNow, readersNow: d.readersNow, usdToday: d.usdToday, dailyBudgetUsd: d.dailyBudgetUsd, openDays: d.openDays, guard: g, openai: c.refused ?? "ok", openaiAnswered: c.answered,
    ...(env?.PUSH ? { push: await pushTo(env)!.fetch(`https://push/state?newest=${g.releases[0]?.build ?? 0}`).then(get).catch(() => undefined) } : {}) };
}

async function route(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health") return json({ ok: true, version: (env as any).VERSION ?? "" });
    const stats = env.STATS?.get(env.STATS.idFromName("global"));
    const directory = env.DIRECTORY?.get(env.DIRECTORY.idFromName("global"));

    // The start page in the visitor's language. A redirect (not a script)
    // keeps the referrer for the visit counter. "?l=de" stays in German.
    if (url.pathname === "/" && env.ASSETS && !url.hostname.startsWith("www.") && /^(GET|HEAD)$/.test(request.method)) {
      const lang = url.searchParams.get("l") || !request.headers.get("accept-language") ? "de" : siteLang(request, ["de", "en", "tr", "pl"]);
      if (lang !== "de") return new Response(null, { status: 302, headers: { location: `/${lang}/${url.search}`, vary: "accept-language", "cache-control": "no-store" } });
      return env.ASSETS.fetch(request);
    }

    // Guessing passwords is slow.
    if (/^\/v1\/(admin|care|trace)\b/.test(url.pathname) && env.RATE_LIMITER) {
      const { success } = await env.RATE_LIMITER.limit({ key: "key:" + (request.headers.get("cf-connecting-ip") ?? "x") });
      if (!success) return json({ error: "rate limited" }, 429);
    }

    // The owner asks the bot for the numbers.
    if (url.pathname === "/telegram" && request.method === "POST" && stats && directory) {
      return onTelegram(request, env as any, () => ownerData(stats, directory), (text) => creditAnswer(text, env, stats, directory));
    }

    // Statistics pages and their data.
    if (request.method === "GET") {
      // www -> bare domain. "/" is the landing page in public/ (static assets).
      if (url.hostname.startsWith("www.")) return Response.redirect(`https://${url.hostname.slice(4)}${url.pathname}${url.search}`, 301);
      if (url.pathname === "/stats") return publicPage();
      if (/^\/(privacy|datenschutz)\/?$/.test(url.pathname)) return privacyPage(request, env);
      if (/^\/(impressum|imprint)\/?$/.test(url.pathname)) return imprintPage(request, env);
      if (/^\/(terms|nutzungsbedingungen)\/?$/.test(url.pathname)) return termsPage(request);
      if (/^\/(support|hilfe)\/?$/.test(url.pathname)) return supportPage(request);
      if (/^\/(sources|quellen)\/?$/.test(url.pathname)) return sourcesPage(request);
      // The code on the mosque's TV -> its khutbah (for people without location).
      if (url.pathname === "/v1/code" && directory) {
        const ip = request.headers.get("cf-connecting-ip") ?? "x";
        // Everyone waiting in a mosque asks through the same Wi-Fi address.
        const limiter = env.CODE_LIMITER ?? env.RATE_LIMITER;
        if (limiter) { const { success } = await limiter.limit({ key: "code:" + ip }); if (!success) return json({ error: "rate limited" }, 429); }
        return directory.fetch(`https://directory/code?c=${encodeURIComponent(url.searchParams.get("c") ?? "")}`);
      }
      // Is there a newer app? Only the version number is asked, nothing about the phone.
      if (url.pathname === "/v1/app" && directory) {
        const build = Number(url.searchParams.get("build"));
        if (!validBuild(build)) return json({ error: "bad build" }, 400);
        const limiter = env.CODE_LIMITER ?? env.RATE_LIMITER;
        if (limiter) { const { success } = await limiter.limit({ key: "app:" + (request.headers.get("cf-connecting-ip") ?? "x") }); if (!success) return json({ error: "rate limited" }, 429); }
        const link = (env as any).APP_STORE_URL ?? "";
        const hint = (await (await directory.fetch(`https://directory/app?build=${build}`)).json()) as { hint: string; build: number };
        return json(link ? { ...hint, url: link } : { hint: "none", build: 0, url: "" });
      }
      if (url.pathname === "/admin") return adminPage();
      const tp = url.pathname.match(/^\/admin\/test\/([A-Za-z0-9-]{6,64})$/);
      if (tp) return testPage(tp[1]);
      const tj = url.pathname.match(/^\/v1\/trace\/([A-Za-z0-9-]{6,64})$/);
      if (tj && stats) {
        if (!env.ADMIN_KEY || !sameSecret(request.headers.get("x-admin-key") ?? "", env.ADMIN_KEY)) return json({ error: "unauthorized" }, env.ADMIN_KEY ? 401 : 503);
        return stats.fetch(`https://stats/trace-get?code=${tj[1]}`);
      }
      const mp = url.pathname.match(/^\/m\/([a-f0-9]{10})$/);
      if (mp) return mosquePage(mp[1]);
      const rp = url.pathname.match(/^\/r\/([a-z0-9-]{1,64})$/);
      if (rp && stats) {
        const r = (await (await stats.fetch(`https://stats/mosque-of?session=${rp[1]}`)).json()) as { mosque: string | null };
        if (!r.mosque) return new Response("No report for this khutbah yet.", { status: 404, headers: { "content-type": "text/plain; charset=utf-8" } });
        return Response.redirect(`${url.origin}/m/${r.mosque}`, 302);
      }
      if (url.pathname === "/v1/public" && stats && directory) {
        const [p, d] = await Promise.all([
          stats.fetch("https://stats/public").then((r: Response) => r.json()),
          directory.fetch("https://directory/stats").then((r: Response) => r.json()),
        ]);
        return new Response(JSON.stringify({ ...p, liveNow: d.liveNow }), {
          headers: { "content-type": "application/json", "cache-control": "public, max-age=60", "access-control-allow-origin": "*" },
        });
      }
      const mj = url.pathname.match(/^\/v1\/mosque\/([a-f0-9]{10})$/);
      if (mj && stats) return stats.fetch(`https://stats/mosque?id=${mj[1]}`);
      if (url.pathname === "/v1/admin") {
        if (!env.ADMIN_KEY) return json({ error: "dashboard off" }, 503);
        if (!sameSecret(request.headers.get("x-admin-key") ?? "", env.ADMIN_KEY)) return json({ error: "unauthorized" }, 401);
        return json(await ownerData(stats, directory, env));
      }
      // The same for whoever looks after the app: can read, never change.
      if (url.pathname === "/v1/care" && stats && directory) {
        const key = (env as any).CARE_KEY as string | undefined;
        if (!key) return json({ error: "off" }, 503);
        if (!sameSecret(request.headers.get("x-care-key") ?? "", key)) return json({ error: "unauthorized" }, 401);
        return json({ version: (env as any).VERSION ?? "", ...careData(await ownerData(stats, directory)) });
      }
    }

    // The owner chooses the days (all, or Fridays and single ones), stops everything,
    // takes one khutbah down or has dealt with a report.
    const order = url.pathname.match(/^\/v1\/admin\/(open|stop|remove|report-done|release|update)$/);
    if (order && request.method === "POST" && directory) {
      if (!env.ADMIN_KEY || !sameSecret(request.headers.get("x-admin-key") ?? "", env.ADMIN_KEY)) return json({ error: "unauthorized" }, 401);
      return directory.fetch(`https://directory/${order[1]}`, { method: "POST", body: await request.text() });
    }

    // A notification to the phones: write, test, send.
    const push = url.pathname.match(/^\/v1\/admin\/(push-draft|push-link|push-test|push-send)$/);
    if (push && request.method === "POST" && directory && env.PUSH) {
      if (!env.ADMIN_KEY || !sameSecret(request.headers.get("x-admin-key") ?? "", env.ADMIN_KEY)) return json({ error: "unauthorized" }, 401);
      const { releases } = (await (await directory.fetch("https://directory/guard")).json()) as { releases: { build: number }[] };
      return pushTo(env)!.fetch(`https://push/${push[1]}?newest=${releases[0]?.build ?? 0}`, { method: "POST", body: await request.text() });
    }

    // Web pages: read along in a browser (/s/<id>), mosque TV screen
    // (/tv/<id or code>), short join links (/j/<code>).
    const page = url.pathname.match(/^\/(s|tv|j)\/([A-Za-z0-9-]{6,64})$/);
    if (page && request.method === "GET" && env.DIRECTORY) {
      const id = page[2].toLowerCase(), tv = page[1] === "tv";
      const r = (await (await directory.fetch(`https://directory/code?${id.length === 6 ? "c" : "id"}=${id}${tv ? "&screen=1" : ""}`)).json()) as { session: string | null; code: string | null };
      // A mosque's fixed address waits for the next khutbah by itself.
      if (r.code && id === r.code.toLowerCase()) return livePage(request, { session: null, code: r.code, tv });
      if (!r.session) return messagePage(request, tv ? "missing" : "over", tv);
      // A TV opened with the code of one khutbah moves to the fixed address,
      // so it can simply stay on until next Friday.
      if (tv) return r.code ? Response.redirect(`${url.origin}/tv/${r.code}${url.search}`, 302) : livePage(request, { session: r.session, code: null, tv });
      if (page[1] === "j") return Response.redirect(`${url.origin}/s/${r.session}${url.search}`, 302);
      return livePage(request, { session: r.session, code: null, tv });
    }

    // Short entry links for sharing (WhatsApp and QR codes send no referrer):
    // the channel goes to the page as ?k=, the page counts it and removes it.
    const short = url.pathname.match(/^\/(w|i|qr|t|f|y)\/?$/);
    if (short && request.method === "GET") return Response.redirect(`${url.origin}/?k=${short[1]}`, 302);

    if (request.method === "GET" && !url.pathname.startsWith("/v1/") && (request.headers.get("accept") ?? "").includes("text/html")) return messagePage(request, "missing");

    // Website counter: anonymous events from the landing page. No cookie, no
    // ID, nothing stored on the device; the IP is only used for rate limiting
    // and never stored. Answers with the App Store button state.
    if (url.pathname === "/v1/web" && request.method === "POST") {
      const ip = request.headers.get("cf-connecting-ip") ?? "x";
      if (env.RATE_LIMITER) { const { success } = await env.RATE_LIMITER.limit({ key: "web:" + ip }); if (!success) return json({ ok: false }, 429); }
      const body = (await request.json().catch(() => ({}))) as Record<string, unknown>;
      const ua = request.headers.get("user-agent") ?? "";
      const dev = /iPhone|iPod|Android.*Mobile|Mobile Safari/i.test(ua) ? "phone" : /iPad|Tablet|Android/i.test(ua) ? "tablet" : "computer";
      const os = /iPhone|iPad|iPod|Mac OS X/i.test(ua) && /Mobile/i.test(ua) ? "ios" : /Android/i.test(ua) ? "android" : "other";
      const bot = /bot|crawl|spider|preview|facebookexternalhit|whatsapp|telegram|slack|discord/i.test(ua);
      const cf = (request as any).cf ?? {};
      if (stats && !bot) await stats.fetch("https://stats/web", { method: "POST", body: JSON.stringify({ ...body, dev, os, country: cf.country ?? "" }) });
      const state = ["soon", "beta", "preorder", "live"].includes((env as any).APP_STORE_STATE) ? (env as any).APP_STORE_STATE : "soon";
      return json({ cta: { state, url: state === "soon" ? "" : ((env as any).APP_STORE_URL ?? "") } });
    }

    // Optional shared token (only useful for private test servers; a token
    // inside a public app is not a secret).
    if (env.APP_TOKEN && (request.headers.get("x-app-token") ?? url.searchParams.get("token")) !== env.APP_TOKEN) {
      return json({ error: "unauthorized" }, 401);
    }
    const device = request.headers.get("x-device-id") ?? url.searchParams.get("device") ?? "unknown";
    if (env.RATE_LIMITER && request.method === "POST") {
      const { success } = await env.RATE_LIMITER.limit({ key: device });
      if (!success) return json({ error: "rate limited" }, 429);
    }

    // The fixed TV address of the mosque where this phone is (set up any day).
    if (url.pathname === "/v1/screen" && request.method === "POST" && directory) {
      if (env.RATE_LIMITER) { const { success } = await env.RATE_LIMITER.limit({ key: "screen:" + (request.headers.get("cf-connecting-ip") ?? "x") }); if (!success) return json({ error: "rate limited" }, 429); }
      return directory.fetch("https://directory/screen", { method: "POST", headers: { "cf-connecting-ip": request.headers.get("cf-connecting-ip") ?? "", "x-device-id": request.headers.get("x-device-id") ?? "" }, body: await request.text() });
    }

    // A phone is paired with the TV, so that nobody else can write on it.
    const tv = url.pathname.match(/^\/v1\/tv\/(code|state|done|clear|pair|show|look)$/);
    if (tv && request.method === "POST" && directory) {
      const ip = request.headers.get("cf-connecting-ip") ?? "";
      if (env.RATE_LIMITER) { const { success } = await env.RATE_LIMITER.limit({ key: `tv-${tv[1]}:${ip || "x"}` }); if (!success) return json({ error: "rate limited" }, 429); }
      if (Number(request.headers.get("content-length") ?? 0) > 1000) return json({ error: "too long" }, 413);
      return directory.fetch(`https://directory/tv?do=${tv[1]}`, { method: "POST", headers: { "cf-connecting-ip": ip, "x-device-id": request.headers.get("x-device-id") ?? "" }, body: await request.text() });
    }

    if (url.pathname === "/v1/pass" && request.method === "POST" && directory) {
      if (Number(request.headers.get("content-length") ?? 0) > 6000) return json({ error: "too long" }, 413);
      return directory.fetch("https://directory/pass", { method: "POST", headers: { "x-device-id": request.headers.get("x-device-id") ?? "" }, body: await request.text() });
    }

    if (env.DIRECTORY && (url.pathname === "/v1/locate" || url.pathname === "/v1/stats")) {
      return directory.fetch(withPlace(request, (env as any).TEST_ZONE));
    }

    // This phone wants the owner's notifications, or no longer.
    const wish = url.pathname.match(/^\/v1\/push\/(on|off)$/);
    if (wish && request.method === "POST" && env.PUSH) {
      if (env.EVENT_LIMITER) { const { success } = await env.EVENT_LIMITER.limit({ key: "push:" + (request.headers.get("cf-connecting-ip") ?? "x") }); if (!success) return json({ error: "rate limited" }, 429); }
      if (Number(request.headers.get("content-length") ?? 0) > 1500) return json({ error: "too long" }, 413);
      return pushTo(env)!.fetch(`https://push/${wish[1]}`, { method: "POST", body: await request.text() });
    }

    // Somebody reports a khutbah: the owner looks at it in the dashboard.
    if (url.pathname === "/v1/report" && request.method === "POST" && directory) {
      if (Number(request.headers.get("content-length") ?? 0) > 20_000) return json({ error: "too long" }, 413);
      return directory.fetch("https://directory/report", { method: "POST", headers: { "cf-connecting-ip": request.headers.get("cf-connecting-ip") ?? "" }, body: await request.text() });
    }

    // Anonymous app events (opened today, manuscript saved, feedback ...).
    if (url.pathname === "/v1/event" && request.method === "POST" && stats) {
      if (env.EVENT_LIMITER) { const { success } = await env.EVENT_LIMITER.limit({ key: "event:" + (request.headers.get("cf-connecting-ip") ?? "x") }); if (!success) return json({ error: "rate limited" }, 429); }
      const body = (await request.json().catch(() => ({}))) as Record<string, unknown>;
      const cf = (request as any).cf ?? {};
      return stats.fetch("https://stats/event", { method: "POST", body: JSON.stringify({ ...body, device, country: cf.country ?? "" }) });
    }

    if (url.pathname === "/v1/summarize" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as { segments?: Segment[]; lang?: string } | null;
      const ip = request.headers.get("cf-connecting-ip") ?? "";
      if (env.RATE_LIMITER) { const { success } = await env.RATE_LIMITER.limit({ key: "sum:" + ip }); if (!success) return json({ error: "rate limited" }, 429); }
      const segs = (Array.isArray(body?.segments) ? body!.segments.slice(0, 1500) : []).filter((s) => typeof s?.english === "string" && s.english.length < 4000 && typeof s?.arabic === "string" && s.arabic.length < 4000);
      if (segs.length < 3) return json({ error: "too short" }, 400);
      try {
        const dir = env.DIRECTORY?.get(env.DIRECTORY.idFromName("global"));
        const b = dir ? ((await (await dir.fetch(`https://directory/budget?pot=summary&ip=${encodeURIComponent(ip)}`)).json()) as { ok: boolean }) : { ok: true };
        if (!b.ok) return json({ error: "daily limit reached" }, 503);
        const m = newMeter();
        const out = await summarize(env, segs, LANGS.some((l) => l[0] === body?.lang) ? body!.lang! : "en", m);
        if (dir) await dir.fetch("https://directory/usage", { method: "POST", body: JSON.stringify({ ...m, ip, pot: "summary" }) });
        return json(out);
      } catch (e) { await logFault(env, "summary", e); return json({ error: "summary failed" }, 502); }
    }

    // Written down without internet, handed in afterwards: for one archive only.
    if (url.pathname === "/v1/late" && request.method === "POST") {
      const ip = request.headers.get("cf-connecting-ip") ?? "";
      if (env.RATE_LIMITER) { const { success } = await env.RATE_LIMITER.limit({ key: "late:" + ip }); if (!success) return json({ error: "rate limited" }, 429); }
      const late = readLate(await request.text());
      if (!late) return json({ error: "bad text" }, 400);
      const meter = newMeter();
      try {
        const q = new URLSearchParams({ pot: "late", ip, device });
        const b = directory ? ((await (await directory.fetch(`https://directory/budget?${q}`)).json()) as { ok: boolean }) : { ok: true };
        if (!b.ok) return json({ error: "not now", code: "limit" }, 503);
        return json(await translateLate(env, late, meter));
      } catch (e) { await logFault(env, "translation", e); return json({ error: "translation failed" }, 502); }
      finally { if (directory && meter.usd) await directory.fetch("https://directory/usage", { method: "POST", body: JSON.stringify({ ...meter, ip, pot: "late" }) }).catch(() => undefined); }
    }

    const m = url.pathname.match(SESSION_PATH);
    if (!m || !env.SESSIONS) return json({ error: "not found" }, 404);
    if (m[2] === "ws" && request.headers.get("upgrade")?.toLowerCase() !== "websocket") {
      return json({ error: "expected websocket" }, 426);
    }
    // Generous: a full mosque shares one address.
    if (m[2] === "ws" && env.CODE_LIMITER) { const { success } = await env.CODE_LIMITER.limit({ key: "ws:" + (request.headers.get("cf-connecting-ip") ?? "x") }); if (!success) return json({ error: "rate limited" }, 429); }
    // A summary costs money. Anyone who knows the public code could ask for it
    // in every language again and again, so it is slowed per internet address.
    if (m[2] === "summary" && env.EVENT_LIMITER) { const { success } = await env.EVENT_LIMITER.limit({ key: "sum:" + (request.headers.get("cf-connecting-ip") ?? "x") }); if (!success) return json({ error: "rate limited" }, 429); }
    // Arabic is written by the phone itself; sound is only for the other
    // languages (which one it is, the session checks).
    if (m[2] === "audio" && !(env as any).SOUND_ON) return json({ error: "Please update the app.", code: "update" }, 410);
    const stub = env.SESSIONS.get(env.SESSIONS.idFromName(m[1]));
    try {
      // The session object learns its own id from this header.
      const fwd = withPlace(request, (env as any).TEST_ZONE);
      fwd.headers.set("x-session-id", m[1]);
      return await stub.fetch(fwd);
    } catch (e) {
      await logFault(env, "server", e);
      return json({ error: "server error" }, 502);
    }
}
