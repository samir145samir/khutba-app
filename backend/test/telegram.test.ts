import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { answer, onTelegram, webhookSecret } from "../src/telegram.ts";
import { careData } from "../src/care.ts";

const day = (i: number) => new Date(Date.now() - i * 86_400_000).toISOString().slice(0, 10);
const data = () => ({
  stats: {
    today: { readers: 1234, sessions: 1, latAvgMs: 2140, errors: 2 },
    weeks: [{ key: "a", readers: 80, mosques: 3 }, { key: "b", readers: 1300, mosques: 1 }],
    days: Array.from({ length: 30 }, (_, i) => ({ day: day(29 - i), readers: 5, sessions: 1, audioSec: 600, latSum: 4000, latN: 2, lat: {}, err: {}, ver: { "0.1.0": 1 }, lang: { de: 3, tr: 1 }, ev: {} })),
  },
  costs: [{ day: day(0), usd: 0.5 }, { day: day(6), usd: 1 }, { day: day(7), usd: 2 }, { day: day(40), usd: 9 }],
  liveNow: 1, readersNow: 40, usdToday: 0.5, dailyBudgetUsd: 5, openDays: [],
  guard: { stopped: false, everyDay: true, running: [{ session: "secret-session" }], reports: [{ id: "rep:1", at: 0, reason: "wrong", note: "n", lang: "de", session: "secret-session", mosque: "M", text: ["t"], from: "server" }] },
});

test("telegram: the numbers as text", () => {
  assert.equal(answer("/heute", data()), "1.234 Leser · 1 Khutba\nGerade live: 1 · 40 lesen mit\nBis zum Text: 2,1 s · Fehler: 2\nKosten: 0,50 $ von 5,00 $");
  assert.equal(answer("/woche@open_khutbah_bot", data()), "Seit Montag: 1.300 Leser in 1 Moschee\nWoche davor: 80 Leser\nLetzte 7 Tage: 7 Khutbas · 70 Min. übersetzt\nSprachen: Deutsch, Türkisch\nKosten: 1,50 $");
  assert.equal(answer("Kosten", data()), "Heute: 0,50 $ von 5,00 $\n7 Tage: 1,50 $\n30 Tage: 3,50 $");
  assert.match(answer("/stand", data()), /ist an\.\nOffen: an allen Tagen\nGerade live: 1\nOffene Meldungen: 1$/);
  assert.match(answer("/stand", { ...data(), openai: "credit" }), /ist an\.\n🚨 Das OpenAI-Guthaben ist leer\.\nOffen/);
  assert.match(answer("/start", data()), /\/heute/);
});

test("telegram: only the owner's chat, only with Telegram's secret", async () => {
  const orig = globalThis.fetch, sent: any[] = [];
  globalThis.fetch = (async (_u: string, init: any) => { sent.push(JSON.parse(init.body)); return new Response("{}"); }) as any;
  try {
    const env = { TELEGRAM_BOT_TOKEN: "1:x", TELEGRAM_CHAT_ID: "42" };
    const secret = createHash("sha256").update("telegram-webhook:1:x").digest("hex"); // as in the deploy
    assert.equal(await webhookSecret("1:x"), secret);
    const ask = (id: number, key: string, type = "private") => onTelegram(new Request("https://x/telegram", { method: "POST", headers: { "x-telegram-bot-api-secret-token": key },
      body: JSON.stringify({ message: { text: "/kosten", chat: { id, type } } }) }), env, async () => data());
    assert.equal((await ask(42, "wrong")).status, 401);
    assert.equal((await ask(43, secret)).status, 200);
    assert.equal((await ask(42, secret, "group")).status, 200);
    assert.equal(sent.length, 0);
    assert.equal((await ask(42, secret)).status, 200);
    assert.equal(sent.length, 1);
    assert.equal(sent[0].chat_id, "42");
  } finally { globalThis.fetch = orig; }
});

test("care: numbers and reports, but no way into a khutbah", () => {
  const c = careData(data());
  assert.doesNotMatch(JSON.stringify(c), /secret-session/);
  assert.equal(c.days.length, 30);
  assert.equal(c.days.at(-1).usd, 0.5);
  assert.equal(c.reports[0].text[0], "t");
});
