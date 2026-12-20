/**
 * Khutba Live backend (Cloudflare Worker + one Durable Object per live session).
 * Holds the provider API keys so the app never contains them.
 *
 *   POST /v1/locate              { lat, lon, create } -> nearest session (or new one)
 *   GET  /v1/nearby?lat&lon&km   live sessions around a point (map)
 *   GET  /v1/session/:id/ws      WebSocket: live text for everyone
 *   POST /v1/session/:id/audio   audio/wav chunk from the current host
 *   POST /v1/session/:id/end     host stopped: translate what is left
 *
 * Every request carries X-App-Token and X-Device-ID headers.
 */
import { json, type Env } from "./providers";

export { Session } from "./session";
export { Directory } from "./directory";

const SESSION_PATH = /^\/v1\/session\/([a-z0-9-]{1,64})\/(ws|audio|end|state)$/;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health") return json({ ok: true });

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

    if (env.DIRECTORY && (url.pathname === "/v1/locate" || url.pathname === "/v1/nearby")) {
      const dir = env.DIRECTORY.get(env.DIRECTORY.idFromName("global"));
      return dir.fetch(request);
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
