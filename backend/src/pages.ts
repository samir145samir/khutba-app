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
  sw: "Swahili", ha: "Hausa", zh: "Chinese", auto: "automatic",
};

const BASE_CSS = `
  :root { --bg:#F4EEE3; --card:#fff; --text:#1E2430; --sec:#6B6458; --line:#E6DCCB; --grid:#EEE6D8; --accent:#9A6A22; --accent2:#C9A465; --live:#C2402F; }
  @media (prefers-color-scheme: dark) { :root { --bg:#0C1726; --card:#14243A; --text:#F1ECE2; --sec:#9AA6B8; --line:#22344E; --grid:#1C2D45; --accent:#D8AE5A; --accent2:#8E7440; --live:#E2604E; } }
  * { box-sizing:border-box; }
  body { margin:0; background:var(--bg); color:var(--text); font:15px/1.45 -apple-system, system-ui, "Segoe UI", Roboto, sans-serif; }
  main { max-width:1080px; margin:0 auto; padding:20px 16px 60px; }
  h1 { font:600 26px Georgia, serif; margin:6px 0 2px; }
  h2 { font-size:15px; margin:0 0 10px; }
  .sub { color:var(--sec); margin:0 0 18px; }
  .grid { display:grid; grid-template-columns:repeat(auto-fit, minmax(150px, 1fr)); gap:12px; margin-bottom:12px; }
  .cards { display:grid; grid-template-columns:repeat(auto-fit, minmax(320px, 1fr)); gap:12px; }
  .card { background:var(--card); border:1px solid var(--line); border-radius:14px; padding:14px 16px; }
  .tile .v { font:600 30px/1.1 Georgia, serif; font-variant-numeric:tabular-nums; }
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
<footer id="foot">Counted anonymously: no names, no accounts, no tracking of where anyone is. Updated live.</footer>`, `
const de = (navigator.language || "").startsWith("de");
if (de) {
  const t = { lead: "Live-Übersetzung der Freitagspredigt, kostenlos für jede Moschee.", "l-live": "gerade live", "l-readers": "Leser diese Woche",
    "l-mosques": "Moscheen diese Woche", "l-langs": "Sprachen", "l-countries": "Länder", "h-weeks": "Leser pro Woche", "h-top": "Meistgelesene Sprachen",
    foot: "Anonym gezählt: keine Namen, keine Konten, kein Verfolgen, wo jemand ist. Live aktualisiert." };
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
<footer id="foot">Counted anonymously: how many phones read along, never who. Mosques appear only once at least 5 people have read along.</footer>`, `
const ID = ${JSON.stringify(id)};
const de = (navigator.language || "").startsWith("de");
const T = de ? { readers: "Leser insgesamt", fridays: "Khutbas", langs: "Sprachen", perDay: "Leser pro Khutba", byLang: "Gelesen auf", day: "Datum", min: "Minuten", peak: "gleichzeitig", ch: { app: "App", web: "Browser", tv: "TV" },
  hidden: "Dieser Bericht erscheint, sobald mindestens 5 Personen mitgelesen haben.", nf: "Moschee nicht gefunden.", foot: "Anonym gezählt: wie viele Handys mitlesen, nie wer. Moscheen erscheinen erst ab 5 Lesern.", title: "Moschee-Bericht" }
  : { readers: "readers in total", fridays: "khutbahs", langs: "languages", perDay: "Readers per khutbah", byLang: "Read in", day: "Date", min: "Minutes", peak: "at once", ch: { app: "App", web: "Browser", tv: "TV" },
  hidden: "This report appears once at least 5 people have read along.", nf: "Mosque not found.", foot: document.getElementById("foot").textContent, title: "Mosque report" };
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
  return page("Open Khutbah · Dashboard", `
