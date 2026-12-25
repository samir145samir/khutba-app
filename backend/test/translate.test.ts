import { test } from "node:test";
import assert from "node:assert/strict";
import { translate, systemPrompt } from "../src/providers.ts";

const reply = (o: unknown) => new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }] }));
const env = { TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: "http://ai", HEDGE_MS: 30 } as any;
const req = { pending: "وكل يوم نعيش فيه صفقة تبيع فيها.", context: [], target: "en", flush: false };
const segment = { arabic: "ا", english: "a", isQuran: false };
async function withAI<T>(answer: (n: number, body: any, signal: AbortSignal) => Promise<Response>, job: () => Promise<T>): Promise<[T, number]> {
  const real = globalThis.fetch; let n = 0;
  globalThis.fetch = ((_: string, i: any) => answer(++n, JSON.parse(i.body), i.signal)) as any;
  try { return [await job(), n]; } finally { globalThis.fetch = real; }
}
const never = (s: AbortSignal) => new Promise<Response>((_, no) => s.addEventListener("abort", () => no(new Error("stopped"))));

test("the full stop at a cut is not shown to the AI, at the end it stays", async () => {
  const seen: string[] = [], ai = async (_: number, b: any) => { seen.push(JSON.parse(b.messages[1].content).pending); return reply({ segments: [segment], remainder: "" }); };
  await withAI(ai, () => translate(env, req)); await withAI(ai, () => translate(env, { ...req, flush: true })); await withAI(ai, () => translate(env, { ...req, pending: "هل بدأت؟" }));
  assert.deepEqual(seen, ["وكل يوم نعيش فيه صفقة تبيع فيها", req.pending, "هل بدأت؟"]);
});
test("a hanging request is overtaken by a second one, a quick one is alone", async () => {
  const [r, n] = await withAI(async (k, _, s) => k === 1 ? never(s) : reply({ segments: [segment], remainder: "" }), () => translate(env, req));
  assert.equal(r.segments.length, 1); assert.equal(n, 2);
  assert.equal((await withAI(async () => reply({ segments: [segment], remainder: "" }), () => translate(env, req)))[1], 1);
});
test("an error comes back at once and without a second request", async () => {
  await withAI(async () => new Response("no", { status: 500 }), () => assert.rejects(translate(env, req), /chat 500/));
});
test("a late first answer still counts when the second fails", async () => {
  const [r] = await withAI(async (k) => { if (k === 2) return new Response("no", { status: 500 }); await new Promise((x) => setTimeout(x, 80)); return reply({ segments: [segment], remainder: "" }); }, () => translate(env, req));
  assert.equal(r.segments.length, 1);
});
test("the second language only when asked for", async () => {
  const ai = async () => reply({ segments: [{ ...segment, other: "der" }], remainder: "" });
  assert.equal((await withAI(ai, () => translate(env, { ...req, also: "de" })))[0].segments[0].other, "der");
  assert.equal((await withAI(ai, () => translate(env, req)))[0].segments[0].other, undefined);
  assert.ok(!systemPrompt("en").includes('"other"')); assert.ok(systemPrompt("en", "ar", "de").includes("natural German"));
});
