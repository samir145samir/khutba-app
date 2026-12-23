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

  function skeleton(w) { return w.replace(/[\u0627\u0648\u064A]/g, "") || w; }

  function bigrams(text) {
    var w = words(text).map(skeleton), set = new Set();
    for (var i = 0; i + 1 < w.length; i++) set.add(w[i] + " " + w[i + 1]);
    return set;
  }

  /** data: {names: [114 surah names], ar: [[verses of surah 1], ...]} */
  function Index(data) {
    var self = this;
    this.verses = [];
    this.sets = [];
    this.index = new Map();
    data.ar.forEach(function (list, s) {
      list.forEach(function (ar, a) {
        var k = self.verses.length;
        self.verses.push({ number: k, surah: s + 1, ayah: a + 1, name: data.names[s], arabic: ar, count: words(ar).length });
        var set = bigrams(ar);
        self.sets.push(set);
        set.forEach(function (b) { var l = self.index.get(b); if (l) l.push(k); else self.index.set(b, [k]); });
      });
    });
  }

  function better(a, b) { for (var i = 0; i < 4; i++) if (a[i] !== b[i]) return a[i] > b[i]; return false; }

  /** Part of a verse is only a quote when the verses found make up this much
   *  of what was said. Many hadiths share half a dozen words with a verse. */
  var MOSTLY = 0.8, WHOLE = 0.6;

  /** {verses, share}: share = how much of the text the verses explain. */
  Index.prototype.find = function (text, hint, lenient) {
    var self = this, left = bigrams(text), total = left.size, last = this.verses.length - 1;
    if (!total) return { verses: [], share: 0 };
    var hinted = typeof hint === "number";
    if (lenient && hinted) {
      for (var h = hint; h <= Math.min(hint + 3, last); h++) {
        var all = true;
        left.forEach(function (b) { if (!self.sets[h].has(b)) all = false; });
        if (all) return { verses: [this.verses[h]], share: 1 };
      }
    }
    var accepted = [], found = [];
    while (left.size) {
      var votes = new Map();
      left.forEach(function (b) { (self.index.get(b) || []).forEach(function (k) { votes.set(k, (votes.get(k) || 0) + 1); }); });
      var best = null;
      votes.forEach(function (c, k) {
        var cov = c / self.sets[k].size;
        var near = accepted.some(function (x) { return Math.abs(x - k) === 1; }) || (hinted && k - hint >= 0 && k - hint <= 3);
        var strong = c >= 3 && (c >= 5 || cov >= 0.6);
        if (!(strong || (near && cov >= 0.99) || (lenient && cov >= 0.99) || (lenient && near && cov >= 0.5))) return;
        var key = [near && cov >= 0.5 ? 1 : 0, c, cov, -k];
        if (!best || better(key, best.key)) best = { key: key, k: k, c: c, whole: cov >= WHOLE || (lenient && near && cov >= 0.5) };
      });
      if (!best) break;
      accepted.push(best.k);
      found.push(best);
      self.sets[best.k].forEach(function (b) { left.delete(b); });
    }
    function share(l) { return l.reduce(function (s, f) { return s + f.c; }, 0) / total; }
    if (share(found) < MOSTLY) found = found.filter(function (f) { return f.whole; });
    return { verses: found.map(function (f) { return f.k; }).sort(function (a, b) { return a - b; }).map(function (k) { return self.verses[k]; }), share: share(found) };
  };
  Index.prototype.match = function (text, hint, lenient) { return this.find(text, hint, lenient).verses; };

  /** Turns the server's sentences into what the screen shows. Without an
   *  index (still loading, or offline) verses stay marked as AI text. */
  function Assembler(index) { this.index = index || null; this.lastVerse = null; this.lastShown = null; }

  Assembler.prototype.add = function (seg) {
    var speech = { type: "speech", arabic: seg.arabic, text: seg.english };
    var unverified = { type: "ai-verse", arabic: seg.arabic, text: seg.english };
    var out, n = Math.max(words(seg.arabic || "").length, 1), r = this.index ? this.index.find(seg.arabic || "", this.lastVerse, !!seg.isQuran) : { verses: [], share: 0 }, found = r.verses;
    if (found.length) {
      this.lastVerse = found[found.length - 1].number;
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

  root.KhutbaQuran = { words: words, Index: Index, Assembler: Assembler };
})(typeof window === "undefined" ? globalThis : window);
