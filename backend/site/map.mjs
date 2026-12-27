// The drawing in "Why we need your location": two mosques in a town, seen from
// above, in the look of the map in the app (App/Sources/MosqueMap.swift). In
// yours one phone listens and the text travels to all the others; the mosque
// next door has a khutbah of its own. One scene for phones, one for wide screens.
const C = { ground: "#1d1e20", road: "#36373a", roof: "#2c2d30", light: "#313236", wall: "#141416", tree: "#1d3226", hall: "#123b29", wallOn: "#2e7a57", rows: "#27503d" };
const f = (n) => +n.toFixed(1);

/** One block of houses around a yard with trees. `rnd` keeps the town the same in every build. */
function block([x0, y0, x1, y1], rnd) {
  let out = `<rect x="${x0}" y="${y0}" width="${x1 - x0}" height="${y1 - y0}" rx="3" fill="${C.ground}"/>`, walls = "", roofs = "", lights = "";
  const house = (x, y, w, h) => {
    const d = `M${f(x)} ${f(y)}h${f(w)}v${f(h)}h${f(-w)}z`;
    walls += `M${f(x)} ${f(y + 3.5)}h${f(w)}v${f(h)}h${f(-w)}z`;
    if (rnd() < 0.35) lights += d; else roofs += d;
  };
  const row = (a, b, put) => { for (let p = a; p < b - 8;) { let w = 15 + rnd() * 15; if (b - p - w < 12) w = b - p; if (rnd() > 0.07) put(p, w - 1.2, 18 + rnd() * 6); p += w; } };
  const m = 5;
  row(x0 + m, x1 - m, (p, w, d) => house(p, y0 + m, w, d));
  row(x0 + m, x1 - m, (p, w, d) => house(p, y1 - m - d, w, d));
  if (y1 - y0 > 95) {
    row(y0 + m + 27, y1 - m - 27, (p, h, d) => house(x0 + m, p, d, h));
    row(y0 + m + 27, y1 - m - 27, (p, h, d) => house(x1 - m - d, p, d, h));
  }
  let trees = "";
  if (x1 - x0 > 90 && y1 - y0 > 95) for (let i = 0; i < 5; i++) trees += `<circle cx="${f(x0 + 42 + rnd() * (x1 - x0 - 84))}" cy="${f(y0 + 40 + rnd() * (y1 - y0 - 80))}" r="${f(4 + rnd() * 3)}"/>`;
  return `${out}<g fill="${C.tree}">${trees}</g><path d="${walls}" fill="${C.wall}"/><path d="${roofs}" fill="${C.roof}"/><path d="${lights}" fill="${C.light}"/>`;
}

/** Hall with prayer rows, niche towards Mecca, dome and minaret; the middle is 0,0. */
function hall(on) {
  const line = on ? C.wallOn : "#4a4c50", fill = on ? C.hall : "#232527", rows = on ? C.rows : "#303235";
  let r = "";
  for (let y = -84; y < 104; y += 18) r += `M-132 ${y}H132`;
  return `<path d="M-140 -104H-20V-114Q0 -130 20 -114V-104H140V104H-140Z" fill="${fill}" stroke="${line}" stroke-width="3.5" stroke-linejoin="round"/><path d="${r}" stroke="${rows}"/>
<circle cx="-140" cy="-104" r="10" fill="${fill}" stroke="${line}" stroke-width="3.5"/>`;
}

const LINES = [[-8, 8, 0], [-4.5, 6, 0], [-1, 7, 0], [4, 8, 1], [7.5, 5.5, 1]];
function phone(x, y, turn, text = true, k = 1) {
  const inside = text
    ? LINES.map(([ly, w, now]) => `<rect x="-4" y="${ly - 0.75}" width="${w}" height="1.5" rx=".75" fill="${now ? "#fff" : "#a6a6a6"}"/>`).join("")
    : [4, 10, 7, 3].map((h, i) => `<rect class="mv" style="animation-delay:${-i * 0.27}s" x="${-5 + i * 2.75}" y="${-h / 2}" width="1.8" height="${h}" rx=".9" fill="#30d158"/>`).join("");
  return `<g transform="translate(${x} ${y}) rotate(${turn}) scale(${k})"><rect x="-7.5" y="-14.5" width="15" height="29" rx="4" fill="#0b0b0b" stroke="#8f8f8f" stroke-width="1.2"/>${inside}</g>`;
}

const ME = [0, -62];
const READERS = [[-102, 4, -6], [-36, -2, 5], [36, 0, -4], [102, 6, 7], [-68, 58, 4], [0, 60, 0], [68, 58, -5]];
const way = ([x, y]) => `M${ME[0]} ${ME[1]}Q${f(x * 0.62)} ${f(ME[1] + (y - ME[1]) * 0.3)} ${x} ${y}`;

