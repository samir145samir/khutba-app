/**
 * Statistics pages served by the worker:
 *   /stats      public live numbers (anyone)
 *   /m/<id>     report for one mosque (link from the app)
 *   /admin      the owner's dashboard (password = ADMIN_KEY)
 * All three are plain HTML with a small shared chart helper; data comes from
 * the JSON endpoints, never from the page itself.
 */

const LANG_NAMES: Record<string, string> = {
  en: "English", de: "Deutsch", tr: "Türkçe", fa: "Dari/Farsi", ps: "Pashto", ur: "Urdu", ar: "Arabic", bs: "Bosnian",
  sq: "Albanian", ku: "Kurdish", nl: "Dutch", fr: "French", es: "Spanish", it: "Italian", ru: "Russian", uz: "Uzbek",
  az: "Azerbaijani", id: "Indonesian", ms: "Malay", bn: "Bengali", hi: "Hindi", ta: "Tamil", so: "Somali",
  sw: "Swahili", ha: "Hausa", zh: "Chinese", pl: "Polish", auto: "automatic",
};

const BASE_CSS = `
  :root { --bg:#E8EEEA; --card:#F7FAF8; --text:#13201A; --sec:#4F6157; --line:#CBD6CF; --grid:#DDE6E0; --accent:#0A7A4B; --accent2:#5C6F65; --live:#0A7A4B; }
  @media (prefers-color-scheme: dark) { :root { --bg:#000; --card:#1C1C1E; --text:#F2F2F7; --sec:#A6A6AD; --line:#38383A; --grid:#2C2C2E; --accent:#30D158; --accent2:#98989F; --live:#30D158; } }
  * { box-sizing:border-box; }
  body { margin:0; background:var(--bg); color:var(--text); font:15px/1.45 -apple-system, system-ui, "Segoe UI", Roboto, sans-serif; }
  main { max-width:1080px; margin:0 auto; padding:20px 16px 60px; }
  h1 { font-size:30px; font-weight:700; letter-spacing:-.02em; line-height:1.15; margin:10px 0 4px; }
  h2 { font-size:15px; margin:0 0 10px; }
  .sub { color:var(--sec); margin:0 0 18px; }
  .grid { display:grid; grid-template-columns:repeat(auto-fit, minmax(150px, 1fr)); gap:12px; margin-bottom:12px; }
  .cards { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(320px, 100%), 1fr)); gap:12px; }
  .card { background:var(--card); border-radius:16px; padding:16px; }
  .tile .v { font-size:30px; font-weight:600; line-height:1.1; font-variant-numeric:tabular-nums; }
  .tile .l { color:var(--sec); font-size:13px; margin-top:4px; }
  .note { color:var(--sec); font-size:12.5px; margin-top:8px; }
  .hbar { display:grid; grid-template-columns:minmax(80px, 34%) 1fr auto; align-items:center; gap:8px; font-size:13.5px; margin:5px 0; }
  .hbar .track { height:10px; }
  .hbar .fill { height:10px; background:var(--accent); border-radius:0 4px 4px 0; min-width:2px; }
  .hbar .n { color:var(--sec); font-variant-numeric:tabular-nums; min-width:34px; text-align:right; }
  table { width:100%; border-collapse:collapse; font-size:13.5px; }
  th, td { text-align:left; padding:6px 4px; border-bottom:1px solid var(--line); }
  th { color:var(--sec); font-weight:500; }
  td.num, th.num { text-align:right; font-variant-numeric:tabular-nums; }
  #tip { position:fixed; pointer-events:none; background:var(--text); color:var(--bg); font-size:12.5px; padding:5px 8px; border-radius:6px; opacity:0; transition:opacity .1s; z-index:9; white-space:nowrap; }
  svg text { fill:var(--sec); font-size:11px; }
  .empty { color:var(--sec); font-size:13px; padding:20px 0; text-align:center; }
  footer { color:var(--sec); font-size:12.5px; margin-top:22px; }
  a { color:var(--accent); }
`;

/** Tiny chart helpers shared by all pages (one series each, hover tooltips). */
const CHART_JS = `
const tip = document.createElement("div"); tip.id = "tip"; document.body.appendChild(tip);
function showTip(e, text) { tip.textContent = text; tip.style.opacity = 1; tip.style.left = (e.clientX + 12) + "px"; tip.style.top = (e.clientY - 30) + "px"; }
function hideTip() { tip.style.opacity = 0; }
const fmt = n => { n = Number(n || 0); return n % 1 ? n.toLocaleString(undefined, { maximumFractionDigits: 1 }) : n.toLocaleString(); };
function bars(el, labels, values, opts = {}) {
  el = typeof el === "string" ? document.getElementById(el) : el;
  if (!values.some(v => v > 0)) { el.innerHTML = '<div class="empty">' + (opts.empty || "No data yet") + '</div>'; return; }
  const W = Math.max(260, el.clientWidth || 600), H = opts.height || 170, pl = 38, pb = 22, pt = 8;
  const max = Math.max(...values, 1), nice = Math.pow(10, Math.floor(Math.log10(max)));
  const top = Math.ceil(max / nice) * nice;
  const n = values.length, step = (W - pl) / n, bw = Math.max(2, Math.min(28, step * 0.62));
  let s = '<svg viewBox="0 0 ' + W + ' ' + H + '" width="100%" role="img" aria-label="' + (opts.title || "chart") + '">';
  for (let i = 0; i <= 2; i++) {
    const y = pt + (H - pb - pt) * (1 - i / 2), v = top * i / 2;
    s += '<line x1="' + pl + '" x2="' + W + '" y1="' + y + '" y2="' + y + '" stroke="var(--grid)" stroke-width="1"/>';
    s += '<text x="' + (pl - 6) + '" y="' + (y + 4) + '" text-anchor="end">' + (opts.axis ? opts.axis(v) : fmt(v)) + '</text>';
  }
  const every = Math.ceil(n / Math.max(3, Math.floor(W / 56)));
  values.forEach((v, i) => {
    const h = (H - pb - pt) * v / top, x = pl + i * step + (step - bw) / 2, y = H - pb - h;
    if (h > 0) s += '<path d="M' + x + ',' + (H - pb) + 'V' + (y + Math.min(4, h)) + 'q0,-' + Math.min(4, h) + ' ' + Math.min(4, bw / 2) + ',-' + Math.min(4, h) + 'H' + (x + bw - Math.min(4, bw / 2)) + 'q' + Math.min(4, bw / 2) + ',0 ' + Math.min(4, bw / 2) + ',' + Math.min(4, h) + 'V' + (H - pb) + 'Z" fill="var(--accent)"/>';
    s += '<rect class="hit" data-i="' + i + '" x="' + (pl + i * step) + '" y="' + pt + '" width="' + step + '" height="' + (H - pb - pt) + '" fill="transparent"/>';
    if (i % every === 0 || i === n - 1) {
      const lastOne = i === n - 1 && n > 1;
      s += '<text x="' + (lastOne ? Math.min(W - 1, x + bw) : x + bw / 2) + '" y="' + (H - 6) + '" text-anchor="' + (lastOne ? "end" : "middle") + '">' + labels[i] + '</text>';
    }
  });
  s += '<line x1="' + pl + '" x2="' + W + '" y1="' + (H - pb) + '" y2="' + (H - pb) + '" stroke="var(--line)" stroke-width="1"/></svg>';
  el.innerHTML = s;
  el.querySelectorAll(".hit").forEach(r => {
    const i = +r.dataset.i;
    r.addEventListener("mousemove", e => showTip(e, (opts.tipLabels || labels)[i] + ": " + fmt(values[i]) + (opts.unit ? " " + opts.unit : "")));
    r.addEventListener("mouseleave", hideTip);
  });
}
function hbars(el, counts, opts = {}) {
  el = typeof el === "string" ? document.getElementById(el) : el;
  const rows = Object.entries(counts || {}).filter(([k, v]) => k && v > 0).sort((a, b) => b[1] - a[1]);
  if (!rows.length) { el.innerHTML = '<div class="empty">' + (opts.empty || "No data yet") + '</div>'; return; }
  const shown = rows.slice(0, opts.max || 8);
  const rest = rows.slice(opts.max || 8).reduce((s, r) => s + r[1], 0);
  if (rest) shown.push([opts.other || "Other", rest]);
  const max = Math.max(...shown.map(r => r[1]));
  el.innerHTML = shown.map(([k, v]) => '<div class="hbar"><span>' + (opts.name ? opts.name(k) : k) + '</span><div class="track"><div class="fill" style="width:' + (100 * v / max) + '%"></div></div><span class="n">' + fmt(v) + '</span></div>').join("");
}
`;

