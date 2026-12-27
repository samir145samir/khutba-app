import { test } from "node:test";
import assert from "node:assert/strict";
import { notify, sendHeld } from "../src/notify.ts";

function memory() {
  const m = new Map<string, unknown>();
  return { get: async <T>(k: string) => m.get(k) as T | undefined, put: async (k: string, v: unknown) => { if (v === undefined) throw new TypeError("put() called with undefined value."); m.set(k, v); } };
}

test("notify: sends once per cooldown, nothing without a topic", async () => {
  const orig = globalThis.fetch;
  const sent: any[] = [];
  globalThis.fetch = (async (_u: string, init: any) => { sent.push(JSON.parse(init.body)); return new Response("{}"); }) as any;
  try {
    const st = memory();
    const n = { key: "x", title: "Fehler", message: "3 Fehler", priority: 5 as const, cooldownMin: 30 };
    assert.equal(await notify({} as any, st, n), false);              // no topic: off
    assert.equal(await notify({ NTFY_TOPIC: "t" } as any, st, n), true);
    assert.equal(await notify({ NTFY_TOPIC: "t" } as any, st, n), false); // cooldown
    assert.equal(sent.length, 1);
    assert.equal(sent[0].topic, "t");
    assert.equal(sent[0].priority, 5);
    assert.equal(sent[0].title, "Fehler");
  } finally { globalThis.fetch = orig; }
});

test("notify: Telegram finds the owner's chat once and sends with a button", async () => {
  const orig = globalThis.fetch;
  const calls: string[] = [];
  let sent: any;
  globalThis.fetch = (async (u: string, init: any) => {
    calls.push(u.split("/").pop()!);
    if (u.endsWith("getUpdates")) return new Response(JSON.stringify({ result: [{ message: { chat: { id: 42, type: "private" } } }] }));
    sent = JSON.parse(init.body);
    return new Response("{}");
  }) as any;
  try {
    const st = memory();
    const env = { TELEGRAM_BOT_TOKEN: "x" } as any;
    assert.equal(await notify(env, st, { key: "a", title: "T <1>", message: "m", priority: 5, cooldownMin: 0, click: "https://openkhutbah.com/admin" }), true);
    assert.equal(sent.chat_id, "42");
    assert.match(sent.text, /<b>T &lt;1&gt;<\/b>/);
    assert.equal(sent.reply_markup.inline_keyboard[0][0].url, "https://openkhutbah.com/admin");
    await notify(env, st, { key: "b", title: "T", message: "m", priority: 5, cooldownMin: 0 });
    assert.deepEqual(calls, ["getUpdates", "sendMessage", "sendMessage"]);
  } finally { globalThis.fetch = orig; }
});

test("notify: once ever is sent once, and a failed message is not swallowed", async () => {
  const orig = globalThis.fetch;
  let ok = true, calls = 0;
  globalThis.fetch = (async () => { calls++; return new Response("{}", { status: ok ? 200 : 500 }); }) as any;
  try {
    const st = memory(), env = { NTFY_TOPIC: "t" } as any;
    const n = { key: "budget", title: "T", message: "m", priority: 5 as const, cooldownMin: Infinity };
    assert.equal(await notify(env, st, n), true);
    assert.equal(await notify(env, st, n), false);
    ok = false;
    const f = { ...n, key: "failed" };
    assert.equal(await notify(env, st, f), false);
    ok = true;
    assert.equal(await notify(env, st, f), false);          // not again at once ...
    await st.put("nt:failed:tried", Date.now() - 3 * 60_000);
    assert.equal(await notify(env, st, f), true);           // ... but soon
    assert.equal(calls, 3);
  } finally { globalThis.fetch = orig; }
});

test("notify: what is not urgent waits at night and comes as one message in the morning", async () => {
  const orig = globalThis.fetch, now = Date.now;
  const sent: any[] = [];
  let up = true;
  globalThis.fetch = (async (_u: string, init: any) => { if (up) sent.push(JSON.parse(init.body)); return new Response("{}", { status: up ? 200 : 500 }); }) as any;
  const at = (t: string) => { Date.now = () => Date.parse(t); };
  try {
    const st = memory(), env = { NTFY_TOPIC: "t" } as any;
    at("2026-12-27T23:30:00Z"); // 00:30 in Berlin
    await notify(env, st, { key: "a", title: "Neue Moschee", message: "Köln" });
    await notify(env, st, { key: "a", title: "Neue Moschee", message: "Köln" });   // cooldown
    await notify(env, st, { key: "b", title: "Langsam", message: "3×", priority: 4 });
    assert.equal(sent.length, 0);
    assert.equal(await notify(env, st, { key: "c", title: "Störung", message: "x", priority: 5 }), true);
    await sendHeld(env, st);
    assert.equal(sent.length, 1);                            // still night
    at("2026-12-28T06:00:00Z"); // 07:00
    up = false; await sendHeld(env, st); up = true;          // not delivered: kept
    await sendHeld(env, st); await sendHeld(env, st);
    assert.equal(sent.length, 2);
    assert.equal(sent[1].title, "Heute Nacht");
    assert.equal(sent[1].message, "• Neue Moschee: Köln\n• Langsam: 3×");
  } finally { globalThis.fetch = orig; Date.now = now; }
});