<div style="display:flex;align-items:baseline;gap:12px;flex-wrap:wrap"><h1>Dashboard</h1><span class="sub" id="upd" style="margin:0"></span></div>
<form id="login" class="card" style="max-width:360px;display:none;margin-top:16px">
  <h2>Passwort</h2>
  <input id="pw" type="password" autocomplete="current-password" style="width:100%;font:inherit;padding:8px;border-radius:8px;border:1px solid var(--line);background:var(--bg);color:var(--text)">
  <button style="margin-top:10px;font:inherit;padding:8px 14px;border-radius:8px;border:0;background:var(--accent);color:#fff">Öffnen</button>
  <div class="note" id="err"></div>
</form>
<div id="dash" style="display:none">
  <div class="grid">
    <div class="card tile"><div class="v" id="t-live">–</div><div class="l">gerade live</div></div>
    <div class="card tile"><div class="v" id="t-wau">–</div><div class="l">Leser diese Woche</div></div>
    <div class="card tile"><div class="v" id="t-mau">–</div><div class="l">aktive Geräte diesen Monat</div></div>
    <div class="card tile"><div class="v" id="t-mosq">–</div><div class="l">Moscheen diese Woche</div></div>
    <div class="card tile"><div class="v" id="t-back">–</div><div class="l">kommen wieder (Anteil der Starts)</div></div>
    <div class="card tile"><div class="v" id="t-cost">–</div><div class="l" id="l-cost">Kosten 30 Tage</div></div>
  </div>
  <div class="cards">
    <div class="card"><h2>Leser pro Woche</h2><div id="c-weeks"></div><div class="note">Hauptkennzahl. Jedes Handy zählt pro Woche einmal.</div></div>
    <div class="card"><h2>Leser pro Tag (30 Tage)</h2><div id="c-days"></div></div>
    <div class="card"><h2>Wiederkehr (App-Starts, 30 Tage)</h2><div id="c-ret"></div><div class="note">Das Handy meldet nur die Kategorie, der Server verknüpft nichts.</div></div>
    <div class="card"><h2>Uhrzeit (deine Zeitzone)</h2><div id="c-hour"></div></div>
    <div class="card"><h2>Übersetzt in</h2><div id="c-lang"></div></div>
    <div class="card"><h2>Gesprochene Sprache</h2><div id="c-src"></div><div class="note">Nur wenn sie in der App fest eingestellt ist, sonst „automatisch“.</div></div>
    <div class="card"><h2>Länder</h2><div id="c-country"></div></div>
    <div class="card"><h2>Städte</h2><div id="c-city"></div></div>
    <div class="card"><h2>Wie gelesen wird</h2><div id="c-ch"></div></div>
    <div class="card"><h2>Funktionen</h2><div id="c-ev"></div></div>
    <div class="card"><h2>Verzögerung bis zum Text</h2><div id="c-lat"></div><div class="note" id="n-lat"></div></div>
    <div class="card"><h2>Fehler</h2><div id="c-err"></div></div>
    <div class="card"><h2>Kosten pro Tag ($)</h2><div id="c-cost"></div><div class="note" id="n-cost"></div></div>
    <div class="card"><h2>App-Versionen</h2><div id="c-ver"></div></div>
  </div>
  <div class="card" style="margin-top:12px"><h2>Moscheen (30 Tage)</h2><div id="t-mosques"></div><div class="note" id="n-small"></div></div>
  <footer>Alle Zahlen anonym: keine Geräte-IDs, keine Standorte von Handys, Zeiten pro Stunde. Moscheen erst ab 5 Lesern einzeln.</footer>
</div>`, `
const EV = { open: "App geöffnet", manuscript_saved: "Manuskript gespeichert", shared_pdf: "PDF geteilt", shared_text: "Text geteilt", shared_link: "Live-Link geteilt",
  tv_link: "TV-Link geöffnet", summary_viewed: "Zusammenfassung gelesen", feedback_up: "Daumen hoch", feedback_down: "Daumen runter", mosque_report: "Moschee-Bericht geöffnet",
  host_takeover: "Backup-Handy übernommen", mosques_active: "Moschee-Tage" };
