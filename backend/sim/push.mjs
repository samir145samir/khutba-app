// Notifications of the owner, against the real server code and a pretended
// Apple: who gets one, in which language, how often, and what is forgotten.
//   node sim/push.mjs
import http from "node:http";
import { spawn } from "node:child_process";
import { generateKeyPairSync, verify } from "node:crypto";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8885, AI = 8886, APPLE = 8887, BASE = `http://127.0.0.1:${PORT}`, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
const listen = (port, act) => http.createServer(async (q, s) => { const parts = []; for await (const c of q) parts.push(c); act(q, s, Buffer.concat(parts).toString()); }).listen(port, "127.0.0.1");

let half = false;
listen(AI, (q, s, body) => {
  const { title } = JSON.parse(JSON.parse(body).messages[1].content);
  const out = Object.fromEntries(["en", "tr", "pl", "ar"].map((l) => [l, { title: `${l}: ${title}`, body: half && l === "ar" ? "" : `${l} text` }]));
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(out) } }], usage: { prompt_tokens: 1, completion_tokens: 1 } }));
});

const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
const got = [], proofs = new Set(); let answer = () => [200], now = 0, most = 0;
listen(APPLE, async (q, s, body) => {
  most = Math.max(most, ++now); await sleep(5); now--;
  const token = q.url.split("/").pop(), jwt = q.headers.authorization.replace("bearer ", ""), [h, c, sig] = jwt.split(".");
  proofs.add(jwt);
  check(verify("sha256", Buffer.from(`${h}.${c}`), { key: publicKey, dsaEncoding: "ieee-p1363" }, Buffer.from(sig, "base64url")), "the proof for Apple is wrong");
  check(JSON.parse(Buffer.from(h, "base64url")).kid === "KEY1" && JSON.parse(Buffer.from(c, "base64url")).iss === "TEAM1", "the proof names the wrong key");
  check(q.headers["apns-topic"] === "com.openkhutbah.app" && q.headers["apns-push-type"] === "alert" && Number(q.headers["apns-expiration"]) > Date.now() / 1000, "a header for Apple is missing");
  const [status, reason, timestamp] = answer(token);
  if (status === 200) got.push({ token, id: q.headers["apns-collapse-id"], ...JSON.parse(body).aps.alert });
  s.statusCode = status; s.end(reason ? JSON.stringify({ reason, timestamp }) : "");
});