function page(title: string, body: string, script: string, lang = "en"): Response {
  const html = `<!DOCTYPE html><html lang="${lang}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${title}</title><style>${BASE_CSS}</style></head>
<body><main>${body}</main>
<script>const LANG_NAMES = ${JSON.stringify(LANG_NAMES)}; ${CHART_JS}</script>
<script>${script}</script></body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}

// MARK: Public numbers

export function publicPage(): Response {
  return page("Open Khutbah · in numbers", `
<h1>Open Khutbah</h1>
<p class="sub" id="lead">Live translation of the Friday khutbah, free for every mosque.</p>
<div class="grid">
  <div class="card tile"><div class="v" id="live">–</div><div class="l" id="l-live">live right now</div></div>
  <div class="card tile"><div class="v" id="readers">–</div><div class="l" id="l-readers">people reading this week</div></div>
  <div class="card tile"><div class="v" id="mosques">–</div><div class="l" id="l-mosques">mosques this week</div></div>
  <div class="card tile"><div class="v" id="langs">–</div><div class="l" id="l-langs">languages</div></div>
  <div class="card tile"><div class="v" id="countries">–</div><div class="l" id="l-countries">countries</div></div>
</div>
<div class="cards">
  <div class="card"><h2 id="h-weeks">People reading per week</h2><div id="weeks"></div></div>
  <div class="card"><h2 id="h-top">Most read languages</h2><div id="top"></div></div>
</div>
<footer id="foot">Only phones whose owners agreed are counted. No names, no accounts. Updated live.</footer>`, `
const de = (navigator.language || "").startsWith("de");
if (de) {
  const t = { lead: "Live-Übersetzung der Freitagspredigt, kostenlos für jede Moschee.", "l-live": "gerade live", "l-readers": "Leser diese Woche",
    "l-mosques": "Moscheen diese Woche", "l-langs": "Sprachen", "l-countries": "Länder", "h-weeks": "Leser pro Woche", "h-top": "Meistgelesene Sprachen",
    foot: "Gezählt werden nur Handys, deren Besitzer zugestimmt haben. Keine Namen, keine Konten. Live aktualisiert." };
  for (const [k, v] of Object.entries(t)) document.getElementById(k).textContent = v;
  document.documentElement.lang = "de";
}
async function load() {
  const r = await fetch("/v1/public").then(r => r.json());
  document.getElementById("live").textContent = fmt(r.liveNow);
  for (const k of ["readers", "mosques", "countries"]) document.getElementById(k).textContent = fmt(r.week[k]);
  document.getElementById("langs").textContent = fmt(r.week.languages);
  bars("weeks", r.weeks.map(w => w.week.slice(5)), r.weeks.map(w => w.readers), { tipLabels: r.weeks.map(w => w.week), empty: de ? "Noch keine Daten" : "No data yet" });
  document.getElementById("top").innerHTML = r.topLanguages.length
    ? '<p style="font-size:17px;line-height:1.8;margin:0">' + r.topLanguages.map(l => LANG_NAMES[l] || l).join(" · ") + '</p>'
    : '<div class="empty">' + (de ? "Noch keine Daten" : "No data yet") + '</div>';
}
load(); setInterval(load, 60000);`);
}

// MARK: One mosque

export function mosquePage(id: string): Response {
  return page("Open Khutbah · mosque report", `
<h1 id="name">Mosque report</h1>
<p class="sub" id="place"></p>
<div id="content"></div>
<footer id="foot">Only phones whose owners agreed are counted: how many read along, never who. A phone that reads in two mosques on one day counts only in the first. “At once” is the largest number reading at the same time, also in browsers; TVs and the phone that translates do not count. Mosques appear only once at least 5 readers were counted.</footer>`, `
const ID = ${JSON.stringify(id)};
const de = (navigator.language || "").startsWith("de");
const T = de ? { readers: "Leser insgesamt", fridays: "Khutbas", langs: "Sprachen", perDay: "Leser pro Khutba", byLang: "Gelesen auf", day: "Datum", min: "Minuten", peak: "gleichzeitig", ch: { app: "App", web: "Browser", tv: "TV" },
  hidden: "Dieser Bericht erscheint, sobald mindestens 5 Leser gezählt wurden.", nf: "Moschee nicht gefunden.", foot: "Gezählt werden nur Handys, deren Besitzer zugestimmt haben: wie viele mitlesen, nie wer. Liest ein Handy an einem Tag in zwei Moscheen, zählt es nur in der ersten. „Gleichzeitig“ ist die höchste Zahl der Mitleser zur selben Zeit, auch im Browser, ohne Fernseher und ohne das übersetzende Handy. Moscheen erscheinen erst ab 5 Lesern.", title: "Moschee-Bericht" }
  : { readers: "readers in total", fridays: "khutbahs", langs: "languages", perDay: "Readers per khutbah", byLang: "Read in", day: "Date", min: "Minutes", peak: "at once", ch: { app: "App", web: "Browser", tv: "TV" },
  hidden: "This report appears once at least 5 readers were counted.", nf: "Mosque not found.", foot: document.getElementById("foot").textContent, title: "Mosque report" };
document.getElementById("foot").textContent = T.foot;
(async () => {
  const r = await fetch("/v1/mosque/" + ID).then(r => r.json());
  const c = document.getElementById("content");
  if (!r.found) { c.innerHTML = '<div class="card empty">' + T.nf + '</div>'; return; }
  document.getElementById("name").textContent = r.name || T.title;
  document.getElementById("place").textContent = [r.city, r.country].filter(Boolean).join(", ");
  if (r.hidden) { c.innerHTML = '<div class="card empty">' + T.hidden + '</div>'; return; }
  const langs = {}; r.days.forEach(d => Object.entries(d.lang).forEach(([k, v]) => langs[k] = (langs[k] || 0) + v));
  const days = r.days.slice().reverse();
  c.innerHTML = '<div class="grid"><div class="card tile"><div class="v">' + fmt(r.total) + '</div><div class="l">' + T.readers + '</div></div>'
    + '<div class="card tile"><div class="v">' + fmt(r.days.reduce((a, d) => a + (d.khutbahs || 0), 0)) + '</div><div class="l">' + T.fridays + '</div></div>'
    + '<div class="card tile"><div class="v">' + fmt(Object.keys(langs).length) + '</div><div class="l">' + T.langs + '</div></div></div>'
    + '<div class="cards"><div class="card"><h2>' + T.perDay + '</h2><div id="per"></div></div><div class="card"><h2>' + T.byLang + '</h2><div id="lang"></div></div></div>'
    + '<div class="card" style="margin-top:12px"><table><thead><tr><th>' + T.day + '</th><th class="num">' + T.readers.split(" ")[0] + '</th><th class="num">' + T.peak + '</th><th class="num">' + T.min + '</th></tr></thead><tbody>'
    + r.days.map(d => '<tr><td>' + new Date(d.day).toLocaleDateString(undefined, { weekday: "short", day: "numeric", month: "short" }) + '</td><td class="num">' + fmt(d.readers) + '</td><td class="num">' + fmt(d.peak) + '</td><td class="num">' + fmt(d.minutes) + '</td></tr>').join("")
    + '</tbody></table></div>';
  bars("per", days.map(d => d.day.slice(5)), days.map(d => d.readers), { tipLabels: days.map(d => d.day) });
  hbars("lang", langs, { name: k => LANG_NAMES[k] || k });
})();`);
}

// MARK: Owner dashboard

export function adminPage(): Response {
  const html = `<!DOCTYPE html>
<html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex"><meta name="theme-color" content="#000000">
<title>Open Khutbah · Dashboard</title>
<style>
*{box-sizing:border-box;min-width:0}
body{margin:0;background:#000;color:#f2f2f7;font:16px/1.45 -apple-system,"SF Pro Text",system-ui,"Segoe UI",Roboto,sans-serif;-webkit-font-smoothing:antialiased}
main{max-width:860px;margin:0 auto;padding:calc(18px + env(safe-area-inset-top)) 18px 70px}
.top{display:flex;justify-content:space-between;align-items:center;color:#8e8e93;font-size:13px}
.top b{color:#f2f2f7;font-weight:600;font-size:15px}
h1{font-size:clamp(24px,4.4vw,34px);line-height:1.2;font-weight:700;letter-spacing:-.02em;margin:14px 0 18px;text-wrap:balance}
h1 em{font-style:normal;color:#30d158}
h2{font-size:20px;font-weight:700;letter-spacing:-.01em;margin:38px 0 4px}
.q{color:#8e8e93;font-size:14px;margin:0 0 12px}
.strip{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:1px;background:#2c2c2e;border-radius:16px;overflow:hidden}
.strip div{background:#1c1c1e;padding:12px 14px}
.strip span{display:block;font-size:12px;color:#8e8e93}
.strip b{display:block;font-size:19px;font-weight:600;margin-top:2px;font-variant-numeric:tabular-nums}
.ok{color:#30d158}.warn{color:#ffd60a}.bad{color:#ff453a}
.card{background:#1c1c1e;border-radius:16px;padding:16px}
.cols{display:flex;align-items:flex-end;gap:6px;height:150px}
.col{flex:1;display:flex;flex-direction:column;justify-content:flex-end;align-items:center;height:100%;position:relative}
.col i{display:block;width:100%;border-radius:5px 5px 0 0;background:#3a3a3c}
.col.last i{background:#30d158}
.col .n{font-size:11px;color:#8e8e93;margin-bottom:4px;font-variant-numeric:tabular-nums}
.col.last .n{color:#f2f2f7;font-weight:600}
.axis{display:flex;gap:6px;margin-top:6px}.axis span{flex:1;text-align:center;font-size:10.5px;color:#636366}
.sub2{display:flex;gap:18px;flex-wrap:wrap;margin-top:12px;font-size:13px;color:#8e8e93}.sub2 b{color:#f2f2f7;font-weight:600}
.hb{display:grid;grid-template-columns:96px 1fr 46px;align-items:center;gap:10px;margin:7px 0;font-size:14px}
.hb .l{color:#8e8e93}.hb .t{height:12px;background:#2c2c2e;border-radius:3px;overflow:hidden}.hb .t i{display:block;height:100%;background:#30d158;border-radius:3px}
.hb .t i.n{background:#636366}.hb .t i.w{background:#ffd60a}.hb .t i.b{background:#ff453a}
.hb .v{text-align:right;font-variant-numeric:tabular-nums}
.two{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.kv{display:flex;justify-content:space-between;padding:10px 0;border-top:1px solid #2c2c2e;font-size:15px}.kv:first-child{border-top:0}
.kv span{color:#8e8e93}.kv b{font-weight:600;font-variant-numeric:tabular-nums}
.spark{display:flex;align-items:flex-end;gap:2px;height:34px;margin-top:10px}.spark i{flex:1;background:#3a3a3c;border-radius:2px}.spark i.over{background:#ff9f0a}
table{width:100%;border-collapse:collapse;font-size:14px}
th{font-weight:400;font-size:12px;color:#8e8e93;text-align:left;padding:0 0 8px}
td{padding:11px 0;border-top:1px solid #2c2c2e;vertical-align:top}
td.r,th.r{text-align:right;font-variant-numeric:tabular-nums;padding-left:10px}
td small{display:block;color:#8e8e93;font-size:12.5px;margin-top:1px}
.up{color:#30d158}.down{color:#ff9f0a}.same{color:#8e8e93}
.wh{font-size:17px;line-height:1.4;margin-bottom:14px}.wh em{font-style:normal;color:#30d158;font-weight:600}
.foot{margin-top:40px;color:#636366;font-size:12.5px;line-height:1.5}
.empty{color:#8e8e93;font-size:14px;padding:8px 0}
form{max-width:340px;margin:12vh auto 0}
form input{width:100%;height:48px;font:inherit;padding:0 14px;border-radius:12px;border:1px solid #38383a;background:#1c1c1e;color:#f2f2f7}
form button{width:100%;height:48px;margin-top:10px;font:600 16px -apple-system,system-ui,sans-serif;border-radius:12px;border:0;background:#30d158;color:#000}
.days{display:flex;gap:10px}.days input{flex:1;height:44px;font:inherit;padding:0 12px;border-radius:10px;border:1px solid #38383a;background:#000;color:#f2f2f7;color-scheme:dark}
.days button,.kv button{height:44px;padding:0 16px;font:600 15px -apple-system,system-ui,sans-serif;border-radius:10px;border:0;background:#2c2c2e;color:#f2f2f7}#ol .kv{align-items:center}
.seg{display:flex;gap:4px;padding:4px;border-radius:12px;background:#000}.seg button{flex:1;min-height:44px;padding:0 8px;font:600 15px -apple-system,system-ui,sans-serif;border-radius:9px;border:0;background:none;color:#aeaeb2}.seg button[aria-pressed=true]{background:#30d158;color:#000}
.halt{display:flex;align-items:center;justify-content:space-between;gap:14px}.halt b{display:block;font-size:17px}.halt span{color:#8e8e93;font-size:14px}
button.red{background:#ff453a!important;color:#000!important}button.sure{background:#ffd60a!important;color:#000!important}
.act{height:44px;padding:0 16px;font:600 15px -apple-system,system-ui,sans-serif;border-radius:10px;border:0;background:#2c2c2e;color:#f2f2f7}
.rp{padding:14px 0;border-top:1px solid #2c2c2e}.rp:first-of-type{border-top:0}.rp b{font-size:16px}.rp small{display:block;color:#8e8e93;font-size:13px;margin:2px 0 8px}
.rp blockquote{margin:8px 0;padding:0 0 0 12px;border-left:3px solid #3a3a3c;color:#d1d1d6;font-size:15px;overflow-wrap:anywhere}.rp .bt{display:flex;gap:10px;flex-wrap:wrap;margin-top:10px}
.nf label{display:block;font-size:13px;color:#8e8e93;margin:16px 0 6px}.nf label:first-child{margin-top:0}
.nf input[type=text],.nf textarea{display:block;width:100%;font:inherit;padding:11px 12px;border-radius:10px;border:1px solid #38383a;background:#000;color:#f2f2f7;resize:vertical}
.opt{display:flex!important;gap:12px;align-items:center;min-height:46px;margin:0!important;border-top:1px solid #2c2c2e;font-size:16px!important;color:#f2f2f7!important}.opt:first-of-type{border-top:0}.opt span{flex:1}.opt b{color:#8e8e93;font-weight:500;font-variant-numeric:tabular-nums}.opt input{width:20px;height:20px;margin:0;accent-color:#30d158}
.wide{display:block;width:100%;min-height:50px;margin-top:10px;padding:8px 12px;font:600 16px -apple-system,system-ui,sans-serif;border:0;border-radius:12px;background:#2c2c2e;color:#f2f2f7}.wide.go{background:#30d158;color:#000}.wide:disabled{opacity:.45}
.nl{padding:12px 0;border-top:1px solid #2c2c2e}.nl:first-child{border-top:0;padding-top:0}.nl small{display:block;color:#8e8e93;font-size:13px}.nl p{margin:2px 0 0;overflow-wrap:anywhere}
#err{color:#ff453a;font-size:14px;margin-top:10px;min-height:20px}
@media (max-width:640px){.strip{grid-template-columns:repeat(2,minmax(0,1fr))}.two{grid-template-columns:1fr}.cols{height:120px}.axis span:nth-child(even){visibility:hidden}}
</style></head><body><main>
<form id="login" style="display:none"><h1>Dashboard</h1><input id="pw" type="password" autocomplete="current-password" placeholder="Admin-Schlüssel" aria-label="Admin-Schlüssel"><button>Öffnen</button><div id="err" aria-live="polite"></div></form>
<div id="dash" style="display:none">
 <div class="top"><b>Open Khutbah</b><span id="upd"></span></div>
 <h1 id="head"></h1>
 <div class="strip" id="strip"></div>
 <h2>Stopp und Meldungen</h2><p class="q">Der Stopp hält die Übersetzung überall an, bis du sie wieder einschaltest. Einzelne Khutbas kannst du entfernen: Ihr Text wird gelöscht und das Handy, das sie übersetzt hat, für 30 Tage gesperrt.</p>
 <div class="card" id="gs"></div><div class="card" id="gr" style="margin-top:12px"></div><div class="card" id="gm" style="margin-top:12px"></div>
 <h2>Wann wird übersetzt?</h2><p class="q">Gilt sofort für alle Handys. Die Kostengrenze am Tag bleibt in beiden Fällen gleich.</p>
 <div class="card"><div class="seg" id="gd"></div><div id="fd"><p class="q" style="margin:14px 0 10px">Für Eid oder einen Test kannst du einzelne Tage dazunehmen.</p><div class="days"><input id="od" type="date" aria-label="Tag"><button id="oa" type="button">Tag öffnen</button></div><div id="ol"></div></div></div>
 <h2>Updates</h2><p class="q">Du entscheidest bei jeder Version, was Leute mit einer älteren sehen. Neue Versionen starten mit „Pflicht“, sobald alle sie laden können.</p>
 <div class="card" id="gu"></div>
 <div id="nw" style="display:none"><h2>Mitteilung senden</h2><p class="q" id="nq"></p><div class="card" id="nc"></div></div>
 <h2>Wächst es?</h2><p class="q">Leser und Moscheen an den letzten Freitagen</p>
 <div class="card"><div class="cols" id="fr"></div><div class="axis" id="fra"></div><div class="sub2" id="frs"></div></div>
 <h2>Kommen die Leute wieder?</h2><p class="q">Leser am letzten Freitag, nach ihrem letzten Mitlesen</p>
 <div class="card" id="ret"></div>
 <h2>Ist die Übersetzung gut?</h2><p class="q">Zeit vom gesprochenen Satz bis zum Text, letzter Freitag</p>
 <div class="card" id="lat"></div>
 <div class="card" id="fl" style="margin-top:12px"></div>
 <h2>Was kostet es?</h2><p class="q">Letzter Freitag und die letzten 30 Tage</p>
 <div class="two"><div class="card" id="cost"></div><div class="card"><div class="kv"><span>Kosten pro Tag, 30 Tage</span></div><div class="spark" id="spark"></div><div class="q" id="sparkn" style="margin:8px 0 0"></div></div></div>
 <h2>Moscheen</h2><p class="q">Letzter Freitag im Vergleich zum Freitag davor. Ein Handy zählt am Tag nur in der ersten Moschee. Spitze: die meisten Mitleser gleichzeitig, ohne Fernseher und ohne das übersetzende Handy. Moscheen mit weniger als 5 Lesern sind ausgeblendet.</p>
 <div class="card"><table id="mt"></table></div>
 <h2>Sprachen</h2><p class="q">Worin am letzten Freitag gelesen wurde</p>
 <div class="card" id="langs"></div>
 <h2>Website</h2><p class="q">Letzte 7 Tage auf openkhutbah.com. Gezählt werden Besuche, nicht Personen.</p>
 <div class="card"><div class="wh" id="wh"></div><div class="cols" id="wv" style="height:90px"></div><div class="axis" id="wva"></div></div>
 <div class="two" style="margin-top:12px"><div class="card"><div class="kv"><span>Wie weit die Leute kommen</span></div><div id="wf"></div></div><div class="card"><div class="kv"><span>Woher</span></div><table id="ws"></table></div></div>
 <div class="two" style="margin-top:12px"><div class="card" id="wt"></div><div class="card" id="wp"></div></div>
 <p class="foot">Alle Zahlen sind anonym: Der Server zählt nur, wer wie oft dabei war, nie wer. Ob jemand wiederkommt, rechnet das Handy selbst aus. Neue Werte wie die Wiederkehr gibt es ab der nächsten App-Version.</p>
</div>
</main>
<script>
{
const $=id=>document.getElementById(id);
const LN=${JSON.stringify(LANG_NAMES)};
const DE={English:"Englisch",Deutsch:"Deutsch","Türkçe":"Türkisch",Arabic:"Arabisch",Bosnian:"Bosnisch",Albanian:"Albanisch",Kurdish:"Kurdisch",French:"Französisch",Dutch:"Niederländisch",Russian:"Russisch",Polish:"Polnisch",Spanish:"Spanisch",Italian:"Italienisch",Indonesian:"Indonesisch",Pashto:"Paschtu",Bengali:"Bengalisch",Chinese:"Chinesisch",Uzbek:"Usbekisch",Azerbaijani:"Aserbaidschanisch",Malay:"Malaiisch",Hindi:"Hindi",Tamil:"Tamil",Somali:"Somali",Swahili:"Suaheli",Hausa:"Hausa",Urdu:"Urdu","Dari/Farsi":"Dari/Farsi"};
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const nf=new Intl.NumberFormat("de-DE"),usd=v=>(v||0).toLocaleString("de-DE",{minimumFractionDigits:2,maximumFractionDigits:2})+" $";
const sec=ms=>(ms/1000).toLocaleString("de-DE",{maximumFractionDigits:1})+" s";
const dd=d=>new Date(d+"T12:00:00Z").toLocaleDateString("de-DE",{day:"numeric",month:"short"});
const sum=o=>Object.values(o||{}).reduce((a,b)=>a+b,0);
const pct=(a,b)=>b?Math.round(a/b*100):0;
let key=(()=>{try{return localStorage.getItem("kl-admin")||""}catch{return ""}})();
async function load(){
 if(!key){$("login").style.display="";return}
 const r=await fetch("/v1/admin",{headers:{"x-admin-key":key}});
 if(r.status===401){key="";$("login").style.display="";$("err").textContent="Falscher Schlüssel.";return}
 if(!r.ok){$("login").style.display="";$("err").textContent="Server antwortet nicht ("+r.status+").";return}
 try{localStorage.setItem("kl-admin",key)}catch{}
 $("login").style.display="none";$("dash").style.display="";render(await r.json());
}
$("login").onsubmit=e=>{e.preventDefault();key=$("pw").value.trim();if(!key){$("err").textContent="Bitte den Schlüssel eingeben.";return}$("err").textContent="";load()};
$("pw").oninput=()=>{$("err").textContent=""};
function days(list){
 $("ol").innerHTML=(list||[]).map(d=>'<div class="kv" style="border:0;padding-bottom:0"><b>'+new Date(d+"T12:00:00Z").toLocaleDateString("de-DE",{weekday:"long",day:"numeric",month:"long"})+'</b><button type="button" data-d="'+esc(d)+'">Schließen</button></div>').join("");
}
async function openDay(day,on){
 const r=await fetch("/v1/admin/open",{method:"POST",headers:{"x-admin-key":key,"content-type":"application/json"},body:JSON.stringify({day,on})});
 if(r.ok)days((await r.json()).openDays);else $("ol").textContent="Hat nicht geklappt ("+r.status+").";
}
const WHY={wrong:"Übersetzung falsch",abuse:"Keine Khutba oder beleidigend",consent:"Moschee nicht einverstanden",other:"Etwas anderes"};
function guard(G){
 if(!G)return;
 const when=t=>new Date(t).toLocaleString("de-DE",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"});
 $("gs").innerHTML='<div class="halt"><div><b class="'+(G.stopped?"bad":"ok")+'">'+(G.stopped?"Übersetzung ist gestoppt":"Übersetzung läuft normal")+'</b><span>'+(G.stopped?"Niemand kann gerade übersetzen.":G.everyDay?"An allen Tagen.":"Freitags und an geöffneten Tagen.")+'</span></div><button type="button" class="act '+(G.stopped?"":"red")+'" data-act="stop" data-on="'+(G.stopped?"":"1")+'">'+(G.stopped?"Wieder einschalten":"Alles stoppen")+'</button></div>';
 $("gd").innerHTML=[["1","An allen Tagen"],["","Nur freitags"]].map(([v,t])=>'<button type="button" data-act="open" data-on="'+v+'" aria-pressed="'+(G.everyDay===!!v)+'">'+t+'</button>').join("");
 const UP={none:["Nichts","Niemand sieht etwas."],banner:["Banner","Kleines Banner, das man wegtippen kann."],must:["Pflicht","Wer eine ältere hat, muss erst aktualisieren. Nicht freitags und nie während einer Khutba."]};
 $("gu").innerHTML=(G.releases||[]).length?G.releases.map((r,i)=>'<div class="rp"><b>Version '+r.build+'</b><small>'+(i?"":"Neueste Version · ")+'seit '+new Date(r.since).toLocaleDateString("de-DE",{weekday:"short",day:"numeric",month:"short"})+'</small><div class="seg">'+Object.entries(UP).map(([h,[t]])=>'<button type="button" data-act="update" data-build="'+r.build+'" data-hint="'+h+'" aria-pressed="'+(r.hint===h)+'">'+t+'</button>').join("")+'</div><p class="q" style="margin:10px 0 0">'+UP[r.hint][1]+'</p></div>').join(""):'<div class="empty">Noch keine Version. Neue erscheinen hier von selbst, sobald alle sie laden können.</div>';
 $("fd").style.display=G.everyDay?"none":"";
 $("gr").innerHTML='<b>Khutbas gerade</b>'+(G.running.length?G.running.map(e=>'<div class="rp"><b>'+esc(e.mosque||"Ohne Namen")+'</b><small>'+(e.live?"läuft":"Pause oder vorbei")+' · '+nf.format(e.listeners||0)+' dabei · seit '+when(e.since)+'</small><button type="button" class="act" data-act="remove" data-id="'+esc(e.session)+'">Entfernen</button></div>').join(""):'<div class="empty">Gerade läuft keine.</div>');
 $("gm").innerHTML='<b>Meldungen</b>'+(G.reports.length?G.reports.map(r=>'<div class="rp"><b>'+esc(WHY[r.reason]||r.reason)+'</b><small>'+when(r.at)+' · '+esc(r.mosque||"Moschee unbekannt")+(r.lang?' · gelesen auf '+esc(DE[LN[r.lang]]||LN[r.lang]||r.lang):"")+'</small>'+(r.note?'<div>„'+esc(r.note)+'“</div>':"")+(r.text.length?'<blockquote>'+r.text.map(esc).join("<br>")+'</blockquote>':"")+(r.from==="phone"&&r.text.length?'<small>Diese Sätze hat das Handy geschickt, wir können sie nicht prüfen.</small>':"")+'<div class="bt">'+(r.running?'<button type="button" class="act" data-act="remove" data-id="'+esc(r.session)+'">Khutba entfernen</button>':"")+'<button type="button" class="act" data-act="report-done" data-id="'+esc(r.id)+'">Erledigt</button></div></div>').join(""):'<div class="empty">Keine offenen Meldungen.</div>');
}
// Stopping and removing ask once more: the same button, yellow.
$("dash").onclick=async e=>{
 const b=e.target.closest?.("[data-act]");if(!b)return;
 const a=b.dataset.act,on=b.dataset.on==="1";
 const must=b.dataset.hint==="must";
 if(a==="update"&&b.getAttribute("aria-pressed")==="true")return;
 if((a==="remove"||must||(a==="stop"&&on))&&!b.classList.contains("sure")){const t=b.textContent;b.classList.add("sure");b.textContent=a==="stop"?"Wirklich alles stoppen?":must?"Wirklich Pflicht?":"Wirklich entfernen?";setTimeout(()=>{if(b.isConnected){b.classList.remove("sure");b.textContent=t}},5000);return}
 b.disabled=true;
 const body=a==="stop"?{on}:a==="open"?{everyDay:on}:a==="remove"?{session:b.dataset.id}:a==="update"?{build:Number(b.dataset.build),hint:b.dataset.hint}:{id:b.dataset.id};
 const r=await fetch("/v1/admin/"+a,{method:"POST",headers:{"x-admin-key":key,"content-type":"application/json"},body:JSON.stringify(body)}).catch(()=>null);
 if(r?.ok)guard(await r.json());else{b.disabled=false;b.textContent="Hat nicht geklappt, noch einmal"}
};
$("oa").onclick=()=>{if($("od").value)openDay($("od").value,true)};
$("ol").onclick=e=>{const d=e.target.dataset?.d;if(d)openDay(d,false)};
$("od").value=new Date().toLocaleDateString("en-CA");
// A notification to the phones: write, look at it in all languages, send. What
// is typed stays while the page refreshes itself.
let N=null,draft=null,note="";const typed={title:"",body:"",to:"old"};
const NT={old:"Alle mit einer älteren Version",model:"Alle, denen das Modell fehlt",all:"Alle"},NL={de:"Deutsch",en:"Englisch",tr:"Türkisch",pl:"Polnisch",ar:"Arabisch"};
const NB={running:"Gerade wird eine gesendet.",today:"Heute schon gesendet. Die nächste geht morgen.",friday:"Freitags zwischen 11 und 15 Uhr geht keine Mitteilung raus."};
const phones=n=>nf.format(n)+" iPhone"+(n===1?"":"s");
function pushCard(fresh){
 if(!N){$("nw").style.display="none";return}
 $("nw").style.display="";
 $("nq").textContent=N.blocked?NB[N.blocked]:draft?"Jeder bekommt sie in der Sprache seiner App.":"Kommt auf den Sperrbildschirm. Tippt jemand darauf, öffnet sich die App.";
 // Not while somebody types or is about to send.
 if(!fresh&&$("nc").childElementCount&&($("nc").contains(document.activeElement)||$("nc").querySelector(".sure,:disabled.busy")))return;
 const L=N.last,last=L?'<div class="nl"'+(N.blocked&&!draft?'':' style="margin-top:18px"')+'><b>'+esc(L.title)+'</b><small>'+new Date(L.at).toLocaleString("de-DE",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"})+' · '+NT[L.to]+'</small>'
  +(L.error?'<p class="bad">Nicht gesendet: Apple lehnt unseren Schlüssel ab ('+esc(L.error)+').</p>':'<div class="kv" style="border:0"><span>Von Apple angenommen</span><b class="ok">'+nf.format(L.ok)+'</b></div>'+(L.gone?'<div class="kv"><span>Nicht mehr erreichbar, zum Beispiel App gelöscht</span><b>'+nf.format(L.gone)+'</b></div>':"")+(L.failed?'<div class="kv"><span>Hat nicht geklappt</span><b class="warn">'+nf.format(L.failed)+'</b></div>':"")+(L.done?"":'<p class="q" style="margin:4px 0 0">Wird noch gesendet …</p>'))+'</div>':"";
 const err=note?'<p class="'+(note.startsWith("✓")?"ok":"bad")+'" role="status" style="margin:12px 0 0;font-size:14px">'+esc(note)+'</p>':"";
 if(draft){
  const n=N.counts[typed.to];
  $("nc").innerHTML=Object.keys(NL).map(l=>'<div class="nl"><small>'+NL[l]+'</small><div lang="'+l+'" dir="'+(l==="ar"?"rtl":"ltr")+'"><b>'+esc(draft.texts[l].title)+'</b><p>'+esc(draft.texts[l].body)+'</p></div></div>').join("")
   +(N.own?'<button type="button" class="wide" data-n="test">Erst nur an mein iPhone</button>':'<button type="button" class="wide" data-n="link">Mein iPhone für Proben verbinden</button>')
   +'<button type="button" class="wide go" data-n="send"'+(N.blocked||!n?" disabled":"")+'>An '+phones(n)+' senden</button><button type="button" class="wide" data-n="back">Text ändern</button>'+err+'<p class="q" style="margin:12px 0 0;text-align:center">Gesendet ist gesendet, zurückholen geht nicht.</p>';
  return;
 }
 $("nc").innerHTML=(N.ready?"":'<p class="warn" style="margin:0 0 14px">Es fehlt noch der Push-Schlüssel von Apple. Bis dahin kannst du nichts senden.</p>')
  +'<form class="nf" id="nform" style="max-width:none;margin:0"><label for="nt">Überschrift</label><input type="text" id="nt" maxlength="60" value="'+esc(typed.title)+'"><label for="nb">Text</label><textarea id="nb" rows="3" maxlength="200">'+esc(typed.body)+'</textarea><label>An wen?</label>'
  +Object.keys(NT).map(t=>'<label class="opt"><input type="radio" name="nto" value="'+t+'"'+(typed.to===t?" checked":"")+'><span>'+NT[t]+'</span><b>'+nf.format(N.counts[t])+'</b></label>').join("")
  +'<button class="wide go">Weiter</button></form>'+err+last;
}
async function pushAsk(path,body){
 const r=await fetch("/v1/admin/"+path,{method:"POST",headers:{"x-admin-key":key,"content-type":"application/json"},body:JSON.stringify(body||{})}).catch(()=>null);
 const j=r?await r.json().catch(()=>({})):{};
 if(r?.ok)return j;
 const W={"bad text":"Bitte Überschrift und Text ausfüllen.","translation failed":"Die Übersetzung hat nicht geklappt. Bitte noch einmal.","old draft":"Der Entwurf ist zu alt. Tippe auf „Text ändern“ und dann auf „Weiter“.","no key":"Es fehlt noch der Push-Schlüssel von Apple.","no phone":"Dein iPhone ist nicht mehr verbunden. Bitte neu verbinden.","nobody":"Niemand passt zu dieser Auswahl.","refused":"Apple hat abgelehnt: "+(j.why||""),"not now":NB[j.why]};
 note=W[j.error]||"Hat nicht geklappt. Bitte noch einmal.";return null;
}
$("nc").oninput=e=>{if(e.target.id==="nt")typed.title=e.target.value;if(e.target.id==="nb")typed.body=e.target.value;if(e.target.name==="nto")typed.to=e.target.value};
$("nc").onsubmit=async e=>{e.preventDefault();const b=e.target.querySelector("button");b.disabled=true;b.classList.add("busy");b.textContent="Wird übersetzt …";note="";draft=await pushAsk("push-draft",{title:typed.title,body:typed.body});pushCard(true)};
$("nc").onclick=async e=>{
 const b=e.target.closest?.("[data-n]");if(!b)return;const a=b.dataset.n;
 if(a==="back"){draft=null;note="";pushCard(true);return}
 // The same button once more, yellow: like stopping and removing.
 if(a==="send"&&!b.classList.contains("sure")){const t=b.textContent;b.classList.add("sure");b.textContent="Wirklich an "+phones(N.counts[typed.to])+" senden?";setTimeout(()=>{if(b.isConnected&&!b.disabled){b.classList.remove("sure");b.textContent=t}},5000);return}
 b.disabled=true;b.classList.add("busy");note="";
 if(a==="test"){if(await pushAsk("push-test",{id:draft.id}))note="✓ Probe ist unterwegs. Sperr dein iPhone, damit du sie siehst."}
 if(a==="link"){const r=await pushAsk("push-link");if(r){location.href=r.url;note="✓ Geht nur auf deinem iPhone. Die App öffnet sich und verbindet sich. Komm danach hierher zurück."}}
 if(a==="send"){const r=await pushAsk("push-send",{id:draft.id,to:typed.to});if(r){N=r;draft=null;typed.title=typed.body=""}}
 pushCard(true);
};
document.addEventListener("visibilitychange",()=>{if(key&&document.visibilityState==="visible")load()});
function render(D){
 days(D.openDays);guard(D.guard);N=D.push||null;pushCard();
 const S=D.stats,F=S.fridays||[],last=F[F.length-1]||{readers:0,mosques:0,day:""},prev=F[F.length-2]||{readers:0},T=S.today||{};
 const costOf=day=>(D.costs||[]).find(c=>c.day===day)?.usd||0;
 $("upd").textContent="Stand "+new Date().toLocaleTimeString("de-DE",{hour:"2-digit",minute:"2-digit"});
 const ch=prev.readers?Math.round((last.readers-prev.readers)/prev.readers*100):null;
 $("head").innerHTML=last.readers?("Letzten Freitag lasen <em>"+nf.format(last.readers)+" Menschen</em> in "+nf.format(last.mosques)+" Moschee"+(last.mosques===1?"":"n")+" mit"+(ch===null?".":", "+(ch>=0?ch+" % mehr":Math.abs(ch)+" % weniger")+" als die Woche davor.")):"Noch kein Freitag mit Lesern.";
 // status strip
 const live=D.liveNow||0,lat=T.latAvgMs||0,err=T.errors||0,bud=D.dailyBudgetUsd||5,today=D.usdToday||0;
 const cls=(v,a,b)=>v<=a?"ok":v<=b?"warn":"bad";
 $("strip").innerHTML=[
  ["Live jetzt",live?(live+" Khutba"+(live===1?"":"s")+" · "+nf.format(D.readersNow||0)+" Leser"):"nichts live",live?"ok":""],
  ["Bis zum Text heute",lat?sec(lat):"–",lat?cls(lat,3000,6000):""],
  ["Fehler heute",nf.format(err)+(T.fallback?" · Whisper-Ersatz aktiv":""),cls(err,0,5)],
  ["Kosten heute",usd(today)+" von "+bud+" $",cls(today/bud,.5,.8)]
 ].map(([l,v,c])=>'<div><span>'+l+'</span><b class="'+c+'">'+esc(v)+'</b></div>').join("");
 // fridays
 const mx=Math.max(1,...F.map(f=>f.readers));
 $("fr").innerHTML=F.length?F.map((f,i)=>'<div class="col'+(i===F.length-1?' last':'')+'"><span class="n">'+(f.readers||"")+'</span><i style="height:'+Math.max(2,f.readers/mx*100)+'%" title="'+dd(f.day)+': '+f.readers+' Leser, '+f.mosques+' Moscheen"></i></div>').join(""):'<div class="empty">Noch keine Daten.</div>';
 $("fra").innerHTML=F.map(f=>'<span>'+dd(f.day)+'</span>').join("");
 const newM=(S.mosques||[]).length;
 $("frs").innerHTML='<span>Moscheen letzter Freitag <b>'+nf.format(last.mosques||0)+'</b></span><span>Khutbas <b>'+nf.format(last.sessions||0)+'</b></span><span>Minuten übersetzt <b>'+nf.format(last.minutes||0)+'</b></span><span>Moscheen 30 Tage <b>'+nf.format(newM)+'</b></span>';
 // return
 const rw=last.rw||{},rwN=sum(rw);
 const rows=[["Letzte Woche auch",rw.last_week||0,""],["Früher schon mal",rw.earlier||0,"n"],["Zum ersten Mal",rw.first||0,"n"]];
 $("ret").innerHTML=rwN?rows.map(([l,v,c])=>'<div class="hb"><span class="l">'+l+'</span><span class="t"><i class="'+c+'" style="width:'+pct(v,rwN)+'%"></i></span><span class="v">'+pct(v,rwN)+' %</span></div>').join("")+'<div class="q" style="margin:8px 0 0">'+nf.format(rwN)+' Leser mit dieser Angabe</div>':'<div class="empty">Kommt mit der nächsten App-Version: Das Handy meldet dann anonym, ob es letzte Woche auch dabei war.</div>';
 // latency
 const L=last.lat&&sum(last.lat)?last.lat:(S.totals30?.lat||{}),LN2=sum(L);
 const lr=[["unter 2 s",(L["<2s"]||0),""],["2 bis 4 s",(L["2-4s"]||0),""],["4 bis 8 s",(L["4-8s"]||0),"w"],["über 8 s",(L[">8s"]||0),"b"]];
 $("lat").innerHTML=LN2?lr.map(([l,v,c])=>'<div class="hb"><span class="l">'+l+'</span><span class="t"><i class="'+c+'" style="width:'+pct(v,LN2)+'%"></i></span><span class="v">'+pct(v,LN2)+' %</span></div>').join("")+'<div class="sub2"><span>Durchschnitt <b>'+(last.latAvgMs?sec(last.latAvgMs):"–")+'</b></span><span>Fehler <b>'+nf.format(last.errors||0)+'</b></span><span>OpenAI eingesprungen <b>'+(last.fallback?"ja":"nein")+'</b></span></div>':'<div class="empty">Noch keine Messwerte.</div>';
 // error log: when, what, why
 const FW={speech:"Spracherkennung",translation:"Übersetzung",empty:"Satz ohne Übersetzung",stt_fallback:"Ersatz für OpenAI eingesprungen",control_off:"Tonprüfung aus",no_verses:"Koranverse in türkischer Khutba aus",summary:"Zusammenfassung",server:"Server"};
 const FY=w=>/quota/.test(w)?"Guthaben bei OpenAI leer":/^429/.test(w)?"zu viele Anfragen":/^40[13]/.test(w)?"Schlüssel abgelehnt":/^5/.test(w)?"Störung beim Anbieter":w==="timeout"?"keine Antwort":w==="not_json"||w==="no_answer"?"Antwort unbrauchbar":"";
 const FL=S.faults||[];
 $("fl").innerHTML='<b>Letzte Fehler</b>'+(FL.length?FL.slice(0,12).map(f=>'<div class="rp"><b>'+esc(FW[f.what]||f.what)+(f.n>1?" · "+nf.format(f.n)+"×":"")+'</b><small style="margin-bottom:0">'+new Date(f.at).toLocaleString("de-DE",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"})+(FY(f.why)?" · "+FY(f.why):"")+(f.why?" · Code "+esc(f.why):"")+'</small></div>').join(""):'<div class="empty">Keine in den letzten 14 Tagen.</div>');
 // cost
 const fc=costOf(last.day),c30=(D.costs||[]).slice(0,30).reduce((a,c)=>a+c.usd,0);
 $("cost").innerHTML=[["Letzter Freitag",usd(fc)],["Pro Khutba",last.sessions?usd(fc/last.sessions):"–"],["Pro Leser",last.readers?usd(fc/last.readers):"–"],["30 Tage gesamt",usd(c30)]].map(([l,v])=>'<div class="kv"><span>'+l+'</span><b>'+v+'</b></div>').join("");
 const cs=(D.costs||[]).slice(0,30).reverse(),cmx=Math.max(.01,...cs.map(c=>c.usd));
 $("spark").innerHTML=cs.map(c=>'<i class="'+(c.usd>=bud*.8?"over":"")+'" style="height:'+Math.max(4,c.usd/cmx*100)+'%" title="'+dd(c.day)+': '+usd(c.usd)+'"></i>').join("");
 $("sparkn").textContent="Höchster Tag "+usd(cmx)+" · Tagesgrenze "+bud+" $";
 // mosques
 const M=S.mosqueFridays||[];
 $("mt").innerHTML=M.length?'<tr><th>Moschee</th><th class="r">Freitag</th><th class="r">davor</th><th class="r">Spitze</th></tr>'+M.slice(0,40).map(m=>{const d=m.last-m.prev;return '<tr><td>'+esc(m.name||"Ohne Namen")+'<small>'+esc([m.city,(m.langs||[]).map(l=>DE[LN[l]]||LN[l]||l).join(", ")].filter(Boolean).join(" · "))+'</small></td><td class="r">'+m.last+' <span class="'+(d>0?"up":d<0?"down":"same")+'">'+(d>0?"+"+d:d<0?d:"±0")+'</span></td><td class="r">'+m.prev+'</td><td class="r">'+m.peak+'</td></tr>'}).join(""):'<tr><td class="empty">Noch keine Moschee mit genug Lesern.</td></tr>';
 // languages
 const lg=Object.entries(last.lang&&sum(last.lang)?last.lang:(S.totals30?.lang||{})).sort((a,b)=>b[1]-a[1]).slice(0,8),lgN=lg.reduce((a,[,v])=>a+v,0);
 $("langs").innerHTML=lgN?lg.map(([l,v])=>'<div class="hb"><span class="l">'+esc(DE[LN[l]]||LN[l]||l)+'</span><span class="t"><i style="width:'+pct(v,lgN)+'%"></i></span><span class="v">'+nf.format(v)+'</span></div>').join(""):'<div class="empty">Noch keine Daten.</div>';

 // website
 const W=S.web||[],w7=W.slice(-7),ev=k=>w7.reduce((a,d)=>a+((d.ev||{})[k]||0),0),mg=f=>{const o={};w7.forEach(d=>Object.entries(d[f]||{}).forEach(([k,v])=>o[k]=(o[k]||0)+v));return o};
 const views=ev("view"),eng=ev("engaged"),ctaN=ev("cta");
 const cm=mg("cta"),ctaLbl=cm.beta?"haben auf „Beta laden“ getippt":cm.live?"haben auf „Im App Store laden“ getippt":cm.preorder?"haben auf „Jetzt vorbestellen“ getippt":"haben auf den App-Store-Knopf getippt";
 $("wh").innerHTML=views?("<em>"+nf.format(views)+" Besuche</em>, davon "+pct(eng,views)+" % länger als 10 Sekunden. "+nf.format(ctaN)+" "+ctaLbl+"."):"Noch keine Besuche gezählt.";
 const weeks=[];for(let i=0;i<8;i++){const sl=W.slice(W.length-7*(8-i),W.length-7*(7-i));weeks.push({d:sl[0]?.day,v:sl.reduce((a,d)=>a+((d.ev||{}).view||0),0)})}
 const wmx=Math.max(1,...weeks.map(x=>x.v));
 $("wv").innerHTML=weeks.map((x,i)=>'<div class="col'+(i===7?' last':'')+'"><span class="n">'+(x.v||"")+'</span><i style="height:'+Math.max(2,x.v/wmx*100)+'%"></i></div>').join("");
 $("wva").innerHTML=weeks.map((x,i)=>'<span>'+(i===7?"diese Woche":x.d?dd(x.d):"")+'</span>').join("");
 const fl=[["Geöffnet",views,""],["Über 10 Sekunden",eng,""],["Handy groß",ev("phone"),""],["Unten angekommen",ev("bottom"),""],["App-Store-Knopf",ctaN,""],["Ton gestartet",ev("audio"),"n"],["Ton bis zum Ende",ev("audio_end"),"n"]];
 $("wf").innerHTML=views?fl.map(([l,v,c],i)=>(i===5?'<div class="q" style="margin:12px 0 2px">Nebenweg</div>':'')+'<div class="hb"><span class="l">'+l+'</span><span class="t"><i class="'+c+'" style="width:'+pct(v,views)+'%"></i></span><span class="v">'+(i?pct(v,views)+" %":nf.format(v))+'</span></div>').join(""):'<div class="empty">Noch keine Daten.</div>';
 const SN={w:"WhatsApp (/w)",i:"Instagram (/i)",qr:"Aushang, QR (/qr)",t:"Telegram (/t)",f:"Facebook (/f)",y:"YouTube (/y)",google:"Google",search:"Andere Suche",instagram:"Instagram",facebook:"Facebook",tiktok:"TikTok",youtube:"YouTube",x:"X",direct:"Direkt / unbekannt",other:"Andere Seiten"};
 const srcs=Object.entries(mg("src")).sort((a,b)=>b[1]-a[1]),es=mg("engSrc"),cs2=mg("ctaSrc");
 $("ws").innerHTML=srcs.length?'<tr><th></th><th class="r">Besuche</th><th class="r">&gt;10 s</th><th class="r">Knopf</th></tr>'+srcs.map(([k,v])=>'<tr><td>'+esc(SN[k]||k)+'</td><td class="r">'+nf.format(v)+'</td><td class="r">'+pct(es[k]||0,v)+' %</td><td class="r">'+nf.format(cs2[k]||0)+'</td></tr>').join(""):'<tr><td class="empty">Noch keine Daten.</td></tr>';
 const dv=mg("dev"),dvN=sum(dv),os=mg("os"),co=Object.entries(mg("country")).sort((a,b)=>b[1]-a[1]).slice(0,4);
 $("wt").innerHTML='<div class="kv"><span>Handy · Computer</span><b>'+(dvN?pct((dv.phone||0)+(dv.tablet||0),dvN)+" % · "+pct(dv.computer||0,dvN)+" %":"–")+'</b></div><div class="kv"><span>iPhone unter den Handys</span><b>'+(dvN?pct(os.ios||0,(dv.phone||0)+(dv.tablet||0))+" %":"–")+'</b></div><div class="kv"><span>Länder</span><b>'+(co.length?co.map(([k,v])=>esc(k)+" "+pct(v,dvN)+" %").join(" · "):"–")+'</b></div><div class="kv"><span>Klicks Für Moscheen · E-Mail</span><b>'+nf.format(ev("mosque"))+" · "+nf.format(ev("mail"))+'</b></div>';
 const vit=(o,lbl)=>{const n=sum(o);if(!n)return '<div class="kv"><span>'+lbl+'</span><b>–</b></div>';const g=pct(o.good||0,n),p=pct(o.poor||0,n);const c=g>=75?"ok":p>25?"bad":"warn";return '<div class="kv"><span>'+lbl+'</span><b class="'+c+'">'+g+' % gut</b></div>'};
 $("wp").innerHTML=vit(mg("lcp"),"Ladezeit bis zur Szene")+vit(mg("inp"),"Reaktion auf Tippen")+'<div class="q" style="margin:10px 0 0">Gut heißt unter 2,5 s Laden und unter 200 ms Reaktion. Ziel: mindestens 75 % gut.</div>';
}
load();setInterval(()=>{if(key&&document.visibilityState==="visible")load()},60000);
}
</script></body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "x-robots-tag": "noindex" } });
}

export function testPage(code: string): Response {
  return page(`Testlauf ${code}`, `
<div style="display:flex;align-items:baseline;gap:12px;flex-wrap:wrap"><h1>Testlauf ${code.replace(/[^A-Za-z0-9-]/g, "")}</h1><span class="sub" id="upd" style="margin:0">verbinde…</span></div>
<form id="login" class="card" style="max-width:360px;display:none;margin-top:16px">
  <h2>Passwort</h2>
  <input id="pw" type="password" autocomplete="current-password" style="width:100%;font:inherit;padding:8px;border-radius:8px;border:1px solid var(--line);background:var(--bg);color:var(--text)">
  <button style="margin-top:10px;font:inherit;padding:8px 14px;border-radius:8px;border:0;background:var(--accent);color:#fff">Öffnen</button>
  <div class="note" id="err"></div>
</form>
<div id="dash" style="display:none">
  <div class="grid" id="tiles"></div>
  <div class="card" style="margin-top:12px;overflow-x:auto"><table id="rows"><thead><tr>
    <th class="num">#</th><th>Zeit</th><th class="num">Audio</th><th>Handy</th><th class="num">Erkennung</th><th class="num">Übersetzung</th><th class="num">Gesamt</th><th>Gehört (roh)</th><th>Übersetzt</th><th>Hinweise</th>
  </tr></thead><tbody></tbody></table></div>
  <footer>Aktualisiert sich alle 2 Sekunden. Testläufe werden 7 Tage gespeichert.</footer>
</div>
<style>
  td { vertical-align:top; font-size:12.5px; }
  td.txt { min-width:220px; max-width:360px; }
  td.ar { direction:rtl; text-align:right; }
  tr.bad td { background:color-mix(in srgb, var(--live) 12%, transparent); }
  tr.warn td { background:color-mix(in srgb, var(--accent2) 18%, transparent); }
  .pill { display:inline-block; font-size:11px; padding:1px 6px; border-radius:6px; border:1px solid var(--line); margin:0 4px 2px 0; white-space:nowrap; }
  .pill.r { border-color:var(--live); color:var(--live); }
</style>`, `
const CODE = ${JSON.stringify(code)};
let key = (() => { try { return localStorage.getItem("kl-admin") || ""; } catch { return ""; } })();
const login = document.getElementById("login");
login.onsubmit = e => { e.preventDefault(); key = document.getElementById("pw").value; load(); };
const esc = t => String(t ?? "").replace(/[&<>]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[c]);
const s1 = ms => ms == null ? "–" : (ms / 1000).toFixed(1) + " s";
const med = a => { const b = a.filter(x => x != null).sort((x, y) => x - y); return b.length ? b[Math.floor(b.length / 2)] : null; };
const p90 = a => { const b = a.filter(x => x != null).sort((x, y) => x - y); return b.length ? b[Math.floor(b.length * 0.9)] : null; };
async function load() {
  const r = await fetch("/v1/trace/" + CODE, { headers: { "x-admin-key": key } });
  if (r.status === 401 || r.status === 503) { login.style.display = "block"; document.getElementById("dash").style.display = "none";
    document.getElementById("err").textContent = r.status === 503 ? "ADMIN_KEY fehlt auf dem Server." : (key ? "Falsches Passwort." : ""); return; }
  try { localStorage.setItem("kl-admin", key); } catch {}
  login.style.display = "none"; document.getElementById("dash").style.display = "block";
  const d = await r.json();
  document.getElementById("upd").textContent = d.found ? "Stand " + new Date().toLocaleTimeString("de-DE") : "Noch keine Daten – Testlauf in der App einschalten und aufnehmen.";
  if (!d.found) return;
  render(d);
}
function issues(e) {
  const out = [];
  if (e.event) { out.push([e.event === "start" ? "Aufnahme gestartet" : "Aufnahme beendet", 0]); return out; }
  if (e.error) out.push(["Fehler: " + e.error, 1]);
  if (e.engine === "whisper-fallback") out.push(["Whisper-Ersatz", 0]);
  if (e.heard === "" ) out.push(["nichts erkannt", 1]);
  if (e.totalMs > 8000) out.push(["langsam", 1]); else if (e.totalMs > 5000) out.push(["etwas langsam", 0]);
  if (e.sttMs > 4000) out.push(["Erkennung langsam", 0]);
  if (e.client && e.client.level != null && e.client.level < 0.05) out.push(["sehr leise", 1]);
  if (e.client && e.client.queuedMs > 3000) out.push(["Handy wartete " + s1(e.client.queuedMs), 0]);
  if (e.hostChange) out.push(["Handy-Wechsel" + (e.overlapRemoved ? ", Wiederholung entfernt" : ""), 0]);
  if (e.client && e.client.thermal >= 2) out.push(["Handy heiß", 1]);
  return out;
}
function render(d) {
  const all = d.entries, E = all.filter(e => !e.event), tot = E.map(e => e.totalMs), stt = E.map(e => e.sttMs), tr = E.map(e => e.translateMs);
  const errs = E.filter(e => e.error).length, slow = E.filter(e => e.totalMs > 8000).length, oai = E.filter(e => e.engine === "whisper-fallback").length;
  const empty = E.filter(e => e.heard === "").length, audio = E.reduce((a, e) => a + (e.audioSec || 0), 0), usd = E.reduce((a, e) => a + (e.usd || 0), 0);
  const last = E[E.length - 1] || {}, c = last.client || {};
  const tiles = [["Abschnitte", E.length], ["Audio", Math.round(audio / 60) + " Min."], ["Median bis Text", s1(med(tot))], ["90 % unter", s1(p90(tot))],
    ["Median Erkennung", s1(med(stt))], ["Median Übersetzung", s1(med(tr))], ["Langsam (> 8 s)", slow], ["Fehler", errs], ["Whisper-Ersatz", oai], ["Nichts erkannt", empty],
    ["Kosten", "$" + usd.toFixed(3)], ["Handy", (c.battery != null ? Math.round(c.battery * 100) + " %" : "–") + (c.charging ? " ⚡" : "") + (c.net ? " · " + c.net : "")]];
  document.getElementById("tiles").innerHTML = tiles.map(([l, v]) => '<div class="card tile"><div class="v" style="font-size:22px">' + esc(v) + '</div><div class="l">' + l + '</div></div>').join("");
  document.querySelector("#rows tbody").innerHTML = all.slice().reverse().map(e => {
    const is = issues(e), bad = is.some(x => x[1]), cl = e.client || {};
    const phone = [cl.level != null ? "Pegel " + Math.round(cl.level * 100) : "", cl.queuedMs != null ? "wartete " + s1(cl.queuedMs) : "", cl.prevRoundTripMs != null ? "vorher " + s1(cl.prevRoundTripMs) : ""].filter(Boolean).join("<br>");
    const outText = (e.out || []).map(s => (s.isQuran ? "📖 " : "") + esc(s.english)).join("<br>") + (e.pending ? '<div class="note">offen: <span dir="rtl">' + esc(e.pending.slice(-80)) + '</span></div>' : "");
    return '<tr class="' + (bad ? "bad" : is.length ? "warn" : "") + '"><td class="num">' + e.seq + '</td><td>' + new Date(e.at).toLocaleTimeString("de-DE") + '</td><td class="num">' + (e.audioSec ?? "–") + ' s</td><td>' + phone
      + '</td><td class="num">' + s1(e.sttMs) + '<div class="note">' + esc(e.engine || "") + '</div></td><td class="num">' + s1(e.translateMs) + '</td><td class="num"><b>' + s1(e.totalMs) + '</b></td>'
      + '<td class="txt ar">' + esc(e.heard) + '</td><td class="txt">' + outText + '</td><td>' + is.map(([t, r]) => '<span class="pill' + (r ? " r" : "") + '">' + esc(t) + '</span>').join("") + '</td></tr>';
  }).join("");
}
load(); setInterval(() => { if (key) load(); }, 2000);`, "de");
}