const RET = { new: "neu", same_week: "diese Woche schon da", last_week: "letzte Woche da", "2_4_weeks": "vor 2–4 Wochen", lapsed: "länger weg" };
const CH = { app: "App", web: "Browser", tv: "TV-Bildschirm" };
const ERR = { speech: "Spracherkennung", translation: "Übersetzung", stt_fallback: "Cloudflare-Spracherkennung → Ersatz OpenAI" };
let key = (() => { try { return localStorage.getItem("kl-admin") || ""; } catch { return ""; } })();
const login = document.getElementById("login");
login.onsubmit = e => { e.preventDefault(); key = document.getElementById("pw").value; load(); };
async function load() {
  const r = await fetch("/v1/admin", { headers: { "x-admin-key": key } });
  if (!r.ok) { login.style.display = "block"; document.getElementById("dash").style.display = "none";
    document.getElementById("err").textContent = r.status === 503 ? "Dashboard ist aus: ADMIN_KEY ist auf dem Server nicht gesetzt." : (key ? "Falsches Passwort." : ""); return; }
  try { localStorage.setItem("kl-admin", key); } catch {}
  login.style.display = "none"; document.getElementById("dash").style.display = "block";
  render(await r.json());
}
function render(d) {
  const s = d.stats, t = s.totals30, wk = s.weeks[s.weeks.length - 1] || {}, mo = s.months[s.months.length - 1] || {};
  document.getElementById("upd").textContent = "Stand " + new Date().toLocaleTimeString("de-DE", { hour: "2-digit", minute: "2-digit" }) + " Uhr";
  document.getElementById("t-live").textContent = fmt(d.liveNow);
  document.getElementById("t-wau").textContent = fmt(wk.readers);
  document.getElementById("t-mau").textContent = fmt(mo.active);
  document.getElementById("t-mosq").textContent = fmt(wk.mosques);
  const r = t.ret, starts = Object.values(r).reduce((a, b) => a + b, 0);
  document.getElementById("t-back").textContent = starts ? Math.round(100 * (starts - (r.new || 0)) / starts) + " %" : "–";
  const usd = d.costs.reduce((a, c) => a + c.usd, 0);
  document.getElementById("t-cost").textContent = "$" + usd.toFixed(2);
  document.getElementById("l-cost").textContent = "Kosten 30 Tage" + (t.readers ? " · " + (100 * usd / t.readers).toFixed(1) + " ct pro Leser" : "");
  bars("c-weeks", s.weeks.map(w => w.key.slice(5)), s.weeks.map(w => w.readers || 0), { tipLabels: s.weeks.map(w => w.key) });
  bars("c-days", s.days.map(x => x.day.slice(8) + "." + x.day.slice(5, 7) + "."), s.days.map(x => x.readers), { tipLabels: s.days.map(x => x.day) });
  hbars("c-ret", Object.fromEntries(Object.entries(r).map(([k, v]) => [RET[k] || k, v])));
  // Hours are stored in UTC; shown in the viewer's time zone.
  const off = -new Date().getTimezoneOffset() / 60, hours = Array(24).fill(0);
  Object.entries(t.hour).forEach(([h, v]) => hours[((+h + off) % 24 + 24) % 24] += v);
  bars("c-hour", hours.map((_, i) => String(i)), hours, { tipLabels: hours.map((_, i) => i + ":00"), height: 140 });
  hbars("c-lang", t.lang, { name: k => LANG_NAMES[k] || k, other: "Andere" });
  hbars("c-src", t.src, { name: k => LANG_NAMES[k] || k, empty: "Alles automatisch erkannt" });
  const dn = (() => { try { return new Intl.DisplayNames(["de"], { type: "region" }); } catch { return null; } })();
  hbars("c-country", t.country, { name: k => (dn && /^[A-Z]{2}$/.test(k) ? dn.of(k) : k), other: "Andere" });
  hbars("c-city", t.city, { other: "Andere", max: 10 });
  hbars("c-ch", Object.fromEntries(Object.entries(t.ch).map(([k, v]) => [CH[k] || k, v])));
  hbars("c-ev", Object.fromEntries(Object.entries(t.ev).map(([k, v]) => [EV[k] || k, v])), { max: 12 });
  hbars("c-lat", Object.fromEntries(["<2s", "2-4s", "4-8s", ">8s"].map(k => [k.replace("s", " s"), t.lat[k] || 0])));
  document.getElementById("n-lat").textContent = t.latAvgMs ? "Durchschnitt " + (t.latAvgMs / 1000).toFixed(1) + " s nach Ende eines Audio-Stücks" : "";
  hbars("c-err", Object.fromEntries(Object.entries(t.err).map(([k, v]) => [ERR[k] || k, v])), { empty: "Keine Fehler" });
  const costs = d.costs.slice().reverse();
  bars("c-cost", costs.map(c => c.day.slice(8)), costs.map(c => c.usd * 100), { tipLabels: costs.map(c => c.day), unit: "ct", axis: v => v.toFixed(v < 10 ? 1 : 0), empty: "Noch keine Kosten" });
  // tooltip values in cents with one decimal
  document.getElementById("n-cost").textContent = "Not-Aus bei $" + d.dailyBudgetUsd + " pro Tag.";
  hbars("c-ver", t.ver);
  const m = s.mosques;
  document.getElementById("t-mosques").innerHTML = m.length
    ? '<table><thead><tr><th>Moschee</th><th>Ort</th><th class="num">Leser</th><th class="num">Khutbas</th><th class="num">max. gleichzeitig</th><th class="num">Min.</th></tr></thead><tbody>'
      + m.map(x => '<tr><td><a href="/m/' + x.id + '" target="_blank">' + (x.name || "ohne Namen") + '</a></td><td>' + [x.city, x.country].filter(Boolean).join(", ") + '</td><td class="num">' + fmt(x.readers) + '</td><td class="num">' + fmt(x.khutbahs) + '</td><td class="num">' + fmt(x.peak) + '</td><td class="num">' + fmt(x.minutes) + '</td></tr>').join("")
      + '</tbody></table>'
    : '<div class="empty">Noch keine Moschee mit mindestens 5 Lesern</div>';
  document.getElementById("n-small").textContent = s.smallMosques.count ? (s.smallMosques.count === 1 ? "1 weitere Moschee" : s.smallMosques.count + " weitere Moscheen") + " mit zusammen " + s.smallMosques.readers + (s.smallMosques.readers === 1 ? " Leser" : " Lesern") + " (unter 5 Lesern, darum nicht einzeln)." : "";
}
let last; const _render = render; render = d => { last = d; _render(d); };
addEventListener("resize", () => { if (last) _render(last); });
load(); setInterval(() => { if (key) load(); }, 60000);`, "de");
}

// MARK: Test run, live view for the laptop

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
  if (e.engine === "openai-fallback") out.push(["OpenAI-Ersatz", 0]);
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
  const errs = E.filter(e => e.error).length, slow = E.filter(e => e.totalMs > 8000).length, oai = E.filter(e => e.engine === "openai-fallback").length;
  const empty = E.filter(e => e.heard === "").length, audio = E.reduce((a, e) => a + (e.audioSec || 0), 0), usd = E.reduce((a, e) => a + (e.usd || 0), 0);
  const last = E[E.length - 1] || {}, c = last.client || {};
  const tiles = [["Abschnitte", E.length], ["Audio", Math.round(audio / 60) + " Min."], ["Median bis Text", s1(med(tot))], ["90 % unter", s1(p90(tot))],
    ["Median Erkennung", s1(med(stt))], ["Median Übersetzung", s1(med(tr))], ["Langsam (> 8 s)", slow], ["Fehler", errs], ["OpenAI-Ersatz", oai], ["Nichts erkannt", empty],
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
