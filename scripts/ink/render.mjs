// Draws the still pictures of the ink design and writes them, cut out, into
// App/Resources/Assets.xcassets/Ink (day and night, 2x and 3x).
//
//   node scripts/ink/render.mjs <folder of the design> [names,comma,separated]
//
// The folder holds basis.js, malkasten.js and schirme-1..3.js: the pictures are
// drawn by the very code of the design. Needs Playwright with Chromium, and
// "sharp" for small files. Both may also be found through NODE_PATH.
import { createRequire } from 'node:module'
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import { fileURLToPath } from 'node:url'

const require = createRequire(import.meta.url)
const { chromium } = require('playwright')
const sharp = require('sharp')
const [dir, only = ''] = process.argv.slice(2)
if (!dir) { console.error('usage: render.mjs <folder of the design> [names]'); process.exit(1) }
const here = path.dirname(fileURLToPath(import.meta.url))
const out = path.join(here, '../../App/Resources/Assets.xcassets/Ink')

// The design keeps its parts private; each file hands out the ones needed here.
const give = {
  'schirme-1': '{webstuhl,stoff,farben,fransen,RA,TB,TH}',
  'schirme-2': '{riss,ruhe,runter,wirr,iphone,borte,faltMalen,perlen,ROT}',
  'schirme-3': '{knoten}',
}
const source = name => {
  const text = fs.readFileSync(path.join(dir, name + '.js'), 'utf8')
  if (!give[name]) return text
  const end = text.lastIndexOf('})();')
  return text.slice(0, end) + `;Object.assign(window.GIVE??={},${give[name]});` + text.slice(end)
}

