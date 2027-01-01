import { test } from "node:test";
import assert from "node:assert/strict";
import { accountCosts, amountIn, askOpenAI, creditLeft, creditText, levelOf, refusedFor, type Credit } from "../src/credit.ts";

const c = (usd: number, o: Partial<Credit> = {}): Credit => ({ usd, at: 1, day: "2026-12-31", app0: 0.1, org0: null, ...o });
const faked = async (answer: (u: string, i: any) => Response, job: () => Promise<void>) => {
  const orig = globalThis.fetch; globalThis.fetch = (async (u: string, i: any) => answer(u, i)) as any;
  try { await job(); } finally { globalThis.fetch = orig; }
};

test("credit: what is left, and the levels", () => {
  assert.equal(creditLeft(c(20), 1.1, null), 19);
  assert.equal(creditLeft(c(20, { org0: 3 }), 1.1, 10), 13);     // tests on the same account count
  assert.equal(creditLeft(c(20, { org0: 3 }), 6.1, 4), 14);      // OpenAI's list is late
  assert.equal(creditLeft(c(20), 1.1, 50), 19);                  // the key came later: no start value
  assert.equal(creditLeft(c(20), 0, null), 20);
  assert.deepEqual([20, 5, 4.99, 2, 1.99, -1].map((l) => levelOf(c(20), l)), [null, null, 5, 5, 2, 2]);
  assert.equal(levelOf(c(4), 3.9), null);                        // told 4: no warning at once
  assert.equal(levelOf(c(4), 1), 2);
});

test("credit: amounts from the chat", () => {
  assert.deepEqual(["/guthaben 20", "guthaben 20,5 $", "/guthaben@open_khutbah_bot 7.25", "/guthaben", "/guthaben viel", "/guthaben 0"].map(amountIn), [20, 20.5, 7.25, null, null, 0]);
  assert.match(creditText(null, null, null, false), /weiß ich noch nicht/);
  assert.match(creditText(c(20), 12.5, null, false), /12,50 \$ von 20,00 \$[^]*nur die App/);
  assert.match(creditText(c(20), -1, "credit", true), /leer[^]*0,00 \$[^]*alles auf dem Konto/);
});

test("credit: only a refusal for money means empty", async () => {
  assert.deepEqual(["429 insufficient_quota", "429 credit_balance_exhausted", "429 organization_spend_limit_exceeded", "429 organization_usage_limit_exceeded", "429 rate_limit_exceeded", "timeout", undefined].map(refusedFor),
    ["credit", "credit", "limit", "limit", null, null, null]);
  const ask = () => askOpenAI("https://api.openai.com/v1", "k", "m", "none");
  await faked(() => new Response("{}"), async () => assert.equal(await ask(), "no"));
  await faked(() => new Response('{"error":{"code":"insufficient_quota"}}', { status: 429 }), async () => assert.equal(await ask(), "credit"));
  await faked(() => new Response('{"error":{"code":"rate_limit_exceeded","type":"requests"}}', { status: 429 }), async () => assert.equal(await ask(), null));
  await faked(() => new Response("down", { status: 500 }), async () => assert.equal(await ask(), null));
  await faked(() => { throw new Error("net"); }, async () => assert.equal(await ask(), null));
});

test("credit: costs of the account over several pages", async () => {
  const seen: string[] = [], bucket = (...v: number[]) => ({ results: v.map((value) => ({ amount: { value, currency: "usd" } })) });
  await faked((u) => { seen.push(u); return new Response(JSON.stringify(seen.length === 1 ? { data: [bucket(1, 0.5), bucket()], has_more: true, next_page: "p 2" } : { data: [bucket(2)], has_more: false })); }, async () => {
    assert.equal(await accountCosts("k", "2026-12-31"), 3.5);
  });
  assert.match(seen[0], /start_time=1798675200&/);
  assert.match(seen[1], /page=p%202$/);
  assert.equal(await accountCosts(undefined, "2026-12-31"), null);
  await faked(() => new Response("{}", { status: 403 }), async () => assert.equal(await accountCosts("k", "2026-12-31"), null));
});
