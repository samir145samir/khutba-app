/** Privacy policy, imprint and help page (German and English), in the look of
 *  the website. Who runs it is a Cloudflare secret (OPERATOR, "name|street|town"):
 *  this code is public and keeps every old version forever. */

import { INK_HEAD, LOGO } from "./pages";
import type { Env } from "./providers";
import { LANGS, QURAN_SOURCES } from "./web";

type Lang = "de" | "en";

function pick(request: Request): Lang {
  const q = new URL(request.url).searchParams.get("lang");
  if (q === "de" || q === "en") return q;
  if (/\/(datenschutz|hilfe|impressum|quellen)/.test(new URL(request.url).pathname)) return "de";
  return /^de\b/i.test(request.headers.get("accept-language") ?? "") ? "de" : "en";
}

// The same words as the page titles; the current page carries the red thread.
const PAGES: Record<Lang, [path: string, title: string][]> = {
  de: [["/hilfe", "Hilfe"], ["/datenschutz", "Datenschutz"], ["/nutzungsbedingungen", "Nutzungsbedingungen"], ["/impressum", "Impressum"], ["/quellen", "Quellen und Lizenzen"]],
  en: [["/support?lang=en", "Help"], ["/privacy?lang=en", "Privacy"], ["/terms?lang=en", "Terms of use"], ["/imprint?lang=en", "Imprint"], ["/sources?lang=en", "Sources and licences"]],
};

