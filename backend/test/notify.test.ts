import { test } from "node:test";
import assert from "node:assert/strict";
import { notify } from "../src/notify.ts";

function memory() {
  const m = new Map<string, unknown>();
  return { get: async <T>(k: string) => m.get(k) as T | undefined, put: async (k: string, v: unknown) => { m.set(k, v); } };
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
