/*
 * Reading page (phones, Android included) and TV page of a live khutbah.
 * Plain old JavaScript: mosque TVs run browsers from 2018, so no "?.", no
 * "??", no async. window.KHUTBA = {session, code, tv} comes from src/web.ts.
 */
(function () {
  "use strict";
  var CFG = window.KHUTBA, TV = !!CFG.tv;
  var LANGS = CFG.langs, RTL = { ar: 1, fa: 1, ps: 1, ur: 1 };
  var TRANSLATORS = CFG.translators;

  // The few fixed words. Other reading languages see English.
  var WORDS = {
    en: { sources: "Sources", removed: "This khutbah was removed.", stopped: "The translation is paused right now.", report: "Report khutbah", rTitle: "What is wrong?", rwrong: "The translation is wrong", rabuse: "Not a khutbah, or offensive", rconsent: "The mosque does not agree", rother: "Something else", rNote: "Message (optional)", rWhat: "The last sentences are sent with it. Please write no names. We delete the report after 30 days.", rSend: "Send report", rCancel: "Cancel", rClose: "Close", rThanks: "Thank you. We will look at it.", rFail: "That did not work. Please try again.",
      language: "Language", privacy: "Privacy", imprint: "Imprint", connecting: "Connecting…", waiting: "Waiting for the khutbah", live: "Live", paused: "Paused", ended: "The khutbah is over", offline: "No connection",
      soon: "The khutbah is running. The first text is coming.", wait1: "The khutbah has not started yet.", wait2: "The text appears here by itself. You can leave this page open.", over: "The khutbah is over. The text stays here as long as this page is open.",
      nonet: "No connection. The text goes on by itself.", limit: "Today's limit of the free service is reached. There is no more translation today.", sound: "The sound is not clear right now. The translation goes on as soon as it is better.",
      jump: "Back to the live text", ai: "Translated by an AI. It can make mistakes.", aiVerse: "Quran · AI translation, not verified", quran: "Quran",
      tv1: "Read the khutbah in your language", tv2: "Scan the code with your phone. The translation starts by itself.", scan: "In your language on your phone" },
    de: { sources: "Quellen", removed: "Diese Khutba wurde entfernt.", stopped: "Die Übersetzung ist gerade angehalten.", report: "Khutba melden", rTitle: "Was stimmt nicht?", rwrong: "Die Übersetzung ist falsch", rabuse: "Keine Khutba oder beleidigend", rconsent: "Die Moschee ist nicht einverstanden", rother: "Etwas anderes", rNote: "Nachricht (freiwillig)", rWhat: "Die letzten Sätze werden mitgeschickt. Bitte schreib keine Namen. Nach 30 Tagen löschen wir die Meldung.", rSend: "Meldung senden", rCancel: "Abbrechen", rClose: "Schließen", rThanks: "Danke. Wir sehen es uns an.", rFail: "Das hat nicht geklappt. Bitte versuch es noch einmal.",
      language: "Sprache", privacy: "Datenschutz", imprint: "Impressum", connecting: "Verbindet…", waiting: "Wartet auf die Khutba", live: "Live", paused: "Pause", ended: "Die Khutba ist vorbei", offline: "Keine Verbindung",
      soon: "Die Khutba läuft. Der erste Text kommt gleich.", wait1: "Die Khutba hat noch nicht begonnen.", wait2: "Der Text erscheint hier von selbst. Du kannst die Seite offen lassen.", over: "Die Khutba ist vorbei. Der Text bleibt, solange diese Seite offen ist.",
      nonet: "Keine Verbindung. Der Text geht von selbst weiter.", limit: "Das Tageslimit des kostenlosen Dienstes ist erreicht. Heute wird nicht weiter übersetzt.", sound: "Der Ton ist gerade zu undeutlich. Die Übersetzung geht weiter, sobald er besser ist.",
      jump: "Zum Live-Text", ai: "Von einer KI übersetzt. Sie kann Fehler machen.", aiVerse: "Koran · KI-Übersetzung, ungeprüft", quran: "Koran",
      tv1: "Lies die Khutba in deiner Sprache", tv2: "Scanne den Code mit deinem Handy. Die Übersetzung beginnt von selbst.", scan: "In deiner Sprache auf dem Handy" },
    tr: { sources: "Kaynaklar", removed: "Bu hutbe kaldırıldı.", stopped: "Çeviri şu anda durduruldu.", report: "Hutbeyi bildir", rTitle: "Sorun nedir?", rwrong: "Çeviri yanlış", rabuse: "Hutbe değil ya da hakaret içeriyor", rconsent: "Cami buna izin vermiyor", rother: "Başka bir şey", rNote: "Mesaj (isteğe bağlı)", rWhat: "Son cümleler de gönderilir. Lütfen isim yazma. Bildirimi 30 gün sonra sileriz.", rSend: "Bildirimi gönder", rCancel: "Vazgeç", rClose: "Kapat", rThanks: "Teşekkürler. İnceleyeceğiz.", rFail: "Olmadı. Lütfen tekrar dene.",
      language: "Dil", privacy: "Gizlilik", imprint: "Künye", connecting: "Bağlanıyor…", waiting: "Hutbe bekleniyor", live: "Canlı", paused: "Duraklatıldı", ended: "Hutbe bitti", offline: "Bağlantı yok",
      soon: "Hutbe sürüyor. İlk metin birazdan geliyor.", wait1: "Hutbe henüz başlamadı.", wait2: "Metin burada kendiliğinden görünür. Sayfayı açık bırakabilirsin.", over: "Hutbe bitti. Bu sayfa açık kaldığı sürece metin burada durur.",
      nonet: "Bağlantı yok. Metin kendiliğinden devam eder.", limit: "Ücretsiz hizmetin günlük sınırına ulaşıldı. Bugün artık çeviri yapılmayacak.", sound: "Ses şu anda net değil. Düzelince çeviri devam eder.",
      jump: "Canlı metne dön", ai: "Yapay zekâ çevirdi. Hata yapabilir.", aiVerse: "Kur'an · yapay zekâ çevirisi, doğrulanmadı", quran: "Kur'an",
      tv1: "Hutbeyi kendi dilinde oku", tv2: "Kodu telefonunla tara. Çeviri kendiliğinden başlar.", scan: "Telefonunda kendi dilinde" },
    pl: { sources: "Źródła", removed: "Ta chutba została usunięta.", stopped: "Tłumaczenie jest teraz wstrzymane.", report: "Zgłoś chutbę", rTitle: "Co jest nie tak?", rwrong: "Tłumaczenie jest błędne", rabuse: "To nie chutba albo treść obraźliwa", rconsent: "Meczet się nie zgadza", rother: "Coś innego", rNote: "Wiadomość (opcjonalnie)", rWhat: "Razem ze zgłoszeniem wysyłamy ostatnie zdania. Nie podawaj imion ani nazwisk. Zgłoszenie usuwamy po 30 dniach.", rSend: "Wyślij zgłoszenie", rCancel: "Anuluj", rClose: "Zamknij", rThanks: "Dziękujemy. Sprawdzimy to.", rFail: "Nie udało się. Spróbuj ponownie.",
      language: "Język", privacy: "Prywatność", imprint: "Dane wydawcy", connecting: "Łączenie…", waiting: "Oczekiwanie na chutbę", live: "Na żywo", paused: "Wstrzymano", ended: "Chutba się skończyła", offline: "Brak połączenia",
      soon: "Chutba trwa. Za chwilę pojawi się pierwszy tekst.", wait1: "Chutba jeszcze się nie zaczęła.", wait2: "Tekst sam pojawi się tutaj. Możesz zostawić tę stronę otwartą.", over: "Chutba się skończyła. Tekst zostanie tutaj, dopóki ta strona jest otwarta.",
      nonet: "Brak połączenia. Dalszy tekst pojawi się sam.", limit: "Dzienny limit bezpłatnej usługi został wykorzystany. Dziś nie będzie już tłumaczenia.", sound: "Dźwięk jest teraz niewyraźny. Tłumaczenie ruszy dalej, gdy się poprawi.",
      jump: "Wróć do tekstu na żywo", ai: "Tłumaczy AI. Może popełniać błędy.", aiVerse: "Koran · tłumaczenie AI, niesprawdzone", quran: "Koran",
      tv1: "Czytaj chutbę w swoim języku", tv2: "Zeskanuj kod telefonem. Tłumaczenie zacznie się samo.", scan: "W Twoim języku na telefonie" },
    ar: { sources: "المصادر", removed: "أُزيلت هذه الخطبة.", stopped: "الترجمة متوقفة حاليًا.", report: "الإبلاغ عن الخطبة", rTitle: "ما المشكلة؟", rwrong: "الترجمة خاطئة", rabuse: "ليست خطبة أو فيها إساءة", rconsent: "المسجد غير موافق", rother: "شيء آخر", rNote: "رسالة (اختيارية)", rWhat: "تُرسل معها آخر الجمل. يُرجى عدم كتابة أسماء. نحذف البلاغ بعد 30 يومًا.", rSend: "إرسال البلاغ", rCancel: "إلغاء", rClose: "إغلاق", rThanks: "شكرًا لك. سننظر في الأمر.", rFail: "لم ينجح ذلك. يُرجى المحاولة مرة أخرى.",
      language: "اللغة", privacy: "الخصوصية", imprint: "بيانات الناشر", connecting: "جارٍ الاتصال…", waiting: "في انتظار الخطبة", live: "مباشر", paused: "متوقفة مؤقتًا", ended: "انتهت الخطبة", offline: "لا يوجد اتصال",
      soon: "الخطبة جارية، وسيظهر أول نص بعد قليل.", wait1: "لم تبدأ الخطبة بعد.", wait2: "سيظهر النص هنا تلقائيًا، ويمكنك ترك الصفحة مفتوحة.", over: "انتهت الخطبة. يبقى النص هنا ما دامت هذه الصفحة مفتوحة.",
      nonet: "لا يوجد اتصال. سيتابع النص تلقائيًا.", limit: "بلغت الخدمة المجانية حدّها اليومي. لن تُترجم خطب أخرى اليوم.", sound: "الصوت غير واضح الآن. ستستأنف الترجمة عندما يتحسّن.",
      jump: "العودة إلى النص المباشر", ai: "ترجمة بالذكاء الاصطناعي، وقد تحتوي على أخطاء.", aiVerse: "القرآن · ترجمة بالذكاء الاصطناعي غير مدققة", quran: "القرآن",
      tv1: "اقرأ الخطبة بلغتك", tv2: "امسح الرمز بهاتفك، وستبدأ الترجمة تلقائيًا.", scan: "بلغتك على هاتفك" }
  };

  function $(id) { return document.getElementById(id); }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; }
  function store(k, v) { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) { /* private mode */ } return null; }
  function param(k) { var m = new RegExp("[?&]" + k + "=([^&]*)").exec(location.search); try { return m ? decodeURIComponent(m[1]) : null; } catch (e) { return null; } }
  function known(l) { return LANGS.some(function (x) { return x[0] === l; }); }
  function arabic(t) { return /[\u0600-\u06FF]/.test(t); }

  // The TV and somebody reading in the same browser keep their own settings.
  var LANG_KEY = TV ? "kl-lang-tv" : "kl-lang", DEV_KEY = TV ? "kl-device-tv" : "kl-device";
  var nav = (navigator.language || "en").slice(0, 2);
  var lang = [param("lang"), store(LANG_KEY), nav, "en"].filter(function (l) { return l && known(l); })[0];
  var device = store(DEV_KEY);
  if (!device) { device = (TV ? "tv-" : "web-") + Math.random().toString(36).slice(2, 12) + Date.now().toString(36); store(DEV_KEY, device); }
  function w(k) { return (WORDS[lang] || WORDS.en)[k]; }

  var sid = CFG.session, ws = null, retry = 1000, opened = false, lost = false, heard = 0, asked = 0;   // last sign of life, last question
  var live = false, since = Date.now(), segs = [], pending = "", batch = 0;   // batch: sentences that came last
  var limit = false, badSound = false, forgotten = false, over = false, removed = false, stopped = false;

  // MARK: Verified Quran translations (same data as the app, loaded once)

  var index = null, verseText = {}, wanted = {};
  function load(name, done, tries) {
    var r = new XMLHttpRequest();
    // Weak Wi-Fi: until the file is here, verses show the AI's words.
    function again() { setTimeout(function () { load(name, done, (tries || 0) + 1); }, Math.min(5000 * Math.pow(2, tries || 0), 120000)); }
    r.onerror = again;
    r.open("GET", "/assets/quran/" + name + ".json");
    r.onload = function () { if (r.status === 200) { try { done(JSON.parse(r.responseText)); } catch (e) { again(); } } else again(); };
    r.send();
  }
  function loadVerses() {
    if (!index && !wanted.ar) { wanted.ar = 1; load("ar", function (d) { index = new KhutbaQuran.Index(d); render(); }); }
    [lang, "en"].forEach(function (l, i) {
      if (l === "ar" || !TRANSLATORS[l] || wanted[l] || (i && TRANSLATORS[lang]) || (i && lang === "ar")) return;
      wanted[l] = 1; load(l, function (d) { verseText[l] = d; render(); });
    });
  }
  /** Which verified text to show, or null while it is not here (yet). */
  function verified() {
    if (lang === "ar") return { lang: "ar", who: "" };
    var l = TRANSLATORS[lang] ? lang : "en";
    return verseText[l] ? { lang: l, who: TRANSLATORS[l] + (l === lang ? "" : " · English") } : null;
  }

  // MARK: Drawing

  var list = $("list"), jump = $("jump"), notice = $("notice");
  var follow = true, lastY = 0, touched = 0;

  /** The direction comes from the script (Kurdish is written in both). */
  function para(cls, text, x, l) { var p = el("div", cls, text); p.dir = RTL[l] || (arabic(text) && !/[A-Za-z]/.test(text)) ? "rtl" : "ltr"; if (l) p.lang = l; return p; }
  function original(text, cls) { return para(cls || "or", text, null, arabic(text) ? "ar" : ""); }

  function draw(item) {
    var d;
    if (item.type === "verses") {
      var v = verified(), a = item.verses[0], z = item.verses[item.verses.length - 1];
      d = el("div", "it q");
      var tag = el("div", "tag"), ref = a.name + " " + a.surah + ":" + a.ayah + (z !== a && z.surah === a.surah ? "–" + z.ayah : "");
      tag.appendChild(el("b", "", w("quran") + " · " + ref));
      if (v.who) tag.appendChild(el("span", "", v.who));
      d.appendChild(tag);
      item.verses.forEach(function (x) {
        d.appendChild(original(x.arabic, "ayah"));
        if (v.lang !== "ar") d.appendChild(para("tr", verseText[v.lang][x.number] + " (" + x.ayah + ")", null, v.lang));
      });
      return d;
    }
    d = el("div", "it" + (item.type === "ai-verse" ? " q" : ""));
    if (item.type === "ai-verse") { var t = el("div", "tag"); t.appendChild(el("b", "", w("aiVerse"))); d.appendChild(t); }
    var same = lang === "ar" && arabic(item.arabic);
    if (item.arabic && (!same || !item.text)) d.appendChild(original(item.arabic, item.type === "ai-verse" ? "ayah" : "or"));
    if (item.text) d.appendChild(para("tr", item.text, null, lang));
    return d;
  }

  /** Everything new from the sentences: simple, and never out of step. */
  function render() {
    var asm = new KhutbaQuran.Assembler(verified() ? index : null), items = [];
    segs.forEach(function (s, i) {
      asm.add(s).forEach(function (it) { it.fresh = i >= segs.length - batch; items.push(it); });
    });
    if (TV) items = items.slice(-8);
    else if (items.length) items.forEach(function (it, i) { it.fresh = i === items.length - 1; });
    if (items.length && !items.some(function (it) { return it.fresh; })) items[items.length - 1].fresh = true;
    if (!TV) list.style.minHeight = list.offsetHeight + "px";   // the page keeps its place meanwhile
    list.textContent = "";
    items.forEach(function (it) { var e = draw(it); if (it.fresh) e.className += " cur"; list.appendChild(e); });
    if (pending && live && !TV) { var p = original(pending, "pend"); list.appendChild(p); }
    if (!TV) list.style.minHeight = "";
    status();
    if (!TV && follow) toEnd(false);
  }

  /** TV: the newest sentences as large as they fit, older ones only if there
   *  is room. 8 % of the height can be read from about ten metres. */
  function fit() {
    var all = [].slice.call(list.children), old = all.filter(function (e) { return !/\bcur\b/.test(e.className); }), room = list.clientHeight;
    function height() { return all.reduce(function (h, e) { return h + (e.style.display === "none" ? 0 : e.offsetHeight); }, 0); }
    function show(n) { old.forEach(function (e, i) { e.style.display = i >= old.length - n ? "" : "none"; }); }
    var sizes = [8, 7, 6, 5.2, 4.5, 3.8];
    for (var i = 0; i < sizes.length; i++) {
      list.style.fontSize = sizes[i] + "vh";
      for (var n = 2; n >= 0; n--) { show(n); if (height() <= room) return; }
    }
  }

  function atEnd() { return window.innerHeight + window.pageYOffset >= document.documentElement.scrollHeight - 80; }
  function toEnd(smooth) {
    var y = document.documentElement.scrollHeight;
    if (smooth && "scrollBehavior" in document.documentElement.style) window.scrollTo({ top: y, behavior: "smooth" }); else window.scrollTo(0, y);
  }
  if (!TV) {
    // Only a person stops the page from following. iPhones also report a
    // scroll when the text is drawn anew.
    ["touchstart", "touchmove", "wheel", "keydown", "mousedown"].forEach(function (n) { window.addEventListener(n, function () { touched = Date.now(); }, { passive: true }); });
    window.addEventListener("scroll", function () {
      var y = window.pageYOffset;
      if (atEnd()) follow = true; else if (y < lastY - 4 && Date.now() - touched < 1500) follow = false;
      lastY = y;
      jump.hidden = follow || !segs.length;
    }, { passive: true });
    jump.onclick = function () { follow = true; jump.hidden = true; toEnd(true); };
  }

  function state() {
    if (lost) return "offline";
    if (!opened && sid) return "connecting";
    if (live) return "live";
    if (!segs.length) return "waiting";
    return forgotten || over || Date.now() - since > 3 * 60000 ? "ended" : "paused";
  }

  function status() {
    var s = state();
    document.documentElement.lang = WORDS[lang] ? lang : "en";
    document.documentElement.dir = "ltr";
    $("dot").className = "dot " + s;
    if ($("status").textContent !== w(s)) $("status").textContent = w(s);   // read aloud only when it changes
    $("lang").setAttribute("aria-label", w("language"));
    $("ai").textContent = w("ai"); $("ai").parentNode.dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr";
    document.body.className = (TV ? "tv " : "") + s + (segs.length ? " text" : " blank");
    var up = document.querySelectorAll("[data-w]"), i;
    for (i = 0; i < up.length; i++) { var k = up[i].getAttribute("data-w"); up[i].textContent = w(k === "wait1" && live ? "soon" : k); if (up[i].href) up[i].href = up[i].href.replace(/lang=.*/, "lang=" + (lang === "de" ? "de" : "en")); up[i].dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr"; }
    var n = removed ? "removed" : stopped ? "stopped" : limit ? "limit" : lost ? "nonet" : badSound && live ? "sound" : s === "ended" && !TV ? "over" : "";
    notice.hidden = !n;
    if (notice.textContent !== (n ? w(n) : "")) notice.textContent = n ? w(n) : "";
    notice.dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr";
    if ($("rep")) $("rep").hidden = !segs.length;
    if (jump) jump.hidden = follow || !segs.length;
    if (TV && segs.length) fit();   // a warning takes room
  }

  function clear() { over = false; segs = []; pending = ""; batch = 0; limit = false; badSound = false; stopped = false; removed = false; }

  // MARK: Connection

  function connect() {
    if (!sid || ws) return;
    var here = sid, first = lang, sock = new WebSocket((location.protocol === "https:" ? "wss://" : "ws://") + location.host + "/v1/session/" + sid + "/ws?device=" + encodeURIComponent(device) + "&canHost=0&stats=0&lang=" + lang + "&ch=" + (TV ? "tv" : "web"));
    ws = sock; heard = Date.now();
    sock.onopen = function () {
      if (ws !== sock) return;
      retry = 1000; opened = true; lost = false;
      badSound = false;   // if it still is, the server says so right after
      if (first !== lang) sock.send(JSON.stringify({ type: "lang", value: lang }));
      status();
    };
    sock.onmessage = function (e) {
      if (ws !== sock) return;
      heard = Date.now();
      var m = JSON.parse(e.data);
      if (m.type === "removed") { clear(); removed = true; live = false; render(); }
      else if (removed && m.type !== "gone") return;   // for older pages
      else if (m.type === "backlog") {
        // The server forgets a khutbah after a while; here its text stays.
        if (!TV && segs.length && !(m.segments || []).length) { over = true; status(); return; }
        over = false; segs = m.segments || []; pending = m.pending || ""; batch = 1;
        since = Date.now() - (m.idleMs || 0);
        render();
      } else if (m.type === "segments") {
        if (!m.segments.length) return;
        // Pieces of one answer arrive together; the TV shows them all large.
        if (over) clear();
        batch = m.segments.length; segs = segs.concat(m.segments); limit = false; stopped = false;
        render();
      } else if (m.type === "pending") {
        pending = m.arabic || "";
        if (!TV) {
          var p = list.querySelector(".pend");
          if (p) list.removeChild(p);
          if (pending) list.appendChild(original(pending, "pend"));
          if (follow) toEnd(false);
        }
      } else if (m.type === "stats") {
        if (live && !m.live) since = Date.now();
        live = !!m.live;
        status();
      } else if (m.type === "reset") { if (TV || !segs.length) { clear(); render(); } else { over = true; pending = ""; render(); } }
      else if (m.type === "sound") { badSound = !m.ok; status(); }
      else if (m.type === "notice") { if (m.stopped) stopped = true; else limit = true; status(); }
      else if (m.type === "gone") { forgotten = true; live = false; status(); }
    };
    sock.onclose = function (e) {
      if (ws !== sock) return;
      ws = null;
      if (here !== sid) return;
      // The same khutbah is open in another tab: this one goes on when it is
      // looked at again (otherwise both would throw each other out forever).
      if (e && e.reason === "replaced" && document.hidden) return;
      // Says "no connection" only when it stays away for a moment.
      setTimeout(function () { if (!ws || ws.readyState !== 1) { if (sid === here) { lost = true; status(); } } }, 4000);
      setTimeout(function () { if (sid === here) connect(); }, retry);
      retry = Math.min(retry * 2, 15000);
    };
  }

  /** A dead line looks open for minutes. Every 15 s the page asks; if the
   *  question before got no answer, it connects anew. */
  function pulse() {
    if (!ws) return;
    var now = Date.now();
    if (ws.readyState === 1 ? asked > heard && now - asked > 10000 : now - heard > 20000) { var s = ws; s.onclose({}); try { s.close(); } catch (e) { /* already gone */ } return; }
    if (ws.readyState === 1) { asked = now; ws.send('{"type":"ping"}'); }
  }
  setInterval(pulse, 15000);
  window.addEventListener("online", function () { retry = 1000; if (ws) pulse(); else connect(); });

  function drop() { var s = ws; ws = null; opened = false; lost = false; live = false; if (s) s.close(); }

  // MARK: A fixed address waits for the next khutbah

  function find() {
    if (!CFG.code || live) return;
    var r = new XMLHttpRequest();
    r.open("GET", "/v1/code?c=" + CFG.code);
    r.onload = function () {
      var a; try { a = JSON.parse(r.responseText); } catch (e) { return; }
      if (r.status !== 200 || !a.session || live) return;
      if (a.session !== sid ? (a.live || (!sid && !TV)) : (a.live && !ws)) { drop(); clear(); forgotten = false; sid = a.session; since = Date.now(); render(); connect(); }
    };
    r.send();
  }
  function rhythm() {
    var d = new Date(), noon = d.getDay() === 5 && d.getHours() >= 11 && d.getHours() < 17;
    return noon ? (TV ? 15000 : 30000) : 60000;
  }
  function wait() { setTimeout(function () { if (!document.hidden) find(); wait(); }, rhythm()); }

  setInterval(function () {
    status();
    if (!TV || live) return;
    // Ten minutes after the khutbah the TV shows the code again.
    if (sid && CFG.code && Date.now() - since > 10 * 60000 && !lost) { drop(); sid = null; clear(); render(); }
    // Switched on for weeks: once a night it loads the newest page.
    if (new Date().getHours() === 3 && Date.now() - started > 12 * 3600000) {
      // Without internet a reload would leave the browser's error page forever.
      var r = new XMLHttpRequest();
      r.open("GET", location.href);
      r.onload = function () { if (r.status === 200) location.reload(); };
      r.send();
    }
  }, 20000);
  var started = Date.now();

  // MARK: Report a khutbah

  function setUpReport() {
    var box = $("report"), opts = $("ropts"), send = $("rsend"), say = $("rsay"), chosen = "";
    function open(yes) {
      box.hidden = !yes;
      if (!yes) { $("rep").focus(); return; }
      chosen = ""; send.disabled = true; send.hidden = false; say.textContent = ""; $("rnote").value = ""; $("rclose").setAttribute("data-w", "rCancel");
      opts.textContent = ""; opts.dir = lang === "ar" ? "rtl" : "ltr";
      ["wrong", "abuse", "consent", "other"].forEach(function (k) {
        var l = el("label"), i = el("input"); i.type = "radio"; i.name = "reason";
        i.onchange = function () { chosen = k; send.disabled = false; };
        l.appendChild(i); l.appendChild(el("span", "", w("r" + k))); opts.appendChild(l);
      });
      status();
      opts.querySelector("input").focus();
    }
    $("rep").onclick = function () { open(true); };
    $("rclose").onclick = function () { open(false); };
    box.addEventListener("keydown", function (e) { if (e.key === "Escape") open(false); });
    box.querySelector("form").onsubmit = function (e) {
      e.preventDefault();
      if (!chosen || !sid) return;
      send.disabled = true;
      var r = new XMLHttpRequest();
      r.open("POST", "/v1/report"); r.setRequestHeader("content-type", "application/json"); r.setRequestHeader("x-device-id", device);
      r.onload = r.onerror = function () {
        var ok = r.status === 200;
        say.textContent = w(ok ? "rThanks" : "rFail"); send.disabled = ok; send.hidden = ok;
        if (ok) { $("rclose").setAttribute("data-w", "rClose"); status(); }
      };
      r.send(JSON.stringify({ session: sid, reason: chosen, note: $("rnote").value, lang: lang, text: segs.slice(-6).map(function (s) { return s.english; }) }));
    };
  }
  if (!TV) setUpReport();

  // MARK: Start

  var sel = $("lang");
  LANGS.forEach(function (l) { var o = el("option", "", l[1]); o.value = l[0]; sel.appendChild(o); });
  sel.value = lang;
  sel.onchange = function () {
    lang = sel.value; store(LANG_KEY, lang); loadVerses(); render();
    if (ws && ws.readyState === 1) ws.send(JSON.stringify({ type: "lang", value: lang }));
  };
  if (TV) {
    var path = "/j/" + (CFG.code || CFG.short), qr = qrcode(0, "M");
    qr.addData(location.origin + path); qr.make();
    var svg = qr.createSvgTag({ cellSize: 4, margin: 0, scalable: true });
    [].forEach.call(document.querySelectorAll(".qr"), function (q) { q.innerHTML = svg; });
    [].forEach.call(document.querySelectorAll(".addr"), function (q) { q.textContent = location.host + path; });
    window.addEventListener("resize", fit);
    if (navigator.wakeLock) { var keep = function () { navigator.wakeLock.request("screen").catch(function () {}); }; keep(); document.addEventListener("visibilitychange", function () { if (!document.hidden) keep(); }); }
  }
  document.addEventListener("visibilitychange", function () { if (!document.hidden) { find(); if (sid && !ws) connect(); else pulse(); } });
  loadVerses(); render(); connect();
  if (CFG.code) { find(); wait(); }
})();