function page(lang: Lang, title: string, body: string): Response {
  const other = lang === "de" ? "en" : "de";
  const html = `<!DOCTYPE html><html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${title} · Open Khutbah</title>${INK_HEAD}<style>
*{box-sizing:border-box}html{-webkit-text-size-adjust:100%}body{margin:0;background:var(--paper);color:var(--ink);font:18px/1.6 var(--sans);-webkit-font-smoothing:antialiased;overflow-x:clip}
.in{max-width:1000px;margin:0 auto;padding:0 28px;position:relative}
header{display:flex;align-items:center;justify-content:space-between;padding-top:calc(26px + env(safe-area-inset-top))!important}
header img{display:block;width:76px;height:auto}.lang{display:flex;align-items:center;min-height:44px;font-size:17px;font-weight:560;text-decoration:none}
.twig{display:block;position:absolute;z-index:-1;top:96px;right:0;width:min(212px,56vw);pointer-events:none}.twig img{display:block;width:100%;height:auto}
h1{font-size:clamp(38px,5.4vw,60px);line-height:1.06;font-weight:540;letter-spacing:-.035em;margin:150px 0 24px;text-wrap:balance;hyphens:auto;overflow-wrap:break-word}
h2{font-size:22px;line-height:1.25;font-weight:600;letter-spacing:-.02em;margin:52px 0 10px;text-wrap:balance}
p,ul{margin:0 0 16px}ul{padding-left:20px}li{margin:8px 0}li::marker{color:var(--soft)}b{font-weight:650}
a{color:var(--ink);text-decoration-thickness:1px;text-underline-offset:.22em}a:hover{text-decoration-thickness:2px}a:focus-visible{outline:2px solid var(--ink);outline-offset:4px}
.s{color:var(--soft)}.s a{color:inherit}
table{width:100%;border-collapse:collapse;margin:14px 0 22px}tr{border-top:1px solid var(--line)}tr:last-child{border-bottom:1px solid var(--line)}td{display:block;font-size:17px;line-height:1.5;color:var(--soft);overflow-wrap:anywhere}td a{color:inherit}
td:first-child{padding-top:13px;font-size:18px;font-weight:560;color:var(--ink)}td:last-child{padding-bottom:13px}:lang(ar),:lang(fa),:lang(ur),:lang(ps){font-family:Naskh,var(--sans)}
footer.in{margin-top:88px;padding-bottom:calc(48px + env(safe-area-inset-bottom))}footer a{display:flex;align-items:center;min-height:56px;border-top:1px solid var(--line);text-decoration:none;position:relative}footer a:last-child{border-bottom:1px solid var(--line)}
footer a[aria-current]{font-weight:600}footer a[aria-current]::before{content:"";position:absolute;left:-14px;top:15px;bottom:15px;width:2px;background:var(--red)}
@media (min-width:640px){td{display:table-cell;padding:13px 0!important;vertical-align:top}td:first-child{width:40%;padding-right:20px!important}.twig{width:300px}h1{margin-top:170px}}
/* Wide: the heading stands beside its text, so the lines stay short. */
@media (min-width:900px){main{display:grid;grid-template-columns:260px minmax(0,1fr);column-gap:56px}main>*{grid-column:2}h1{grid-column:1/-1;margin:130px 0 44px;max-width:min(620px,58vw)}h2{grid-column:1;font-size:20px;margin:44px 0 16px;padding-top:2px}h2+*{margin-top:44px}.twig{width:clamp(260px,29vw,420px);top:84px}
footer nav{display:flex;flex-wrap:wrap;gap:0 32px;border-top:1px solid var(--line);padding-top:14px}footer a,footer a:last-child{border:0;font-size:17px}footer a[aria-current]::before{left:0;right:0;top:auto;bottom:12px;width:auto;height:2px}}
</style></head><body><picture class="twig"><source srcset="/assets/ink/twig-night.webp" media="(prefers-color-scheme:dark)"><img src="/assets/ink/twig.webp" width="675" height="393" alt=""></picture>
<header class="in"><a href="/">${LOGO}</a><a class="lang" href="?lang=${other}" hreflang="${other}">${other === "de" ? "Deutsch" : "English"}</a></header><main class="in">${body}</main>
<footer class="in"><nav aria-label="Open Khutbah">${PAGES[lang].map(([path, name]) => `<a href="${path}"${name === title ? ' aria-current="page"' : ""}>${name}</a>`).join("")}</nav></footer></body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "public, max-age=300", vary: "accept-language" } });
}

const MAIL = `<a href="mailto:info@openkhutbah.com">info@openkhutbah.com</a>`;

const escape = (s: string) => s.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);
const operator = (env: Env) => (env.OPERATOR ?? "").split("|").map((x) => escape(x.trim())).filter(Boolean);

export function imprintPage(request: Request, env: Env): Response {
  const lang = pick(request), who = operator(env);
  if (!who.length) return new Response("Not found", { status: 404 });
  const res = lang === "de" ? page(lang, "Impressum", `
<h1>Impressum</h1>
<p>Angaben nach § 5 DDG</p>
<p>${who.join("<br>")}<br>Deutschland</p>
<h2>Kontakt</h2><p>${MAIL}</p><p><a href="/datenschutz">Datenschutz</a></p>`) : page(lang, "Imprint", `
<h1>Imprint</h1>
<p>Information according to § 5 of the German Digital Services Act (DDG)</p>
<p>${who.join("<br>")}<br>Germany</p>
<h2>Contact</h2><p>${MAIL}</p><p><a href="/privacy">Privacy</a></p>`);
  // Findable on the website, but not by searching for the name.
  res.headers.set("x-robots-tag", "noindex");
  return res;
}

export function privacyPage(request: Request, env: Env): Response {
  const lang = pick(request), name = operator(env)[0];
  if (lang === "de") return page(lang, "Datenschutz", `
<h1>Was mit deinen Daten passiert</h1>
<p>Open Khutbah braucht kein Konto, keinen Namen und keine Mailadresse. Es gibt keine Werbung und kein Tracking, und wir verkaufen keine Daten. Damit die Übersetzung funktioniert, müssen aber einige Daten dein Handy verlassen. Hier steht, welche.</p>
<p class="s">Stand: 31. Dezember 2026. Open Khutbah ist noch im Test.</p>${name ? `
<h2>Wer verantwortlich ist</h2>
<p>${name}, ${MAIL}. Die Anschrift steht im <a href="/impressum">Impressum</a>.</p>` : ""}
<h2>Der Ton</h2>
<p>Dein Handy hört nur zu, wenn du auf „Übersetzen“ tippst und vorher zugestimmt hast. Was dann mit dem Ton passiert, hängt von der Sprache der Khutba ab, die du in den Einstellungen wählst.</p>
<p><b>Arabisch und Türkisch:</b> Dein Handy macht selbst aus dem Ton Text (ab iPhone 13). Der Ton verlässt dein Handy nicht, auch nicht, wenn es zu heiß oder zu langsam wird. Dann pausiert der Text oder kommt später. Dafür lädt die App einmal Daten von <b>Hugging Face</b>, wenn du zustimmst, 506 MB für Arabisch und Türkisch zusammen, ohne WLAN auch über mobile Daten. Hattest du früher nur eine der beiden Sprachen geladen, holt sie den Rest von selbst, aber nur im WLAN. Hugging Face sieht dabei deine Internetadresse, wie jede Website, aber nichts von der Khutba und nicht deinen Standort. Wer nur mitliest, braucht keinen Download. In den Einstellungen kannst du jeden einzeln löschen. (Ältere Testversionen der App behandeln Türkisch noch wie die anderen Sprachen.)</p>
<p><b>Alle anderen Sprachen:</b> Dein Handy schickt den Ton in kurzen Stücken an unseren Server. Er gibt ihn an <b>OpenAI</b> (USA) weiter, das daraus Text macht, und an <b>Cloudflare</b>, das die Tonqualität prüft und den Ton in Text umwandelt, wenn OpenAI ausfällt. Die App fragt dich vorher um Erlaubnis. Wir speichern den Ton nicht. Auch OpenAI bewahrt ihn nach <a href="https://developers.openai.com/api/docs/guides/your-data">eigenen Angaben</a> nicht auf, Cloudflare nur, <a href="https://developers.cloudflare.com/workers-ai/privacy/">solange es für die Verarbeitung nötig ist</a>.</p>
<p>Tippen mehrere in der Moschee auf „Übersetzen“, arbeitet nur ein Handy. Die anderen halten die letzten Sekunden bereit, falls es ausfällt.</p>
<h2>Der Text</h2>
<p>Der Text geht an unseren Server und von dort an <b>OpenAI</b> (USA). OpenAI übersetzt ihn und schreibt die Zusammenfassung, wenn eine Khutba auf deinem Handy endet oder du sie im Archiv öffnest. Dafür wird ihr Text noch einmal gesendet, wenn er nicht mehr auf unserem Server liegt. Der Text kann dort bis zu 30 Tage in Protokollen gegen Missbrauch liegen. Zum Trainieren von KI werden diese Daten nach Angaben von OpenAI nicht benutzt.</p>
<p>Auf unserem Server bleibt der Text einer Khutba, bis 90 Minuten lang niemand mehr gesprochen hat. Eine Khutba ist öffentlich: Sehen kann den Text, wer am selben Ort mitliest, den Link oder den Code hat oder mit der App in dieser Gegend danach sucht. Nur bei Testläufen, die jemand in den Einstellungen der App einschaltet, speichern wir den Text und technische Messwerte (zum Beispiel Akku und Netz) bis zu 7 Tage. Dein Archiv ist auf deinem Handy gespeichert, nicht bei uns. Löschst du dort eine Khutba, ist sie in der App weg. In einer Sicherung deines iPhones kann sie noch stehen.</p>
<h2>Eine Khutba melden</h2>
<p>Meldest du eine Khutba, speichern wir den Grund, deine Nachricht, die Zeit, die Kennung der Khutba, den Namen der Moschee und die letzten übersetzten Sätze, damit wir die Meldung prüfen können. Liegt der Text nicht mehr auf unserem Server, schickt dein Handy diese Sätze mit. Deine Geräte-Kennung und deine Internetadresse speichern wir nicht dazu. Bitte schreib keine Namen und nichts über deine Gesundheit in die Nachricht. Nach 30 Tagen löschen wir die Meldung.</p>
<p>Wird eine Khutba missbraucht, löschen wir ihren Text und sperren das Handy, das sie übersetzt hat. Dafür speichern wir seine Geräte-Kennung 30 Tage.</p>
<h2>Der Standort</h2>
<p>Dein Standort dient dazu, die Khutba in deiner Moschee zu finden. Liest du nur mit, schickt dein Handy unserem Server nicht den genauen Ort, sondern nur ein Feld von etwa einem Kilometer. Der Server nennt ihm die Khutbas in dieser Gegend, und dein Handy sucht selbst die richtige heraus. (Ältere Testversionen der App schicken noch den genauen Ort und fragen auch beim Mitlesen Apple Karten.) Findet dein Handy eine Khutba, verbindet es sich von selbst mit ihr. Dann weiß der Server, zu welcher du gehörst.</p>
<p>Tippst du auf „Übersetzen“, geht dein genauer Standort an unseren Server und an Apple Karten, das den Namen der Moschee kennt. Wir speichern den Ort, an dem eine Khutba beginnt, auf etwa zehn Meter gerundet, und Namen und Stadt der Moschee, bis einige Stunden nach der letzten Aktivität. Handys in der Umgebung bekommen das, um die Khutba zu finden. Die App zeigt nur Namen und Stadt an. Ohne Standort kannst du den Code eingeben, den der Fernseher in der Moschee zeigt.</p>
<p>Öffnet jemand die Ansicht für den Fernseher in der Moschee, schickt das Handy seinen genauen Standort. Wir speichern diesen Ort, ebenfalls auf etwa zehn Meter gerundet und ohne Angaben zu dir. Wir löschen ihn, wenn die Adresse 400 Tage lang niemand geöffnet hat. Verbindest du dein Handy mit einem Fernseher, speichern wir eine unkenntlich gemachte Form seiner Geräte-Kennung, damit nur verbundene Handys dort Text zeigen. Sie bleibt, bis am Fernseher jemand die Handys trennt oder ihn 400 Tage lang niemand geöffnet hat. Übersetzt dein Handy länger in einer Moschee, bekommt es dafür einen Ausweis: den Ort, auf etwa zehn Meter gerundet, und die letzten drei Wochen, in denen es dort übersetzt hat. Er liegt nur auf deinem Handy. Tippst du dort auf „Übersetzen“, schickt es ihn mit, damit bekannte Handys vorgehen. Wir speichern den Ausweis nicht. Nur bis die Khutba gelöscht ist, merken wir uns, welches Handy dort bekannt ist.</p>
<h2>Mitteilungen</h2>
<p>Erlaubst du Mitteilungen, kommen zwei davon von deinem Handy selbst: wenn deine Übersetzung stehen bleibt und freitags vor dem Gebet. Davon erfahren wir nichts. Nur wenn du auch „Wichtige Updates“ einschaltest, schreiben wir dir, zum Beispiel wenn du vor Freitag etwas laden musst. Dafür speichern wir eine Push-Adresse, die Apple deinem iPhone gibt, die Sprache und die Version der App, ob die Spracherkennung geladen ist und wann sich dein Handy zuletzt gemeldet hat. Deine Geräte-Kennung und deinen Standort speichern wir nicht dazu. Die Mitteilung geht über <b>Apple</b>. Schaltest du sie in der App aus, löschen wir die Angaben, sonst wenn Apple uns meldet, dass die App nicht mehr da ist, spätestens nach 400 Tagen ohne Lebenszeichen.</p>
<h2>Die Statistik</h2>
<p>Die Statistik ist aus, bis du in der App zustimmst. Stimmst du zu, zählen wir, wie viele Handys mitlesen, in welchen Sprachen, Ländern und Städten, und wie oft Funktionen benutzt werden. Dazu kommen die Version der App, ihre Sprache, die Uhrzeit und ob du zuletzt vor einer Woche oder länger dabei warst. Städte schätzen wir aus der Internetadresse. Damit wir ein Handy nicht doppelt zählen, speichern wir eine unkenntlich gemachte Form seiner Kennung, höchstens bis kurz nach dem Ende des Monats. In welcher Moschee ein Handy war, speichert die Statistik nicht. Zur Moschee speichern wir Name, Stadt und Ort, auf etwa 100 Meter gerundet. Ab fünf gezählten Lesern zeigt eine Seite mit eigenem Link, wie viele dort mitlesen. Wir löschen diese Angaben 400 Tage nach der letzten Khutba dort. Tagessummen bleiben ohne feste Frist, enthalten aber keine Person und kein Handy. In den Einstellungen kannst du deine Zustimmung jederzeit zurücknehmen. Ohne sie zählen wir weder dein Handy noch die Moschee, in der du eine Khutba startest. Wie viele Bildschirme gleichzeitig offen sind, zählen wir ohne Kennung immer. Der Ort der Khutba wird dann nur so lange gespeichert, wie andere sie finden sollen (siehe Standort). Beim Öffnen fragt die App, ob es eine neue Version gibt. Dabei nennt sie nur ihre Versionsnummer, und wir speichern das nicht.</p>
<h2>Schutz vor Missbrauch</h2>
<p>Damit niemand die Übersetzung für alle anderen aufbraucht, zählt unser Server, wie viel ein Internetanschluss am Tag benutzt und in wie vielen Gegenden er nach Khutbas sucht. Die Internetadresse steht dafür nur im Arbeitsspeicher und verschwindet spätestens, wenn der Server am nächsten Tag wieder zählt. Wir schreiben sie nicht in unsere Datenbank. Aus ihr schätzen wir auch die Zeitzone, um zu wissen, ob bei dir Freitag ist. Geht etwas schief, merken wir uns 14 Tage lang nur Uhrzeit und Art des Fehlers.</p>
<h2>Die Geräte-Kennung</h2>
<p>Dein Handy erzeugt eine zufällige Kennung, damit der Server weiß, welches Handy gerade zuhört. Sie enthält weder Namen noch Telefonnummer. Solange eine Khutba läuft und kurz danach, kennt der Server deshalb auch die Kennungen der Handys, die dabei sind. Löschst du die App, ist sie auf dem Handy weg, auf unserem Server spätestens einige Stunden nach der Khutba. Ausnahme: Hast du es mit einem Fernseher verbunden, bleibt die unkenntlich gemachte Form (siehe Standort).</p>
<h2>Wer die Daten verarbeitet</h2>
<table><tr><td>Cloudflare</td><td>Server, Schutz vor Überlastung; bei Khutbas in anderen Sprachen als Arabisch und Türkisch auch Kontrolle der Tonqualität und Ersatz für OpenAI</td></tr><tr><td>OpenAI, USA</td><td>Übersetzung, Zusammenfassung; bei Khutbas in anderen Sprachen als Arabisch und Türkisch auch Ton zu Text</td></tr><tr><td>Apple</td><td>Name der Moschee, wenn du auf „Übersetzen“ tippst; Zustellung wichtiger Updates, wenn du sie einschaltest</td></tr><tr><td>Hugging Face</td><td>Download der Spracherkennung, einmal je Sprache (ab iPhone 13)</td></tr><tr><td>Telegram</td><td>Kurze Meldungen an uns, zum Beispiel bei Störungen oder einer neuen Moschee, ohne Angaben zu Personen</td></tr></table>
<p>Gelöschte Daten können bei Cloudflare noch bis zu 30 Tage in Sicherungen liegen.</p>
<p>Die Website setzt keine Cookies. Sie zählt Aufrufe, ohne dich wiederzuerkennen. Die Leseseite im Browser merkt sich deine Sprache und eine zufällige Kennung.</p>
<h2>Deine Rechte</h2>
<p>Grundlage für Ton, Text, Standort, Statistik und wichtige Updates ist deine Zustimmung. Du kannst sie jederzeit zurücknehmen: für Ton, Text, Statistik und wichtige Updates in den Einstellungen der App, für Mikrofon und Standort in den iPhone-Einstellungen unter Open Khutbah. Du kannst Auskunft, Berichtigung und Löschung verlangen und dich bei einer Datenschutzbehörde beschweren. Weil wir dich nicht kennen, brauchen wir dafür Ort und Uhrzeit der Khutba. Schreib uns an ${MAIL}.</p>
<h2>Für Moscheen</h2>
<p>Bitte fragt den Imam und die Moschee, ob sie einverstanden sind, bevor ihr eine Khutba übersetzen lasst. Der Text der Khutba verlässt das Handy immer, der Ton nur, wenn die Khutba weder arabisch noch türkisch ist.</p>`);
  return page(lang, "Privacy", `
<h1>What happens to your data</h1>
<p>Open Khutbah needs no account, no name and no email address. There are no ads and no tracking, and we do not sell data. For the translation to work, some data has to leave your phone. This page says which.</p>
<p class="s">As of 31 December 2026. Open Khutbah is still being tested.</p>${name ? `
<h2>Who is responsible</h2>
<p>${name}, ${MAIL}. The postal address is in the <a href="/imprint">imprint</a>.</p>` : ""}
<h2>The sound</h2>
<p>Your phone only listens when you tap “Translate” and have agreed first. What then happens to the sound depends on the khutbah language you choose in Settings.</p>
<p><b>Arabic and Turkish:</b> your phone turns the sound into text by itself (iPhone 13 or later). The sound does not leave your phone, not even when it gets too hot or too slow. Then the text pauses or comes later. For this the app downloads data once from <b>Hugging Face</b> if you agree, 506 MB for Arabic and Turkish together, without Wi-Fi also over mobile data. If you loaded only one of the two languages before, it fetches the rest by itself, but only over Wi-Fi. Hugging Face sees your internet address, as every website does, but nothing of the khutbah and not your location. Whoever only reads along needs no download. In Settings you can delete each one separately. (Older test versions of the app still treat Turkish like the other languages.)</p>
<p><b>All other languages:</b> your phone sends the sound to our server in short pieces. The server passes it to <b>OpenAI</b> (USA), which turns it into text, and to <b>Cloudflare</b>, which checks the sound quality and turns it into text when OpenAI fails. The app asks for your permission first. We do not store the sound. OpenAI <a href="https://developers.openai.com/api/docs/guides/your-data">says</a> it does not keep it either, and Cloudflare only <a href="https://developers.cloudflare.com/workers-ai/privacy/">as long as processing takes</a>.</p>
<p>If several people in the mosque tap “Translate”, only one phone works. The others keep the last seconds ready in case it stops.</p>
<h2>The text</h2>
<p>The text goes to our server and from there to <b>OpenAI</b> (USA). OpenAI translates it and writes the summary when a khutbah ends on your phone or when you open it in your archive. For that its text is sent again if it is no longer on our server. The text can stay there for up to 30 days in logs against abuse. OpenAI says this data is not used to train AI.</p>
<p>On our server the text of a khutbah stays until nobody has spoken for 90 minutes. A khutbah is public: the text can be seen by everyone who reads along at the same place, has the link or the code, or searches this area with the app. Only for test runs that somebody turns on in the app's settings do we store the text and technical readings (such as battery and network) for up to 7 days. Your archive is stored on your phone, not with us. If you delete a khutbah there, it is gone from the app. A backup of your iPhone may still contain it.</p>
<h2>Reporting a khutbah</h2>
<p>If you report a khutbah, we store the reason, your message, the time, the number of the khutbah, the name of the mosque and the last translated sentences, so that we can check the report. If the text is no longer on our server, your phone sends these sentences along. We do not store your device number or internet address with it. Please write no names and nothing about your health in the message. We delete the report after 30 days.</p>
<p>If a khutbah is misused, we delete its text and block the phone that translated it. For this we store its device number for 30 days.</p>
<h2>Your location</h2>
<p>Your location is used to find the khutbah in your mosque. If you only read along, your phone does not send our server the exact place, only a square of about one kilometre. The server names the khutbahs in that area, and your phone picks the right one itself. (Older test versions of the app still send the exact place and ask Apple Maps also when you only read.) When your phone finds a khutbah, it connects to it by itself. The server then knows which one you belong to.</p>
<p>When you tap “Translate”, your exact location goes to our server and to Apple Maps, which knows the name of the mosque. We store the place where a khutbah starts, rounded to about ten metres, and the name and town of the mosque, until a few hours after the last activity. Phones in the area receive this to find the khutbah. The app displays only the name and town. Without location you can enter the code shown on the mosque's TV.</p>
<p>When someone opens the TV view for a mosque, the phone sends its exact location. We store that place, also rounded to about ten metres and without anything about you. We delete it when nobody has opened the address for 400 days. If you connect your phone with a TV, we store a disguised form of its random number (see below), so that only connected phones show text there. It stays until someone disconnects the phones on the TV or nobody has opened it for 400 days. If your phone translates in a mosque for a while, it receives a pass: the place, rounded to about ten metres, and the last three weeks in which it translated there. It is kept only on your phone. When you tap “Translate” there, the phone sends it along, so that known phones go first. We do not store the pass. Only until the khutbah is deleted do we remember which phone is known there.</p>
<h2>Notifications</h2>
<p>If you allow notifications, two of them come from your phone itself: when your translation stops, and on Fridays before the prayer. We learn nothing about these. Only if you also turn on “Important updates” do we write to you, for example when you need to load something before Friday. For this we store a push address that Apple gives your iPhone, the language and version of the app, whether the speech recognition is loaded and when your phone last got in touch. We do not store your device number or your location with it. The notification goes through <b>Apple</b>. If you turn it off in the app, we delete these details, otherwise when Apple tells us that the app is gone, and at the latest after 400 days without a sign of your phone.</p>
<h2>Statistics</h2>
<p>Statistics are off until you agree in the app. If you agree, we count how many phones read along, in which languages, countries and cities, and how often features are used. We also count the version of the app, its language, the hour and whether you last took part a week ago or longer. Cities are estimated from the internet address. So that no phone is counted twice, we store a scrambled form of its number until shortly after the end of the month at most. The statistics do not store which mosque a phone was in. For the mosque we store its name, city and place, rounded to about 100 metres. From five counted readers on, a page with its own link shows how many read along there. We delete these details 400 days after the last khutbah there. Daily totals are kept without a fixed limit but contain no person and no phone. You can withdraw your consent in Settings at any time. Without it we count neither your phone nor the mosque where you start a khutbah. How many screens are open at the same time is always counted, without any number of a phone. The place of the khutbah is then only stored as long as others need to find it (see Your location). When it is opened, the app asks whether there is a new version. It only names its version number, and we do not store that.</p>
<h2>Protection against abuse</h2>
<p>So that nobody can use up the translation for everyone else, our server counts how much one internet connection uses per day and in how many areas it looks for khutbahs. For this the internet address is only held in working memory and is gone at the latest when the server counts again the next day. We do not write it to our database. We also estimate the time zone from it, to know whether it is Friday where you are. When something fails, we only keep the time and the kind of fault, for 14 days.</p>
<h2>Device number</h2>
<p>Your phone creates a random number so the server knows which phone is listening. It contains no name and no phone number. While a khutbah is running and shortly after, the server therefore also knows the numbers of the phones taking part. If you delete the app, it is gone from the phone, and from our server a few hours after the khutbah at the latest. Exception: if you connected it with a TV, the disguised form stays (see Location).</p>
<h2>Who processes the data</h2>
<table><tr><td>Cloudflare</td><td>Server, protection against overload; for khutbahs in languages other than Arabic and Turkish also sound quality check and replacement for OpenAI</td></tr><tr><td>OpenAI, USA</td><td>Translation, summary; for khutbahs in languages other than Arabic and Turkish also sound to text</td></tr><tr><td>Apple</td><td>Name of the mosque when you tap “Translate”; delivery of important updates if you turn them on</td></tr><tr><td>Hugging Face</td><td>Download of the speech recognition, once per language (iPhone 13 or later)</td></tr><tr><td>Telegram</td><td>Short messages to us, for example about faults or a new mosque, without details about people</td></tr></table>
<p>Deleted data can remain in backups at Cloudflare for up to 30 days.</p>
<p>The website sets no cookies. It counts visits without recognising you. The reading page in the browser remembers your language and a random number.</p>
<h2>Your rights</h2>
<p>Sound, text, location, statistics and important updates are processed because you agreed. You can withdraw that at any time: for sound, text, statistics and important updates in the settings of the app, for the microphone and location in the iPhone Settings under Open Khutbah. You can ask for access, correction and deletion, and complain to a data protection authority. As we do not know who you are, we need the place and time of the khutbah for that. Write to ${MAIL}.</p>
<h2>For mosques</h2>
<p>Please ask the imam and the mosque whether they agree before you have a khutbah translated. The text of the khutbah always leaves the phone; the sound does only if the khutbah is neither in Arabic nor in Turkish.</p>`);
}

/** Draft for the owner's lawyer; the app itself is under Apple's standard licence. */
export function termsPage(request: Request): Response {
  const lang = pick(request);
  return lang === "de" ? page(lang, "Nutzungsbedingungen", `
<h1>Nutzungsbedingungen</h1>
<p class="s">Stand: 28. Dezember 2026. Sie gelten für die App, die Website und die Ansicht für den Fernseher. Wer dahintersteht, steht im <a href="/impressum">Impressum</a>.</p>
<h2>Was du bekommst</h2><p>Open Khutbah übersetzt Freitagspredigten live und zeigt sie zum Mitlesen. Das ist kostenlos, ohne Werbung und ohne Konto.</p>
<h2>Die Übersetzung kann falsch sein</h2><p>Eine KI übersetzt, und sie macht Fehler. Verlass dich bei religiösen, rechtlichen oder gesundheitlichen Fragen nicht auf den Text, sondern frag den Imam oder eine Fachperson. Was in einer Khutba gesagt wird, ist die Meinung der Person, die spricht, nicht unsere.</p>
<h2>Bevor du übersetzt</h2><p>Frag den Imam und die Moschee, ob sie einverstanden sind. Übersetze nur die Predigt, keine privaten Gespräche. Die Rechte an der Predigt bleiben bei der Person, die sie hält. Teile gespeicherte Texte nur, wenn du das darfst.</p>
<h2>Was nicht erlaubt ist</h2><ul><li>Beleidigungen, Hass, Aufrufe zu Gewalt und andere strafbare Inhalte. Dafür gibt es keine Toleranz.</li><li>Menschen aufnehmen, die nichts davon wissen oder es nicht wollen.</li><li>Die Übersetzung einer anderen Person stören oder übernehmen.</li><li>Den Server mit Programmen abfragen, überlasten oder seine Grenzen umgehen.</li></ul>
<h2>Was wir bei Missbrauch tun</h2><p>Jede Khutba lässt sich in der App und im Browser melden. Wir sehen uns jede Meldung an. Verstößt eine Khutba gegen diese Regeln, können wir sie sofort löschen und das Handy, das sie übersetzt hat, für 30 Tage sperren.</p>
<h2>Keine Garantie, dass es immer geht</h2><p>Es gibt ein Tageslimit und höchstens 90 Minuten je Khutba, und manchmal gibt es Störungen. Wir können Open Khutbah ändern, unterbrechen oder beenden.</p>
<h2>Haftung</h2><p>Wir haften ohne Grenze bei Vorsatz und grober Fahrlässigkeit, bei Schäden an Leben, Körper und Gesundheit und überall, wo das Gesetz es verlangt. Bei leichter Fahrlässigkeit haften wir nur, wenn wir eine Pflicht verletzen, auf die du dich bei der Nutzung verlassen musst, und nur für den Schaden, der dabei typisch und vorhersehbar ist. Sonst haften wir nicht.</p>
<h2>Außerdem</h2><p>Für die App gilt zusätzlich der <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Standardvertrag von Apple</a>. Es gilt deutsches Recht. Schutzrechte, die du als Verbraucher in deinem Land hast, bleiben bestehen. Ändern wir diese Bedingungen, steht hier die neue Fassung mit Datum.</p>
<p>Fragen? ${MAIL} · <a href="/datenschutz">Datenschutz</a></p>`) : page(lang, "Terms of use", `
<h1>Terms of use</h1>
<p class="s">As of 28 December 2026. They apply to the app, the website and the TV view. Who is behind it is in the <a href="/imprint?lang=en">imprint</a>.</p>
<h2>What you get</h2><p>Open Khutbah translates Friday sermons live and shows them to read along. It is free, without ads and without an account.</p>
<h2>The translation can be wrong</h2><p>An AI translates, and it makes mistakes. For religious, legal or health questions do not rely on the text; ask the imam or a professional. What is said in a khutbah is the opinion of the person speaking, not ours.</p>
<h2>Before you translate</h2><p>Ask the imam and the mosque whether they agree. Translate only the sermon, no private conversations. The rights to the sermon stay with the person who gives it. Share saved texts only if you are allowed to.</p>
<h2>What is not allowed</h2><ul><li>Insults, hate, calls for violence and other illegal content. There is no tolerance for this.</li><li>Recording people who do not know about it or do not want it.</li><li>Disturbing or taking over another person's translation.</li><li>Querying the server with programs, overloading it or getting around its limits.</li></ul>
<h2>What we do about misuse</h2><p>Every khutbah can be reported in the app and in the browser. We look at every report. If a khutbah breaks these rules, we can delete it at once and block the phone that translated it for 30 days.</p>
<h2>No guarantee that it always works</h2><p>There is a daily limit and at most 90 minutes per khutbah, and sometimes there are faults. We can change, interrupt or end Open Khutbah.</p>
<h2>Liability</h2><p>We are liable without limit for intent and gross negligence, for harm to life, body and health, and wherever the law requires it. For slight negligence we are only liable if we break a duty you must be able to rely on when using the service, and only for the damage that is typical and foreseeable. Otherwise we are not liable.</p>
<h2>Also</h2><p>For the app, <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Apple's standard licence agreement</a> applies as well. German law applies. Rights that protect you as a consumer in your country remain. If we change these terms, the new version with its date is shown here.</p>
<p>Questions? ${MAIL} · <a href="/privacy?lang=en">Privacy</a></p>`);
}

export function supportPage(request: Request): Response {
  const lang = pick(request);
  if (lang === "de") return page(lang, "Hilfe", `
<h1>Hilfe</h1>
<h2>Es kommt kein Text</h2><p>Oben in der App steht, was gerade passiert. „Hört zu…“ heißt, dass dein Handy zuhört. Der erste Text braucht etwa 15 bis 30 Sekunden. Leg das Handy offen hin, möglichst nah an einen Lautsprecher.</p>
<h2>Die App findet meine Moschee nicht</h2><p>Prüfe in den iPhone-Einstellungen unter Open Khutbah, ob Standort und „Genauer Standort“ an sind. Du kannst auch den Code eingeben, den der Fernseher in der Moschee zeigt.</p>
<h2>Muss ich das Handy entsperrt lassen?</h2><p>Nein. Einmal gestartet, hört es auch gesperrt weiter zu. Es hört auf, wenn du es beendest, wenn nach der Khutba zehn Minuten lang niemand spricht, wenn du weggehst oder nach 90 Minuten.</p>
<h2>An welchen Tagen geht es?</h2><p>Das kann sich ändern. Open Khutbah ist kostenlos, aber jede Übersetzung kostet uns Geld. Deshalb gibt es ein Tageslimit und höchstens 90 Minuten je Khutba, und zeitweise übersetzen wir nur freitags. Die App sagt dir, wenn es heute nicht geht. Eine Beispiel-Khutba kannst du dir dann trotzdem ansehen.</p>
<h2>Welche Khutbas gehen?</h2><p>Arabische und türkische schreibt dein Handy selbst mit. Dafür brauchst du ein iPhone 13 oder neuer und einmal einen Download, 506 MB für Arabisch und Türkisch zusammen. Die App fragt dich beim ersten Start nach der Sprache. Ohne WLAN lädt sie über mobile Daten. Öffne sie danach noch einmal vor der Khutba. Für andere Sprachen wähle vorher in den Einstellungen die Sprache der Khutba. Mitlesen geht immer, in 27 Sprachen.</p>
<h2>Geht der Ton ins Internet?</h2><p>Bei arabischen und türkischen Khutbas nicht: Dein Handy schreibt selbst mit, und nur der Text geht zum Übersetzen über unseren Server an OpenAI in den USA. Bei anderen Sprachen geht auch der Ton dorthin und an Cloudflare. Die App fragt dich vorher.</p>
<h2>Ein Satz ist falsch übersetzt</h2><p>Die Übersetzung macht eine KI, und sie macht Fehler, vor allem bei viel Hall. Koranverse erkennt die App und zeigt dafür in den meisten Sprachen eine geprüfte Übersetzung. Frag im Zweifel den Imam. Du kannst den Fehler auch melden.</p>
<h2>Eine Khutba melden</h2><p>Während der Khutba: oben rechts auf „AA“, dann „Khutba melden“. Später: im Archiv ganz unten. Im Browser steht der Knopf unter dem Text. Wir sehen uns jede Meldung an und können eine Khutba sofort stoppen und löschen.</p>
<h2>Android</h2><p>Eine App gibt es noch nicht. Mitlesen geht im Browser, über den Link oder den QR-Code auf dem Fernseher.</p>
<h2>Kontakt</h2><p>${MAIL}</p><p><a href="/datenschutz">Datenschutz</a> · <a href="/quellen">Quellen und Lizenzen</a></p>`);
  return page(lang, "Help", `
<h1>Help</h1>
<h2>No text appears</h2><p>The top of the app says what is happening. “Listening…” means your phone is listening. The first text takes about 15 to 30 seconds. Put the phone down in the open, as close to a loudspeaker as you can.</p>
<h2>The app does not find my mosque</h2><p>Check in the iPhone Settings under Open Khutbah that Location and “Precise Location” are on. You can also enter the code shown on the mosque's TV.</p>
<h2>Do I have to keep the phone unlocked?</h2><p>No. Once started, it keeps listening while locked. It stops when you end it, when nobody speaks for ten minutes after the khutbah, when you walk away, or after 90 minutes.</p>
<h2>On which days does it work?</h2><p>That can change. Open Khutbah is free, but every translation costs us money. That is why there is a daily limit and at most 90 minutes per khutbah, and at times we translate on Fridays only. The app tells you when it does not work today. You can still see a sample khutbah then.</p>
<h2>Which khutbahs work?</h2><p>Arabic and Turkish ones are written by your phone itself. That needs an iPhone 13 or later and one download, 506 MB for Arabic and Turkish together. The app asks you for the language at the first start. Without Wi-Fi it uses mobile data. Open it once more after that, before the khutbah. For other languages choose the khutbah language in Settings first. Reading along always works, in 27 languages.</p>
<h2>Does the sound go to the internet?</h2><p>Not for Arabic and Turkish khutbahs: your phone writes the text itself, and only the text goes through our server to OpenAI in the USA to be translated. For other languages the sound goes there too, and to Cloudflare. The app asks you first.</p>
<h2>A sentence is translated wrongly</h2><p>An AI translates, and it makes mistakes, especially in rooms with a lot of echo. The app recognises Quran verses and shows a verified translation for them in most languages. If in doubt, ask the imam. You can also report the mistake.</p>
<h2>Reporting a khutbah</h2><p>During the khutbah: “AA” at the top right, then “Report khutbah”. Later: at the very bottom in the archive. In the browser the button is below the text. We look at every report and can stop and delete a khutbah at once.</p>
<h2>Android</h2><p>There is no app yet. You can read along in the browser, with the link or the QR code on the TV.</p>
<h2>Contact</h2><p>${MAIL}</p><p><a href="/privacy">Privacy</a> · <a href="/sources">Sources and licences</a></p>`);
}

const MIT = `Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:<br><br>The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.<br><br>THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.`;

/** Where the verses, the fonts and the software come from (as in the app, SourcesView.swift). */
export function sourcesPage(request: Request): Response {
  const lang = pick(request), de = lang === "de";
  const rows = LANGS.filter(([l]) => QURAN_SOURCES[l]).map(([l, name]) => {
    const [who, version, key] = QURAN_SOURCES[l];
    return `<tr><td><bdi lang="${l}">${name}</bdi></td><td>${escape(who)}<br><a href="https://quranenc.com/en/browse/${key}">QuranEnc.com</a>, Version ${version}</td></tr>`;
  }).join("");
  const quran = `<a href="https://quranenc.com">QuranEnc.com</a>`, json = `<a href="https://github.com/risan/quran-json">quran-json</a> (<a href="https://creativecommons.org/licenses/by-sa/4.0/">CC BY-SA 4.0</a>)`;
  const works = `<table>
<tr><td>llama.cpp</td><td>Copyright (c) 2023-2026 The ggml authors, MIT</td></tr>
<tr><td>Cohere Transcribe 2.0 Nano</td><td>Cohere Labs, <a href="https://www.apache.org/licenses/LICENSE-2.0">Apache 2.0</a>${de ? ", umgewandelt von ggml-org" : ", converted by ggml-org"}</td></tr>
<tr><td>QR Code Generator</td><td>Copyright (c) 2009 Kazuhiko Arase, MIT</td></tr>
<tr><td>Amiri Quran</td><td>Copyright 2010-2022 The Amiri Project Authors, <a href="/assets/OFL.txt">OFL 1.1</a></td></tr>
<tr><td>Noto Naskh Arabic</td><td>Copyright 2022 The Noto Project Authors, <a href="/assets/OFL.txt">OFL 1.1</a></td></tr>
<tr><td>Atkinson Hyperlegible</td><td>Copyright 2020 Braille Institute of America, Inc., <a href="/assets/OFL.txt">OFL 1.1</a></td></tr>
<tr><td>Reem Kufi</td><td>Copyright 2015-2022 The Reem Kufi Project Authors, <a href="/assets/OFL.txt">OFL 1.1</a></td></tr></table>
<h2>MIT</h2><p class="s" lang="en">${MIT}</p>`;
  return de ? page(lang, "Quellen und Lizenzen", `
<h1>Quellen und Lizenzen</h1>
<h2>Koran</h2>
<p>Der arabische Text und alle Übersetzungen der Koranverse stammen von ${quran}. Den arabischen Text und einen Teil der Übersetzungen haben wir über ${json} bezogen.</p>
<p class="s">Den Wortlaut ändern wir nicht. Versnummern zeigen wir auf unsere Art, einige arabische Zeichen so, dass jedes Gerät sie darstellen kann. Die Fußnoten der Übersetzer zeigen wir nicht, sie stehen bei QuranEnc.com.</p>
<table>${rows}</table>
<h2>Die Khutba</h2>
<p>Die Predigt selbst übersetzt eine KI von OpenAI. Sie kann Fehler machen. Erkennt die App einen Koranvers nicht, übersetzt ihn auch die KI. Dann steht das dabei.</p>
<h2>Software und Schriften</h2>${works}`) : page(lang, "Sources and licences", `
<h1>Sources and licences</h1>
<h2>Quran</h2>
<p>The Arabic text and all translations of Quran verses come from ${quran}. We obtained the Arabic text and some of the translations through ${json}.</p>
<p class="s">We do not change the wording. We show verse numbers in our own way, and some Arabic signs so that every device can draw them. The translators' footnotes are not shown; you find them at QuranEnc.com.</p>
<table>${rows}</table>
<h2>The khutbah</h2>
<p>The sermon itself is translated by an AI from OpenAI. It can make mistakes. If the app does not recognise a verse, the AI translates it too, and the text says so.</p>
<h2>Software and fonts</h2>${works}`);
}
