// The drawing in "Why we need your location": two mosques seen from above, in
// the look of the app ("ink"). In yours one phone listens and a red thread
// carries the text to every other phone; the mosque next door has a khutbah of
// its own, drawn in pale ink. One scene for phones, one for wide screens.
// Three layers: walls (svg), rugs (pictures, see .rg in sections.css) and the
// threads with the phones on top (svg). Names are HTML, so they never shrink.
// What moves (the beads on the threads, the bars of the voice) is HTML too and
// moves by transform only: a change inside an svg would paint all of it anew.
const f = (n) => +n.toFixed(1);

/** A brush stroke through `pts`: uneven edges, dry streaks in the paper colour. */
function brush(pts, w, rnd) {
  const way = [];
  pts.slice(1).forEach(([x, y], i) => {
    const [a, b] = pts[i], n = Math.max(2, Math.round(Math.hypot(x - a, y - b) / 7));
    for (let k = i ? 1 : 0; k <= n; k++) way.push([a + (x - a) * k / n, b + (y - b) * k / n]);
  });
  const left = [], right = [], dry = [];
  let drift = 0;
  way.forEach(([x, y], i) => {
    const [px, py] = way[Math.max(0, i - 1)], [qx, qy] = way[Math.min(way.length - 1, i + 1)], l = Math.hypot(qx - px, qy - py) || 1;
    const nx = -(qy - py) / l, ny = (qx - px) / l, tip = Math.min(1, 0.45 + Math.min(i, way.length - 1 - i) * 0.3);
    drift = drift * 0.8 + (rnd() - 0.5) * 0.5;
    const a = w * tip * (0.5 + (rnd() - 0.5) * 0.16) + drift, b = w * tip * (0.5 + (rnd() - 0.5) * 0.16) - drift;
    left.push(`${f(x + nx * a)} ${f(y + ny * a)}`); right.unshift(`${f(x - nx * b)} ${f(y - ny * b)}`);
    if (rnd() < 0.3 && i > 1 && i < way.length - 3) { const o = (rnd() - 0.5) * w * 0.6; dry.push(`M${f(x + nx * o)} ${f(y + ny * o)}L${f(qx + nx * o)} ${f(qy + ny * o)}`); }
  });
  return `<path class="wl" d="M${left.join("L")}L${right.join("L")}Z"/><path class="dr" d="${dry.join("")}"/>`;
}

/** The walls of a hall, open at the back, with the stepped niche of the rugs towards Mecca. */
function walls(x0, y0, x1, y1, k, rnd) {
  const m = (x0 + x1) / 2, steps = [[-46, 0], [-46, -14], [-34, -14], [-34, -26], [-22, -26], [-22, -38], [-10, -38], [-10, -50], [10, -50], [10, -38], [22, -38], [22, -26], [34, -26], [34, -14], [46, -14], [46, 0]];
  return brush([[x0, y1], [x0, y0]], 7 * k, rnd) + brush([[x0 - 3 * k, y0], ...steps.map(([x, y]) => [m + x * k, y0 + y * k]), [x1 + 3 * k, y0]], 7 * k, rnd) + brush([[x1, y0], [x1, y1]], 7 * k, rnd);
}

/** A phone; 0,0 is its middle. `host` listens, all others show the text. */
function phone([x, y], turn, k, host) {
  const inside = host ? "" : `<path class="tx" d="M-8.5 -17H6M-8.5 -11.5H8.5M-8.5 -6H2M-8.5 1.5H8M-8.5 7H4"/><path class="nw" d="M-8.5 14.5H8.5M-8.5 19.5H1"/>`;
  return `<g class="${host ? "ph ho" : "ph"}" transform="translate(${f(x)} ${f(y)}) rotate(${turn}) scale(${k})"><path class="bd" d="M-8.4 -28.3Q0 -28.9 8.6 -28.2Q14.1 -28.3 14 -22.6Q14.5 0 14.1 22.4Q14.2 28.2 8.7 28.3Q0 28.8 -8.5 28.2Q-14.2 28.3 -14.1 22.7Q-13.6 0 -14.2 -22.4Q-14.1 -28.3 -8.4 -28.3Z"/><path class="sp" d="M-3.5 -24.3H3.5"/>${inside}</g>`;
}

