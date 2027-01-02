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

/** Font, colours for day and night, and the lettering: every page built by the worker starts with this. */
export const INK_HEAD = `<link rel="preload" href="/assets/instrument.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/assets/ink.css">
<link rel="icon" href="/favicon.ico" sizes="48x48"><link rel="apple-touch-icon" href="/assets/apple-touch-icon.png">
<meta name="theme-color" content="#f5f4f2" media="(prefers-color-scheme:light)"><meta name="theme-color" content="#0d0b0b" media="(prefers-color-scheme:dark)">`;
export const LOGO = `<picture><source srcset="/assets/ink/logo-night.png" media="(prefers-color-scheme:dark)"><img src="/assets/ink/logo.png" width="604" height="351" alt="Open Khutbah"></picture>`;

// Status colours for the working pages only. Red is a problem or a dangerous button
// there, ochre a warning; "good" is ink with a tick. --past: bars before the current one.
const mask = (path: string, fill = "none") => `url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20' fill='${fill}' stroke='%23000' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E${path}%3C/svg%3E")`;
const STATUS_CSS = `
:root{color-scheme:light dark;--warn:#805200;--past:#948c86}
@media (prefers-color-scheme:dark){:root{--warn:#dba64a;--past:#6d645f}}
.ok{color:var(--ink)}.warn{color:var(--warn)}.bad{color:var(--red)}
b.ok::before,b.warn::before,b.bad::before,p.warn::before,p.bad::before,.issue.r::before{content:"";display:inline-block;width:.95em;height:.95em;margin-right:.35em;vertical-align:-.1em;background:currentColor;-webkit-mask:var(--m) center/contain no-repeat;mask:var(--m) center/contain no-repeat}
b.ok{--m:${mask("%3Cpath d='M3 11l5 5L17 5'/%3E")}}
.warn{--m:${mask("%3Cpath d='M10 2.5L18.5 17.5H1.5ZM10 8v4M10 14.8v.1'/%3E")}}
.bad,.issue.r{--m:${mask("%3Cpath fill-rule='evenodd' stroke='none' d='M10 0.8L20 19H0ZM8.9 7h2.2v6H8.9ZM8.9 14.4h2.2v2.2H8.9Z'/%3E", "%23000")}}
.field{display:block;width:100%;min-height:54px;font:inherit;font-size:18px;padding:12px 14px;border:0;border-bottom:1.5px solid var(--ink);border-radius:0;background:var(--plane);color:var(--ink)}
.field::placeholder{color:var(--soft);opacity:1}
.main{display:block;width:100%;min-height:58px;padding:8px 20px;font:600 19px/1.25 var(--sans);letter-spacing:-.01em;border:0;border-radius:6px;background:var(--ink);color:var(--paper)}
button{cursor:pointer}:focus-visible{outline:2px solid var(--ink);outline-offset:3px}`;