function mosques([x, y, k], [ox, oy, ok], t) {
  const you = READERS.length - 2, names = [...t.langs]; names.splice(you, 0, t.you);
  const ways = READERS.map((r, i) => `<path d="${way(r)}" stroke="#30d158" stroke-opacity=".5" stroke-width="1.3"/><path class="ms" style="animation-delay:${f(i * 0.17)}s" pathLength="100" d="${way(r)}" stroke="#30d158" stroke-width="2.6" stroke-linecap="round"/>`).join("");
  const label = (s, lx, ly, extra) => `<text x="${lx}" y="${ly}" text-anchor="middle" ${extra}>${s}</text>`;
  const few = [READERS[0], READERS[3], READERS[5]];
  return `<circle cx="${x}" cy="${y}" r="${f(215 * k)}" fill="url(#glow)"/>
<g transform="translate(${x} ${y}) scale(${k})">${hall(true)}<g fill="none">${ways}</g>
<circle class="mp" cx="${READERS[you][0]}" cy="${READERS[you][1]}" r="27" fill="#0a84ff"/>
${READERS.map(([px, py, turn], i) => phone(px, py, turn) + label(names[i], px, py + 28, i === you ? 'fill="#fff" font-weight="700"' : 'fill="#b9d3c5"')).join("")}
${phone(...ME, 0, false, 1.3)}<text x="17" y="-78" fill="#30d158" font-weight="600">${t.host}</text>${label(t.yours, 0, 130, 'fill="#f2f2f7" font-weight="600" style="font-size:16px"')}</g>
<g transform="translate(${ox} ${oy}) scale(${ok})">${hall(false)}<g fill="none" stroke="#7b7d82" stroke-width="2">${few.map((r) => `<path d="${way(r)}"/>`).join("")}</g>
<g opacity=".7">${few.map(([px, py, turn]) => phone(px, py, turn, true, 1.5)).join("")}${phone(...ME, 0, true, 1.7).replaceAll("#fff", "#a6a6a6")}</g></g>
${label(t.other, ox, f(oy + 104 * ok + 17), 'fill="#a6a6ad" font-weight="500"')}`;
}

function scene(cls, w, h, blocks, yours, other, t) {
  let seed = 11; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  // The gradient has its own name in each scene: a hidden svg takes its gradients with it.
  return `<svg class="${cls}" viewBox="0 0 ${w} ${h}" aria-hidden="true"><defs><radialGradient id="glow"><stop stop-color="#0f6b43" stop-opacity=".55"/><stop offset="1" stop-color="#0f6b43" stop-opacity="0"/></radialGradient></defs>
<rect width="${w}" height="${h}" fill="${C.road}"/><g transform="rotate(6 ${w / 2} ${h / 2})">${blocks.map((b) => block(b, rnd)).join("")}
${[yours, other].map(([, , , ...p]) => `<rect x="${p[0]}" y="${p[1]}" width="${p[2] - p[0]}" height="${p[3] - p[1]}" rx="3" fill="${C.ground}"/>`).join("")}${mosques(yours, other, t)}</g></svg>`.replaceAll("glow", `glow-${cls}`);
}

/** `t`: yours, other, you, host (labels), langs (six reading languages). */
export function map(t) {
  const phoneScene = scene("mapn", 390, 560, [
    [-160, -150, 30, 8], [50, -150, 210, 8], [230, -150, 500, 8],
    [-160, 28, -10, 178], [10, 28, 172, 178], [394, 28, 540, 178],
    [-160, 198, 12, 330], [-160, 350, 12, 482], [378, 198, 540, 330], [378, 350, 540, 482],
    [-160, 502, 70, 680], [90, 502, 260, 680], [280, 502, 540, 680],
  ], [195, 336, 1, 32, 198, 358, 482], [283, 92, 0.48, 192, 28, 374, 178], t);
  const wideScene = scene("mapw", 980, 560, [
    [-120, -160, 90, 60], [110, -160, 300, 60], [320, -160, 520, 60], [540, -160, 760, 60], [780, -160, 1100, 60],
    [-120, 82, 60, 270], [80, 82, 186, 270], [-120, 290, 60, 482], [80, 290, 186, 482],
    [652, 330, 800, 482], [820, 330, 1100, 482], [906, 82, 1100, 310],
    [-120, 502, 120, 740], [140, 502, 340, 740], [360, 502, 560, 740], [580, 502, 800, 740], [820, 502, 1100, 740],
  ], [419, 276, 1.36, 206, 82, 632, 482], [779, 182, 0.72, 652, 82, 886, 310], t);
  return phoneScene + wideScene;
}
