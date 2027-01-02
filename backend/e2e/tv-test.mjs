// The app in the iPhone simulator and the page on the TV, connected for real:
// real server code, a real browser as the TV, the app operated like a person
// does (App/UITests/TVLinkTests.swift). Only the AI is fake.
//
//   node tv-test.mjs <simulator UDID> <derived data path> <sound file>
//       after "xcodebuild build-for-testing" into that path
//   node tv-test.mjs selftest      a script plays the app
//
// Needs playwright-core or playwright, and Chrome.
import http from "node:http";
import path from "node:path";
import { spawn, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, openSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";

const PORT = 8893, CONTROL = 8894, AI = 8788;   // 8788: mock-provider.mjs
const SERVER = `http://127.0.0.1:${PORT}`, TV = `http://127.0.0.1:${CONTROL}`;
const here = path.dirname(fileURLToPath(import.meta.url)), root = path.join(here, "../..");
const tmp = mkdtempSync(path.join(tmpdir(), "khutba-tv-")), pictures = path.join(process.cwd(), "tv-pictures");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const require = createRequire(import.meta.url);
const { chromium } = (() => { try { return require("playwright-core"); } catch { return require("playwright"); } })();
mkdirSync(pictures, { recursive: true });

const vars = path.join(tmp, "vars"), children = [];
writeFileSync(vars, `STT_API_KEY=x\nTRANSLATE_API_KEY=x\nSTT_BASE_URL=http://127.0.0.1:${AI}\nTRANSLATE_BASE_URL=http://127.0.0.1:${AI}\nDAILY_BUDGET_USD=100000\n`);
const log = path.join(tmp, "server.log"), out = openSync(log, "a");
const start = (cmd, args) => children.push(spawn(cmd, args, { cwd: path.join(here, ".."), stdio: ["ignore", out, out], detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } }));
const stop = () => { for (const p of children) try { process.kill(-p.pid); } catch { /* gone */ } };
start("node", ["e2e/mock-provider.mjs"]);
start("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9341", "--ip", "127.0.0.1", "--env-file", vars, "--persist-to", tmp, "--log-level", "error"]);
const healthy = async () => { try { return (await fetch(`${SERVER}/health`, { signal: AbortSignal.timeout(4000) })).ok; } catch { return false; } };
for (let i = 0; !(await healthy()); i++) { if (i > 90) { stop(); console.log("FAILED: the server did not start"); process.exit(1); } await sleep(1000); }

// MARK: The person in front of the TV

const browser = await chromium.launch(process.env.CHROME ? { executablePath: process.env.CHROME } : process.platform === "darwin" ? { channel: "chrome" } : {});
const page = await (await browser.newContext({ viewport: { width: 1280, height: 720 }, locale: "de-DE" })).newPage();
page.on("pageerror", (e) => console.log(`page: ${e.message}`));
const read = (id) => page.evaluate((x) => document.getElementById(x).textContent.trim(), id);
const until = async (what, seconds, get) => {
  for (const end = Date.now() + seconds * 1000; Date.now() < end; await sleep(300)) { const x = await get(); if (x) return x; }
  await page.screenshot({ path: path.join(pictures, "tv-failed.png") });
  throw new Error(`${what}: not after ${seconds} s, the TV says "${await read("status")}"`);
};
const does = {
  /** Types the address in. The code must come without touching anything. */
  open: async (q) => {
    await page.goto(`http://${q.get("address")}`);
    const code = await until("code", 20, async () => /^\d{6}$/.test(await read("pcode")) && read("pcode"));
    await page.screenshot({ path: path.join(pictures, "tv-1-code.png") });
    return code;
  },
  joined: async () => {
    await until("connected", 20, () => page.evaluate(() => document.body.classList.contains("joined")));
    await page.screenshot({ path: path.join(pictures, "tv-2-connected.png") });
    return read("ph");
  },
  /** A phone has chosen a second language: nobody touches the TV. */
  two: async () => {
    await until("two languages", 30, () => page.evaluate(() => document.body.classList.contains("two")));
    await page.screenshot({ path: path.join(pictures, "tv-3-two.png") });
    return page.evaluate(() => localStorage.getItem("kl-lang-tv") + "+" + localStorage.getItem("kl-second-tv"));
  },
  /** One step smaller, on the TV itself. */
  smaller: async () => {
    await sleep(5000);   // a size from the phone arrives first
    await page.click("#setbtn"); await page.click("#dless");
    await page.screenshot({ path: path.join(pictures, "tv-4-settings.png") });
    await page.click("#ddone"); await sleep(1500);
    return page.evaluate(() => localStorage.getItem("kl-size2-tv"));
  },
  /** The first sentence of the khutbah, on the normal page again. */
  text: async () => {
    const text = await until("text", 120, async () => (await page.evaluate(() => !document.body.classList.contains("pairing"))) && read("list"));
    await sleep(1000);
    await page.screenshot({ path: path.join(pictures, "tv-5-text.png") });
    return text;
  },
  /** The khutbah goes on for more than a minute: the server answers all the time and the TV stays live. */
  stays: async () => {
    const begin = Date.now();
    for (let missed = 0; Date.now() - begin < 75000; await sleep(5000)) {
      const up = await healthy(), says = await read("status");
      missed = up && says === "Live" ? 0 : missed + 1;
      if (missed) console.log(`after ${Math.round((Date.now() - begin) / 1000)} s: the server ${up ? "answers" : "does not answer"}, the TV says "${says}"`);
      if (missed > 2) throw new Error(up ? `the TV says "${says}"` : "the server does not answer any more");
    }
    return "75 s";
  },
};
const seen = {};
http.createServer(async (q, s) => {
  const url = new URL(q.url, TV), what = url.pathname.slice(1);
  try {
    seen[what] = await does[what](url.searchParams);
    console.log(`TV, ${what}: ${seen[what].slice(0, 100)}`);
    s.end(seen[what]);
  } catch (e) { console.log(`TV, ${what}: ${e.message}`); s.statusCode = 500; s.end(e.message); }
}).listen(CONTROL, "127.0.0.1");

