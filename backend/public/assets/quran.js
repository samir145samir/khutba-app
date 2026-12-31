/*
 * Finds the Quran verses in a khutbah, in the browser. The same rules as the
 * app (Packages/KhutbaCore: ArabicNormalizer, QuranIndex, TranscriptAssembler);
 * keep both in step, test/quran.test.ts checks this copy with the same texts.
 * Plain old JavaScript: mosque TVs run browsers from 2018.
 */
(function (root) {
  "use strict";

  function words(text) {
    var out = "";
    for (var i = 0; i < text.length; i++) {
      var v = text.charCodeAt(i);
      if ((v >= 0x0610 && v <= 0x061A) || (v >= 0x064B && v <= 0x065F) || v === 0x0670 || (v >= 0x06D6 && v <= 0x06ED) || v === 0x0640 || v === 0x0621 || (v >= 0x08F0 && v <= 0x08F2)) continue;
      if (v === 0x0623 || v === 0x0625 || v === 0x0622 || (v >= 0x0671 && v <= 0x0673)) out += "\u0627";
      else if (v === 0x0649 || v === 0x0626) out += "\u064A";
      else if (v === 0x0629) out += "\u0647";
      else if (v === 0x0624) out += "\u0648";
      else if (v > 0x0621 && v <= 0x064A) out += text.charAt(i);
      else out += " ";
    }
    return out.split(" ").filter(Boolean);
  }

  /** Written as one word or as two in the Quran. */
  function split(text) {
    var out = [];
    words(text).forEach(function (w) { if (w === "مما") out.push("من", "ما"); else if (w === "ومما") out.push("ومن", "ما"); else out.push(w); });
    return out;
  }

  /** Without long vowels, and with one way to write the last letter of nimat. */
  function skeleton(w) {
    var s = w.replace(/[\u0627\u0648\u064A]/g, "") || w;
    return s.length > 2 && s.charAt(s.length - 1) === "\u062A" ? s.slice(0, -1) + "\u0647" : s;
  }
  function bones(text) { return split(text).map(skeleton).join(" "); }

  /** data: {names: [114 surah names], ar: [[verses of surah 1], ...]} */
  function Index(data) {
    var self = this;
    this.verses = [];
    this.raw = [];      // every word of the Quran in order,
    this.bare = [];     // its skeleton,
    this.of = [];       // and the number of its verse
    this.begins = [];   // first word of each verse, and one after the last
    this.pairs = new Map();
    this.often = new Map();
    data.ar.forEach(function (list, s) {
      var first = self.bare.length;
      list.forEach(function (ar, a) {
        var k = self.verses.length, w = split(ar);
        self.verses.push({ number: k, surah: s + 1, ayah: a + 1, name: data.names[s], arabic: ar, count: w.length });
        self.begins.push(self.raw.length);
        w.forEach(function (x) { var b = skeleton(x); self.raw.push(x); self.bare.push(b); self.of.push(k); self.often.set(b, (self.often.get(b) || 0) + 1); });
      });
      for (var i = first; i + 1 < self.bare.length; i++) {
        var key = self.bare[i] + " " + self.bare[i + 1], l = self.pairs.get(key);
        if (l) l.push(i); else self.pairs.set(key, [i]);
      }
    });
    this.begins.push(this.raw.length);
    // "In the name of Allah": 1:1, and in the middle of 27:30.
    var name = this.bare.slice(0, 4).join(" ");
    this.basmala = (this.pairs.get(this.bare[0] + " " + this.bare[1]) || []).filter(function (p) { return self.bare.slice(p, p + 4).join(" ") === name; });
  }

  /** One letter wrong, missing or too many, in words of four letters or more. */
  function near(a, b) {
    if (a === b) return true;
    var s = Math.min(a.length, b.length), l = Math.max(a.length, b.length), i = 0, j = 0;
    if (s < 4 || l - s > 1) return false;
    while (i < s && a[i] === b[i]) i++;
    while (j < s - i && a[a.length - 1 - j] === b[b.length - 1 - j]) j++;
    return l - i - j <= 1;
  }

  // Limits, in bits: how rare the words are together. Set on 27 khutbahs and
  // 82 written ones, checked on 20 others. Rather no verse than a wrong one.
  var STRONG = 42, CUED = 22, HADITH = 70, WHOLE = 30, SAME = 3, SLIP = 4, TWIN = 0.85;
  var TITLES = "تعالي|سبحانه|علاه|شانه|جلاله|تنزيله|كتابه", SAID = "قال|يقول|قوله|بقوله|لقوله";
  /** "Allah says", at the end of what was said just before. */
  var CUE = new RegExp("(?:" + SAID + "|القايل|القائل|قائلا|قول)(?: (?:الله|ربنا|ربكم|خالقنا|عز|وجل|سبحانه|وتعالي|تعالي|جل|وعلا|في|علاه|شانه|جلاله|من|القائل|قائل|اسمه|ذكره|ثناوه|الحق|المولي|تبارك|لنا|وهو|اصدق|القائلين|العزيز|كتابه|محكم|تنزيله|المبين|الكريم))+$");
  var TITLE = new RegExp("(?:" + TITLES + ")$"), SAY = new RegExp("(?:^| )[وف]?(?:" + SAID + "|القايل|القائل|قايل|قائل|قول|كتابه|تنزيله)(?: |$)");
  var PROPHET = /(?:رسول الله|النبي|نبينا|نبيكم|نبيه|عليه وسلم|والسلام)(?: \S+){0,3}$/;
  /** Words of the preacher that can also open a run. */
  var INTRO = new RegExp("^(?:" + TITLES + "|وجل|وعلا|قايل|القايل|" + SAID + ")$");
  /** Said in every khutbah without quoting a verse. */
  var FORMULAS = {};
  ["الحمد لله رب العالمين", "بسم الله الرحمن الرحيم", "بالله من الشيطان الرجيم", "فاستعذ بالله من الشيطان الرجيم", "لا قوه الا بالله", "له الملك وله الحمد", "له الملك وله الحمد وهو علي كل شي قدير", "وهو علي كل شي قدير", "هو علي كل شي قدير",
    "يومن بالله واليوم الاخر", "من كان يومن بالله واليوم الاخر", "صلوا عليه وسلموا تسليما", "اياك نعبد واياك نستعين"].forEach(function (t) { FORMULAS[bones(t)] = true; });
  /** Prayers and hadiths that share words with a verse. */
  var SAYINGS = /يضر مع اسمه|بكلمات الله التامات|ترضون دينه|وحده لا شريك له له الملك|ما تقدم من ذنبه?ا?|لا حول ولا|من بالله وملايكته وكتبه ورسله واليوم الاخر وت/;

  /** The longest run of Quran words from word i of the text on, for every
   *  place it could be from; best first (exactly: words that also agree with
   *  their long vowels). A slip is one word misheard, left
   *  out or put in; two right ones must follow. */
  Index.prototype.runs = function (raw, w, i) {
    var self = this, n = w.length, all = this.bare.length, got = [];
    (this.pairs.get(w[i] + " " + w[i + 1]) || []).forEach(function (s) {
      var a = i, p = s, hits = 0, slips = 0, score = 0, ea = i, ep = s, exactly = 0, slipped = false, surah = self.verses[self.of[s]].surah;
      function ok(x, y) { return x < n && y < all && w[x] === self.bare[y] && (x + 1 >= n || w[x + 1] === self.bare[y + 1]); }
      while (a < n && p < all && self.verses[self.of[p]].surah === surah) {
        var same = w[a] === self.bare[p];
        if (same || near(raw[a], self.raw[p])) {
          var part = same ? 1 : 0.5; exactly += near(raw[a], self.raw[p]) ? 1 : 0;
          hits += part; score += part * Math.log2(all / self.often.get(self.bare[p]));
          a++; p++; ea = a; ep = p; slipped = false; continue;
        }
        if (slipped || slips >= Math.max(1, Math.floor(hits / 5))) break;
        if (ok(a + 1, p + 1)) { a++; p++; } else if (ok(a, p + 1)) p++; else if (ok(a + 1, p)) a++; else break;
        slips++; slipped = true;
      }
      got.push({ a: i, b: ea, p: s, q: ep, score: score - slips * SLIP, exactly: exactly });
    });
    return got.sort(function (x, y) { return y.score - x.score || y.exactly - x.exactly || x.p - y.p; });
  };

  /** {verses, share, end}: share = how much of the text the verses explain.
   *  before: what was said just before; last: {q, ago}, the word of the Quran
   *  after the last verse shown and how many words ago that was (returned as
   *  end, for the next call); flagged: the translator says it is recitation. */
  Index.prototype.find = function (text, before, last, flagged) {
    var self = this, raw = split(text), w = raw.map(skeleton), n = w.length, pre = split(before || ""), found = new Set(), covered = 0;
    var lastQ = last ? last.q : -99, lastEnd = last ? -last.ago : -99, i = 0;
    while (i + 1 < n) {
      var got = this.runs(raw, w, i);
      if (got.length && INTRO.test(raw[i]) && !got.some(function (g) { var k = 0; while (k < 5 && i + k < n && w[i + k] === self.bare[g.p + k]) k++; return k === 5; })) got = [];
      if (!got.length) { i++; continue; }
      var best = got[0], from = i, like = got.filter(function (g) { return g === best || (g.score >= best.score - SAME && g.b >= best.b - 1); });
      i = Math.max(i + 1, best.b - (best.b - best.a > 2 ? 0 : 1));
      // Said before every recitation: what follows is searched on its own, or
      // its first words would count as 1:2 or 27:31.
      var name = this.basmala.filter(function (p) { return best.p >= p && best.p < p + 4 && best.q > p + 4; })[0];
      if (name !== undefined && !(best.p - lastQ >= -1 && best.p - lastQ <= 4 && from - lastEnd <= 4)) { i = Math.max(from + 1, best.b - (best.q - name - 4)); continue; }
      var lead = pre.slice(-12).concat(raw.slice(0, from)).slice(-12).join(" ");
      var cue = CUE.test(lead) || (TITLE.test(lead) && SAY.test(lead)), hadith = !cue && PROPHET.test(lead);
      function whole(g) { return g.p <= self.begins[self.of[g.p]] && g.q >= self.begins[self.of[g.p] + 1]; }
      var c = like.filter(function (g) { return g.p - lastQ >= -1 && g.p - lastQ <= 4 && from - lastEnd <= 4; })[0], follows = !!c;
      if (!c && like.length > 1) {
        // The same words in several verses: only if one of them is complete.
        c = like.filter(function (g) { return g.p <= self.begins[self.of[g.p]] + 1 && g.q >= self.begins[self.of[g.p] + 1] - 1; })[0];
        if (!c && like.some(function (g) { return self.of[g.p] !== self.of[best.p]; })) continue;
      }
      c = c || best;
      // Nearly the same words in another verse: only what was heard as it is written.
      if (!follows && !(whole(c) && c.exactly === c.q - c.p) && got.some(function (g) { return self.of[g.p] !== self.of[c.p] && g.score >= c.score * TWIN && g.b - g.a >= 4 && !(g.p >= self.begins[self.of[c.p]] && g.p < self.begins[self.of[c.p] + 1]); })) continue;
      var size = c.b - c.a, full = whole(c), trusted = flagged && size >= n / 2, sure = trusted || cue || follows;
      var known = FORMULAS[this.bare.slice(c.p, c.q).join(" ")] || SAYINGS.test(pre.slice(-6).concat(raw.slice(0, Math.min(n, c.b + 3))).slice(-(size + 12)).join(" "));
      if (known && !cue && !follows && !(flagged && size >= n * MOSTLY)) continue;
      var exact = size === 4 && c.q - c.p === 4 && raw.slice(c.a, c.b).every(function (x, k) { return x.replace(/^[وف]/, "") === self.raw[c.p + k].replace(/^[وف]/, ""); });
      if (!(sure ? size >= 3 && c.score >= CUED : size >= 5 && c.score >= (hadith ? HADITH : full ? WHOLE : STRONG))
        && !(exact && full && !hadith && c.score >= WHOLE) && !(full && (trusted || follows))) continue;
      var any = false;
      for (var k = this.of[c.p]; k <= this.of[c.q - 1]; k++) {
        var x = this.begins[k], y = this.begins[k + 1];
        if (Math.min(c.q, y) - Math.max(c.p, x) >= Math.min(3, y - x)) { found.add(k); any = true; }
      }
      if (!any) found.add(this.of[c.p]);
      covered += c.b - Math.max(c.a, lastEnd); lastQ = c.q; lastEnd = c.b;
    }
    return { verses: Array.from(found).sort(function (a, b) { return a - b; }).map(function (k) { return self.verses[k]; }), share: n ? covered / n : 0, end: lastQ < 0 ? null : { q: lastQ, ago: n - lastEnd } };
  };
  Index.prototype.match = function (text) { return this.find(text).verses; };

  /** The verses replace a sentence that is (nearly) nothing else. */
  var MOSTLY = 0.8;

  /** "94:1-8": verses that were already looked up. */
  Index.prototype.range = function (text) {
    var m = /^(\d+):(\d+)(?:-(\d+))?$/.exec(text);
    return m ? this.verses.filter(function (v) { return v.surah === +m[1] && v.ayah >= +m[2] && v.ayah <= +(m[3] || m[2]); }) : [];
  };

  /** Turns the server's sentences into what the screen shows. Without an
   *  index (still loading, or offline) verses stay marked as AI text. */
  function Assembler(index) { this.index = index || null; this.before = ""; this.end = null; this.lastShown = null; }

  Assembler.prototype.add = function (seg) {
    var known = this.index && seg.verse ? this.index.range(seg.verse) : [];
    if (known.length) return this.known(known);
    var speech = { type: "speech", arabic: seg.arabic, text: seg.english };
    var unverified = { type: "ai-verse", arabic: seg.arabic, text: seg.english };
    var out, n = Math.max(words(seg.arabic || "").length, 1), r = this.index ? this.index.find(seg.arabic || "", this.before, this.end, !!seg.isQuran) : { verses: [], share: 0, end: null }, found = r.verses;
    this.before = split(this.before + " " + (seg.arabic || "")).slice(-12).join(" "); this.end = r.end;
    if (found.length) {
      var shown = this.lastShown;
      if (shown) found = found.filter(function (v) { return !shown.some(function (x) { return x.number === v.number; }); });
      // The verse replaces the sentence only if it is (nearly) all that was
      // said; otherwise the sentence stays and the verse comes after it.
      var all = r.share >= (seg.isQuran ? 0.5 : MOSTLY);
      if (found.length) out = all ? [{ type: "verses", verses: found }] : [speech, { type: "verses", verses: found }];
      else out = all && seg.isQuran ? [] : [speech];
    } else out = [seg.isQuran && (n <= 25 || !this.index) ? unverified : speech];
    if (out.length) { var l = out[out.length - 1]; this.lastShown = l.type === "verses" ? l.verses : null; }
    return out;
  };

  Assembler.prototype.known = function (found) {
    var shown = this.lastShown || [], last = found[found.length - 1];
    found = found.filter(function (v) { return !shown.some(function (x) { return x.number === v.number; }); });
    this.before = split(last.arabic).slice(-12).join(" "); this.end = { q: this.index.begins[last.number + 1], ago: 0 };
    if (found.length) this.lastShown = found;
    return found.length ? [{ type: "verses", verses: found }] : [];
  };

  root.KhutbaQuran = { words: words, Index: Index, Assembler: Assembler };
})(typeof window === "undefined" ? globalThis : window);