// name: [width, height, how to draw it], in points
// Runs in the page. x is scaled to points; n is 1 at night.
const inPage = () => {
  // A fill of the whole page is the paper: leave it out, and the picture is cut out.
  const fill = CanvasRenderingContext2D.prototype.fillRect
  CanvasRenderingContext2D.prototype.fillRect = function (a, b, c, d) {
    if (a === 0 && b === 0 && c === 402 && d === 874) return
    fill.call(this, a, b, c, d)
  }
  const G = window.GIVE, M = window.MAL
  const screen = (id, t) => (x, n, q, mem) => SCHIRME.find(s => s.id === id).f(x, t, 0, n, mem, q)
  const put = (x, c, q, X = 0, Y = 0) => x.drawImage(c, X, Y, c.width / q, c.height / q)
  const loom = {}
  const parts = (n, q) => {
    const k = n + '/' + q
    if (!loom[k]) { const c = M.leer(402, 874, q), m = {}; G.webstuhl({ fest: 0 })(c.getContext('2d'), 0, 0, n, m, q); loom[k] = m }
    return loom[k]
  }
  // One rug of the rows in the mosque; the app lays them side by side.
  const rowRug = red => (x, n, q) => {
    const { stoff, farben, fransen, RA, TB, TH } = G, z = M.zufall(1071), ink = n ? '#ebe6dc' : '#171514'
    for (const d of [1, -1]) fransen(x, RA + 1, RA + TB - 1, d > 0 ? RA + TH : RA, d, ink, z, 9.5, 6.2)
    put(x, stoff(M.webe(q * TB / M.TW * 1.25, n), TB, q, farben(n, red), 2), q)
  }
  const pearl = (R, i, count, c) => (x, n, q) => { const k = c ? G.perlen(q, n, R, 1, c(n))[0] : G.perlen(q, n, R, count)[i]; x.drawImage(k, 0, 0, (R + 3) * 2, (R + 3) * 2) }
  const P = window.PICTURES = {
    InkRowRug: [188, 287, rowRug(0)],
    InkRowRugRed: [188, 287, rowRug(1)],
    InkMosqueRowsQuiet: [402, 480, screen('standort-aus', 0)],
    InkTwig: [402, 320, screen('zustimmung', 0)],
    InkTwigs: [402, 320, screen('mitteilungen', 2)],
    InkLeafRed: [0, 0, (x, n, q, mem) => { screen('mitteilungen', 2)(M.leer(402, 874, q).getContext('2d'), n, q, mem); return mem.C }],
    InkRugRolled: [402, 480, screen('mikro-aus', 0)],
    InkRugNew: [402, 560, screen('update', 0)],
    InkRugFolded: [346, 224, (x, n, q) => G.faltMalen(x, n, q)],
    InkRugsKnotted: [402, 260, (x, n, q) => G.knoten(x, 402, 260, q, n)],
    InkTreeEmpty: [402, 874, screen('archiv-leer', 0)],
    InkLoomBranch: [402, 200, (x, n, q) => { const m = parts(n, q); for (const T of m.Zw) M.zweigmalen(x, q, T, m.St, () => .1, 0, () => 0); x.setTransform(q, 0, 0, q, 0, 0); put(x, m.ast, q, 0, 50) }],
    InkLoomRug: [286, 449, (x, n, q) => put(x, parts(n, q).T, q)],
    InkLoomFringe: [270, 26, (x, n, q) => put(x, parts(n, q).FR, q)],
    InkTassel: [60, 90, (x, n, q) => { const m = parts(n, q), s = .42; x.translate(30, 10); x.rotate(.06); x.drawImage(m.qu, -85 * s, 46 * s, 150 * s, 140 * s); x.drawImage(m.im, -22 * s, -8 * s, 44 * s, 76 * s) }],
    InkThreadTangled: [104, 118, (x, n, q) => G.wirr(x, n, q)],
    InkThreadTorn: [104, 118, (x, n, q) => G.riss(x, n, q)],
    InkThreadStill: [104, 118, (x, n, q) => G.ruhe(x, n, q)],
    InkThreadDown: [22, 42, (x, n, q) => G.runter(x, n, q)],
    InkPhoneSwipeDown: [346, 232, (x, n, q) => G.iphone(x, n, q)],
    InkPhoneSwipeUp: [346, 232, (x, n, q) => G.iphone(x, n, q, 1)],
    // Eight lozenges, cut between two of them: repeats sideways.
    InkWovenBorder: [120, 13, (x, n, q) => { const c = M.leer(360, 13, q), y = c.getContext('2d'); y.scale(q, q); G.borte(y, 360, 13, n, q); put(x, c, q, -120, 0) }],
    InkPearlKnob: [34, 34, pearl(14, 0, 1)],
    InkPearlRed: [20, 20, pearl(7, 0, 1, G.ROT)],
  }
  for (let i = 0; i < 6; i++) P['InkPearl' + i] = [20, 20, pearl(7, i, 6)]
  for (let i = 0; i < 6; i++) P['InkBead' + i] = [0, 0, (x, n, q) => { const k = parts(n, q).Ps[i * 2 - (i > 5)].b, c = M.leer(16, 16, q), y = c.getContext('2d'); y.imageSmoothingQuality = 'high'; y.drawImage(k, 0, 0, c.width, c.height); return c }]
  // Whole pictures keep their size; the others lose the empty margin.
  const whole = /^Ink(Pearl|Bead|WovenBorder|RowRug|Loom(Rug|Fringe)|Tassel|Phone|Thread|RugFolded)/
  const draw = (name, n, q) => {
    const [w, h, f] = P[name], c = M.leer(w || 1, h || 1, q), x = c.getContext('2d')
    x.scale(q, q)
    return f(x, n, q, {}) || c
  }
  const box = c => {
    const w = c.width, h = c.height, d = c.getContext('2d').getImageData(0, 0, w, h).data
    let a = w, b = h, e = 0, f = 0
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (d[(y * w + x) * 4 + 3] > 3) { a = Math.min(a, x); e = Math.max(e, x + 1); b = Math.min(b, y); f = Math.max(f, y + 1) }
    return [a, b, e, f]
  }
  // Day and night, 2x and 3x get the same frame, in whole points, so they never jump.
  window.make = name => {
    const all = [0, 1].map(n => ({ 2: draw(name, n, 2), 3: draw(name, n, 3) })), W = Math.round(all[0][2].width / 2), H = Math.round(all[0][2].height / 2)
    let r = [0, 0, W, H]
    if (!whole.test(name)) {
      const u = all.flatMap(o => [2, 3].map(q => box(o[q]).map(v => v / q)))
      r = [0, 1].map(i => Math.floor(Math.min(...u.map(b => b[i])))).concat([2, 3].map(i => Math.min([W, H][i - 2], Math.ceil(Math.max(...u.map(b => b[i]))))))
    }
    const cut = (c, q) => { const k = M.leer(r[2] - r[0], r[3] - r[1], q); k.getContext('2d').drawImage(c, -r[0] * q, -r[1] * q); return k.toDataURL('image/png').split(',')[1] }
    return { frame: [r[0], r[1], r[2] - r[0], r[3] - r[1]], night: all.map(o => ({ 2: cut(o[2], 2), 3: cut(o[3], 3) })) }
  }
}

