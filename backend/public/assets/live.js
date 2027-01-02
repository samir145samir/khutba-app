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
      tv1: "Read the khutbah in your language", tv2: "Scan the code with your phone. The translation starts by itself.", scan: "In your language on your phone",
      pTitle: "Connect a phone", pEnter: "Enter this code in the app", pText: "On the phone that translates the khutbah. In the app: *Settings*, *TV in the mosque*.", pSpare: "For a spare phone, in case the other one is missing one day. In the app: *Settings*, *TV in the mosque*.", pOk: "Phone connected", pNext: "Tap “Translate” there when the khutbah begins. The text then appears here.", pNone: "Waiting for your phone", pOne: "1 phone connected", pMany: "Phones connected: #", pBack: "Back", pSkip: "Continue without a phone", pClear: "Disconnect all phones", pOther: "Another phone is translating here that is not connected with this TV. If you know it, connect it here.", pSure: "Really disconnect all?",
      dOpen: "Settings", dSize: "Text size", dLang: "Language", dSecond: "Second language", dNone: "None", dDone: "Done", dLess: "Smaller text", dMore: "Larger text", dTry: ["This is how large the text will be during the khutbah.", "Go to the very back once and see whether you can read everything.", "Smaller letters show more text, and it stays longer."] },
    de: { sources: "Quellen", removed: "Diese Khutba wurde entfernt.", stopped: "Die Übersetzung ist gerade angehalten.", report: "Khutba melden", rTitle: "Was stimmt nicht?", rwrong: "Die Übersetzung ist falsch", rabuse: "Keine Khutba oder beleidigend", rconsent: "Die Moschee ist nicht einverstanden", rother: "Etwas anderes", rNote: "Nachricht (freiwillig)", rWhat: "Die letzten Sätze werden mitgeschickt. Bitte schreib keine Namen. Nach 30 Tagen löschen wir die Meldung.", rSend: "Meldung senden", rCancel: "Abbrechen", rClose: "Schließen", rThanks: "Danke. Wir sehen es uns an.", rFail: "Das hat nicht geklappt. Bitte versuch es noch einmal.",
      language: "Sprache", privacy: "Datenschutz", imprint: "Impressum", connecting: "Verbindet…", waiting: "Wartet auf die Khutba", live: "Live", paused: "Pause", ended: "Die Khutba ist vorbei", offline: "Keine Verbindung",
      soon: "Die Khutba läuft. Der erste Text kommt gleich.", wait1: "Die Khutba hat noch nicht begonnen.", wait2: "Der Text erscheint hier von selbst. Du kannst die Seite offen lassen.", over: "Die Khutba ist vorbei. Der Text bleibt, solange diese Seite offen ist.",
      nonet: "Keine Verbindung. Der Text geht von selbst weiter.", limit: "Das Tageslimit des kostenlosen Dienstes ist erreicht. Heute wird nicht weiter übersetzt.", sound: "Der Ton ist gerade zu undeutlich. Die Übersetzung geht weiter, sobald er besser ist.",
      jump: "Zum Live-Text", ai: "Von einer KI übersetzt. Sie kann Fehler machen.", aiVerse: "Koran · KI-Übersetzung, ungeprüft", quran: "Koran",
      tv1: "Lies die Khutba in deiner Sprache", tv2: "Scanne den Code mit deinem Handy. Die Übersetzung beginnt von selbst.", scan: "In deiner Sprache auf dem Handy",
      pTitle: "Handy verbinden", pEnter: "Gib diesen Code in der App ein", pText: "Auf dem Handy, das die Khutba übersetzt. In der App: *Einstellungen*, *Fernseher in der Moschee*.", pSpare: "Für ein Ersatzhandy, falls das andere einmal fehlt. In der App: *Einstellungen*, *Fernseher in der Moschee*.", pOk: "Handy verbunden", pNext: "Tippe dort auf „Übersetzen“, wenn die Khutba beginnt. Der Text erscheint dann hier.", pNone: "Wartet auf dein Handy", pOne: "1 Handy verbunden", pMany: "# Handys verbunden", pBack: "Zurück", pSkip: "Ohne Handy weiter", pClear: "Alle Handys trennen", pOther: "Hier übersetzt gerade ein Handy, das nicht verbunden ist. Wenn du es kennst, verbinde es hier.", pSure: "Wirklich alle trennen?",
      dOpen: "Einstellungen", dSize: "Schriftgröße", dLang: "Sprache", dSecond: "Zweite Sprache", dNone: "Keine", dDone: "Fertig", dLess: "Kleinere Schrift", dMore: "Größere Schrift", dTry: ["So groß steht der Text während der Khutba hier.", "Geh einmal ganz nach hinten und schau, ob du alles lesen kannst.", "Kleinere Schrift zeigt mehr Text, und er bleibt länger stehen."] },
    tr: { sources: "Kaynaklar", removed: "Bu hutbe kaldırıldı.", stopped: "Çeviri şu anda durduruldu.", report: "Hutbeyi bildir", rTitle: "Sorun nedir?", rwrong: "Çeviri yanlış", rabuse: "Hutbe değil ya da hakaret içeriyor", rconsent: "Cami buna izin vermiyor", rother: "Başka bir şey", rNote: "Mesaj (isteğe bağlı)", rWhat: "Son cümleler de gönderilir. Lütfen isim yazma. Bildirimi 30 gün sonra sileriz.", rSend: "Bildirimi gönder", rCancel: "Vazgeç", rClose: "Kapat", rThanks: "Teşekkürler. İnceleyeceğiz.", rFail: "Olmadı. Lütfen tekrar dene.",
      language: "Dil", privacy: "Gizlilik", imprint: "Künye", connecting: "Bağlanıyor…", waiting: "Hutbe bekleniyor", live: "Canlı", paused: "Duraklatıldı", ended: "Hutbe bitti", offline: "Bağlantı yok",
      soon: "Hutbe sürüyor. İlk metin birazdan geliyor.", wait1: "Hutbe henüz başlamadı.", wait2: "Metin burada kendiliğinden görünür. Sayfayı açık bırakabilirsin.", over: "Hutbe bitti. Bu sayfa açık kaldığı sürece metin burada durur.",
      nonet: "Bağlantı yok. Metin kendiliğinden devam eder.", limit: "Ücretsiz hizmetin günlük sınırına ulaşıldı. Bugün artık çeviri yapılmayacak.", sound: "Ses şu anda net değil. Düzelince çeviri devam eder.",
      jump: "Canlı metne dön", ai: "Yapay zekâ çevirdi. Hata yapabilir.", aiVerse: "Kur'an · yapay zekâ çevirisi, doğrulanmadı", quran: "Kur'an",
      tv1: "Hutbeyi kendi dilinde oku", tv2: "Kodu telefonunla tara. Çeviri kendiliğinden başlar.", scan: "Telefonunda kendi dilinde",
      pTitle: "Telefon bağla", pEnter: "Bu kodu uygulamaya gir", pText: "Hutbeyi çeviren telefonda. Uygulamada: *Ayarlar*, *Camideki televizyon*.", pSpare: "Yedek telefon için, diğeri bir gün yoksa diye. Uygulamada: *Ayarlar*, *Camideki televizyon*.", pOk: "Telefon bağlandı", pNext: "Hutbe başlayınca telefonda “Çevir”e dokun. Metin burada görünür.", pNone: "Telefonunu bekliyor", pOne: "1 telefon bağlı", pMany: "# telefon bağlı", pBack: "Geri", pSkip: "Telefonsuz devam et", pClear: "Tüm telefonları ayır", pOther: "Burada bu televizyona bağlı olmayan bir telefon çeviriyor. Tanıyorsan buradan bağla.", pSure: "Hepsi ayrılsın mı?",
      dOpen: "Ayarlar", dSize: "Yazı boyutu", dLang: "Dil", dSecond: "İkinci dil", dNone: "Yok", dDone: "Bitti", dLess: "Yazıyı küçült", dMore: "Yazıyı büyüt", dTry: ["Hutbe sırasında metin burada bu büyüklükte görünür.", "Bir kez en arkaya git ve her şeyi okuyabiliyor musun diye bak.", "Yazı küçülünce daha çok metin sığar ve daha uzun süre kalır."] },
    pl: { sources: "Źródła", removed: "Ta chutba została usunięta.", stopped: "Tłumaczenie jest teraz wstrzymane.", report: "Zgłoś chutbę", rTitle: "Co jest nie tak?", rwrong: "Tłumaczenie jest błędne", rabuse: "To nie chutba albo treść obraźliwa", rconsent: "Meczet się nie zgadza", rother: "Coś innego", rNote: "Wiadomość (opcjonalnie)", rWhat: "Razem ze zgłoszeniem wysyłamy ostatnie zdania. Nie podawaj imion ani nazwisk. Zgłoszenie usuwamy po 30 dniach.", rSend: "Wyślij zgłoszenie", rCancel: "Anuluj", rClose: "Zamknij", rThanks: "Dziękujemy. Sprawdzimy to.", rFail: "Nie udało się. Spróbuj ponownie.",
      language: "Język", privacy: "Prywatność", imprint: "Dane wydawcy", connecting: "Łączenie…", waiting: "Oczekiwanie na chutbę", live: "Na żywo", paused: "Wstrzymano", ended: "Chutba się skończyła", offline: "Brak połączenia",
      soon: "Chutba trwa. Za chwilę pojawi się pierwszy tekst.", wait1: "Chutba jeszcze się nie zaczęła.", wait2: "Tekst sam pojawi się tutaj. Możesz zostawić tę stronę otwartą.", over: "Chutba się skończyła. Tekst zostanie tutaj, dopóki ta strona jest otwarta.",
      nonet: "Brak połączenia. Dalszy tekst pojawi się sam.", limit: "Dzienny limit bezpłatnej usługi został wykorzystany. Dziś nie będzie już tłumaczenia.", sound: "Dźwięk jest teraz niewyraźny. Tłumaczenie ruszy dalej, gdy się poprawi.",
      jump: "Wróć do tekstu na żywo", ai: "Tłumaczy AI. Może popełniać błędy.", aiVerse: "Koran · tłumaczenie AI, niesprawdzone", quran: "Koran",
      tv1: "Czytaj chutbę w swoim języku", tv2: "Zeskanuj kod telefonem. Tłumaczenie zacznie się samo.", scan: "W Twoim języku na telefonie",
      pTitle: "Połącz telefon", pEnter: "Wpisz ten kod w aplikacji", pText: "Na telefonie, który tłumaczy chutbę. W aplikacji: *Ustawienia*, *Telewizor w meczecie*.", pSpare: "Dla telefonu zapasowego, gdyby tamtego kiedyś zabrakło. W aplikacji: *Ustawienia*, *Telewizor w meczecie*.", pOk: "Telefon połączony", pNext: "Dotknij tam „Tłumacz”, gdy zacznie się chutba. Tekst pojawi się tutaj.", pNone: "Czeka na twój telefon", pOne: "Połączono 1 telefon", pMany: "Połączone telefony: #", pBack: "Wróć", pSkip: "Dalej bez telefonu", pClear: "Odłącz wszystkie telefony", pOther: "Tłumaczy tu telefon, który nie jest połączony z tym telewizorem. Jeśli go znasz, połącz go tutaj.", pSure: "Na pewno odłączyć wszystkie?",
      dOpen: "Ustawienia", dSize: "Wielkość tekstu", dLang: "Język", dSecond: "Drugi język", dNone: "Brak", dDone: "Gotowe", dLess: "Mniejszy tekst", dMore: "Większy tekst", dTry: ["Tak duży będzie tutaj tekst podczas chutby.", "Przejdź na sam koniec sali i sprawdź, czy wszystko da się przeczytać.", "Mniejsze litery pokazują więcej tekstu, który dłużej zostaje na ekranie."] },
    ar: { sources: "المصادر", removed: "أُزيلت هذه الخطبة.", stopped: "الترجمة متوقفة حاليًا.", report: "الإبلاغ عن الخطبة", rTitle: "ما المشكلة؟", rwrong: "الترجمة خاطئة", rabuse: "ليست خطبة أو فيها إساءة", rconsent: "المسجد غير موافق", rother: "شيء آخر", rNote: "رسالة (اختيارية)", rWhat: "تُرسل معها آخر الجمل. يُرجى عدم كتابة أسماء. نحذف البلاغ بعد 30 يومًا.", rSend: "إرسال البلاغ", rCancel: "إلغاء", rClose: "إغلاق", rThanks: "شكرًا لك. سننظر في الأمر.", rFail: "لم ينجح ذلك. يُرجى المحاولة مرة أخرى.",
      language: "اللغة", privacy: "الخصوصية", imprint: "بيانات الناشر", connecting: "جارٍ الاتصال…", waiting: "في انتظار الخطبة", live: "مباشر", paused: "متوقفة مؤقتًا", ended: "انتهت الخطبة", offline: "لا يوجد اتصال",
      soon: "الخطبة جارية، وسيظهر أول نص بعد قليل.", wait1: "لم تبدأ الخطبة بعد.", wait2: "سيظهر النص هنا تلقائيًا، ويمكنك ترك الصفحة مفتوحة.", over: "انتهت الخطبة. يبقى النص هنا ما دامت هذه الصفحة مفتوحة.",
      nonet: "لا يوجد اتصال. سيتابع النص تلقائيًا.", limit: "بلغت الخدمة المجانية حدّها اليومي. لن تُترجم خطب أخرى اليوم.", sound: "الصوت غير واضح الآن. ستستأنف الترجمة عندما يتحسّن.",
      jump: "العودة إلى النص المباشر", ai: "ترجمة بالذكاء الاصطناعي، وقد تحتوي على أخطاء.", aiVerse: "القرآن · ترجمة بالذكاء الاصطناعي غير مدققة", quran: "القرآن",
      tv1: "اقرأ الخطبة بلغتك", tv2: "امسح الرمز بهاتفك، وستبدأ الترجمة تلقائيًا.", scan: "بلغتك على هاتفك",
      pTitle: "ربط هاتف", pEnter: "أدخل هذا الرمز في التطبيق", pText: "على الهاتف الذي يترجم الخطبة. في التطبيق: *الإعدادات*، *شاشة في المسجد*.", pSpare: "لهاتف احتياطي، تحسّبًا لغياب الآخر يومًا ما. في التطبيق: *الإعدادات*، *شاشة في المسجد*.", pOk: "تم ربط الهاتف", pNext: "اضغط هناك على «ترجمة» عندما تبدأ الخطبة، فيظهر النص هنا.", pNone: "بانتظار هاتفك", pOne: "هاتف واحد مرتبط", pMany: "الهواتف المرتبطة: #", pBack: "رجوع", pSkip: "المتابعة بدون هاتف", pClear: "فصل كل الهواتف", pOther: "يترجم هنا هاتف غير مرتبط بهذه الشاشة. إذا كنت تعرفه فاربطه من هنا.", pSure: "هل تريد فصل الكل فعلًا؟",
      dOpen: "الإعدادات", dSize: "حجم الخط", dLang: "اللغة", dSecond: "اللغة الثانية", dNone: "بدون", dDone: "تم", dLess: "تصغير الخط", dMore: "تكبير الخط", dTry: ["هكذا يظهر حجم النص هنا أثناء الخطبة.", "اذهب إلى آخر المكان وتأكد من أنك تستطيع قراءة كل شيء.", "الخط الأصغر يعرض نصًا أكثر ويبقى مدة أطول."] }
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
  function w(k, l) { return (WORDS[l || lang] || WORDS.en)[k]; }

  // TV: a second language below the first, and how large the letters are (% of
  // the height). One language has Arabic above it, so each keeps its own size;
  // 0 is the size the page finds by itself.
  var SECOND_KEY = "kl-second-tv", STEPS = [2.8, 3.3, 3.8, 4.5, 5.2, 6, 7, 8];
  var second = TV ? [param("second"), store(SECOND_KEY)].filter(function (l) { return l !== null; })[0] || "" : "";
  if (!known(second) || second === lang) second = "";
  function sizeKey() { return second ? "kl-size2-tv" : "kl-size-tv"; }
  function size() { var n = TV ? +store(sizeKey()) : 0; return STEPS.indexOf(n) >= 0 ? n : second ? 4.5 : 0; }
  /** The same in both languages, unless they have the same word for it. */
  function both(k) { var a = w(k), b = second ? w(k, second) : a; return b === a ? [a] : [a, b]; }

  var sid = CFG.session, ws = null, retry = 1000, opened = false, lost = false, heard = 0, asked = 0;   // last sign of life, last question
  var live = false, since = Date.now(), segs = [], pending = "", batch = 0;   // batch: sentences that came last
  var setting = false, demo = false, calm = null;   // TV: the bar with size and languages, with example text, closes by itself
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
    [lang, second].map(function (l) { return !l || l === "ar" || TRANSLATORS[l] ? l : "en"; }).forEach(function (l) {
      if (!l || l === "ar" || wanted[l]) return;
      wanted[l] = 1; load(l, function (d) { verseText[l] = d; render(); });
    });
  }
  /** Which verified text to show, or null while it is not here (yet). */
  function verified(reads) {
    reads = reads || lang;
    if (reads === "ar") return { lang: "ar", who: "" };
    var l = TRANSLATORS[reads] ? reads : "en";
    return verseText[l] ? { lang: l, who: TRANSLATORS[l] + (l === reads ? "" : " · English") } : null;
  }

  // MARK: Drawing

  var list = $("list"), jump = $("jump"), notice = $("notice");
  var follow = true, lastY = 0, touched = 0, finger = false;   // finger: on the screen right now

  /** The direction comes from the script (Kurdish is written in both). */
  function para(cls, text, x, l) { var p = el("div", cls, text); p.dir = RTL[l] || (arabic(text) && !/[A-Za-z]/.test(text)) ? "rtl" : "ltr"; if (l) p.lang = l; return p; }
  /** The words the imam is saying. The beads beside them go on although it is drawn anew. */
  function saying(text) { var p = original(text, "pend"); p.style.setProperty("--at", -(Date.now() % 4400) + "ms"); for (var i = 0; i < 3; i++) p.appendChild(el("i")); return p; }
  function original(text, cls) { return para(cls || "or", text, null, arabic(text) ? "ar" : ""); }

  function draw(item) {
    var d;
    if (item.type === "verses") {
      var v = verified();
      d = el("div", "it q");
      var tag = el("div", "tag");
      tag.appendChild(el("b", "", w("quran") + " · " + where(item.verses)));
      if (v.who) tag.appendChild(el("span", "", v.who));
      d.appendChild(tag);
      item.verses.forEach(function (x) {
        d.appendChild(original(x.arabic, "ayah"));
        if (v.lang !== "ar") d.appendChild(para("tr", verseText[v.lang][x.number] + " (" + x.ayah + ")", null, v.lang));
      });
      return d;
    }
    d = el("div", "it" + (item.type === "ai-verse" ? " q ai" : ""));
    if (item.type === "ai-verse") { var t = el("div", "tag"); t.appendChild(el("b", "", w("aiVerse"))); d.appendChild(t); }
    var same = lang === "ar" && arabic(item.arabic);
    if (item.arabic && (!same || !item.text)) d.appendChild(original(item.arabic, item.type === "ai-verse" ? "ayah" : "or"));
    if (item.text) d.appendChild(para("tr", item.text, null, lang));
    return d;
  }

  /** What each sentence becomes on the screen. Only new sentences are worked
   *  out: looking up verses for the whole khutbah takes a TV too long. */
  var made = { of: [], asm: null, by: null, out: [] };
  function assembled() {
    var by = verified() && (!second || verified(second)) ? index : null, n = made.of.length;
    if (!made.asm || made.by !== by || n > segs.length || (n && (made.of[0] !== segs[0] || made.of[n - 1] !== segs[n - 1]))) made = { of: [], asm: new KhutbaQuran.Assembler(by), by: by, out: [] };
    for (var i = made.of.length; i < segs.length; i++) made.out.push(made.asm.add(segs[i]).map(function (it) { it.second = segs[i].second; return it; }));
    made.of = segs;
    return made.out;
  }

  // MARK: TV: two languages, one above the other

  /** New sentences begin a paragraph of their own, so that it stays as it is
   *  while it moves up. Long answers are several paragraphs. */
  var begins = {};
  function paragraphs() {
    var out = [], last = null, end = shown, parts = assembled(), from = Math.max(0, end - 40);
    while (from > 0 && !begins[from]) from--;
    for (var i = from; i < end; i++) parts[i].forEach(function (it) {
      var fresh = i >= end - batch, plain = it.type === "speech";
      if (!last || !plain || !last.plain || last.fresh !== fresh || last.words > 22 || (begins[i] && last.at < i)) { last = { plain: plain, fresh: fresh, words: 0, items: [] }; out.push(last); }
      last.at = i; last.items.push(it); last.words += length([{ english: it.text }]);
    });
    if (out.length && !out.some(function (p) { return p.fresh; })) out[out.length - 1].fresh = true;
    return out;
  }
  /** The Arabic of a verse stands once, above the first language. */
  function drawHalf(p, l, top) {
    var d = el("div", "it" + (p.plain ? "" : p.items[0].type === "verses" ? " q" : " q ai") + (p.fresh ? " cur" : "")), it = p.items[0];
    if (p.plain) { d.appendChild(para("tr", p.items.map(function (x) { return (top ? x.text : x.second || x.text) || x.arabic; }).join(" "), null, l)); return d; }
    var v = it.type === "verses" ? verified(l) : null, tag = el("div", "tag");
    tag.appendChild(el("b", "", v ? w("quran", l) + " · " + where(it.verses) : w("aiVerse", l)));
    if (v && v.who) tag.appendChild(el("span", "", v.who));
    d.appendChild(tag);
    if (top || l === "ar") d.appendChild(original(v ? it.verses.map(function (x) { return x.arabic; }).join(" ") : it.arabic, "ayah"));
    if (l === "ar") return d;
    d.appendChild(para("tr", v ? it.verses.map(function (x) { return verseText[v.lang][x.number] + " (" + x.ayah + ")"; }).join(" ") : top ? it.text : it.second || it.text, null, v ? v.lang : l));
    return d;
  }
  function renderTwo() {
    var all = paragraphs();
    list.textContent = "";
    if (segs.length) [lang, second].forEach(function (l, n) {
      var h = el("div", "half"), name = el("div", "which", LANGS.filter(function (x) { return x[0] === l; })[0][1]), box = el("div", "box");
      if (RTL[l]) name.dir = "rtl";
      all.forEach(function (p) { box.appendChild(drawHalf(p, l, !n)); });
      h.appendChild(name); h.appendChild(box); list.appendChild(h);
    });
    status();
  }
  function heights(es) { return [].map.call(es, function (e) { return e.offsetHeight + 2 * parseFloat(getComputedStyle(e).marginTop); }); }
  /** The chosen size first; smaller only if the new text does not fit. */
  function sizesFrom(own) { return [2, 2.4].concat(STEPS.slice(0, STEPS.indexOf(own) + 1)).reverse(); }
  /** The same paragraphs in both halves, as many as fit. */
  function fitTwo() {
    var boxes = [].slice.call(list.querySelectorAll(".box")), sizes = sizesFrom(size());
    if (!boxes.length) return;
    var total = boxes[0].children.length, fresh = boxes[0].querySelectorAll(".cur").length;
    for (var i = 0; i < sizes.length; i++) {
      list.style.fontSize = sizes[i] + "vh"; small = i;
      boxes.forEach(function (b) { [].forEach.call(b.children, function (e) { e.style.display = ""; }); });
      var fits = Math.min.apply(null, boxes.map(function (b) {
        var room = b.clientHeight, h = heights(b.children), n = 0;
        while (n < total && h[total - 1 - n] <= room) { room -= h[total - 1 - n]; n++; }
        return n;
      }));
      boxes.forEach(function (b) { for (var k = 0; k < total - Math.max(fits, fresh); k++) b.children[k].style.display = "none"; });
      if (fits >= fresh) return;
    }
    small = sizes.length;
  }
  function where(verses) { var a = verses[0], z = verses[verses.length - 1]; return a.name + " " + a.surah + ":" + a.ayah + (z !== a && z.surah === a.surah ? "–" + z.ayah : ""); }

  function render() {
    if (TV) begins[shown - batch] = 1;
    if (second) { renderTwo(); return; }
    var items = [], end = TV ? shown : segs.length;
    assembled().slice(0, end).forEach(function (part, i) {
      part.forEach(function (it) { it.fresh = i >= end - batch; items.push(it); });
    });
    if (TV) items = items.slice(-Math.max(size() ? 24 : 8, items.filter(function (it) { return it.fresh; }).length));
    else if (items.length) items.forEach(function (it, i) { it.fresh = i === items.length - 1; });
    if (items.length && !items.some(function (it) { return it.fresh; })) items[items.length - 1].fresh = true;
    if (TV) list.textContent = "";
    // What looks the same stays: a whole khutbah drawn anew would stop a swipe.
    var old = [].slice.call(list.children), all = items.map(function (it) { var e = draw(it); if (it.fresh) e.className += " cur"; return e; });
    all.forEach(function (e, i) { if (!old[i]) list.appendChild(e); else if (!old[i].isEqualNode(e)) list.replaceChild(e, old[i]); });
    old.slice(all.length).forEach(function (e) { list.removeChild(e); });
    if (pending && live && !TV) list.appendChild(saying(pending));
    status();
    if (!TV && follow && !finger && segs.length) toEnd(false);
  }

  /** TV: the newest sentences as large as they fit, older ones only if there
   *  is room. 8 % of the height can be read from about ten metres. */
  function fit() {
    if (second) { fitTwo(); return; }
    var all = [].slice.call(list.children), old = all.map(function (e) { return !/\bcur\b/.test(e.className); }), room = list.clientHeight;
    var own = size(), most = own ? all.length : 2, sizes = own ? sizesFrom(own) : [8, 7, 6, 5.2, 4.5, 3.8];
    for (var i = 0; i < sizes.length; i++) {
      list.style.fontSize = sizes[i] + "vh"; small = i;
      all.forEach(function (e) { e.style.display = ""; });
      var h = heights(all), used = 0, n = 0, k;
      for (k = 0; k < all.length; k++) if (!old[k]) used += h[k];
      for (k = all.length - 1; k >= 0; k--) if (old[k]) {
        if (n < most && used + h[k] <= room) { used += h[k]; n++; } else { most = n; all[k].style.display = "none"; }
      }
      if (used <= room) return;
      most = own ? all.length : 2;
    }
    small = sizes.length;   // does not fit at all
  }

  // MARK: TV: a lot of text at once comes page by page
  // A fast imam fills the screen several times with one answer. Nobody can
  // scroll on a TV, so what does not fit in large letters waits for its turn.

  var shown = 0, small = 0, turn = null;   // sentences shown so far, how small the letters are, time until the next page
  /** How many steps smaller the letters may get: down to 5.2 % of the height,
   *  but not at all when somebody has chosen a size. */
  function least() { return second || size() ? 0 : 3; }

  /** Words to read (Chinese has no spaces: about 0.6 words per sign). */
  function length(list) {
    return list.reduce(function (n, s) {
      var t = s.english || s.arabic || "", signs = (t.match(/[\u4E00-\u9FFF]/g) || []).length;
      return n + (signs ? signs * 0.6 : t.split(/\s+/).length);
    }, 0);
  }
  function page() {
    turn = null;
    while (shown < segs.length && !assembled()[shown].length) shown++;   // a verse already on the screen
    if (shown >= segs.length) return;
    shown++; batch = 1; render();
    while (shown < segs.length && small <= least()) {
      shown++; batch++; render();
      if (small > least()) { shown--; batch--; render(); break; }
    }
    // Verses count with the text on the screen, not with the AI's.
    // 200 words a minute; faster while more is waiting, so that the TV never
    // falls far behind the imam.
    var read = [].map.call((second ? list.firstChild : list).querySelectorAll(lang === "ar" ? ".cur .tr, .cur .ayah" : ".cur .tr"), function (e) { return { english: e.textContent }; });
    var here = Math.max(length(segs.slice(shown - batch, shown)), length(read)), all = here + length(segs.slice(shown));
    turn = setTimeout(page, Math.max(3, here * Math.max(0.15, Math.min(0.3, 24 / all))) * 1000);
  }
  /** Everything counts as shown (just opened, another language, a new khutbah). */
  function pageEnd() { clearTimeout(turn); turn = null; shown = segs.length; }

  function atEnd() { return window.innerHeight + window.pageYOffset >= document.documentElement.scrollHeight - 80; }
  function toEnd(smooth) {
    var y = document.documentElement.scrollHeight;
    if (smooth && "scrollBehavior" in document.documentElement.style) window.scrollTo({ top: y, behavior: "smooth" }); else window.scrollTo(0, y);
  }
  if (!TV) {
    // Only a person stops the page from following. iPhones also report a
    // scroll when the text is drawn anew.
    ["touchstart", "touchmove", "wheel", "keydown", "mousedown"].forEach(function (n) { window.addEventListener(n, function () { touched = Date.now(); }, { passive: true }); });
    window.addEventListener("touchstart", function () { finger = true; }, { passive: true });
    ["touchend", "touchcancel"].forEach(function (n) { window.addEventListener(n, function (e) { finger = e.touches.length > 0; }, { passive: true }); });
    window.addEventListener("scroll", function () {
      var y = window.pageYOffset;
      if (atEnd()) follow = true; else if (y < lastY - 4 && Date.now() - touched < 1500) follow = false;
      lastY = y;
      jump.hidden = follow || !segs.length;
    }, { passive: true });
    jump.onclick = function () { follow = true; jump.hidden = true; toEnd(true); };
  }

  function state() {
    if (demo) return live ? "live" : "waiting";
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
    $("dot").className = "dot " + (pairing && phones ? "live" : pairing ? "" : s);
    var says = !pairing ? w(s) : phones ? w(phones === 1 ? "pOne" : "pMany").replace("#", phones) : w("pNone");
    if ($("status").textContent !== says) $("status").textContent = says;   // read aloud only when it changes
    if (!TV) $("lang").setAttribute("aria-label", w("language"));
    $("ai").textContent = both("ai").join(" · "); $("ai").parentNode.dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr";
    if ($("pairbtn")) $("pairbtn").textContent = !pair || !pair.on || !linked ? w("pTitle") : w(linked === 1 ? "pOne" : "pMany").replace("#", linked);
    document.body.className = (TV ? "tv " : "") + (second ? "two " : size() ? "sized " : "") + s + (segs.length && !pairing ? " text" : " blank") + (pairing ? " pairing" : "") + (pairing && fresh ? " joined" : "") + (pair && pair.on ? " paired" : "");
    var up = document.querySelectorAll("[data-w]"), i;
    for (i = 0; i < up.length; i++) { var k = up[i].getAttribute("data-w"); lines(up[i], both(k === "wait1" && live ? "soon" : k)); if (up[i].href) up[i].href = up[i].href.replace(/lang=.*/, "lang=" + (lang === "de" ? "de" : "en")); up[i].dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr"; }
    var n = removed ? "removed" : stopped ? "stopped" : limit ? "limit" : lost ? "nonet" : badSound && live ? "sound" : other && !live ? "pOther" : s === "ended" && !TV ? "over" : "";
    if (pairing) n = "";
    notice.hidden = !n;
    var tells = n ? both(n).join(" · ") : "";
    notice.className = n;
    if (notice.textContent !== tells) say(notice, tells);
    notice.dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr";
    if ($("rep")) $("rep").hidden = !segs.length;
    if (jump) jump.hidden = follow || !segs.length;
    if (pairing) drawPairing();
    if (TV) drawSetting();
    if (TV && segs.length && !pairing) fit();   // a warning takes room
  }

  /** On a phone the first sentence stands out. */
  function say(e, text) {
    var m = TV ? null : /^(.+?[.!?؟])(\s+)(.+)$/.exec(text);
    e.textContent = "";
    if (TV || !text) { e.textContent = text; return; }
    e.appendChild(el("b", "", m ? m[1] : text));
    if (m) { e.appendChild(document.createTextNode(m[2])); e.appendChild(el("span", "", m[3])); }
  }
  function lines(e, texts) {
    if (texts.length < 2) { e.removeAttribute("data-t"); e.textContent = texts[0]; return; }
    if (e.getAttribute("data-t") === texts.join("|")) return;
    e.setAttribute("data-t", texts.join("|")); e.textContent = "";
    texts.forEach(function (t, i) { e.appendChild(el("span", i ? "l2" : "l1", t)); });
  }

  function clear() { demo = false; begins = {}; over = false; segs = []; pageEnd(); pending = ""; batch = 0; limit = false; badSound = false; stopped = false; removed = false; }

  // MARK: Connection

  function sayLang() { if (ws && ws.readyState === 1) ws.send(JSON.stringify({ type: "lang", value: lang, second: second })); }

  function connect() {
    if (!sid || ws) return;
    var here = sid, first = lang + second, sock = new WebSocket((location.protocol === "https:" ? "wss://" : "ws://") + location.host + "/v1/session/" + sid + "/ws?device=" + encodeURIComponent(device) + "&canHost=0&stats=0&lang=" + lang + (second ? "&second=" + second : "") + "&ch=" + (TV ? "tv" : "web"));
    ws = sock; heard = Date.now();
    sock.onopen = function () {
      if (ws !== sock) return;
      retry = 1000; opened = true; lost = false;
      if (document.hidden) away();
      badSound = false;   // if it still is, the server says so right after
      if (first !== lang + second) sayLang();
      status();
    };
    sock.onmessage = function (e) {
      if (ws !== sock) return;
      heard = Date.now();
      var m = JSON.parse(e.data);
      if (demo && (m.segments || []).length) clear();   // the khutbah itself
      else if (demo && m.type === "backlog") return;
      if (m.type === "removed") { clear(); removed = true; live = false; render(); }
      else if (removed && m.type !== "gone") return;   // for older pages
      else if (m.type === "backlog") {
        // The server forgets a khutbah after a while; here its text stays.
        if (!TV && segs.length && !(m.segments || []).length) { over = true; status(); return; }
        var next = m.segments || [], goes = TV && shown && next.length >= shown && next[0].arabic === segs[0].arabic && next[shown - 1].arabic === segs[shown - 1].arabic;
        over = false; segs = next; pending = m.pending || "";
        // The same khutbah again (reconnected, another language): the TV goes on
        // where it was. After a long gap only the last minute of it is left.
        if (goes) {
          if (turn) { clearTimeout(turn); turn = null; shown -= batch; }
          while (length(segs.slice(shown)) > 250) shown++;
        } else { begins = {}; batch = 1; pageEnd(); }
        since = Date.now() - (m.idleMs || 0);
        if (goes && shown < segs.length) page(); else render();
      } else if (m.type === "segments") {
        if (!m.segments.length) return;
        if (over) clear();
        segs = segs.concat(m.segments); limit = false; stopped = false;
        if (!TV) { batch = m.segments.length; render(); } else if (turn) status(); else page();
      } else if (m.type === "pending") {
        pending = m.arabic || "";
        if (!TV) {
          var p = list.querySelector(".pend");
          if (p && pending) list.replaceChild(saying(pending), p); else if (p) list.removeChild(p); else if (pending) list.appendChild(saying(pending));
          if (follow && !finger) toEnd(false);
        }
      } else if (m.type === "stats") {
        if (live && !m.live) since = Date.now();
        live = !!m.live;
        status();
      } else if (m.type === "reset") { if (TV || !segs.length) { clear(); render(); } else { over = true; pending = ""; render(); } }
      else if (m.type === "sound") { badSound = !m.ok; status(); }
      else if (m.type === "look") looks(m.look);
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

  /** Only who looks at the page counts as reading along. */
  function away() { if (ws && ws.readyState === 1) ws.send(JSON.stringify({ type: "away", value: document.hidden })); }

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

  // MARK: TV: pairing a phone (src/pairing.ts)
  // A paired screen has an address of its own and shows only what its phones
  // translate. The key that opens this page of the TV stays in its browser.

  // Opened from the address a phone has just shown, the page starts with the code.
  var linked = 0, first = true, byItself = false, ran = false;
  var pairing = false, closes = 0, other = false, asking = false, phones = 0, fresh = false, sure = false, digits = "", failed = false;
  var pair = null, HOME = CFG.code, CODE = CFG.code, PAIR_KEY = "kl-pair";
  if (TV && CODE) {
    try { pair = JSON.parse(store(PAIR_KEY) || "null"); } catch (e) { pair = null; }
    if (pair && pair.at !== CODE && pair.id !== CODE) pair = null;
    if (pair) { HOME = pair.at; if (pair.on) CODE = pair.id; }
  }
  /** The TV follows its own phones from now on, or whatever runs here. */
  function follows(on) {
    pair.on = on; store(PAIR_KEY, JSON.stringify(on ? pair : null));
    CODE = on ? pair.id : HOME; other = false;
    if (!on) pair = null;
    // Also when the browser forgets its storage, the TV opens this address.
    try { history.replaceState(null, "", "/tv/" + CODE + location.search); } catch (e) { /* stays */ }
    drop(); sid = null; clear(); forgotten = false; address(); render(); find();
  }
  function ask(what, done, look) {
    var r = new XMLHttpRequest();
    r.open("POST", "/v1/tv/" + what); r.setRequestHeader("content-type", "application/json"); r.setRequestHeader("x-device-id", device);
    r.timeout = 15000;
    r.onload = r.onerror = r.ontimeout = function () { var a = null; try { a = JSON.parse(r.responseText); } catch (e) { /* no answer */ } done(r.status === 200 ? a : null, r.status); };
    r.send(JSON.stringify({ code: CODE, id: pair ? pair.id : "", key: pair ? pair.key : "", look: look }));
  }
  function newCode() {
    digits = ""; failed = false; status();
    ask("code", function (a) {
      if (!a) { failed = true; status(); return; }
      if (a.key) { pair = { id: a.id, key: a.key, at: a.at, on: false }; HOME = a.at; store(PAIR_KEY, JSON.stringify(pair)); }
      phones = linked = a.phones; digits = a.digits; closes = Date.now() + a.leftMs;
      if (!pairing) done();   // closed meanwhile
      status();
    });
  }
  function openPairing() { if (setting) openSetting(false); pairing = true; byItself = false; closes = Date.now() + 600000; fresh = false; sure = false; phones = 0; newCode(); $("pdone").focus(); }
  function closePairing() {
    var ready = fresh;
    pairing = false; fresh = false; digits = ""; done(); render();
    if (ready) document.activeElement.blur(); else $("pairbtn").focus();   // no frame around it for the whole mosque
  }
  /** Fills the screen for ten seconds, then comes the page for everyone. */
  function connected() {
    fresh = true; digits = "";
    setTimeout(function () { if (pairing && fresh && segs.length) closePairing(); }, 4000);
    setTimeout(function () { if (pairing && fresh) closePairing(); }, 10000);
  }
  /** The code stops working. A phone may have used it in the last moment. */
  function done() {
    if (!pair) return;
    asking = true;   // no answer: asked again below, or the phone is paired and the TV does not know
    ask("done", function (a, code) {
      if (a || code === 404) asking = false;
      if (a && a.phones && pair && !pair.on) follows(true);
    });
  }
  function words(e, text) {   // *bold*
    if (e.getAttribute("data-t") === text) return;
    e.setAttribute("data-t", text); e.textContent = "";
    text.split("*").forEach(function (t, i) { e.appendChild(i % 2 ? el("b", "", t) : document.createTextNode(t)); });
  }
  function drawPairing() {
    var two = $("pcode").children;
    document.querySelector(".pair").dir = WORDS[lang] && RTL[lang] ? "rtl" : "ltr";
    words($("ph"), w(fresh ? "pOk" : "pEnter")); words($("pp"), w(fresh ? "pNext" : phones ? "pSpare" : "pText"));
    two[0].textContent = digits.slice(0, 3); two[1].textContent = digits.slice(3);
    $("pleft").textContent = failed ? w("rFail") : "";
    $("pdone").textContent = w(phones || !byItself ? "pBack" : "pSkip");
    $("pclear").textContent = w(sure ? "pSure" : "pClear"); $("pclear").hidden = !phones || fresh;
  }
  function setUpPairing() {
    $("pairbtn").onclick = function () { openPairing(); };
    $("pdone").onclick = closePairing;
    $("pclear").onclick = function () {
      if (!sure) { sure = true; status(); return; }
      ask("clear", function (a, code) {
        if (!a && code !== 404) { failed = true; status(); return; }
        pairing = false; digits = ""; phones = linked = 0;
        if (pair) follows(false);
        $("pairbtn").focus();
      });
    };
    document.addEventListener("keydown", function (e) { if (pairing && e.key === "Escape") closePairing(); });
    var tried = 0;
    setInterval(function () {
      if (!pairing) { if (asking && Date.now() - tried > 20000) { tried = Date.now(); done(); } return; }
      // Nobody needs the code any more: it does not stay on the wall.
      if (Date.now() > closes || (byItself && !ran && !fresh && live && segs.length)) { closePairing(); return; }
      if (!digits) return;
      ask("state", function (a) {
        if (!a || !pairing || !digits) return;
        if (!a.open) {   // a phone has used the code
          phones = linked = a.phones;
          connected();
          if (!pair.on) follows(true); else status();
        } else status();
      });
    }, 3000);
  }

  // MARK: A fixed address waits for the next khutbah

  function find() {
    // A paired screen also asks during the khutbah: a phone may have changed
    // its look while the line was down.
    if (!CODE || (live && !(pair && pair.on))) return;
    var here = CODE;
    var r = new XMLHttpRequest();
    r.open("GET", "/v1/code?c=" + CODE);
    r.onload = function () {
      var a; try { a = JSON.parse(r.responseText); } catch (e) { return; }
      if (r.status !== 200 || here !== CODE) return;
      if (pair && pair.on && a.code !== null) { if (a.look && !unsent) looks(a.look); else tellLook(); }
      if (live) return;
      // The server knows nothing of this pairing any more.
      if (pair && pair.on && a.code === null) { follows(false); return; }
      if (TV && linked !== (a.phones || 0) && !pairing) { linked = a.phones || 0; status(); }
      // Only right after the page was opened: a code must not appear on a TV
      // that hangs there, for whoever stands in front of it. A TV with phones
      // shows it when somebody typed in the open address again.
      if (first && TV && a.ask && !pairing && (pair && pair.on ? CFG.code === pair.at : !a.phones)) { openPairing(); byItself = true; ran = a.live; }
      first = false;
      if (other !== !!a.other) { other = !!a.other; status(); }
      if (!a.session) return;
      if (a.session !== sid ? (a.live || (!sid && !TV)) : (a.live && !ws)) { drop(); clear(); forgotten = false; sid = a.session; since = Date.now(); render(); connect(); }
    };
    r.send();
  }
  function rhythm() {
    var d = new Date(), noon = d.getDay() === 5 && d.getHours() >= 11 && d.getHours() < 17;
    // Somebody is setting the size on the phone and looks at the screen.
    if (pair && pair.on) return Date.now() - chosen < 300000 ? 3000 : 15000;
    return noon ? (TV ? 15000 : 30000) : 60000;
  }
  // Looked at anew every second: after connecting a phone it goes faster at once.
  function wait() { var last = Date.now(); setInterval(function () { if (Date.now() - last < rhythm()) return; last = Date.now(); if (!document.hidden) find(); }, 1000); }

  setInterval(function () {
    status();
    if (!TV || live) return;
    // Ten minutes after the khutbah the TV shows the code again.
    if (sid && CODE && Date.now() - since > 10 * 60000 && !lost) { drop(); sid = null; clear(); render(); }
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
    var box = $("report"), opts = $("ropts"), send = $("rsend"), answer = $("rsay"), form = box.querySelector("form"), chosen = "";
    function open(yes) {
      box.hidden = !yes;
      if (!yes) { $("rep").focus(); return; }
      chosen = ""; send.disabled = true; send.hidden = false; answer.textContent = ""; form.className = ""; $("rnote").value = ""; $("rclose").setAttribute("data-w", "rCancel");
      opts.textContent = ""; opts.dir = answer.dir = lang === "ar" ? "rtl" : "ltr";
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
    form.onsubmit = function (e) {
      e.preventDefault();
      if (!chosen || !sid) return;
      send.disabled = true;
      var r = new XMLHttpRequest();
      r.open("POST", "/v1/report"); r.setRequestHeader("content-type", "application/json"); r.setRequestHeader("x-device-id", device);
      r.onload = r.onerror = function () {
        var ok = r.status === 200;
        say(answer, w(ok ? "rThanks" : "rFail")); send.disabled = ok; send.hidden = ok; if (ok) form.className = "sent";
        if (ok) { $("rclose").setAttribute("data-w", "rClose"); status(); }
      };
      r.send(JSON.stringify({ session: sid, reason: chosen, note: $("rnote").value, lang: lang, text: segs.slice(-6).map(function (s) { return s.english; }) }));
    };
  }
  if (!TV) setUpReport();

  // MARK: TV: size and languages, set on the screen itself

  /** A paired screen: the same can be set on its phones, and the later change
   *  counts. "kl-look-tv": the number of the last one this screen knows. */
  var unsent = false, telling = null, chosen = 0;   // chosen: when the last change from a phone came
  function changed() { unsent = true; clearTimeout(telling); telling = setTimeout(tellLook, 500); }
  function tellLook() {
    clearTimeout(telling);
    if (!pair || !pair.on) return;
    unsent = false;
    ask("show", function (a, status) { if (a && a.look) store("kl-look-tv", String(a.look.at)); else if (status !== 400) unsent = true; },
      { lang: lang, second: second, one: +store("kl-size-tv") || 0, two: +store("kl-size2-tv") || 0 });
  }
  function looks(a) {
    if (!TV || !a || !known(a.lang) || a.at <= (+store("kl-look-tv") || 0)) return;
    clearTimeout(telling); unsent = false; chosen = Date.now();
    store("kl-look-tv", String(a.at)); store("kl-size-tv", a.one ? String(a.one) : ""); store("kl-size2-tv", a.two ? String(a.two) : "");
    var two = known(a.second) && a.second !== a.lang ? a.second : "";
    if (a.lang !== lang || two !== second) { sel.value = a.lang; reads(a.lang, two); } else render();
  }

  function reads(l, two) {
    lang = l; second = two; store(LANG_KEY, lang); if (TV) store(SECOND_KEY, second);
    // What was chosen here counts from now on, not what the address says.
    if (TV && (param("lang") || param("second") !== null)) try { history.replaceState(null, "", location.pathname); } catch (e) { /* stays */ }
    loadVerses();
    if (demo) example();
    render(); sayLang();
  }
  /** Before the khutbah an example shows how large the text will be. */
  function example() {
    var a = w("dTry"), b = second ? w("dTry", second) : a;
    clear(); demo = true;
    for (var i = 0; i < 9; i++) { segs.push({ arabic: "", english: a[i % 3], second: b[i % 3] }); if (i % 3 === 0) begins[i] = 1; }
    shown = 9; batch = 3;
  }
  function openSetting(yes) {
    setting = yes;
    if (yes && !segs.length) example(); else if (!yes && demo) clear();
    render(); rest();
    if (yes) ($("dless").disabled ? $("dmore") : $("dless")).focus(); else document.activeElement.blur();
  }
  /** Nobody has to close it: after a minute it goes by itself. */
  function rest() { clearTimeout(calm); if (setting) calm = setTimeout(function () { openSetting(false); }, 60000); }
  /** One step from what is on the screen now. With one language the largest is
   *  the page's own choice: as large as the text allows. */
  function resize(by) {
    var now = size() || parseFloat(list.style.fontSize) || 8, at = 0;
    STEPS.forEach(function (x, i) { if (x <= now + 0.01) at = i; });
    var to = STEPS[Math.max(0, Math.min(STEPS.length - 1, at + by))];
    store(sizeKey(), !second && to === 8 ? "" : String(to));
    render(); changed();
  }
  function drawSetting() {
    $("setbtn").lastChild.textContent = w("dOpen"); $("set").hidden = !setting;
    if (!setting) return;
    $("dsize").textContent = w("dSize"); $("dlang").textContent = w("dLang"); $("dsecond").textContent = w("dSecond"); $("ddone").textContent = w("dDone");
    $("dless").setAttribute("aria-label", w("dLess")); $("dmore").setAttribute("aria-label", w("dMore"));
    $("dless").disabled = size() === STEPS[0]; $("dmore").disabled = second ? size() === 8 : !size();
    var two = $("lang2");
    if (two.options[0].textContent !== w("dNone")) two.options[0].textContent = w("dNone");
    [].forEach.call(two.options, function (o) { o.disabled = o.value === lang; });
    two.value = second; sel.value = lang;
  }
  function setUpSetting() {
    var two = $("lang2"), none = el("option"); none.value = ""; two.appendChild(none);
    LANGS.forEach(function (l) { var o = el("option", "", l[1]); o.value = l[0]; two.appendChild(o); });
    two.onchange = function () { reads(lang, two.value); changed(); };
    $("setbtn").onclick = function () { openSetting(true); };
    $("ddone").onclick = function () { openSetting(false); };
    $("dless").onclick = function () { resize(-1); if ($("dless").disabled) $("dmore").focus(); };
    $("dmore").onclick = function () { resize(1); if ($("dmore").disabled) $("dless").focus(); };
    $("set").addEventListener("click", rest); $("set").addEventListener("change", rest);
    // A remote control or a laptop: left and right go from one to the next.
    document.addEventListener("keydown", function (e) {
      if (pairing) return;
      if (setting && e.key === "Escape") { openSetting(false); return; }
      if (setting) rest();
      if (!/^Arrow/.test(e.key)) return;
      if (!setting) { if (document.activeElement === document.body) { $("setbtn").focus(); e.preventDefault(); } return; }
      if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
      var all = [].filter.call($("set").querySelectorAll("button,select"), function (x) { return !x.disabled; }), at = all.indexOf(document.activeElement);
      e.preventDefault(); all[Math.max(0, Math.min(all.length - 1, at + (e.key === "ArrowRight" ? 1 : -1)))].focus();
    });
  }

  // MARK: Start

  /** Where the phones in the mosque read along. */
  function address() {
    var path = "/j/" + (CODE || CFG.short), qr = qrcode(0, "M");
    qr.addData(location.origin + path); qr.make();
    var svg = qr.createSvgTag({ cellSize: 4, margin: 0, scalable: true });
    [].forEach.call(document.querySelectorAll(".qr"), function (q) { q.innerHTML = svg; });
    [].forEach.call(document.querySelectorAll(".addr"), function (q) { q.textContent = location.host + path; });
  }

  var sel = $("lang");
  LANGS.forEach(function (l) { var o = el("option", "", l[1]); o.value = l[0]; sel.appendChild(o); });
  sel.value = lang;
  sel.onchange = function () { reads(sel.value, second === sel.value ? "" : second); if (TV) changed(); };
  if (TV) {
    address(); setUpSetting();
    if ($("pairbtn")) { setUpPairing(); if (pair && !pair.on) done(); }
    window.addEventListener("resize", fit);
    // Letters that come late have another width: measure again. The fonts of
    // the Arabic are asked for now, so that they are here before the khutbah.
    if (document.fonts && document.fonts.load) {
      ["600 20px Instrument", "20px Naskh", "20px 'Amiri Quran'"].forEach(function (f) {
        document.fonts.load(f, /^6/.test(f) ? "a" : "\u0628").then(function () { if (segs.length && !pairing) fit(); }, function () { /* the other fonts stay */ });
      });
    }
    if (navigator.wakeLock) { var keep = function () { navigator.wakeLock.request("screen").catch(function () {}); }; keep(); document.addEventListener("visibilitychange", function () { if (!document.hidden) keep(); }); }
  }
  document.addEventListener("visibilitychange", function () { away(); if (!document.hidden) { find(); if (sid && !ws) connect(); else pulse(); } });
  loadVerses(); render(); connect();
  if (CODE) { find(); wait(); }
})();
