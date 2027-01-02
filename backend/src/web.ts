/**
 * Read the live khutbah in a browser (any phone, Android included) and a big
 * screen view for a TV in the mosque. The pages themselves are in
 * public/assets/live.js and live.css; here is only the frame around them.
 */

export const LANGS: [string, string][] = [
  ["en", "English"], ["de", "Deutsch"], ["tr", "Türkçe"], ["fa", "دری / فارسی"], ["ps", "پښتو"], ["ur", "اردو"],
  ["ar", "العربية"], ["bs", "Bosanski"], ["sq", "Shqip"], ["ku", "Kurdî"], ["nl", "Nederlands"], ["fr", "Français"],
  ["es", "Español"], ["it", "Italiano"], ["ru", "Русский"], ["pl", "Polski"], ["uz", "Oʻzbekcha"], ["az", "Azərbaycanca"],
  ["id", "Bahasa Indonesia"], ["ms", "Bahasa Melayu"], ["bn", "বাংলা"], ["hi", "हिन्दी"], ["ta", "தமிழ்"],
  ["so", "Soomaali"], ["sw", "Kiswahili"], ["ha", "Hausa"], ["zh", "中文"],
];

/** Where the verses come from, all from QuranEnc.com: translator, version, name
 *  of the edition there (as in the app, QuranIndex.swift). Polish is missing:
 *  QuranEnc has none, so its readers see the verses in English. */
export const QURAN_SOURCES: Record<string, [string, string, string]> = {
  en: ["Noor International Center (Saheeh International)", "1.1.2", "english_saheeh"],
  de: ["Frank Bubenheim, Nadeem Elyas", "1.1.6", "german_bubenheim"],
  tr: ["Rowwad Translation Center", "1.0.4", "turkish_rwwad"],
  fa: ["Rowwad Translation Center", "1.1.3", "persian_ih"],
  ps: ["Rowwad Translation Center", "1.0.1", "pashto_rwwad"],
  ur: ["Muhammad Junagarhi", "1.1.3", "urdu_junagarhi"],
  bs: ["Muhammad Mahanovic", "1.1.1", "bosnian_mihanovich"],
  sq: ["Hassan Nahi", "1.1.0", "albanian_nahi"],
  ku: ["Muhammad Salih Bamoki", "1.1.1", "kurdish_bamoki"],
  nl: ["Rowwad Translation Center", "2.0.10", "dutch_center"],
  fr: ["Noor International Center", "1.0.0", "french_montada"],
  es: ["Noor International Center", "1.0.1", "spanish_montada_eu"],
  it: ["Rowwad Translation Center", "1.0.2", "italian_rwwad"],
  ru: ["Rowwad Translation Center", "1.0.1", "russian_rwwad"],
  uz: ["Rowwad Translation Center", "1.0.4", "uzbek_rwwad"],
  az: ["Ali Khan Musayev", "1.0.4", "azeri_musayev"],
  id: ["Ministry of Religious Affairs", "1.0.1", "indonesian_affairs"],
  ms: ["Abdullah Basumayyah", "1.0.0", "malay_basumayyah"],
  bn: ["Rowwad Translation Center", "1.1.4", "bengali_rwwad"],
  hi: ["Azizul Haq Al-Omari", "1.1.5", "hindi_omari"],
  ta: ["Omar Sharif", "1.0.3", "tamil_omar"],
  so: ["Abdullah Hasan Yaqoub", "1.0.28", "somali_yacob"],
  sw: ["Ali Mohsin Al-Barwani", "1.0.1", "swahili_barawani"],
  ha: ["Abu Bakr Jumi", "1.2.3", "hausa_gummi"],
  zh: ["Muhammad Makeen", "1.0.2", "chinese_makin"],
};

/** Who translated the verses, for the line above them. */
export const TRANSLATORS: Record<string, string> = {
  ...Object.fromEntries(Object.entries(QURAN_SOURCES).map(([l, s]) => [l, s[0]])), en: "Saheeh International",
};

export function shortCode(sessionId: string): string {
  return sessionId.replace(/-/g, "").slice(0, 6).toUpperCase();
}

export type SiteLang = "de" | "en" | "tr" | "ar" | "pl";

/** Language of the visitor among the ones we have texts for. */
export function siteLang(request: Request, among: SiteLang[] = ["de", "en", "tr", "ar", "pl"]): SiteLang {
  for (const part of (request.headers.get("accept-language") ?? "").toLowerCase().split(",")) {
    const l = part.trim().slice(0, 2) as SiteLang;
    if (among.includes(l)) return l;
  }
  return "en";
}