// Paper inside a picture must be exactly the paper of the page.
const exact = (png, paper) => {
  const at = png.indexOf('PLTE')
  if (at < 0) return png
  const len = png.readUInt32BE(at - 4), tr = png.indexOf('tRNS')
  let best = -1, near = 13
  for (let i = 0; i < len / 3; i++) {
    const a = tr > 0 && i < png.readUInt32BE(tr - 4) ? png[tr + 4 + i] : 255
    const d = Math.max(...paper.map((v, j) => Math.abs(v - png[at + 4 + i * 3 + j])))
    if (a > 250 && d < near) { near = d; best = i }
  }
  if (best < 0) return png
  paper.forEach((v, j) => { png[at + 4 + best * 3 + j] = v })
  png.writeUInt32BE(zlib.crc32(png.subarray(at, at + 4 + len)), at + 4 + len)
  return png
}

const info = { author: 'xcode', version: 1 }
const json = (file, o) => fs.writeFileSync(file, JSON.stringify(o, null, 2) + '\n')
const browser = await chromium.launch()
const page = await browser.newPage()
page.on('pageerror', e => { console.error(e.message); process.exitCode = 1 })
await page.setContent('<!DOCTYPE html><body></body>')
for (const f of ['basis', 'malkasten', 'schirm', 'schirme-2', 'schirme-3', 'schirme-1']) await page.addScriptTag({ content: source(f) })
await page.evaluate(inPage)
fs.mkdirSync(out, { recursive: true })
json(path.join(out, 'Contents.json'), { info })
const names = (await page.evaluate(() => Object.keys(PICTURES))).filter(n => !only || only.split(',').includes(n))
let sum = 0
for (const name of names) {
  const set = path.join(out, name + '.imageset'), images = []
  fs.rmSync(set, { recursive: true, force: true })
  fs.mkdirSync(set, { recursive: true })
  const made = await page.evaluate(a => make(a), name)
  let size = 0
  for (const n of [0, 1]) {
    const r = made.night[n]
    for (const q of [2, 3]) {
      const file = `${name}${n ? '-night' : ''}@${q}x.png`
      const png = await sharp(Buffer.from(r[q], 'base64')).png({ palette: true, colours: /Pearl|Bead/.test(name) ? 64 : 16, effort: 10, dither: .6, compressionLevel: 9 }).toBuffer()
      fs.writeFileSync(path.join(set, file), exact(png, n ? [13, 11, 11] : [245, 244, 242]))
      size += png.length
      images.push({ ...(n && { appearances: [{ appearance: 'luminosity', value: 'dark' }] }), filename: file, idiom: 'universal', scale: q + 'x' })
    }
  }
  json(path.join(set, 'Contents.json'), { images, info })
  sum += size
  console.log(name.padEnd(20), (size / 1024).toFixed(0).padStart(5) + ' KB', made.frame.join(' '))
}
console.log('together', (sum / 1048576).toFixed(2), 'MB')
await browser.close()
