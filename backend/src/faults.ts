/**
 * The error log (dashboard, GET /v1/care): when something failed, what, and a
 * short code for the reason. Never the message itself: the answer of an AI
 * service can repeat what the imam said. No khutbah, no mosque, no phone.
 */
export interface Fault { at: number; what: string; why: string; n: number }

const KEEP_MS = 14 * 86_400_000;
const MAX = 100;
/** The same fault again within this time only counts up. */
const SAME_MS = 10 * 60_000;

/** The reason as a code: "429 insufficient_quota", "timeout", "not_json" ... */
export function reason(e: unknown): string {
  const name = (e as any)?.name, text = String((e as any)?.message ?? "");
  const status = text.match(/^(?:chat|stt) (\d{3}):/)?.[1];
  if (status) {
    const code = text.match(/"code"\s*:\s*"([a-z_]{1,40})"/)?.[1];
    return code ? `${status} ${code}` : status;
  }
  if (name === "TimeoutError" || text === "timeout") return "timeout";
  if (text === "translation was not valid JSON") return "not_json";
  return typeof name === "string" && /^[A-Za-z]{1,40}$/.test(name) ? name : "unknown";
}

export function keepFaults(list: Fault[], now = Date.now()): Fault[] {
  return list.filter((f) => now - f.at < KEEP_MS).slice(-MAX);
}

export function addFault(list: Fault[], what: string, why: unknown, now = Date.now()): Fault[] {
  const code = typeof why === "string" && /^[A-Za-z0-9_ ]{1,50}$/.test(why) ? why : "";
  const same = list.find((f) => f.what === what && f.why === code && now - f.at < SAME_MS);
  if (same) { same.n += 1; return keepFaults(list, now); }
  return keepFaults([...list, { at: now, what, why: code, n: 1 }], now);
}
