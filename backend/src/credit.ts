/**
 * The prepaid credit at OpenAI. OpenAI tells nobody how much is left, so:
 *  - empty: a tiny real request every 15 minutes is refused then (index.ts).
 *  - nearly empty: the owner tells the bot what is there ("/guthaben 20"), and
 *    what was spent since is taken off. With OPENAI_COSTS_KEY (an admin key
 *    that may only read the costs) that is everything on the account, also
 *    tests; without it only what this server spent.
 */
export interface Credit {
  usd: number; at: number;
  /** UTC day it was told, and what that day (app, account) had cost by then. */
  day: string; app0: number; org0: number | null;
}
/** Warnings below these amounts (US dollars). 5 = the most one day may cost. */
export const LEVELS = [5, 2];

/** Why OpenAI refuses everything: the credit is used up, or a limit for the
 *  month that is set at OpenAI. null: another fault (or just too fast). */
export type Refused = "credit" | "limit";
export function refusedFor(why: unknown): Refused | null {
  if (typeof why !== "string") return null;
  return /spend_limit_exceeded|usage_limit_exceeded|billing_hard_limit/.test(why) ? "limit" : /insufficient_quota|credit_balance|billing/.test(why) ? "credit" : null;
}

/** What is left. The higher spending counts: OpenAI's list can be late. */
export function creditLeft(c: Credit, app: number, org: number | null): number {
  const spent = Math.max(app - c.app0, org !== null && c.org0 !== null ? org - c.org0 : 0, 0);
  return c.usd - spent;
}

/** The lowest level it has fallen below; none that was above the start. */
export const levelOf = (c: Credit, left: number) => LEVELS.filter((l) => l < c.usd && left < l).at(-1) ?? null;

/** "/guthaben 20", "20,50 $" -> dollars; null: no amount in it. */
export function amountIn(text: string): number | null {
  const m = text.match(/(\d{1,5})(?:[.,](\d{1,2}))?\s*(?:\$|usd|dollar)?\s*$/i);
  return m ? Number(`${m[1]}.${m[2] ?? 0}`) : null;
}

/** All costs of the account since the start of a UTC day; null: not known. */
export async function accountCosts(key: string | undefined, day: string): Promise<number | null> {
  if (!key) return null;
  let sum = 0, page = "";
  for (let i = 0; i < 5; i++) {
    const res = await fetch(`https://api.openai.com/v1/organization/costs?start_time=${Date.parse(day) / 1000}&limit=180${page && `&page=${encodeURIComponent(page)}`}`,
      { headers: { authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(10_000) }).catch(() => null);
    if (!res?.ok) return null;
    const out = (await res.json().catch(() => null)) as any;
    if (!Array.isArray(out?.data)) return null;
    for (const b of out.data) for (const r of b.results ?? []) sum += Number(r.amount?.value) || 0;
    if (!out.has_more || !out.next_page) return sum;
    page = String(out.next_page);
  }
  return null;
}

/** A tiny real request. "no": it was answered. null: some other fault, which
 *  says nothing about the credit. */
export async function askOpenAI(base: string | undefined, key: string, model: string | undefined, effort?: string): Promise<Refused | "no" | null> {
  if (!base || !model) return null;
  try {
    const res = await fetch(`${base}/chat/completions`, {
      method: "POST", headers: { authorization: `Bearer ${key}`, "content-type": "application/json" }, signal: AbortSignal.timeout(15_000),
      body: JSON.stringify({ model, messages: [{ role: "user", content: "Hi" }], max_completion_tokens: 16, ...(effort ? { reasoning_effort: effort } : {}) }),
    });
    if (res.ok) { await res.body?.cancel(); return "no"; }
    const e = ((await res.json().catch(() => null)) as any)?.error;
    return refusedFor(`${e?.code ?? ""}`) ?? refusedFor(`${e?.type ?? ""}`);
  } catch { return null; }
}

const usd = (n: number) => `${n.toLocaleString("de-DE", { minimumFractionDigits: 2, maximumFractionDigits: 2 })} $`;

/** What the bot answers to /guthaben. */
export function creditText(c: Credit | null, left: number | null, refused: Refused | null, all: boolean): string {
  const now = refused === "credit" ? "OpenAI meldet: Guthaben leer.\n" : refused === "limit" ? "OpenAI meldet: Monatslimit erreicht.\n" : "";
  const how = "Nach dem Aufladen schick mir den neuen Stand, zum Beispiel: /guthaben 20";
  if (!c || left === null) return `${now}Wie viel da ist, weiß ich noch nicht. ${how}`;
  return `${now}Noch etwa ${usd(Math.max(0, left))} von ${usd(c.usd)}.\n`
    + `${all ? "Gezählt ist alles auf dem Konto, mit etwas Verspätung." : "Gezählt ist nur die App, nicht die Tests auf demselben Konto."}\n${how}`;
}
export { usd as dollars };