const BASE_CSS = `${STATUS_CSS}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:17px/1.5 var(--sans);-webkit-font-smoothing:antialiased;-webkit-text-size-adjust:100%}
main{max-width:1080px;margin:0 auto;padding:calc(26px + env(safe-area-inset-top)) 28px 72px}
.logo{display:inline-block;margin-bottom:56px}.logo img{display:block;width:76px;height:auto}
h1{font-size:clamp(36px,5vw,52px);font-weight:540;letter-spacing:-.035em;line-height:1.06;margin:0 0 12px;text-wrap:balance;overflow-wrap:break-word}
h2{font-size:22px;font-weight:560;letter-spacing:-.02em;line-height:1.2;margin:0 0 18px}
.sub{color:var(--soft);font-size:18px;margin:0 0 44px;max-width:34em}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:30px 28px;margin-bottom:56px}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(320px,100%),1fr));gap:48px 56px}
.sec{border-top:1px solid var(--line);padding-top:22px;min-width:0}.sec.list{margin-top:48px;padding-top:8px}
.tile .v{font-size:44px;font-weight:540;letter-spacing:-.035em;line-height:1.05;font-variant-numeric:tabular-nums}
.tile .l{color:var(--soft);font-size:16px;line-height:1.35;margin-top:6px}
.note{color:var(--soft);font-size:15px;margin-top:6px}
.hbar{display:grid;grid-template-columns:minmax(96px,30%) 1fr auto;align-items:center;gap:14px;font-size:17px;min-height:38px}
.hbar .fill{height:10px;background:var(--ink);min-width:2px}
.hbar .n{font-weight:560;font-variant-numeric:tabular-nums;min-width:34px;text-align:right}
.names{font-size:22px;line-height:1.7;letter-spacing:-.015em;margin:0}
table{width:100%;border-collapse:collapse;font-size:17px}
th,td{text-align:left;padding:14px 0 14px 14px;border-bottom:1px solid var(--line)}th:first-child,td:first-child{padding-left:0}
th{color:var(--soft);font-size:15px;font-weight:450}
td.num,th.num{text-align:right;font-variant-numeric:tabular-nums}
#tip{position:fixed;pointer-events:none;background:var(--ink);color:var(--paper);font-size:15px;padding:6px 10px;border-radius:6px;opacity:0;transition:opacity .1s;z-index:9;white-space:nowrap}
svg{display:block}svg text{fill:var(--soft);font-size:15px;font-variant-numeric:tabular-nums}
.empty{color:var(--soft);font-size:17px;padding:20px 0}
footer{color:var(--soft);font-size:16px;margin-top:56px;max-width:44em}
a{color:var(--ink);text-underline-offset:.2em}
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
  const W = Math.max(260, el.clientWidth || 600), H = opts.height || 220, pl = 44, pb = 30, pt = 10;
  const max = Math.max(...values, 1), nice = Math.pow(10, Math.floor(Math.log10(max)));
  const top = Math.ceil(max / nice) * nice;
  const n = values.length, step = (W - pl) / n, bw = Math.max(2, Math.min(32, step * 0.68));
  let s = '<svg viewBox="0 0 ' + W + ' ' + H + '" width="100%" role="img" aria-label="' + (opts.title || "chart") + '">';
  for (let i = 0; i <= 2; i++) {
    const y = pt + (H - pb - pt) * (1 - i / 2), v = top * i / 2;
    s += '<line x1="' + pl + '" x2="' + W + '" y1="' + y + '" y2="' + y + '" stroke="var(--line)" stroke-width="1"/>';
    s += '<text x="' + (pl - 6) + '" y="' + (y + 5) + '" text-anchor="end">' + (opts.axis ? opts.axis(v) : fmt(v)) + '</text>';
  }
  const every = Math.ceil(n / Math.max(3, Math.floor(W / 74)));
  values.forEach((v, i) => {
    const h = (H - pb - pt) * v / top, x = pl + i * step + (step - bw) / 2, y = H - pb - h;
    // The newest bar is red: red means "now".
    if (h > 0) s += '<rect x="' + x + '" y="' + y + '" width="' + bw + '" height="' + h + '" fill="var(--' + (i === n - 1 ? "red" : "ink") + ')"/>';
    s += '<rect class="hit" data-i="' + i + '" x="' + (pl + i * step) + '" y="' + pt + '" width="' + step + '" height="' + (H - pb - pt) + '" fill="transparent"/>';
    if (i === n - 1 || (i % every === 0 && n - 1 - i >= every * 0.8)) {
      const lastOne = i === n - 1 && n > 1;
      s += '<text x="' + (lastOne ? Math.min(W - 1, x + bw) : x + bw / 2) + '" y="' + (H - 6) + '" text-anchor="' + (lastOne ? "end" : "middle") + '">' + labels[i] + '</text>';
    }
  });
  s += '<line x1="' + pl + '" x2="' + W + '" y1="' + (H - pb) + '" y2="' + (H - pb) + '" stroke="var(--ink)" stroke-width="1"/></svg>';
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
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex">
<title>${title}</title>${INK_HEAD}<style>${BASE_CSS}</style></head>
<body><main>${body}</main>
<script>const LANG_NAMES = ${JSON.stringify(LANG_NAMES)}; ${CHART_JS}</script>
<script>${script}</script></body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}

// MARK: Public numbers

export function publicPage(): Response {
  return page("Open Khutbah · in numbers", `
<a class="logo" href="/">${LOGO}</a>
<h1>Open Khutbah</h1>
<p class="sub" id="lead">Live translation of the Friday khutbah, free for every mosque.</p>
<div class="grid">
  <div class="tile"><div class="v" id="live">–</div><div class="l" id="l-live">live right now</div></div>
  <div class="tile"><div class="v" id="readers">–</div><div class="l" id="l-readers">people reading this week</div></div>
  <div class="tile"><div class="v" id="mosques">–</div><div class="l" id="l-mosques">mosques this week</div></div>
  <div class="tile"><div class="v" id="langs">–</div><div class="l" id="l-langs">languages</div></div>
  <div class="tile"><div class="v" id="countries">–</div><div class="l" id="l-countries">countries</div></div>
</div>
<div class="cards">
  <div class="sec"><h2 id="h-weeks">People reading per week</h2><div id="weeks"></div></div>
  <div class="sec"><h2 id="h-top">Most read languages</h2><div id="top"></div></div>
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
    ? '<p class="names">' + r.topLanguages.map(l => LANG_NAMES[l] || l).join(" · ") + '</p>'
    : '<div class="empty">' + (de ? "Noch keine Daten" : "No data yet") + '</div>';
}
load(); setInterval(load, 60000);`);
}

// MARK: One mosque

export function mosquePage(id: string): Response {
  return page("Open Khutbah · mosque report", `