/** Icons and the picture messengers show for a shared link. */
export function headTags(title: string, description: string, lang: string): string {
  const pic = `https://openkhutbah.com/assets/share-${["de", "tr", "pl"].includes(lang) ? lang : "en"}.jpg`;
  return `<link rel="icon" href="/favicon.ico" sizes="48x48"><link rel="icon" href="/assets/icon-192.png" type="image/png"><link rel="apple-touch-icon" href="/assets/apple-touch-icon.png">
<meta name="description" content="${description}"><meta property="og:type" content="website"><meta property="og:site_name" content="Open Khutbah">
<meta property="og:title" content="${title}"><meta property="og:description" content="${description}"><meta property="og:image" content="${pic}"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta name="twitter:card" content="summary_large_image">`;
}

const SHARE: Record<SiteLang, [string, string]> = {
  de: ["Khutba live mitlesen", "Die Freitagspredigt Satz für Satz in deiner Sprache. Kostenlos, ohne App."],
  en: ["Read the khutbah live", "The Friday sermon sentence by sentence in your language. Free, no app needed."],
  tr: ["Hutbeyi canlı oku", "Cuma hutbesi cümle cümle kendi dilinde. Ücretsiz, uygulama gerekmez."],
  pl: ["Czytaj chutbę na żywo", "Piątkowe kazanie zdanie po zdaniu w Twoim języku. Bezpłatnie, bez aplikacji."],
  ar: ["اقرأ الخطبة مباشرةً", "خطبة الجمعة جملةً جملة بلغتك. مجانًا ومن دون تطبيق."],
};

const LOOK = `<link rel="preload" href="/assets/instrument.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/assets/ink.css"><link rel="stylesheet" href="/assets/live.css">`;

/** A drawing for day and night; it says nothing that the text does not say. */
const picture = (name: string, w: number, h: number, cls = ""): string =>
  `<picture><source srcset="/assets/ink/${name}-night.webp" media="(prefers-color-scheme:dark)"><img src="/assets/ink/${name}.webp" width="${w}" height="${h}" alt=""${cls && ` class="${cls}"`}></picture>`;

/** `session`: a khutbah that is known. `code`: the fixed address of a mosque's
 *  screen, which waits for the next khutbah there by itself. */
export function livePage(request: Request, at: { session: string | null; code: string | null; tv: boolean }): Response {
  const lang = siteLang(request), [title, text] = SHARE[lang];
  const config = { session: at.session, code: at.code, short: at.session ? shortCode(at.session) : "", tv: at.tv, langs: LANGS, translators: TRANSLATORS };
  const html = `<!DOCTYPE html>
<html lang="${lang}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${title} · Open Khutbah</title><meta name="robots" content="noindex">
${headTags(title, text, lang)}
${LOOK}</head>
<body class="${at.tv ? "tv " : ""}blank">
<header><div class="name"><b>Open Khutbah</b><i id="dot" class="dot"></i><span id="status" aria-live="polite"></span></div>${at.tv && at.code ? `<button type="button" id="pairbtn"></button>` : ""}
${at.tv ? `<button type="button" id="setbtn"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10.1 4.9L10.2 1.8L13.8 1.8L13.9 4.9L15.7 5.6L18.0 3.5L20.5 6.0L18.4 8.3L19.1 10.1L22.2 10.2L22.2 13.8L19.1 13.9L18.4 15.7L20.5 18.0L18.0 20.5L15.7 18.4L13.9 19.1L13.8 22.2L10.2 22.2L10.1 19.1L8.3 18.4L6.0 20.5L3.5 18.0L5.6 15.7L4.9 13.9L1.8 13.8L1.8 10.2L4.9 10.1L5.6 8.3L3.5 6.0L6.0 3.5L8.3 5.6Z"/><circle cx="12" cy="12" r="3.2"/></svg><span></span></button><div class="join"><div><span data-w="scan"></span><span class="addr"></span></div><div class="qr"></div></div>` : `<select id="lang" aria-label="Language"></select>`}</header>
<div id="notice" role="status" hidden></div>
${at.tv ? `<section class="wait"><div class="qr"></div><div><h1 data-w="tv1"></h1><p data-w="tv2"></p><p class="addr"></p></div></section>
<section class="pair"><img src="/assets/ink/knotted-night.webp" alt="" onerror="this.className='gone'"><svg viewBox="0 0 100 100" aria-hidden="true"><path d="M29 52l14 14 29-31"/></svg><h1 id="ph"></h1><p id="pp"></p><div id="pcode" dir="ltr"><span></span><span></span></div>
<div class="row"><p id="pleft"></p><div><button type="button" id="pdone"></button><button type="button" id="pclear"></button></div></div></section>
<div id="set" role="group" hidden><div><span id="dsize"></span><button type="button" id="dless">A−</button><button type="button" id="dmore">A+</button></div>
<div><label for="lang" id="dlang"></label><select id="lang"></select></div><div><label for="lang2" id="dsecond"></label><select id="lang2"></select></div><button type="button" id="ddone"></button></div>`
    : `<section class="empty">${picture("twigs", 747, 753)}<h1 data-w="wait1"></h1><p data-w="wait2"></p></section>`}
<main id="list" aria-live="off"></main>
<button id="jump" data-w="jump" hidden></button>
<footer><span id="ai"></span>${at.tv ? "" : `<nav><button type="button" id="rep" data-w="report" hidden></button><a href="/sources?lang=en" data-w="sources">Sources</a><a href="/privacy?lang=en" data-w="privacy">Privacy</a><a href="/imprint?lang=en" data-w="imprint">Imprint</a></nav>`}</footer>
${at.tv ? "" : `<div id="report" role="dialog" aria-modal="true" aria-labelledby="rt" hidden><form><h2 id="rt" data-w="rTitle"></h2><div id="ropts"></div>
<label for="rnote" data-w="rNote"></label><textarea id="rnote" rows="3" maxlength="500"></textarea><p data-w="rWhat"></p><div id="rsay" role="status"></div><button id="rsend" class="button" data-w="rSend"></button><button type="button" id="rclose" data-w="rCancel"></button></form></div>`}
<noscript><p style="padding:18px">Please turn on JavaScript to read along.</p></noscript>
<script>window.KHUTBA=${JSON.stringify(config).replace(/</g, "\\u003c")}</script>
<script src="/assets/quran.js"></script>${at.tv ? `<script src="/assets/qrcode.js"></script>` : ""}
<script src="/assets/live.js"></script>
</body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}

