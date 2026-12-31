/**
 * The owner asks the bot: /heute, /woche, /kosten, /stand. It only answers with
 * counts and can change nothing but the credit it was told ("/guthaben 20").
 *
 * Telegram sends every message here (webhook, set on deploy) with a secret that
 * is made from the bot token. Only the chat TELEGRAM_CHAT_ID gets an answer.
 */
interface TelegramEnv { TELEGRAM_BOT_TOKEN?: string; TELEGRAM_CHAT_ID?: string }

/** The deploy makes the same one: sha256("telegram-webhook:" + token). */
export async function webhookSecret(token: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`telegram-webhook:${token}`));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const HELP = "Das kann ich dir zeigen:\n/heute – Leser, Khutbas, Fehler, Kosten\n/woche – die letzten 7 Tage\n/kosten – heute, 7 und 30 Tage\n/stand – läuft alles?\n/guthaben – was bei OpenAI noch da ist";

const nf = (n: number) => new Intl.NumberFormat("de-DE").format(n || 0);
const usd = (n: number) => `${(n || 0).toLocaleString("de-DE", { minimumFractionDigits: 2, maximumFractionDigits: 2 })} $`;
const many = (n: number, one: string, more: string) => `${nf(n)} ${n === 1 ? one : more}`;
const sum = <T>(list: T[], f: (x: T) => number) => list.reduce((s, x) => s + (f(x) || 0), 0);
const language = (code: string) => { try { return new Intl.DisplayNames(["de"], { type: "language" }).of(code) ?? code; } catch { return code; } };

/** `d`: what the dashboard shows (ownerData in index.ts). */
export function answer(text: string, d: any): string {
  const command = text.trim().toLowerCase().match(/^\/?([a-zäöü]+)/)?.[1] ?? "";
  const spent = (days: number) => {
    const from = new Date(Date.now() - (days - 1) * 86_400_000).toISOString().slice(0, 10);
    return sum((d.costs ?? []).filter((c: any) => c.day >= from), (c: any) => c.usd);
  };
  if (command === "heute") {
    const t = d.stats.today;
    if (!t.readers && !t.sessions) return `Heute noch keine Khutba.\nKosten: ${usd(d.usdToday)} von ${usd(d.dailyBudgetUsd)}`;
    return [
      `${nf(t.readers)} Leser · ${many(t.sessions, "Khutba", "Khutbas")}`,
      ...(d.liveNow ? [`Gerade live: ${nf(d.liveNow)} · ${nf(d.readersNow)} lesen mit`] : []),
      `Bis zum Text: ${t.latAvgMs ? `${nf(Math.round(t.latAvgMs / 100) / 10)} s` : "–"} · Fehler: ${nf(t.errors)}`,
      `Kosten: ${usd(d.usdToday)} von ${usd(d.dailyBudgetUsd)}`,
    ].join("\n");
  }
  if (command === "woche") {
    const week = d.stats.days.slice(-7), lang: Record<string, number> = {};
    for (const a of week) for (const [k, n] of Object.entries(a.lang ?? {})) lang[k] = (lang[k] ?? 0) + (n as number);
    const [before, now] = d.stats.weeks.slice(-2);
    const top = Object.entries(lang).sort((a, b) => b[1] - a[1]).slice(0, 4).map(([k]) => language(k)).join(", ");
    return [
      `Seit Montag: ${nf(now?.readers)} Leser in ${many(now?.mosques ?? 0, "Moschee", "Moscheen")}`,
      `Woche davor: ${nf(before?.readers)} Leser`,
      `Letzte 7 Tage: ${many(sum(week, (a: any) => a.sessions), "Khutba", "Khutbas")} · ${nf(Math.round(sum(week, (a: any) => a.audioSec) / 60))} Min. übersetzt`,
      ...(top ? [`Sprachen: ${top}`] : []),
      `Kosten: ${usd(spent(7))}`,
    ].join("\n");
  }
  if (command === "kosten") return `Heute: ${usd(d.usdToday)} von ${usd(d.dailyBudgetUsd)}\n7 Tage: ${usd(spent(7))}\n30 Tage: ${usd(spent(30))}`;
  if (command === "stand") {
    const g = d.guard;
    return [
      g.stopped ? "⛔️ Du hast die Übersetzung gestoppt." : "✅ Die Übersetzung ist an.",
      ...(d.openai === "credit" ? ["🚨 Das OpenAI-Guthaben ist leer."] : d.openai === "limit" ? ["🚨 Das Monatslimit bei OpenAI ist erreicht."] : []),
      g.everyDay ? "Offen: an allen Tagen" : "Offen: freitags und an einzelnen Tagen",
      d.liveNow ? `Gerade live: ${nf(d.liveNow)}` : "Gerade läuft keine Khutba.",
      `Offene Meldungen: ${nf(g.reports.length)}`,
    ].join("\n");
  }
  return HELP;
}

function same(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export async function onTelegram(request: Request, env: TelegramEnv, data: () => Promise<any>, credit?: (text: string) => Promise<string>): Promise<Response> {
  const token = env.TELEGRAM_BOT_TOKEN, ok = () => new Response("{}", { headers: { "content-type": "application/json" } });
  if (!token || !env.TELEGRAM_CHAT_ID || !same(request.headers.get("x-telegram-bot-api-secret-token") ?? "", await webhookSecret(token))) return new Response("{}", { status: 401 });
  const m = ((await request.json().catch(() => null)) as any)?.message;
  if (typeof m?.text !== "string" || m.chat?.type !== "private" || String(m.chat.id) !== env.TELEGRAM_CHAT_ID) return ok();
  let text: string;
  try { text = credit && /^\s*\/?guthaben/i.test(m.text) ? await credit(m.text) : answer(m.text, await data()); } catch { text = "Ich komme gerade nicht an die Zahlen. Versuch es gleich noch einmal."; }
  // Always "ok" to Telegram: it would send the same question again and again.
  await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
    method: "POST", headers: { "content-type": "application/json" }, signal: AbortSignal.timeout(8_000),
    body: JSON.stringify({ chat_id: env.TELEGRAM_CHAT_ID, text }),
  }).catch(() => undefined);
  return ok();
}