<a class="logo" href="/">${LOGO}</a>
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
  if (!r.found) { c.innerHTML = '<div class="empty">' + T.nf + '</div>'; return; }
  document.getElementById("name").textContent = r.name || T.title;
  document.getElementById("place").textContent = [r.city, r.country].filter(Boolean).join(", ");
  if (r.hidden) { c.innerHTML = '<div class="empty">' + T.hidden + '</div>'; return; }
  const langs = {}; r.days.forEach(d => Object.entries(d.lang).forEach(([k, v]) => langs[k] = (langs[k] || 0) + v));
  const days = r.days.slice().reverse();
  c.innerHTML = '<div class="grid"><div class="tile"><div class="v">' + fmt(r.total) + '</div><div class="l">' + T.readers + '</div></div>'
    + '<div class="tile"><div class="v">' + fmt(r.days.reduce((a, d) => a + (d.khutbahs || 0), 0)) + '</div><div class="l">' + T.fridays + '</div></div>'
    + '<div class="tile"><div class="v">' + fmt(Object.keys(langs).length) + '</div><div class="l">' + T.langs + '</div></div></div>'
    + '<div class="cards"><div class="sec"><h2>' + T.perDay + '</h2><div id="per"></div></div><div class="sec"><h2>' + T.byLang + '</h2><div id="lang"></div></div></div>'
    + '<div class="sec list"><table><thead><tr><th>' + T.day + '</th><th class="num">' + T.readers.split(" ")[0] + '</th><th class="num">' + T.peak + '</th><th class="num">' + T.min + '</th></tr></thead><tbody>'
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
<meta name="robots" content="noindex"><title>Open Khutbah · Dashboard</title>${INK_HEAD}
<style>${STATUS_CSS}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--paper);color:var(--ink);font:17px/1.45 var(--sans);word-spacing:.06em;-webkit-font-smoothing:antialiased;-webkit-text-size-adjust:100%}
main{max-width:860px;margin:0 auto;padding:calc(20px + env(safe-area-inset-top)) 20px 72px}
.top{display:flex;justify-content:space-between;align-items:center;color:var(--soft);font-size:15px}
.top img,#login img{display:block;width:64px;height:auto}
h1{font-size:clamp(30px,4.6vw,42px);line-height:1.1;font-weight:540;letter-spacing:-.035em;margin:26px 0 24px;text-wrap:balance}
h1 em,.wh em{font-style:normal}
h2{font-size:26px;line-height:1.15;font-weight:560;letter-spacing:-.025em;margin:68px 0 6px}
.q{color:var(--soft);font-size:16px;margin:0 0 18px;max-width:40em}.q.in{margin:10px 0 0}
.strip{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:2px;border-radius:6px;overflow:hidden}
.strip div{background:var(--plane);padding:13px 14px 14px}
.strip .s-bad{box-shadow:inset 3px 0 var(--red)}.strip .s-warn{box-shadow:inset 3px 0 var(--warn)}
.strip span{display:block;font-size:15px;color:var(--soft)}
.strip b{display:block;text-wrap:balance;word-spacing:0;font-size:18px;line-height:1.3;font-weight:600;margin-top:2px;font-variant-numeric:tabular-nums}
.card{border-top:1px solid var(--line);padding-top:16px}.card+.card{margin-top:30px}.card>b{display:block;font-size:19px;font-weight:600;letter-spacing:-.01em}
#gs{border:0;padding:0}
.cols{display:flex;align-items:flex-end;gap:6px;height:170px}.cols.low{height:110px}
.col{flex:1;display:flex;flex-direction:column;justify-content:flex-end;align-items:center;height:100%;position:relative}
.col i{display:block;width:100%;background:var(--past)}
.col.last i{background:var(--ink)}
.col .n{font-size:15px;color:var(--soft);margin-bottom:4px;font-variant-numeric:tabular-nums}
.col.last .n{color:var(--ink);font-weight:650}
.axis{display:flex;gap:6px;margin-top:8px;border-top:1px solid var(--ink);padding-top:6px}.axis span{flex:1;text-align:center;font-size:15px;line-height:1.25;letter-spacing:-.02em;color:var(--soft)}.axis span:last-child{color:var(--ink);margin-left:-12px;text-align:right}
.sub2{display:flex;gap:8px 22px;flex-wrap:wrap;margin-top:18px;font-size:16px;color:var(--soft)}.sub2 b{color:var(--ink);font-weight:600}
.hb{display:grid;grid-template-columns:132px 1fr 50px;align-items:center;gap:12px;min-height:40px;font-size:16px;line-height:1.25}
.hb .l{color:var(--soft)}.hb .t{height:12px;background:var(--plane)}.hb .t i{display:block;height:100%;background:var(--ink)}
.hb .t i.n{background:var(--past)}.hb .t i.w{background:var(--warn)}.hb .t i.b{background:var(--red)}
.hb .v{text-align:right;font-weight:560;font-variant-numeric:tabular-nums}
.two{display:grid;grid-template-columns:1fr 1fr;gap:30px 44px}.two .card+.card{margin-top:0}.more{margin-top:30px}
.kv{display:flex;justify-content:space-between;align-items:center;gap:16px;min-height:50px;padding:10px 0;border-top:1px solid var(--line)}.kv:first-child{border-top:0}.card>.kv:first-child{margin-top:-14px}
.kv span{color:var(--soft)}.kv b{min-width:min-content;font-weight:600;text-align:right;font-variant-numeric:tabular-nums}
.spark{display:flex;align-items:flex-end;gap:2px;height:64px;margin-top:6px;border-bottom:1px solid var(--ink)}.spark i{flex:1;background:var(--past)}.spark i.over{background:var(--warn)}
table{width:100%;border-collapse:collapse;font-size:16px}
th{font-weight:450;font-size:15px;color:var(--soft);text-align:left;padding:0 0 10px}
td{padding:13px 0;border-top:1px solid var(--line);vertical-align:top}
td.r,th.r{text-align:right;font-variant-numeric:tabular-nums;padding-left:12px}
td small{display:block;color:var(--soft);font-size:15px;line-height:1.35;margin-top:2px}
.up{color:var(--ink);font-weight:600}.down{color:var(--warn);font-weight:600}.same{color:var(--soft)}
.wh{font-size:20px;line-height:1.4;letter-spacing:-.01em;margin-bottom:22px;color:var(--soft)}.wh em{color:var(--ink);font-weight:600}
.foot{margin-top:68px;color:var(--soft);font-size:15px;line-height:1.5}
.empty{color:var(--soft);padding:8px 0}
#login{max-width:360px;margin:9vh auto 0}#login .main{margin-top:14px}
.days{display:flex;gap:10px}.days input{flex:1;min-height:50px;padding:0 12px}#ol .kv{border:0;padding-bottom:0}
.days button,.kv button,.act{min-height:48px;padding:6px 16px;font:600 16px/1.25 var(--sans);border-radius:6px;border:0;background:var(--plane);color:var(--ink)}
.halt div{flex:1 1 140px}.halt .act{flex:none;max-width:46%}
.seg{display:flex;gap:3px;padding:3px;border-radius:6px;background:var(--plane)}.seg button{flex:1;min-height:48px;padding:4px 6px;font:560 16px/1.2 var(--sans);border-radius:4px;border:0;background:none;color:var(--soft)}.seg button[aria-pressed=true]{background:var(--ink);color:var(--paper);font-weight:600}
/* Stopped has to be seen from across the room: the whole block turns red. */
.halt{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:16px;padding:18px 16px;border-radius:6px;background:var(--plane)}.halt b{display:block;font-size:19px;line-height:1.25;font-weight:600;letter-spacing:-.01em}.halt span{display:block;margin-top:3px;color:var(--soft);font-size:16px;line-height:1.35}
.halt.off{background:var(--red)}.halt.off b,.halt.off span{color:var(--paper)}.halt.off .act{background:var(--paper);color:var(--ink)}
/* Dangerous: red outline. Asking once more: the same button, filled red. */
.act.red,.act[data-act=remove]{background:none;color:var(--red);box-shadow:inset 0 0 0 1.5px currentColor}
button.sure{background:var(--red)!important;color:var(--paper)!important;box-shadow:none!important}
.rp{padding:18px 0;border-top:1px solid var(--line)}.card>b+.rp,.rp:first-child{border-top:0;padding-top:12px}.rp:last-child{padding-bottom:0}.rp b{font-size:17px;font-weight:600}.rp small{display:block;color:var(--soft);font-size:15px;margin:2px 0 10px}.rp.log small{margin-bottom:0}
.rp blockquote{margin:10px 0;padding:0 0 0 14px;border-left:2px solid var(--past);overflow-wrap:anywhere}.rp .bt{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}
.nf label{display:block;font-size:16px;color:var(--soft);margin:22px 0 8px}.nf label:first-child{margin-top:0}
.nf .field{resize:vertical}
.nf .opt{display:flex;gap:14px;align-items:center;min-height:54px;margin:0;border-top:1px solid var(--line);font-size:17px;color:var(--ink)}.opt span{flex:1}.opt b{font-weight:560;font-variant-numeric:tabular-nums}.opt input{width:22px;height:22px;margin:0;accent-color:var(--ink)}
.nf .wide{margin-top:22px}
.wide{display:block;width:100%;min-height:58px;margin-top:10px;padding:8px 14px;font:600 18px/1.25 var(--sans);letter-spacing:-.01em;border:0;border-radius:6px;background:var(--plane);color:var(--ink)}.wide.go{background:var(--ink);color:var(--paper)}.wide:disabled{opacity:.45}
.nl{padding:14px 0;border-top:1px solid var(--line)}.nl:first-child{border-top:0;padding-top:0}.nl.past{margin-top:26px}.nl small{display:block;color:var(--soft);font-size:15px}.nl p{margin:2px 0 0;overflow-wrap:anywhere}.nl .kv{min-height:44px}.nl .kv:nth-of-type(1){border-top:0}
.nl [lang=ar]{font-family:Naskh,var(--sans);font-size:19px;line-height:1.7}
#err{color:var(--red);font-size:16px;margin-top:12px;min-height:24px}
@media (max-width:640px){.strip{grid-template-columns:repeat(2,minmax(0,1fr))}.two{grid-template-columns:1fr}td.r,th.r{padding-left:9px}.cols{height:140px;gap:3px}.axis{gap:3px}.col .n{letter-spacing:-.04em}.axis span:nth-last-child(even){visibility:hidden}}
</style></head><body><main>
<form id="login" style="display:none">${LOGO}<h1>Dashboard</h1><input id="pw" class="field" type="password" autocomplete="current-password" placeholder="Admin-Schlüssel" aria-label="Admin-Schlüssel"><button class="main">Öffnen</button><div id="err" aria-live="polite"></div></form>
<div id="dash" style="display:none">
 <div class="top">${LOGO}<span id="upd"></span></div>
 <h1 id="head"></h1>
 <div class="strip" id="strip"></div>
 <h2>Stopp und Meldungen</h2><p class="q">Der Stopp hält die Übersetzung überall an, bis du sie wieder einschaltest. Einzelne Khutbas kannst du entfernen: Ihr Text wird gelöscht und das Handy, das sie übersetzt hat, für 30 Tage gesperrt.</p>
 <div class="card" id="gs"></div><div class="card" id="gr"></div><div class="card" id="gm"></div>
 <h2>Wann wird übersetzt?</h2><p class="q">Gilt sofort für alle Handys. Die Kostengrenze am Tag bleibt in beiden Fällen gleich.</p>
 <div class="card"><div class="seg" id="gd"></div><div id="fd"><p class="q" style="margin:18px 0 12px">Für Eid oder einen Test kannst du einzelne Tage dazunehmen.</p><div class="days"><input id="od" class="field" type="date" aria-label="Tag"><button id="oa" type="button">Tag öffnen</button></div><div id="ol"></div></div></div>
 <h2>Updates</h2><p class="q">Du entscheidest bei jeder Version, was Leute mit einer älteren sehen. Neue Versionen starten mit „Pflicht“, sobald alle sie laden können.</p>
 <div class="card" id="gu"></div>
 <div id="nw" style="display:none"><h2>Mitteilung senden</h2><p class="q" id="nq"></p><div class="card" id="nc"></div></div>
 <h2>Wächst es?</h2><p class="q">Leser und Moscheen an den letzten Freitagen</p>
 <div class="card"><div class="cols" id="fr"></div><div class="axis" id="fra"></div><div class="sub2" id="frs"></div></div>
 <h2>Kommen die Leute wieder?</h2><p class="q">Leser am letzten Freitag, nach ihrem letzten Mitlesen</p>
 <div class="card" id="ret"></div>
 <h2>Ist die Übersetzung gut?</h2><p class="q">Zeit vom gesprochenen Satz bis zum Text, letzter Freitag</p>
 <div class="card" id="lat"></div>
 <div class="card" id="fl"></div>
 <h2>Was kostet es?</h2><p class="q">Letzter Freitag und die letzten 30 Tage</p>
 <div class="two"><div class="card" id="cost"></div><div class="card"><div class="kv"><span>Kosten pro Tag, 30 Tage</span></div><div class="spark" id="spark"></div><div class="q" id="sparkn" style="margin:10px 0 0"></div></div></div>
 <h2>Moscheen</h2><p class="q">Letzter Freitag im Vergleich zum Freitag davor. Ein Handy zählt am Tag nur in der ersten Moschee. Spitze: die meisten Mitleser gleichzeitig, ohne Fernseher und ohne das übersetzende Handy. Moscheen mit weniger als 5 Lesern sind ausgeblendet.</p>
 <div class="card"><table id="mt"></table></div>
 <h2>Sprachen</h2><p class="q">Worin am letzten Freitag gelesen wurde</p>
 <div class="card" id="langs"></div>
 <h2>Website</h2><p class="q">Letzte 7 Tage auf openkhutbah.com. Gezählt werden Besuche, nicht Personen.</p>
 <div class="card"><div class="wh" id="wh"></div><div class="cols low" id="wv"></div><div class="axis" id="wva"></div></div>
 <div class="two more"><div class="card"><div class="kv"><span>Wie weit die Leute kommen</span></div><div id="wf"></div></div><div class="card"><div class="kv"><span>Woher</span></div><table id="ws"></table></div></div>
 <div class="two more"><div class="card" id="wt"></div><div class="card" id="wp"></div></div>
 <p class="foot">Alle Zahlen sind anonym: Der Server zählt nur, wer wie oft dabei war, nie wer. Ob jemand wiederkommt, rechnet das Handy selbst aus. Neue Werte wie die Wiederkehr gibt es ab der nächsten App-Version.</p>