const MESSAGES: Record<"over" | "missing", Record<SiteLang, [string, string, string]>> = {
  over: {
    de: ["Diese Khutba ist vorbei.", "Der Link galt nur für diese eine Khutba. Beim nächsten Mal bekommst du in der Moschee einen neuen.", "Was ist Open Khutbah?"],
    en: ["This khutbah is over.", "The link was only for that one khutbah. Next time you will get a new one in the mosque.", "What is Open Khutbah?"],
    tr: ["Bu hutbe sona erdi.", "Bağlantı yalnızca o hutbe içindi. Bir dahaki sefere camide yenisini alırsın.", "Open Khutbah nedir?"],
    pl: ["Ta chutba już się skończyła.", "Link był tylko do tej jednej chutby. Następnym razem dostaniesz w meczecie nowy.", "Czym jest Open Khutbah?"],
    ar: ["انتهت هذه الخطبة.", "كان الرابط خاصًا بتلك الخطبة فقط، وستحصل في المرة القادمة على رابط جديد في المسجد.", "ما هو Open Khutbah؟"],
  },
  missing: {
    de: ["Diese Adresse gibt es nicht.", "Vielleicht ist ein Buchstabe oder eine Zahl falsch. Bitte prüfe sie noch einmal.", "Zur Startseite"],
    en: ["This address does not exist.", "Maybe one letter or number is wrong. Please check it again.", "Go to the start page"],
    tr: ["Böyle bir adres yok.", "Bir harf ya da rakam yanlış olabilir. Lütfen yeniden kontrol et.", "Ana sayfaya git"],
    pl: ["Taki adres nie istnieje.", "Może jedna litera lub cyfra jest błędna. Sprawdź adres jeszcze raz.", "Przejdź do strony głównej"],
    ar: ["هذا العنوان غير موجود.", "ربما يوجد حرف أو رقم خاطئ. يُرجى التحقق منه مرة أخرى.", "إلى الصفحة الرئيسية"],
  },
};

/** What people see instead of a bare error: an old link from last Friday, or
 *  a mistyped address. */
export function messagePage(request: Request, kind: "over" | "missing", tv = false): Response {
  const lang = siteLang(request), [title, text, link] = MESSAGES[kind][lang];
  const html = `<!DOCTYPE html><html lang="${lang}" dir="${lang === "ar" ? "rtl" : "ltr"}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${title} · Open Khutbah</title><meta name="robots" content="noindex">${headTags(title, text, lang)}
${LOOK}</head><body class="blank${tv ? " big" : ""}"><section class="empty">${kind === "over" ? picture("rolled", 1032, 420, "rug") : picture("twigs", 747, 753)}<h1>${title}</h1><p>${text}</p><a class="button" href="/">${link}</a></section></body></html>`;
  return new Response(html, { status: 404, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", vary: "accept-language" } });
}
