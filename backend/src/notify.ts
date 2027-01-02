/**
 * Push messages to the owner's phone: a Telegram bot (TELEGRAM_BOT_TOKEN) or
 * ntfy (NTFY_TOPIC + NTFY_TOKEN). Without either, nothing is sent. Messages
 * hold counts and events only, never anything about a person.
 *
 * Each kind of message has a cooldown, so a problem that keeps happening
 * sends one message, not hundreds. At night (23:00-07:00 Berlin) only
 * urgent ones (priority 5) go out, the others wait for the morning.
 */
import type { Env } from "./providers";

export interface Note {
  key: string;            // what this is about; repeats within the cooldown are dropped
  title: string;
  message: string;
  priority?: 1 | 2 | 3 | 4 | 5;
  tags?: string[];        // ntfy emoji tags, e.g. "warning", "tada"
  click?: string;         // link opened when tapped
  cooldownMin?: number;   // default 60; 0 = always; Infinity = once ever
}

interface Storage {
  get<T>(key: string): Promise<T | undefined>;
  put(key: string, value: unknown): Promise<void>;
}

export function berlinHour(t = Date.now()): number {
  return Number(new Intl.DateTimeFormat("en-GB", { hour: "numeric", hour12: false, timeZone: "Europe/Berlin" }).format(t)) % 24;
}

export function dashboardURL(env: Env, path = "/admin"): string {
  return `${(env as any).PUBLIC_URL ?? "https://openkhutbah.com"}${path}`;
}

const RETRY_MS = 2 * 60_000;
const TIMEOUT_MS = 8_000;

/** Sends one message unless the same key was sent within its cooldown. */
export async function notify(env: Env, storage: Storage, n: Note): Promise<boolean> {
  const e = env as any;
  if (!e.TELEGRAM_BOT_TOKEN && !e.NTFY_TOPIC) return false;
  const priority = n.priority ?? 3;
  const cooldown = (n.cooldownMin ?? 60) * 60_000;
  const key = `nt:${n.key}`;
  const last = (await storage.get<number | null>(key)) ?? null;
  if (cooldown > 0 && last !== null && Date.now() - last < cooldown) return false;
  const tried = await storage.get<number>(`${key}:tried`);
  if (tried !== undefined && Date.now() - tried < RETRY_MS) return false;
  await storage.put(key, Date.now());
  if (priority < 5 && isNight()) {
    const held = (await storage.get<Note[]>(HELD)) ?? [];
    if (held.length < MAX_HELD) await storage.put(HELD, [...held, { title: n.title, message: n.message, click: n.click }]);
    return false;
  }
  const sent = await send(env, storage, n);
  // Not delivered: the cooldown must not swallow it, the next occasion tries again.
  if (!sent) {
    await storage.put(key, last);   // null, never undefined: the real storage refuses that
    await storage.put(`${key}:tried`, Date.now());
  }
  return sent;
}

const HELD = "nt-held";
const MAX_HELD = 20;
const isNight = (h = berlinHour()) => h >= 23 || h < 7;

/** In the morning: what was kept back at night, as one message. */
export async function sendHeld(env: Env, storage: Storage): Promise<void> {
  if (isNight()) return;
  const held = (await storage.get<Pick<Note, "title" | "message" | "click">[]>(HELD)) ?? [];
  if (!held.length) return;
  const one = held.length === 1;
  const sent = await send(env, storage, {
    key: "held", title: one ? held[0].title : "Heute Nacht", click: held[0].click,
    message: one ? `Heute Nacht: ${held[0].message}` : held.map((n) => `• ${n.title}: ${n.message}`).join("\n").slice(0, 3500),
  });
  if (sent) await storage.put(HELD, ((await storage.get<Note[]>(HELD)) ?? []).slice(held.length));
}

async function send(env: Env, storage: Storage, n: Note): Promise<boolean> {
  const e = env as any, priority = n.priority ?? 3;
  try { return e.TELEGRAM_BOT_TOKEN ? await telegram(e, storage, n, priority) : await ntfy(e, n, priority); } catch { return false; }
}

const ICON: Record<string, string> = {
  rotating_light: "🚨", warning: "⚠️", tada: "🎉", money_with_wings: "💸", hourglass: "⏳",
  arrows_counterclockwise: "🔄", test_tube: "🧪", bar_chart: "📊", white_check_mark: "✅", triangular_flag_on_post: "🚩", bell: "🔔",
};

/** Telegram bot (secret TELEGRAM_BOT_TOKEN). The chat is the first one that
 *  wrote to the bot (send it /start once), unless TELEGRAM_CHAT_ID is set. */
async function telegram(e: any, storage: Storage, n: Note, priority: number): Promise<boolean> {
  const api = `https://api.telegram.org/bot${e.TELEGRAM_BOT_TOKEN}`;
  let chat = e.TELEGRAM_CHAT_ID ?? (await storage.get<string>("tgchat"));
  if (!chat) {
    const r = (await (await fetch(`${api}/getUpdates`, { signal: AbortSignal.timeout(TIMEOUT_MS) })).json()) as any;
    const first = (r?.result ?? []).map((u: any) => u.message?.chat).find((c: any) => c?.type === "private");
    if (!first) return false;
    chat = String(first.id);
    await storage.put("tgchat", chat);
  }
  const esc = (t: string) => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const icon = (n.tags ?? []).map((t) => ICON[t] ?? "").join("");
  const body: Record<string, unknown> = {
    chat_id: chat,
    text: `${icon ? icon + " " : ""}<b>${esc(n.title)}</b>\n${esc(n.message)}`,
    parse_mode: "HTML",
    disable_notification: priority <= 2,
    disable_web_page_preview: true,
  };
  if (n.click) body.reply_markup = { inline_keyboard: [[{ text: "Öffnen", url: n.click }]] };
  const res = await fetch(`${api}/sendMessage`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body), signal: AbortSignal.timeout(TIMEOUT_MS) });
  return res.ok;
}

/** ntfy (secret NTFY_TOPIC, and NTFY_TOKEN from a free ntfy.sh account:
 *  without an account Cloudflare's shared addresses hit ntfy's daily limit). */
async function ntfy(e: any, n: Note, priority: number): Promise<boolean> {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (e.NTFY_TOKEN) headers.authorization = `Bearer ${e.NTFY_TOKEN}`;
  const res = await fetch("https://ntfy.sh/", {
    method: "POST", headers, signal: AbortSignal.timeout(TIMEOUT_MS),
    body: JSON.stringify({ topic: e.NTFY_TOPIC, title: n.title, message: n.message, priority, tags: n.tags ?? [], click: n.click }),
  });
  return res.ok;
}