// MARK: The phone

async function selftest() {
  const id = "phone-selftest-0123456789", at = { lat: 52.5208, lon: 13.4095 };
  const post = async (p, body) => (await fetch(SERVER + p, { method: "POST", headers: { "x-device-id": id }, body: JSON.stringify(body) })).json();
  const tv = async (what) => { const r = await fetch(`${TV}/${what}`); if (!r.ok) throw new Error(await r.text()); return r.text(); };
  const { code } = await post("/v1/screen", { ...at, pair: true });
  const digits = await tv(`open?address=127.0.0.1:${PORT}/tv/${code}`);
  if (!(await post("/v1/tv/pair", { code: digits })).ok) throw new Error("the code does not work");
  if ((await tv("joined")) !== "Handy verbunden") throw new Error("the TV does not say that it is connected");
  const look = async (l) => (await post("/v1/tv/look", l ? { look: l } : {})).look;
  const now = await until("look", 20, async () => look());
  await look({ ...now, second: "en" });
  if ((await tv("two")) !== "de+en") throw new Error("the TV does not take the languages from the phone");
  const size = await tv("smaller");
  if (!(Number(size) < 4.5) || (await look()).two !== Number(size)) throw new Error(`the phone does not see the size set on the TV: ${size}`);
  const { session } = await post("/v1/locate", { ...at, create: true });
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/v1/session/${session}/ws?device=${id}&canHost=1&lang=de&src=ar`);
  await new Promise((ok) => (ws.onopen = ok)); await sleep(300);
  await post(`/v1/session/${session}/text`, { text: "أما بعد فاتقوا الله عباد الله.", sec: 9, poor: false });
  await tv("text");
  await tv("stays");
  ws.close();
}

let ok = false;
const [udid, build, sound] = process.argv.slice(2);
try {
  if (udid === "selftest") { await selftest(); ok = true; }
  else {
    const p = spawn("xcodebuild", ["test-without-building", "-project", "KhutbaLive.xcodeproj", "-scheme", "KhutbaLive", "-configuration", "Debug",
      "-only-testing:KhutbaLiveUITests/TVLinkTests", "-destination", `id=${udid}`, "-derivedDataPath", path.resolve(build), "-resultBundlePath", path.join(tmp, "out.xcresult")],
      { cwd: root, stdio: "inherit", env: { ...process.env, TEST_RUNNER_TV_CONTROL: TV, TEST_RUNNER_TV_SERVER: SERVER, TEST_RUNNER_TV_SOUND: path.resolve(sound) } });
    ok = (await new Promise((r) => p.on("exit", r))) === 0;
    spawnSync("xcrun", ["xcresulttool", "export", "attachments", "--path", path.join(tmp, "out.xcresult"), "--output-path", pictures], { stdio: "inherit" });
  }
  // A skipped test is no passed test.
  for (const what of Object.keys(does)) if (!seen[what]) { ok = false; console.log(`never reached: ${what}`); }
} catch (e) { ok = false; console.log(e.message); }
if (!ok) {
  console.log(`the server ${(await healthy()) ? "answers" : "does not answer"}; its processes: ${children.map((p) => p.exitCode ?? p.signalCode ?? "running").join(", ")}; its last words:`);
  console.log(readFileSync(log, "utf8").slice(-4000));
}
await browser.close();
stop();
console.log(ok ? "OK: the app and the TV are connected and the text arrives" : "FAILED");
process.exit(ok ? 0 : 1);
