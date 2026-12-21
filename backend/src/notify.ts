/**
 * Push messages to the owner's phone through ntfy (https://ntfy.sh): free,
 * no account. The topic name is the secret NTFY_TOPIC; without it nothing
 * is sent. Messages hold counts and events only, never anything about a person.
 *
 * Each kind of message has a cooldown, so a problem that keeps happening
 * sends one message, not hundreds. At night (23:00-07:00 Berlin) only
 * urgent ones (priority 5) go out.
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

function berlinHour(t = Date.now()): number {
  return Number(new Intl.DateTimeFormat("en-GB", { hour: "numeric", hour12: false, timeZone: "Europe/Berlin" }).format(t)) % 24;
}

export function dashboardURL(env: Env, path = "/admin"): string {
  return `${(env as any).PUBLIC_URL ?? "https://openkhutbah.com"}${path}`;
}

/** Sends one message unless the same key was sent within its cooldown. */
export async function notify(env: Env, storage: Storage, n: Note): Promise<boolean> {
  const topic = (env as any).NTFY_TOPIC as string | undefined;
  if (!topic) return false;
  const priority = n.priority ?? 3;
  const h = berlinHour();
  if (priority < 5 && (h >= 23 || h < 7)) return false;
  const cooldown = (n.cooldownMin ?? 60) * 60_000;
  const key = `nt:${n.key}`;
  const last = (await storage.get<number>(key)) ?? 0;
  if (cooldown > 0 && Date.now() - last < cooldown) return false;
  await storage.put(key, Date.now());
  try {
    const res = await fetch("https://ntfy.sh/", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ topic, title: n.title, message: n.message, priority, tags: n.tags ?? [], click: n.click }),
    });
    return res.ok;
  } catch {
    return false;
  }
}