/** `n` + 1 points at equal distances along a thread ("M x y C …", absolute), up to the edge of the phone. */
function along(way, n) {
  const [x, y, ...c] = way.match(/-?[\d.]+/g).map(Number), fine = [[x, y, 0]];
  for (let k = 0, a = [x, y]; k < c.length; a = c.slice(k + 4, k + 6), k += 6) for (let i = 1; i <= 60; i++) {
    const u = i / 60, v = 1 - u, at = (d) => v ** 3 * a[d] + 3 * v * v * u * c[k + d] + 3 * v * u * u * c[k + 2 + d] + u ** 3 * c[k + 4 + d];
    const [px, py, l] = fine[fine.length - 1]; fine.push([at(0), at(1), l + Math.hypot(at(0) - px, at(1) - py)]);
  }
  const all = fine[fine.length - 1][2] - BEAD / 2;
  return Array.from({ length: n + 1 }, (_, i) => fine.find((p) => p[2] >= all * i / n - 1e-6));
}

const BEAD = 9;
const pct = (n, of) => `${+(n / of * 100).toFixed(3)}%`;

function scene(cls, W, H, yours, other, t) {
  let seed = 11; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  let rugs = "", names = "", ink = "", threads = "", moves = "", ways = "", phones = "";
  const name = (x, y, text, c = "") => { names += `<b class="nm ${c}" style="left:${pct(x, W)};top:${pct(y, H)}">${text}</b>`; };
  /** The bars of the voice, on a phone that listens. */
  const voice = ([x, y], k) => [9, 20, 13, 24, 8].forEach((h, i) => { moves += `<i class="wv" style="left:${pct(x + (i * 4 - 9.1) * k, W)};top:${pct(y - (h / 2 + 1.1) * k, H)};width:${pct(2.2 * k, W)};height:${pct((h + 2.2) * k, H)};animation-delay:${f(-i * 0.31)}s"></i>`; });
  const rug = (x, y, w, turn, c, late) => {
    const s = w / 461, r = (k, extra = "") => `<i class="rg ${k}" style="left:${pct(x - 281.5 * s, W)};top:${pct(y - 430.5 * s, H)};width:${pct(564 * s, W)};height:${pct(861 * s, H)};transform:rotate(${turn}deg)${extra}"></i>`;
    rugs += c === "me" ? r("rr") : c ? r("ro") : r("rk") + r("rr fl", `;animation-delay:${late}s`);
  };

  // Yours
  const { box, host, w, seats, k } = yours;
  ink += walls(...box, 1, rnd);
  const list = [...t.langs].slice(0, seats.length - 1); list.splice(yours.you, 0, t.you);
  seats.forEach(({ at: [x, y], way }, i) => {
    const me = i === yours.you, turn = f((rnd() - 0.5) * 2.4), late = f(i * 0.23 % 1.1);
    rug(x, y, w, turn, me ? "me" : "", late);
    threads += `<path class="th" pathLength="100" d="${way}"/><path class="tw" d="${way}"/>`;
    // The bead starts at 26 % of its time and arrives at 50 %; see also "rugred".
    const [[x0, y0], ...points] = along(way, 12), to = (p) => `translate(${Math.round((p[0] - x0) / BEAD * 100)}%,${Math.round((p[1] - y0) / BEAD * 100)}%)`;
    ways += `@keyframes ${cls}${i}{0%,26%{opacity:0;transform:none}${points.map((p, n) => `${26 + (n + 1) * 2}%{${n && n < 11 ? "" : "opacity:1;"}transform:${to(p)}}`).join("")}51%,to{opacity:0;transform:${to(points[11])}}}`;
    moves += `<i class="bead" style="left:${pct(x0 - BEAD / 2, W)};top:${pct(y0 - BEAD / 2, H)};width:${pct(BEAD, W)};height:${pct(BEAD, H)};animation-name:${cls}${i};animation-delay:${late}s"></i>`;
    phones += phone([x, y + w * 0.12], turn, k, false);
    name(x, y + w * 0.9 + 15, list[i], me ? "me" : "");
  });
  phones += phone(host, 0, yours.hk, true); voice(host, yours.hk);
  names += `<b class="nm ho" style="left:${pct(host[0] + 15 * yours.hk + 9, W)};top:${pct(host[1], H)}">${t.host}</b>`;
  names += `<b class="nm ti" style="left:${pct(box[0], W)};top:${pct(yours.title, H)}">${t.yours}</b>`;

  // The other one: nothing red, no thread of yours
  const o = other;
  ink += `<g class="pale">${walls(...o.box, 0.62, rnd)}</g>`;
  let far = "";
  for (const [x, y] of o.seats) { const turn = f((rnd() - 0.5) * 2.4); rug(x, y, o.w, turn, "far"); far += `<path class="ot" d="M${o.host[0]} ${o.host[1] + 15}Q${f(x + (o.host[0] - x) * 0.25)} ${f(o.host[1] + (y - o.host[1]) * 0.45)} ${x} ${f(y - 18 * o.k)}"/>${phone([x, y + o.w * 0.12], turn, o.k, false)}`; }
  phones += `<g class="pale">${far}${phone(o.host, 0, o.k * 1.25, true)}</g>`; voice(o.host, o.k * 1.25);
  names += `<b class="nm ti so" style="left:${pct(o.title[0], W)};top:${pct(o.title[1], H)}">${t.other}</b>`;

  const svg = (inner) => `<svg viewBox="0 0 ${W} ${H}">${inner}</svg>`;
  return `<style>${ways}</style><div class="${cls}" aria-hidden="true" style="aspect-ratio:${W}/${H}">${svg(ink)}${rugs}${svg(threads + phones)}${moves}${names}</div>`;
}

