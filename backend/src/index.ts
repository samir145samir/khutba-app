/**
 * Khutba Live backend (Cloudflare Worker + one Durable Object per live session).
 * Holds the provider API keys so the app never contains them.
 *
 *   POST /v1/locate              { lat, lon, create } -> nearest session (or new one)
 *   GET  /v1/nearby?lat&lon&km   live sessions around a point (map)
 *   POST /v1/summarize           { segments } -> summary (khutbahs whose session expired)
 *   GET  /v1/session/:id/ws      WebSocket: live text for everyone
 *   POST /v1/session/:id/audio   audio/wav chunk from the current host
 *   POST /v1/session/:id/end     host stopped: translate what is left
 *   POST /v1/session/:id/summary AI summary of the whole khutbah (cached)
 *
 * Every request carries X-App-Token and X-Device-ID headers.
 */
import { json, summarize, newMeter, type Env, type Segment } from "./providers";

export { Session } from "./session";
export { Directory } from "./directory";
import { livePage } from "./web";

const SESSION_PATH = /^\/v1\/session\/([a-z0-9-]{1,64})\/(ws|audio|end|state|summary)$/;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health") return json({ ok: true });

    // Web pages: read along in a browser (/s/<id>), mosque TV screen
    // (/tv/<id or code>), short join links (/j/<code>).
    const page = url.pathname.match(/^\/(s|tv|j)\/([A-Za-z0-9-]{6,64})$/);
    if (page && request.method === "GET" && env.DIRECTORY) {
      let id = page[2].toLowerCase();
      if (id.length === 6) {
        const dir = env.DIRECTORY.get(env.DIRECTORY.idFromName("global"));
        const r = (await (await dir.fetch(`https://directory/code?c=${id}`)).json()) as { session: string | null };
        if (!r.session) return new Response("This live khutbah was not found or has ended.", { status: 404, headers: { "content-type": "text/plain; charset=utf-8" } });
        id = r.session;
      }
      if (!/^[a-z0-9-]{1,64}$/.test(id)) return json({ error: "not found" }, 404);
      if (page[1] === "j") return Response.redirect(`${url.origin}/s/${id}${url.search}`, 302);
      return livePage(id, page[1] === "tv" ? "tv" : "reader");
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

    if (env.DIRECTORY && (url.pathname === "/v1/locate" || url.pathname === "/v1/nearby" || url.pathname === "/v1/stats")) {
      const dir = env.DIRECTORY.get(env.DIRECTORY.idFromName("global"));
      return dir.fetch(request);
    }

    if (url.pathname === "/v1/summarize" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as { segments?: Segment[]; lang?: string } | null;
      const segs = Array.isArray(body?.segments) ? body!.segments.slice(0, 1500) : [];
      if (segs.length < 3) return json({ error: "too short" }, 400);
      try {
        const dir = env.DIRECTORY?.get(env.DIRECTORY.idFromName("global"));
        const b = dir ? ((await (await dir.fetch("https://directory/budget")).json()) as { ok: boolean }) : { ok: true };
        if (!b.ok) return json({ error: "daily limit reached" }, 503);
        const m = newMeter();
        const out = await summarize(env, segs, body?.lang ?? "en", m);
        if (dir) await dir.fetch("https://directory/usage", { method: "POST", body: JSON.stringify(m) });
        return json(out);
      } catch (e) { return json({ error: String(e) }, 502); }
    }

    const m = url.pathname.match(SESSION_PATH);
    if (!m || !env.SESSIONS) return json({ error: "not found" }, 404);
    if (m[2] === "ws" && request.headers.get("upgrade")?.toLowerCase() !== "websocket") {
      return json({ error: "expected websocket" }, 426);
    }
    const stub = env.SESSIONS.get(env.SESSIONS.idFromName(m[1]));
    try {
      // The session object learns its own id from this header.
      const fwd = new Request(request);
      fwd.headers.set("x-session-id", m[1]);
      return await stub.fetch(fwd);
    } catch (e) {
      return json({ error: String((e as Error).message ?? e) }, 502);
    }
  },
};
