/**
 * Read the live khutbah in a browser (any phone, Android included) and a big
 * screen view for a TV in the mosque. The pages themselves are in
 * public/assets/live.js and live.css; here is only the frame around them.
 */

export const LANGS: [string, string][] = [
  ["en", "English"], ["de", "Deutsch"], ["tr", "Türkçe"], ["fa", "دری / فارسی"], ["ps", "پښتو"], ["ur", "اردو"],
  ["ar", "العربية"], ["bs", "Bosanski"], ["sq", "Shqip"], ["ku", "Kurdî"], ["nl", "Nederlands"], ["fr", "Français"],
  ["es", "Español"], ["it", "Italiano"], ["ru", "Русский"], ["uz", "Oʻzbekcha"], ["az", "Azərbaycanca"],
  ["id", "Bahasa Indonesia"], ["ms", "Bahasa Melayu"], ["bn", "বাংলা"], ["hi", "हिन्दी"], ["ta", "தமிழ்"],
  ["so", "Soomaali"], ["sw", "Kiswahili"], ["ha", "Hausa"], ["zh", "中文"],
];

/** Who translated the verses (as in the app, QuranIndex.swift). */
export const TRANSLATORS: Record<string, string> = {
  en: "Saheeh International", de: "Frank Bubenheim", tr: "Rowwad Translation Center", fa: "Rowwad Translation Center",
  ps: "Rowwad Translation Center", ur: "Muhammad Junagarhi", bs: "Muhammad Mahanovic", sq: "Hassan Nahi",
  nl: "Rowwad Translation Center", so: "Abdullah Hasan Yaqoub", id: "Ministry of Religious Affairs", bn: "Rowwad Translation Center",
  fr: "Noor International Center", es: "Noor International Center", sw: "Ali Mohsin Al-Barwani", ha: "Abu Bakr Jumi",
  ku: "Muhammad Salih Bamoki", zh: "Muhammad Makeen", ru: "Elmir Kuliev",
};

export function shortCode(sessionId: string): string {
  return sessionId.replace(/-/g, "").slice(0, 6).toUpperCase();
}

export type SiteLang = "de" | "en" | "tr" | "ar";

/** Language of the visitor among the ones we have texts for. */
export function siteLang(request: Request, among: SiteLang[] = ["de", "en", "tr", "ar"]): SiteLang {
  for (const part of (request.headers.get("accept-language") ?? "").toLowerCase().split(",")) {
    const l = part.trim().slice(0, 2) as SiteLang;
    if (among.includes(l)) return l;
  }
  return "en";
}

/** Icons and the picture messengers show for a shared link. */
export function headTags(title: string, description: string, lang: string): string {
  const pic = `https://openkhutbah.com/assets/share-${["de", "tr"].includes(lang) ? lang : "en"}.jpg`;
  return `<link rel="icon" href="/favicon.ico" sizes="48x48"><link rel="icon" href="/assets/icon-192.png" type="image/png"><link rel="apple-touch-icon" href="/assets/apple-touch-icon.png">
<meta name="description" content="${description}"><meta property="og:type" content="website"><meta property="og:site_name" content="Open Khutbah">
<meta property="og:title" content="${title}"><meta property="og:description" content="${description}"><meta property="og:image" content="${pic}"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta name="twitter:card" content="summary_large_image">`;
}

const SHARE: Record<SiteLang, [string, string]> = {
  de: ["Khutba live mitlesen", "Die Freitagspredigt Satz für Satz in deiner Sprache. Kostenlos, ohne App."],
  en: ["Read the khutbah live", "The Friday sermon sentence by sentence in your language. Free, no app needed."],
  tr: ["Hutbeyi canlı oku", "Cuma hutbesi cümle cümle kendi dilinde. Ücretsiz, uygulama gerekmez."],
  ar: ["اقرأ الخطبة مباشرةً", "خطبة الجمعة جملةً جملة بلغتك. مجانًا ومن دون تطبيق."],
};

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
<link rel="stylesheet" href="/assets/live.css"></head>
<body class="${at.tv ? "tv " : ""}blank">
<header><i id="dot" class="dot"></i><div class="name"><b>Open Khutbah</b><span id="status" aria-live="polite"></span></div>
<select id="lang" aria-label="Language"></select>${at.tv ? `<div class="join"><div><span data-w="scan"></span><span class="addr"></span></div><div class="qr"></div></div>` : ""}</header>
<div id="notice" role="status" hidden></div>
${at.tv ? `<section class="wait"><div class="qr"></div><div><h1 data-w="tv1"></h1><p data-w="tv2"></p><p class="addr"></p></div></section>`
    : `<section class="empty"><h1 data-w="wait1"></h1><p data-w="wait2"></p></section>`}
<main id="list" aria-live="off"></main>
<button id="jump" data-w="jump" hidden></button>
<footer><span id="ai"></span>${at.tv ? "" : `<nav><a href="/privacy?lang=en" data-w="privacy">Privacy</a><a href="/imprint?lang=en" data-w="imprint">Imprint</a></nav>`}</footer>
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
    ar: ["انتهت هذه الخطبة.", "كان الرابط خاصًا بتلك الخطبة فقط، وستحصل في المرة القادمة على رابط جديد في المسجد.", "ما هو Open Khutbah؟"],
  },
  missing: {
    de: ["Diese Adresse gibt es nicht.", "Vielleicht ist ein Buchstabe oder eine Zahl falsch. Bitte prüfe sie noch einmal.", "Zur Startseite"],
    en: ["This address does not exist.", "Maybe one letter or number is wrong. Please check it again.", "Go to the start page"],
    tr: ["Böyle bir adres yok.", "Bir harf ya da rakam yanlış olabilir. Lütfen yeniden kontrol et.", "Ana sayfaya git"],
    ar: ["هذا العنوان غير موجود.", "ربما يوجد حرف أو رقم خاطئ. يُرجى التحقق منه مرة أخرى.", "إلى الصفحة الرئيسية"],
  },
};

/** What people see instead of a bare error: an old link from last Friday, or
 *  a mistyped address. */
export function messagePage(request: Request, kind: "over" | "missing", tv = false): Response {
  const lang = siteLang(request), [title, text, link] = MESSAGES[kind][lang];
  const html = `<!DOCTYPE html><html lang="${lang}" dir="${lang === "ar" ? "rtl" : "ltr"}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${title} · Open Khutbah</title><meta name="robots" content="noindex">${headTags(title, text, lang)}
<link rel="stylesheet" href="/assets/live.css"></head><body class="blank${tv ? " big" : ""}"><section class="empty"><h1>${title}</h1><p>${text}</p><p style="margin-top:26px"><a href="/" style="color:var(--green);font-weight:600">${link}</a></p></section></body></html>`;
  return new Response(html, { status: 404, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", vary: "accept-language" } });
}
