/** The rules for push.ts, without storage or network. */
import { localDay } from "./days.ts";

/** The languages the app itself speaks (App/Resources). */
export const APP_LANGS = ["de", "en", "tr", "pl", "ar"];
export type Texts = Record<string, { title: string; body: string }>;

/** `model`: the speech recognition for the chosen language is loaded. null:
 *  this phone needs none or is too old for it. */
export interface Phone { token: string; lang: string; build: number; model: boolean | null; at: number }

export type Target = "old" | "model" | "all";
export const TARGETS: Target[] = ["old", "model", "all"];

export function fits(p: Phone, to: Target, newest: number): boolean {
  return to === "all" || (to === "old" ? p.build < newest : p.model === false);
}

/** Apple: do not assume a length. Hex, and never anything that changes the address. */
export const validToken = (x: unknown): x is string => typeof x === "string" && /^[0-9a-f]{64,200}$/.test(x);

/** Why nothing may be sent now: one is on its way, one went out today, or it is
 *  Friday between 11 and 15 o'clock in Berlin. */
export function blockedNow(now: number, lastDay: string | null, running: boolean, always = false): "" | "running" | "today" | "friday" {
  if (running) return "running";
  if (always) return "";
  const day = localDay(now, null);
  if (lastDay === day.date) return "today";
  const hour = Number(new Intl.DateTimeFormat("en-GB", { hour: "numeric", hour12: false, timeZone: "Europe/Berlin" }).format(now)) % 24;
  return day.friday && hour >= 11 && hour < 15 ? "friday" : "";
}

/** What Apple's answer means. gone: delete the address. key: our key is
 *  refused, so nobody gets anything. later: try again. */
export function verdict(status: number, reason: string, since?: number): { what: "ok" | "gone" | "key" | "later" | "failed"; why: string; since?: number } {
  const why = reason || String(status);
  if (status === 200) return { what: "ok", why: "" };
  if (status === 410) return { what: "gone", why, since };
  if (status === 403) return { what: "key", why };
  if (status === 0 || status === 429 || status >= 500) return { what: "later", why };
  // Also "BadDeviceToken": all addresses would get it if the server were set up
  // wrongly, so alone it is no reason to delete one (push.ts).
  return { what: "failed", why };
}