</div>
</main>
<script>
{
const $=id=>document.getElementById(id);
const LN=${JSON.stringify(LANG_NAMES)};
const DE={English:"Englisch",Deutsch:"Deutsch","Türkçe":"Türkisch",Arabic:"Arabisch",Bosnian:"Bosnisch",Albanian:"Albanisch",Kurdish:"Kurdisch",French:"Französisch",Dutch:"Niederländisch",Russian:"Russisch",Polish:"Polnisch",Spanish:"Spanisch",Italian:"Italienisch",Indonesian:"Indonesisch",Pashto:"Paschtu",Bengali:"Bengalisch",Chinese:"Chinesisch",Uzbek:"Usbekisch",Azerbaijani:"Aserbaidschanisch",Malay:"Malaiisch",Hindi:"Hindi",Tamil:"Tamil",Somali:"Somali",Swahili:"Suaheli",Hausa:"Hausa",Urdu:"Urdu","Dari/Farsi":"Dari/Farsi"};
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const nf=new Intl.NumberFormat("de-DE"),usd=v=>(v||0).toLocaleString("de-DE",{minimumFractionDigits:2,maximumFractionDigits:2})+"\u00a0$";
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
 $("ol").innerHTML=(list||[]).map(d=>'<div class="kv"><b>'+new Date(d+"T12:00:00Z").toLocaleDateString("de-DE",{weekday:"long",day:"numeric",month:"long"})+'</b><button type="button" data-d="'+esc(d)+'">Schließen</button></div>').join("");
}
async function openDay(day,on){
 const r=await fetch("/v1/admin/open",{method:"POST",headers:{"x-admin-key":key,"content-type":"application/json"},body:JSON.stringify({day,on})});
 if(r.ok)days((await r.json()).openDays);else $("ol").textContent="Hat nicht geklappt ("+r.status+").";
}
const WHY={wrong:"Übersetzung falsch",abuse:"Keine Khutba oder beleidigend",consent:"Moschee nicht einverstanden",other:"Etwas anderes"};
function guard(G){
 if(!G)return;
 const when=t=>new Date(t).toLocaleString("de-DE",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"});
 $("gs").innerHTML='<div class="halt'+(G.stopped?" off":"")+'"><div><b class="'+(G.stopped?"bad":"ok")+'">'+(G.stopped?"Übersetzung ist gestoppt":"Übersetzung läuft normal")+'</b><span>'+(G.stopped?"Niemand kann gerade übersetzen.":G.everyDay?"An allen Tagen.":"Freitags und an geöffneten Tagen.")+'</span></div><button type="button" class="act '+(G.stopped?"":"red")+'" data-act="stop" data-on="'+(G.stopped?"":"1")+'">'+(G.stopped?"Wieder einschalten":"Alles stoppen")+'</button></div>';
 $("gd").innerHTML=[["1","An allen Tagen"],["","Nur freitags"]].map(([v,t])=>'<button type="button" data-act="open" data-on="'+v+'" aria-pressed="'+(G.everyDay===!!v)+'">'+t+'</button>').join("");
 const UP={none:["Nichts","Niemand sieht etwas."],banner:["Banner","Kleines Banner, das man wegtippen kann."],must:["Pflicht","Wer eine ältere hat, muss erst aktualisieren. Nicht freitags und nie während einer Khutba."]};
 $("gu").innerHTML=(G.releases||[]).length?G.releases.map((r,i)=>'<div class="rp"><b>Version '+r.build+'</b><small>'+(i?"":"Neueste Version · ")+'seit '+new Date(r.since).toLocaleDateString("de-DE",{weekday:"short",day:"numeric",month:"short"})+'</small><div class="seg">'+Object.entries(UP).map(([h,[t]])=>'<button type="button" data-act="update" data-build="'+r.build+'" data-hint="'+h+'" aria-pressed="'+(r.hint===h)+'">'+t+'</button>').join("")+'</div><p class="q in">'+UP[r.hint][1]+'</p></div>').join(""):'<div class="empty">Noch keine Version. Neue erscheinen hier von selbst, sobald alle sie laden können.</div>';
 $("fd").style.display=G.everyDay?"none":"";
 $("gr").innerHTML='<b>Khutbas gerade</b>'+(G.running.length?G.running.map(e=>'<div class="rp"><b>'+esc(e.mosque||"Ohne Namen")+'</b><small>'+(e.live?"läuft":"Pause oder vorbei")+' · '+nf.format(e.listeners||0)+' dabei · seit '+when(e.since)+'</small><button type="button" class="act" data-act="remove" data-id="'+esc(e.session)+'">Entfernen</button></div>').join(""):'<div class="empty">Gerade läuft keine.</div>');
 $("gm").innerHTML='<b>Meldungen</b>'+(G.reports.length?G.reports.map(r=>'<div class="rp"><b>'+esc(WHY[r.reason]||r.reason)+'</b><small>'+when(r.at)+' · '+esc(r.mosque||"Moschee unbekannt")+(r.lang?' · gelesen auf '+esc(DE[LN[r.lang]]||LN[r.lang]||r.lang):"")+'</small>'+(r.note?'<div>„'+esc(r.note)+'“</div>':"")+(r.text.length?'<blockquote>'+r.text.map(esc).join("<br>")+'</blockquote>':"")+(r.from==="phone"&&r.text.length?'<small>Diese Sätze hat das Handy geschickt, wir können sie nicht prüfen.</small>':"")+'<div class="bt">'+(r.running?'<button type="button" class="act" data-act="remove" data-id="'+esc(r.session)+'">Khutba entfernen</button>':"")+'<button type="button" class="act" data-act="report-done" data-id="'+esc(r.id)+'">Erledigt</button></div></div>').join(""):'<div class="empty">Keine offenen Meldungen.</div>');
}
// Stopping and removing ask once more: the same button, filled red.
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
 const L=N.last,last=L?'<div class="nl'+(N.blocked&&!draft?'':' past')+'"><b>'+esc(L.title)+'</b><small>'+new Date(L.at).toLocaleString("de-DE",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"})+' · '+NT[L.to]+'</small>'
  +(L.error?'<p class="bad">Nicht gesendet: Apple lehnt unseren Schlüssel ab ('+esc(L.error)+').</p>':'<div class="kv"><span>Von Apple angenommen</span><b class="ok">'+nf.format(L.ok)+'</b></div>'+(L.gone?'<div class="kv"><span>Nicht mehr erreichbar, zum Beispiel App gelöscht</span><b>'+nf.format(L.gone)+'</b></div>':"")+(L.failed?'<div class="kv"><span>Hat nicht geklappt</span><b class="warn">'+nf.format(L.failed)+'</b></div>':"")+(L.done?"":'<p class="q" style="margin:4px 0 0">Wird noch gesendet …</p>'))+'</div>':"";
 const err=note?'<p class="'+(note.startsWith("✓")?"ok":"bad")+'" role="status" style="margin:14px 0 0">'+esc(note)+'</p>':"";
 if(draft){
  const n=N.counts[typed.to];
  $("nc").innerHTML=Object.keys(NL).map(l=>'<div class="nl"><small>'+NL[l]+'</small><div lang="'+l+'" dir="'+(l==="ar"?"rtl":"ltr")+'"><b>'+esc(draft.texts[l].title)+'</b><p>'+esc(draft.texts[l].body)+'</p></div></div>').join("")
   +(N.own?'<button type="button" class="wide" data-n="test">Erst nur an mein iPhone</button>':'<button type="button" class="wide" data-n="link">Mein iPhone für Proben verbinden</button>')
   +'<button type="button" class="wide go" data-n="send"'+(N.blocked||!n?" disabled":"")+'>An '+phones(n)+' senden</button><button type="button" class="wide" data-n="back">Text ändern</button>'+err+'<p class="q" style="margin:14px 0 0">Gesendet ist gesendet, zurückholen geht nicht.</p>';
  return;
 }
 $("nc").innerHTML=(N.ready?"":'<p class="warn" style="margin:0 0 20px">Es fehlt noch der Push-Schlüssel von Apple. Bis dahin kannst du nichts senden.</p>')
  +'<form class="nf" id="nform" style="max-width:none;margin:0"><label for="nt">Überschrift</label><input type="text" class="field" id="nt" maxlength="60" value="'+esc(typed.title)+'"><label for="nb">Text</label><textarea class="field" id="nb" rows="3" maxlength="200">'+esc(typed.body)+'</textarea><label>An wen?</label>'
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
 // The same button once more, filled red: like stopping and removing.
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
 $("head").innerHTML=last.readers?("Letzten Freitag lasen <em>"+nf.format(last.readers)+" Menschen</em> in "+nf.format(last.mosques)+" Moschee"+(last.mosques===1?"":"n")+" mit"+(ch===null?".":", "+(ch>=0?ch+"\u00a0% mehr":Math.abs(ch)+"\u00a0% weniger")+" als die Woche davor.")):"Noch kein Freitag mit Lesern.";
 // status strip
 const live=D.liveNow||0,lat=T.latAvgMs||0,err=T.errors||0,bud=D.dailyBudgetUsd||5,today=D.usdToday||0;
 const cls=(v,a,b)=>v<=a?"ok":v<=b?"warn":"bad";
 $("strip").innerHTML=[
  ["Live jetzt",live?(live+" Khutba"+(live===1?"":"s")+" · "+nf.format(D.readersNow||0)+" Leser"):"nichts live",live?"ok":""],
  ["Bis zum Text heute",lat?sec(lat):"–",lat?cls(lat,3000,6000):""],
  ["Fehler heute",nf.format(err)+(T.fallback?" · Whisper-Ersatz aktiv":""),cls(err,0,5)],
  ["Kosten heute",usd(today)+" von "+bud+"\u00a0$",cls(today/bud,.5,.8)]
 ].map(([l,v,c])=>'<div class="s-'+c+'"><span>'+l+'</span><b class="'+c+'">'+esc(v)+'</b></div>').join("");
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
 $("fl").innerHTML='<b>Letzte Fehler</b>'+(FL.length?FL.slice(0,12).map(f=>'<div class="rp log"><b>'+esc(FW[f.what]||f.what)+(f.n>1?" · "+nf.format(f.n)+"×":"")+'</b><small>'+new Date(f.at).toLocaleString("de-DE",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"})+(FY(f.why)?" · "+FY(f.why):"")+(f.why?" · Code "+esc(f.why):"")+'</small></div>').join(""):'<div class="empty">Keine in den letzten 14 Tagen.</div>');
 // cost
 const fc=costOf(last.day),c30=(D.costs||[]).slice(0,30).reduce((a,c)=>a+c.usd,0);
 $("cost").innerHTML=[["Letzter Freitag",usd(fc)],["Pro Khutba",last.sessions?usd(fc/last.sessions):"–"],["Pro Leser",last.readers?usd(fc/last.readers):"–"],["30 Tage gesamt",usd(c30)]].map(([l,v])=>'<div class="kv"><span>'+l+'</span><b>'+v+'</b></div>').join("");
 const cs=(D.costs||[]).slice(0,30).reverse(),cmx=Math.max(.01,...cs.map(c=>c.usd));
 $("spark").innerHTML=cs.map(c=>'<i class="'+(c.usd>=bud*.8?"over":"")+'" style="height:'+Math.max(4,c.usd/cmx*100)+'%" title="'+dd(c.day)+': '+usd(c.usd)+'"></i>').join("");
 $("sparkn").textContent="Höchster Tag "+usd(cmx)+" · Tagesgrenze "+bud+"\u00a0$";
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
<div style="display:flex;align-items:baseline;gap:12px;flex-wrap:wrap"><h1>Testlauf ${code.replace(/[^A-Za-z0-9-]/g, "")}</h1><span class="sub" id="upd" style="margin:0 0 24px">verbinde…</span></div>
<form id="login" style="max-width:360px;display:none">
  <h2>Passwort</h2>
  <input id="pw" class="field" type="password" autocomplete="current-password">
  <button class="main" style="margin-top:14px">Öffnen</button>
  <div class="note" id="err"></div>
</form>
<div id="dash" style="display:none">
  <div class="grid" id="tiles"></div>
  <div class="sec list" style="overflow-x:auto"><table id="rows"><thead><tr>
    <th class="num">#</th><th>Zeit</th><th class="num">Audio</th><th>Handy</th><th class="num">Erkennung</th><th class="num">Übersetzung</th><th class="num">Gesamt</th><th>Gehört (roh)</th><th>Übersetzt</th><th>Hinweise</th>
  </tr></thead><tbody></tbody></table></div>
  <footer>Aktualisiert sich alle 2 Sekunden. Testläufe werden 7 Tage gespeichert.</footer>
</div>
<style>
  main { max-width:1560px; } #err { color:var(--red); font-size:16px; }
  #tiles { grid-template-columns:repeat(auto-fit, minmax(138px, 1fr)); gap:24px 20px; margin-bottom:0; } #tiles .v { font-size:28px; }
  #rows { font-size:16px; } #rows td, #rows th { padding:12px 10px; } td { vertical-align:top; white-space:nowrap; }
  td.txt { min-width:240px; max-width:360px; white-space:normal; }
  td.ar { direction:rtl; text-align:right; font-family:Naskh, var(--sans); font-size:18px; line-height:1.7; }
  tr.bad td { background:color-mix(in srgb, var(--red) 9%, transparent); } tr.bad td:first-child { box-shadow:inset 3px 0 var(--red); }
  tr.warn td { background:var(--plane); } tr.warn td:first-child { box-shadow:inset 3px 0 var(--warn); }
  #rows .bad, #rows .warn { color:var(--ink); }
  .issue { display:block; color:var(--warn); } .issue.r { color:var(--red); font-weight:600; }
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
  document.getElementById("tiles").innerHTML = tiles.map(([l, v]) => '<div class="tile"><div class="v">' + esc(v) + '</div><div class="l">' + l + '</div></div>').join("");
  document.querySelector("#rows tbody").innerHTML = all.slice().reverse().map(e => {
    const is = issues(e), bad = is.some(x => x[1]), cl = e.client || {};
    const phone = [cl.level != null ? "Pegel " + Math.round(cl.level * 100) : "", cl.queuedMs != null ? "wartete " + s1(cl.queuedMs) : "", cl.prevRoundTripMs != null ? "vorher " + s1(cl.prevRoundTripMs) : ""].filter(Boolean).join("<br>");
    const outText = (e.out || []).map(s => (s.isQuran ? "📖 " : "") + esc(s.english)).join("<br>") + (e.pending ? '<div class="note">offen: <span dir="rtl">' + esc(e.pending.slice(-80)) + '</span></div>' : "");
    return '<tr class="' + (bad ? "bad" : is.length ? "warn" : "") + '"><td class="num">' + e.seq + '</td><td>' + new Date(e.at).toLocaleTimeString("de-DE") + '</td><td class="num">' + (e.audioSec ?? "–") + ' s</td><td>' + phone
      + '</td><td class="num">' + s1(e.sttMs) + '<div class="note">' + esc(e.engine || "") + '</div></td><td class="num">' + s1(e.translateMs) + '</td><td class="num"><b>' + s1(e.totalMs) + '</b></td>'
      + '<td class="txt ar">' + esc(e.heard) + '</td><td class="txt">' + outText + '</td><td>' + is.map(([t, r]) => '<span class="issue' + (r ? " r" : "") + '">' + esc(t) + '</span>').join("") + '</td></tr>';
  }).join("");
}
load(); setInterval(() => { if (key) load(); }, 2000);`, "de");
}