/** `t`: yours, other, you, host (labels), langs (six reading languages). */
export function map(t) {
  const H = [195, 128], row1 = 268, row2 = 448, x = [80, 195, 310];
  const narrow = scene("mapn", 390, 790, {
    box: [16, 84, 374, 560], title: 14, host: H, hk: 1.15, w: 82, k: 1, you: 4,
    seats: [
      { at: [x[0], row1], way: `M189 161C186 192 84 168 80 249` },
      { at: [x[1], row1], way: `M195 161C198 188 192 214 195 249` },
      { at: [x[2], row1], way: `M201 161C204 192 306 168 310 249` },
      { at: [x[0], row2], way: `M191 161C188 190 140 178 138 232C136 300 139 330 137 352C134 384 84 372 80 429` },
      { at: [x[1], row2], way: `M197 161C198 184 250 186 252 236C254 300 251 332 251 352C249 388 200 378 195 429` },
      { at: [x[2], row2], way: `M199 161C202 180 257 180 258 234C259 300 256 330 258 350C262 382 306 374 310 429` },
    ],
  }, { box: [150, 642, 374, 776], host: [262, 663], w: 40, k: 0.48, seats: [[186, 726], [237, 728], [288, 726], [339, 728]], title: [16, 706] }, t);
  const X = [68, 192, 316, 440, 564, 688, 812], h = [440, 122], y = 372;
  const wide = scene("mapw", 1240, 520, {
    box: [4, 74, 876, 510], title: 40, host: h, hk: 1.35, w: 96, k: 1.14, you: 4,
    seats: X.map((a, i) => ({ at: [a, y], way: `M${h[0] + (i - 3) * 2.5} ${h[1] + 38}C${f(h[0] + (a - h[0]) * 0.12)} ${h[1] + 118} ${f(a - (a - h[0]) * 0.03)} ${f(h[1] + 88)} ${a} ${y - 21}` })),
  }, { box: [964, 196, 1236, 400], host: [1100, 226], w: 52, k: 0.62, seats: [[1003, 322], [1068, 324], [1133, 322], [1198, 324]], title: [962, 138] }, t);
  return narrow + wide;
}
