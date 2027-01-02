// Makes what public/ needs before a deploy or a local start (wrangler.toml runs it):
//   index.html, en/, tr/, pl/index.html       from index.template.html + parts/ + strings.json (Polish: strings.pl.json)
//   sitemap.xml                               the pages for search engines
//   assets/quran/*.json                       the app's Quran data for browsers
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";
import { map } from "./map.mjs";

const here = path.dirname(fileURLToPath(import.meta.url)), pub = path.join(here, "../public");
const web = fs.readFileSync(path.join(here, "../src/web.ts"), "utf8");
const LANGS = ["de", "en", "tr", "pl"], NAMES = { de: "Deutsch", en: "English", tr: "Türkçe", pl: "Polski" };

// MARK: Start pages

// The first screen (opening.*) and everything below it (sections.*) are in parts/.
const template = fs.readFileSync(path.join(here, "index.template.html"), "utf8")
  .replace(/\{\{>([\w.]+)\}\}/g, (_, f) => fs.readFileSync(path.join(here, "parts", f), "utf8"));
const strings = JSON.parse(fs.readFileSync(path.join(here, "strings.json"), "utf8"));
const reading = [...web.slice(web.indexOf("export const LANGS"), web.indexOf("];")).matchAll(/\["([a-z]{2})", "([^"]+)"\]/g)].map((m) => [m[1], m[2]]);
const polish = JSON.parse(fs.readFileSync(path.join(here, "strings.pl.json"), "utf8"));
// Polish letters: the main font files do not have them.
const POLISH_FONTS = [["Atkinson", "atk-400-pl", 400], ["Atkinson", "atk-700-pl", 700], ["Kufi", "reem-600-pl", 600]]
  .map(([name, file, weight]) => `@font-face{font-family:${name};src:url(/assets/${file}.woff2) format("woff2");font-weight:${weight};unicode-range:U+0104-0107,U+0118-0119,U+0141-0144,U+015A-015B,U+0179-017C}\n`).join("");
/** Pictures in this language, else the English ones. Messengers need the shared one as JPEG; the app's come by day and by night. */
const pics = (name, lang) => ((name === "share" ? [".jpg"] : [".webp", "-night.webp"]).every((end) => fs.existsSync(path.join(pub, `assets/${name}-${lang}${end}`))) ? lang : "en");
if (reading.length !== 27) throw new Error(`27 languages expected on the start page, found ${reading.length}`);
const demo = JSON.parse(template.match(/const SUBS=(\[.*?\]), ENV=/)[1]);

function head(lang, title, text) {
  const pic = `https://openkhutbah.com/assets/share-${pics("share", lang)}.jpg`;
  return `<link rel="icon" href="/favicon.ico" sizes="48x48"><link rel="icon" href="/assets/icon-192.png" type="image/png"><link rel="apple-touch-icon" href="/assets/apple-touch-icon.png">
<meta name="description" content="${text}"><meta property="og:type" content="website"><meta property="og:site_name" content="Open Khutbah"><meta property="og:title" content="${title}"><meta property="og:description" content="${text}">
<meta property="og:image" content="${pic}"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta name="twitter:card" content="summary_large_image">`;
}

// The button as the server will set it (wrangler.toml), so it is right before any script runs.
const toml = fs.readFileSync(path.join(here, "../wrangler.toml"), "utf8"), setting = (n) => toml.match(new RegExp(`^${n} = "(.*)"`, "m"))[1];
const ctaState = setting("APP_STORE_STATE"), ctaUrl = setting("APP_STORE_URL"), CTA_TEXT = { soon: "soon", beta: "beta", preorder: "pre", live: "get" };

LANGS.forEach((lang, i) => {
  const s = Object.fromEntries(Object.entries(strings).map(([k, v]) => [k, lang === "pl" ? polish[k] : v[i]]));
  Object.assign(s, {
    lang, pics: pics("app-live", lang), fonts: lang === "pl" ? POLISH_FONTS : "", path: lang === "de" ? "/" : `/${lang}/`,
    head: head(lang, s.h1.replace(/\.$/, ""), `${s.h1sub} ${s.endsub}`),
    switch: LANGS.filter((l) => l !== lang).map((l) => `<a class="sw" lang="${l}" hreflang="${l}" href="${l === "de" ? "/?l=de" : `/${l}/`}" aria-label="${NAMES[l]}">${l.toUpperCase()}</a>`).join(""),
    langlist: reading.map(([c, n]) => `<bdi lang="${c}">${n}</bdi>`).join(""),
    ctaState, ctaText: s[CTA_TEXT[ctaState]], betaHidden: ctaState === "beta" ? "" : "hidden",
    ctaAttr: `data-state="${ctaState}"` + (ctaState !== "soon" && ctaUrl ? ` href="${ctaUrl}" target="_blank" rel="noopener"` : ""),
    map: map({ yours: s.mapYours, other: s.mapOther, you: s.mapYou, host: s.mapHost, langs: ["Shqip", "Türkçe", "English", "Français", "اردو", "Deutsch", "Bosanski"].filter((n) => n !== NAMES[lang]).slice(0, 6) }),
    tvline1: demo[5][lang], tvline2: demo[6][lang],
  });
  const html = template.replace(/\{\{(\w+)\}\}/g, (_, k) => { if (s[k] === undefined) throw new Error(`no text for {{${k}}} in ${lang}`); return s[k]; });
  const file = path.join(pub, lang === "de" ? "" : lang, "index.html");
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, html);
});

// MARK: For search engines (public/robots.txt names it)

const site = "https://openkhutbah.com", start = (l) => `${site}${l === "de" ? "/" : `/${l}/`}`;
const both = LANGS.map((l) => `<xhtml:link rel="alternate" hreflang="${l}" href="${start(l)}"/>`).join("");
fs.writeFileSync(path.join(pub, "sitemap.xml"), `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${LANGS.map((l) => `<url><loc>${start(l)}</loc>${both}</url>`).join("\n")}
${["hilfe", "support?lang=en", "datenschutz", "privacy?lang=en", "nutzungsbedingungen", "terms?lang=en", "quellen", "sources?lang=en"].map((p) => `<url><loc>${site}/${p}</loc></url>`).join("\n")}
</urlset>
`);

// MARK: Quran (Arabic text and the verified translations, one file each)

const data = path.join(here, "../../Packages/KhutbaCore/Sources/KhutbaCore/Resources"), out = path.join(pub, "assets/quran");
fs.mkdirSync(out, { recursive: true });
const quran = JSON.parse(fs.readFileSync(path.join(data, "quran.json"), "utf8"));
const save = (name, value) => fs.writeFileSync(path.join(out, `${name}.json`), JSON.stringify(value));
// The source writes the open tanween with signs that only its own font draws as
// tanween (others show an inverted damma or a box): the Unicode signs instead.
const OPEN = { "\u0657": "\u08F0", "\u065E": "\u08F1", "\u0656": "\u08F2" };
const signs = (t) => t.replace(/[\u0656\u0657\u065E]/g, (c) => OPEN[c]);
save("ar", { names: quran.surahs.map((s) => s.name), ar: quran.surahs.map((s) => s.v.map((v) => signs(v[0]))) });
save("en", quran.surahs.flatMap((s) => s.v.map((v) => v[1])));
for (const f of fs.readdirSync(path.join(data, "translations"))) {
  const verses = JSON.parse(zlib.inflateRawSync(fs.readFileSync(path.join(data, "translations", f)))).verses;
  if (verses.length !== 6236) throw new Error(`${f}: ${verses.length} verses`);
  save(f.split(".")[0], verses);
}