const dir = mkdtempSync(join(tmpdir(), "khutba-push-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ OPEN_ALWAYS: "1", ADMIN_KEY: "test-key", TRANSLATE_API_KEY: "x", STT_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`,
  APNS_URL: `http://127.0.0.1:${APPLE}`, APNS_KEY: privateKey.export({ type: "pkcs8", format: "pem" }).replace(/\n/g, ""), APNS_KEY_ID: "KEY1", APPLE_TEAM_ID: "TEAM1", PUSH_RETRY_MS: "300" }).map(([k, v]) => `${k}="${v}"`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9341", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

const post = async (path, body, headers = {}) => { const r = await fetch(BASE + path, { method: "POST", headers, body: JSON.stringify(body) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
const owner = (path, body) => post(`/v1/admin/${path}`, body, { "x-admin-key": "test-key" });
const state = async () => (await (await fetch(`${BASE}/v1/admin`, { headers: { "x-admin-key": "test-key" } })).json()).push;
const token = (n) => n.toString(16).padStart(64, "0"), phone = (n, more = {}) => post("/v1/push/on", { token: token(n), lang: "de", build: 44, model: true, ...more });
const draft = () => owner("push-draft", { title: " Bitte jetzt   aktualisieren ", body: "Dann das Modell laden." });
const finished = async () => { for (let i = 0; i < 100; i++) { const s = await state(); if (s.last?.done) return s; await sleep(100); } errors.push("the sending does not end"); return state(); };
const send = async (to) => { got.length = 0; const r = await owner("push-send", { id: (await draft()).id, to }); return r.status === 200 ? finished() : r; };
try {
  for (const p of ["push-draft", "push-link", "push-test", "push-send"]) check((await post(`/v1/admin/${p}`, { to: "all" })).status === 401, `a stranger can use ${p}`);
  await owner("release", { build: 44 });

  // Phones come, change and go.
  check((await phone(1, { token: "../../x" })).status === 400 && (await phone(1, { build: "x" })).status === 400, "a wrong phone is taken");
  await phone(1); await phone(1, { lang: "xx", build: 43 });
  await phone(2, { lang: "tr", model: false }); await phone(3, { lang: "ar", build: 43, model: null });
  let s = await state();
  check(s.ready && !s.own && JSON.stringify(s.counts) === '{"old":2,"model":1,"all":3}', `counts: ${JSON.stringify(s)}`);
  await phone(4, { old: token(3), build: 43, lang: "ar" });
  check((await state()).counts.all === 3, "a phone with a new address counts twice");
  await post("/v1/push/off", { token: token(2) });
  check((await state()).counts.all === 2, "a phone that is switched off stays");
  await phone(2, { lang: "tr", model: false });
  check(!JSON.stringify(await state()).includes(token(1)), "the dashboard shows an address");

  // The text: all languages or none, and what was seen is what is sent.
  check((await owner("push-draft", { title: "", body: "x" })).status === 400 && (await owner("push-draft", { title: "x", body: "a".repeat(201) })).status === 400, "a wrong text is taken");
  half = true; check((await draft()).status === 502, "a message with a language missing is taken"); half = false;
  let d = await draft();
  check(d.texts.de.title === "Bitte jetzt aktualisieren" && Object.keys(d.texts).length === 5, `draft: ${JSON.stringify(d)}`);

  // The owner's own phone.
  check((await owner("push-test", { id: d.id })).error === "no phone", "a test goes to somebody");
  const link = new URL((await owner("push-link")).url).searchParams.get("link");
  check((await phone(1, { build: 43, link: "wrong" })).linked === false && (await phone(1, { build: 43, link })).linked === true, "the own phone cannot be connected");
  check((await phone(2, { lang: "tr", model: false, link })).linked === false, "a link works twice");
  check((await owner("push-test", { id: d.id })).ok && got.length === 1 && got[0].token === token(1), `test: ${JSON.stringify(got)}`);
  check((await state()).last === null, "a test counts as sent");

  // Sending.
  check((await owner("push-send", { id: "old", to: "all" })).error === "old draft" && (await owner("push-send", { id: d.id, to: "some" })).status === 400, "a wrong order is taken");
  got.length = 0;
  const twice = await Promise.all([owner("push-send", { id: d.id, to: "old" }), owner("push-send", { id: d.id, to: "old" })]);
  check(twice.filter((r) => r.status === 200).length === 1, "pressed twice, sent twice");
  s = await finished();
  check(s.last.ok === 2 && got.length === 2 && got.find((g) => g.token === token(1)).title === "Bitte jetzt aktualisieren" && got.find((g) => g.token === token(4)).title.startsWith("ar"), `old versions: ${JSON.stringify([s.last, got])}`);
  s = await send("model"); check(got.length === 1 && got[0].token === token(2) && got[0].title.startsWith("tr"), `without the model: ${JSON.stringify(got)}`);

  // 200 phones in batches; some are gone, some answer only at the third try.
  for (let i = 100; i < 300; i += 20) await Promise.all(Array.from({ length: 20 }, (_, k) => phone(i + k)));
  const tries = {};
  answer = (t) => { const n = parseInt(t, 16); if (n >= 100 && n < 110) return [410, "Unregistered", Date.now()]; if (n >= 110 && n < 120) return [410, "Unregistered", 1000];
    if (n >= 120 && n < 130) return (tries[t] = (tries[t] ?? 0) + 1) < 3 ? [503, "ServiceUnavailable"] : [200]; if (n === 130) return [500]; return [200]; };
  s = await send("all");
  const seen = got.map((g) => g.token);
  check(new Set(seen).size === seen.length, "a phone gets two");
  check(s.last.ok === 182 && s.last.gone === 10 && s.last.failed === 11 && s.last.waiting === 0, `many: ${JSON.stringify(s.last)}`);
  check(s.counts.all === 193, `${s.counts.all} phones left instead of 193`);
  check(most <= 6, `${most} at once`);
  check(proofs.size === 1, `${proofs.size} proofs for Apple instead of one`);

  // Apple refuses our key: stop at once and forget nobody.
  let asked = 0; answer = () => { asked++; return [403, "InvalidProviderToken"]; };
  s = await send("all");
  check(s.last.error === "InvalidProviderToken" && asked <= 6 && s.counts.all === 193, `refused key: ${asked} ${JSON.stringify(s)}`);
  // Everybody "bad": the server is set up wrongly, so nobody is forgotten.
  answer = () => [400, "BadDeviceToken"];
  s = await send("all"); check(s.counts.all === 193 && s.last.failed === 193, `all bad: ${JSON.stringify(s)}`);
  // A new version: everyone is old now.
  await owner("release", { build: 45 }); check((await state()).counts.old === 193, "after a new version");
  check((await fetch(`${BASE}/admin`)).ok, "the dashboard is gone");
} catch (e) { errors.push(String(e.stack ?? e)); }
if (process.env.KEEP) { console.log(errors, BASE); await sleep(1e8); }
try { process.kill(-server.pid); } catch { /* gone */ }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: notifications of the owner");
process.exit(errors.length ? 1 : 0);
