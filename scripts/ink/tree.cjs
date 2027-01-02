// Draws the stamps of the start picture "Am Ast" (olive tree, prayer rug, tasbih) from the
// approved design in tree-template/ and packs them for InkTree*.swift.
//
//   NODE_PATH=$(npm root -g) node scripts/ink/tree.cjs [out folder]
//
// Writes to App/Resources/Ink:
//   tree-stamps-day.png, -night.png   red = ink, green = opacity (both already multiplied), blue = empty
//   tree-rug-day.png, -night.png      red = red wool, green = black wool, blue = weave
//   tree.json                         where every stamp is, where every leaf, bead and fringe hangs
//   tree-still-*.jpg, branch-still-*.jpg   shown where Metal is missing
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const Q = 3; // pixels per point
const STILL = 7.3; // the moment of the still pictures
const BRANCH = [76, 296]; // top and height of the branch picture, as in InkTreeLayout
const src = path.join(__dirname, 'tree-template');
const out = process.argv[2] || path.join(__dirname, '../../App/Resources/Ink');

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  page.on('pageerror', e => { throw e; });
  await page.setContent('<body></body>');
  const read = f => fs.readFileSync(path.join(src, f), 'utf8');
  // The design keeps the cut-out trunk and the line of the branch to itself: hand them out.
  const swap = (s, a, b) => { if (!s.includes(a)) throw new Error('template changed: ' + a); return s.replace(a, b); };
  let kit = swap(read('malkasten.js'), 'return{grund,stamm,', 'return{stamm_,grund,stamm,');
  kit = swap(kit, 'window.MAL={', 'window.MAL={AY,AB,');
  for (const content of [read('basis.js'), kit, read('ast-warten.js')]) await page.addScriptTag({ content });

  const result = await page.evaluate(([q, still, BRANCH]) => {
    const M = MAL, paper = ['#f5f4f2', '#0d0b0b'], ink = ['#171514', '#ebe6dc'], red = ['#a81c34', '#d8475a'];
    const kinds = 'vhful', scenes = [], atlases = [], files = {};
    const canvas = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
    const pixels = c => c.getContext('2d').getImageData(0, 0, c.width, c.height);
    const r3 = v => Math.round(v * 1000) / 1000, r5 = v => Math.round(v * 1e5) / 1e5;

    for (const night of [0, 1]) {
      const mem = {}, c = canvas(402 * q, 874 * q), x = c.getContext('2d');
      STILE[0].f(x, still, say(still), night, mem, q);
      const flat = (k, sx = k.sx, sy = k.sy, w = k.sw, h = k.sh, from = k.A) => { const o = canvas(w, h); o.getContext('2d').drawImage(from, sx, sy, w, h, 0, 0, w, h); return o; };
      const stamps = [], add = (name, img, w, h, ax, ay, o = {}) => stamps.push({ name, img, w, h, ax, ay, ...o });
      const whole = k => flat(0, 0, 0, k.width, k.height, k);
      // Wood. The trunk lies on its side in the sheet.
      const trunk = flat(0, 0, 0, Math.round(144 * q), mem.stamm_.height, mem.stamm_), turned = canvas(trunk.height, trunk.width), y = turned.getContext('2d');
      y.setTransform(0, 1, 1, 0, 0, 0); y.drawImage(trunk, 0, 0);
      add('trunk', turned, trunk.height / q, trunk.width / q, 0, 0);
      add('branch', whole(mem.ast), mem.ast.width / q, mem.ast.height / q, 0, 0);
      // The branch of the waiting screen: the same leaves, its own twigs.
      const z = M.zufall(29), wait = WARTEN.astbild(q, night), St2 = M.blaetter(q, M.hex(ink[night]), paper[night], night, z), Zw2 = M.zweige(q, M.hex(ink[night]), z, WARTEN.ZW);
      add('wait', whole(wait), wait.width / q, wait.height / q, 0, 0);
      const leafName = {};
      for (const a of kinds) mem.St[a].forEach((k, i) => { leafName[a + i] = a + i; add(a + i, flat(k), k.cw, k.ch, k.ax, k.ay); if (Math.abs(k.ax - St2[a][i].ax) > 1e-6) throw new Error('leaves differ'); });
      mem.St.o.forEach((k, i) => add('o' + i, flat(k), k.cw, k.ch, k.ax, k.ay));
      mem.Zw.forEach((T, i) => add('t' + i, flat(T.holz), T.holz.cw, T.holz.ch, 0, 0));
      Zw2.forEach((T, i) => { T.frei = 0; T.d = Math.abs(T.px - 400) * .6; add('w' + i, whole(T.holz), T.holz.cw, T.holz.ch, 0, 0); });
      const H = mem.PR + 3, seen = new Set();
      for (const p of mem.r.L) if (!p.sch && !seen.has(p.i % 11)) { seen.add(p.i % 11); add('a' + p.i % 11, flat(p.a), p.a.cw, p.a.ch, H, H); add('b' + p.i % 11, flat(p.b), p.b.cw, p.b.ch, H, H); }
      mem.im.forEach((k, i) => add('imam' + i, flat(k), k.cw, k.ch, 22, 7));
      add('tassel', whole(mem.qu), mem.qu.width / (q * .42), mem.qu.height / (q * .42), mem.qu.X0, 12, { tint: 1 });
      // A soft round dot and a full field, tinted when drawn.
      const disc = canvas(68, 68), dx = disc.getContext('2d'); dx.beginPath(); dx.arc(34, 34, 32, 0, TAU); dx.fill(); add('disc', disc, 2 * 34 / 32, 2 * 34 / 32, 34 / 32, 34 / 32, { tint: 1 });
      const full = canvas(12, 12), fx = full.getContext('2d'); fx.fillRect(0, 0, 12, 12); add('full', full, 1, 1, 0, 0, { tint: 1 });

      // Pack, tallest first, with room around each stamp for the smaller mip levels.
      const W = turned.width + 16, gap = 8; let X = gap, Y = gap, row = 0; const at = {};
      for (const s of stamps.slice().sort((a, b) => b.img.height - a.img.height || b.img.width - a.img.width)) {
        if (X + s.img.width + gap > W) { X = gap; Y += row + gap; row = 0; }
        s.x = X; s.y = Y; X += s.img.width + gap; row = Math.max(row, s.img.height);
      }
      const HH = Math.ceil((Y + row + gap) / 8) * 8, sheet = canvas(W, HH), sc = sheet.getContext('2d'), I = sc.createImageData(W, HH);
      for (let i = 3; i < I.data.length; i += 4) I.data[i] = 255;
      const P = M.hex(paper[night]), K = M.hex(ink[night]), span = K[0] + K[1] + K[2] - P[0] - P[1] - P[2];
      const step = v => Math.round(Math.round(v * 31) / 31 * 255); // 32 tones, like the design's own colour table
      for (const s of stamps) {
        const d = pixels(s.img).data, w = s.img.width, h = s.img.height;
        for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) {
          const o = (j * w + i) * 4, a = d[o + 3] / 255; if (!a) continue;
          const f = s.tint ? 1 : Math.min(1, Math.max(0, (d[o] + d[o + 1] + d[o + 2] - P[0] - P[1] - P[2]) / span));
          const e = ((s.y + j) * W + s.x + i) * 4; const fine = s.name[0] == 'l' ? v => Math.round(v * 255) : step; I.data[e] = fine(f * a); I.data[e + 1] = fine(a);
        }
        at[s.name] = [s.x, s.y, w, h, ...[s.w, s.h, s.ax, s.ay].map(r5)];
      }
      sc.putImageData(I, 0, 0);
      const name = night ? 'night' : 'day';
      files[`tree-stamps-${name}.png`] = sheet.toDataURL('image/png');
      atlases.push({ size: [W, HH], at });

      // The rug: both colours and the weave.
      const tone = v => Math.round((v >> 3) / 31 * 255), t = mem.tex, rug = canvas(t.w, t.h), rc = rug.getContext('2d'), R = rc.createImageData(t.w, t.h);
      for (let j = 0; j < t.h; j++) for (let i = 0; i < t.w; i++) { const e = t.T[j * t.S + i], o = (j * t.w + i) * 4; R.data[o] = tone(e & 255); R.data[o + 1] = tone(e >> 16 & 255); R.data[o + 2] = step(t.W[j * t.S + i] / 255); R.data[o + 3] = 255; }
      rc.putImageData(R, 0, 0); files[`tree-rug-${name}.png`] = rug.toDataURL('image/png');

      // What hangs where. Must be the same by day and by night.
      const twig = (T, i, pre) => {
        const under = T.B.filter(b => b.art == 'l').length, leaf = b => { const n = mem.St[b.art].length; return { s: b.art + b.n % n, v: [b.x, b.y, b.w, b.f * .44, b.p, b.ph].map(r5) }; };
        return { wood: pre + i, x: r5(T.holz.ox), y: r5(T.holz.oy), px: T.px, py: T.py, far: r5(T.d), phase: r5(T.ph), free: !!T.frei, front: !!T.vorn, under,
          leaves: T.B.map(leaf), olives: T.O.map(o => ({ s: 'o' + o.n, v: [o.x, o.y, o.w, o.f * .44, 1, o.ph].map(r5) })) };
      };
      const p3 = p => [p.x, p.y, p.z].map(r5);
      scenes.push({
        line: [...M.AY].map(r3), thick: [...M.AB].map(r3),
        twigs: mem.Zw.map((T, i) => twig(T, i, 't')), waitTwigs: Zw2.map((T, i) => twig(T, i, 'w')),
        beads: mem.r.L.map(p => ({ s: p.sch ? -1 : p.i % 11, back: !!p.hint, at: p3(p), from: p3(p.v || p), to: p3(p.n || p) })),
        thread: mem.r.F.map(p => ({ back: !!p.hint, at: p3(p) })),
        low: r5(mem.r.a), high: r5(mem.r.r0), radius: mem.r.R, stampRadius: mem.PR,
        fringes: mem.Fr.map(f => [f.u, f.l, f.n, ...f.b].map(r5)),
      });
      // Still pictures.
      const jpg = (w, h, draw) => { const k = canvas(w * 2, h * 2), g = k.getContext('2d'); g.fillStyle = paper[night]; g.fillRect(0, 0, k.width, k.height); g.scale(2, 2); draw(g); return k.toDataURL('image/jpeg', .8); };
      files[`tree-still-${name}.jpg`] = jpg(402, 874, g => g.drawImage(c, 0, 0, 402, 874));
      const all = M.bogen([...Object.values(St2).flat(), ...Zw2.map(T => T.holz)]), W2 = M.welle({}, still), fed = W2(120) * 4.2 * Math.sin(still * 1.3) + Math.sin(still * .6), dy = X => Math.pow(M.kl((402 - X) / 402), 1.5) * fed;
      const St3 = {}; for (const a in St2) St3[a] = St2[a].map(all);
      x.setTransform(1, 0, 0, 1, 0, 0); x.globalAlpha = 1; x.fillStyle = paper[night]; x.fillRect(0, 0, c.width, c.height);
      const grow = front => { for (const T of Zw2) if (!!T.vorn === front) M.zweigmalen(x, q, { ...T, holz: all(T.holz) }, St3, W2, still, dy); };
      grow(false);
      for (let X = 0; X < wait.width; X += 12) { x.setTransform(1, 0, 0, 1, -16 * q + X, (190 + dy(-16 + X / q)) * q); x.drawImage(wait, X, 0, 12, wait.height, 0, 0, 12, wait.height); }
      grow(true);
      files[`branch-still-${name}.jpg`] = jpg(402, BRANCH[1], g => g.drawImage(c, 0, -BRANCH[0], 402, 874));
    }
    // knapp() may cut wood differently by day and night: keep that with the stamps.
    for (const [i, s] of scenes.entries()) for (const T of [...s.twigs, ...s.waitTwigs]) { const a = atlases[i].at[T.wood]; a[6] = -T.x; a[7] = -T.y; delete T.x; delete T.y; }
    const same = JSON.stringify(scenes[0]) === JSON.stringify(scenes[1]);
    return { files, same, json: { day: atlases[0], night: atlases[1], scene: scenes[0] } };
  }, [Q, STILL, BRANCH]);
  if (!result.same) throw new Error('day and night hang differently');
  fs.mkdirSync(out, { recursive: true });
  let sum = 0;
  const put = (f, b) => { fs.writeFileSync(path.join(out, f), b); sum += b.length; console.log(f, b.length); };
  for (const f in result.files) put(f, Buffer.from(result.files[f].split(',')[1], 'base64'));
  put('tree.json', Buffer.from(JSON.stringify(result.json)));
  console.log('sum', sum, result.json.day.size, result.json.night.size);
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
