/**
 * Read the live khutbah in a browser (any phone, Android included) and a big
 * screen view for a TV in the mosque. Both are one HTML page each, served by
 * the worker, talking to the same live session WebSocket as the app.
 */

const LANGS: [string, string][] = [
  ["en", "English"], ["de", "Deutsch"], ["tr", "Türkçe"], ["fa", "دری / فارسی"], ["ps", "پښتو"], ["ur", "اردو"],
  ["ar", "العربية"], ["bs", "Bosanski"], ["sq", "Shqip"], ["ku", "Kurdî"], ["nl", "Nederlands"], ["fr", "Français"],
  ["es", "Español"], ["it", "Italiano"], ["ru", "Русский"], ["uz", "Oʻzbekcha"], ["az", "Azərbaycanca"],
  ["id", "Bahasa Indonesia"], ["ms", "Bahasa Melayu"], ["bn", "বাংলা"], ["hi", "हिन्दी"], ["ta", "தமிழ்"],
  ["so", "Soomaali"], ["sw", "Kiswahili"], ["ha", "Hausa"], ["zh", "中文"],
];

export function shortCode(sessionId: string): string {
  return sessionId.replace(/-/g, "").slice(0, 6).toUpperCase();
}

export function livePage(sessionId: string, mode: "reader" | "tv"): Response {
  const html = `<!DOCTYPE html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Open Khutbah${mode === "tv" ? " · TV" : ""}</title>
<style>
  :root { --bg:#F4EEE3; --card:#fff; --qcard:#FBF5E8; --text:#1E2430; --sec:#6B6458; --gold:#A9782C; --line:#E6DCCB; --live:#C2402F; }
  @media (prefers-color-scheme: dark) { :root { --bg:#0C1726; --card:#14243A; --qcard:#1A2A40; --text:#F1ECE2; --sec:#9AA6B8; --gold:#D8AE5A; --line:#22344E; --live:#E2604E; } }
  body.tv { --bg:#0C1726; --card:#14243A; --qcard:#1A2A40; --text:#F1ECE2; --sec:#9AA6B8; --gold:#D8AE5A; --line:#22344E; }
  * { box-sizing:border-box; }
  body { margin:0; background:var(--bg); color:var(--text); font:17px/1.5 -apple-system, system-ui, "Segoe UI", Roboto, sans-serif; }
  header { position:sticky; top:0; background:var(--bg); border-bottom:1px solid var(--line); padding:12px 16px; display:flex; align-items:center; gap:10px; z-index:2; }
  header h1 { font:600 18px Georgia, serif; margin:0; flex:1; }
  .dot { width:10px; height:10px; border-radius:50%; background:var(--sec); }
  .dot.live { background:var(--live); animation:pulse 1.2s infinite; }
  @keyframes pulse { 50% { opacity:.35 } }
  select { font:inherit; font-size:15px; padding:6px 8px; border-radius:10px; border:1px solid var(--line); background:var(--card); color:var(--text); }
  main { max-width:760px; margin:0 auto; padding:14px 16px 120px; }
  .seg { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:14px 16px; margin:0 0 12px; }
  .seg.q { background:var(--qcard); border-color:var(--gold); }
  .tag { color:var(--gold); font-weight:600; font-size:13px; margin-bottom:6px; }
  .tr { font-size:1.1em; }
  .or { color:var(--sec); font-size:.92em; margin-top:6px; }
  .pending { color:var(--sec); font-style:italic; padding:4px 6px; }
  .empty { text-align:center; color:var(--sec); margin-top:80px; }
  .status { font-size:13px; color:var(--sec); }
  /* TV */
  body.tv { overflow:hidden; }
  body.tv header { padding:2vh 3vw; }
  body.tv header h1 { font-size:3vh; }
  body.tv .status { font-size:2.2vh; }
  body.tv main { max-width:none; padding:2vh 3vw; height:calc(100vh - 9vh); overflow:hidden; display:flex; flex-direction:column; justify-content:flex-end; }
  body.tv .seg { font-size:4.2vh; line-height:1.35; padding:2vh 2.5vw; border-radius:2vh; }
  body.tv .or { font-size:2.6vh; }
  body.tv .tag { font-size:2.2vh; }
  body.tv .pending { font-size:2.6vh; }
  #join { display:none; }
  body.tv #join { display:flex; position:fixed; right:3vw; top:11vh; background:#fff; color:#1E2430; border-radius:2vh; padding:1.5vh; gap:1.5vh; align-items:center; box-shadow:0 1vh 4vh rgba(0,0,0,.4); }
  #join .txt { font-size:2vh; max-width:20vw; }
  #join b { font-size:2.2vh; word-break:break-all; }
  /* Landscape TV: the join box gets its own column, text never runs under it. */
  @media (orientation: landscape) { body.tv main { padding-right:33vw; } }
  /* Portrait screens: join box sits above the text instead of on top of it. */
  @media (orientation: portrait) {
    body.tv #join { position:static; margin:1.5vh 3vw 0; }
    body.tv main { height:calc(100vh - 30vh); }
    #join .txt { max-width:none; }
  }
</style>
</head>
<body class="${mode === "tv" ? "tv" : ""}">
<header>
  <span id="dot" class="dot"></span>
  <h1>Open Khutbah</h1>
  <span id="status" class="status">Connecting…</span>
  <select id="lang" aria-label="Language"></select>
</header>
<div id="join"><div id="qr"></div><div class="txt">Read on your phone in your language<br><b id="code"></b></div></div>
<div id="notice" hidden style="padding:12px 18px;text-align:center;font-weight:600"></div>
<main id="list"><p class="empty" id="empty">The translation appears here as soon as the khutbah is being recorded.</p></main>
<script src="https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js"></script>
<script>
const SID = ${JSON.stringify(sessionId)};
const MODE = ${JSON.stringify(mode)};
const LANGS = ${JSON.stringify(LANGS)};
const RTL = new Set(["ar","fa","ps","ur"]);
const params = new URLSearchParams(location.search);
const saved = (() => { try { return localStorage.getItem("kl-lang"); } catch { return null; } })();
const nav = (navigator.language || "en").slice(0, 2);
let lang = params.get("lang") || saved || (LANGS.some(l => l[0] === nav) ? nav : "en");
const device = (() => { try { let d = localStorage.getItem("kl-device"); if (!d) { d = "web-" + crypto.randomUUID(); localStorage.setItem("kl-device", d); } return d; } catch { return "web-" + Math.random().toString(36).slice(2, 10); } })();
const list = document.getElementById("list"), sel = document.getElementById("lang");
for (const [c, n] of LANGS) { const o = document.createElement("option"); o.value = c; o.textContent = n; sel.appendChild(o); }
sel.value = lang;
let ws, pendingEl, retry = 1000;

const isArabicScript = t => /[\\u0600-\\u06FF]/.test(t);
function card(s) {
  const d = document.createElement("div");
  d.className = "seg" + (s.isQuran ? " q" : "");
  if (s.isQuran) { const t = document.createElement("div"); t.className = "tag"; t.textContent = "Quran · AI translation"; d.appendChild(t); }
  const tr = document.createElement("div"); tr.className = "tr"; tr.textContent = s.english;
  tr.dir = RTL.has(lang) ? "rtl" : "ltr"; d.appendChild(tr);
  if (s.arabic) { const or = document.createElement("div"); or.className = "or"; or.textContent = s.arabic; or.dir = isArabicScript(s.arabic) ? "rtl" : "ltr"; d.appendChild(or); }
  return d;
}
function setPending(t) {
  if (!pendingEl) { pendingEl = document.createElement("div"); pendingEl.className = "pending"; }
  pendingEl.textContent = t ? "… " + t : "";
  pendingEl.dir = isArabicScript(t) ? "rtl" : "ltr";
  list.appendChild(pendingEl);
}
function add(segs) {
  document.getElementById("empty")?.remove();
  for (const s of segs) list.insertBefore(card(s), pendingEl && pendingEl.parentNode ? pendingEl : null);
  if (MODE === "tv") { while (list.children.length > 8) list.removeChild(list.firstChild); }
  else window.scrollTo({ top: document.body.scrollHeight, behavior: "smooth" });
}
let limit = false;
function connect() {
  const u = new URL("/v1/session/" + SID + "/ws", location.href);
  u.protocol = location.protocol === "https:" ? "wss:" : "ws:";
  u.search = new URLSearchParams({ device, canHost: "0", lang, ch: MODE === "tv" ? "tv" : "web" }).toString();
  ws = new WebSocket(u);
  ws.onopen = () => { retry = 1000; document.getElementById("status").textContent = "Connected"; };
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.type === "backlog") { list.innerHTML = ""; pendingEl = null; if (m.segments.length) add(m.segments); else list.innerHTML = '<p class="empty" id="empty">The translation appears here as soon as the khutbah is being recorded.</p>'; setPending(m.pending || ""); }
    if (m.type === "notice") { limit = true; const n = document.getElementById("notice"); n.textContent = m.text || ""; n.hidden = false; }
    if (m.type === "segments") { if (limit) { limit = false; document.getElementById("notice").hidden = true; } add(m.segments); document.getElementById("dot").classList.add("live"); }
    if (m.type === "pending") { setPending(m.arabic || ""); if (m.arabic) document.getElementById("dot").classList.add("live"); }
    if (m.type === "stats") document.getElementById("status").textContent = m.listeners + " reading";
    if (m.type === "sound") { const n = document.getElementById("notice"); n.textContent = m.text || ""; n.hidden = !!m.ok; }
    if (m.type === "reset") { list.innerHTML = ""; pendingEl = null; }
  };
  ws.onclose = () => { document.getElementById("status").textContent = "Reconnecting…"; document.getElementById("dot").classList.remove("live"); setTimeout(connect, retry); retry = Math.min(retry * 2, 15000); };
}
sel.onchange = () => {
  lang = sel.value;
  try { localStorage.setItem("kl-lang", lang); } catch {}
  if (ws && ws.readyState === 1) ws.send(JSON.stringify({ type: "lang", value: lang }));
};
if (MODE === "tv") {
  const code = ${JSON.stringify(shortCode(sessionId))};
  const url = location.origin + "/j/" + code;
  document.getElementById("code").textContent = location.host + "/j/" + code;
  try { new QRCode(document.getElementById("qr"), { text: url, width: Math.round(innerHeight * 0.16), height: Math.round(innerHeight * 0.16) }); } catch {}
}
connect();
</script>
</body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}
