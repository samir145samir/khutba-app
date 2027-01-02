// Only for the scroll test: server.py puts this into the page, the real site never has it.
// Writes down every frame, where the page stands and what goes wrong, and sends it to the test server.
(() => {
  const page = Math.round(performance.timeOrigin), at = (t) => Math.round(page + t), now = () => at(performance.now());
  let frames = [], events = [], work = 0, last = 0, info = null, old = {};
  const event = (type, more) => events.push({ t: now(), type, ...more });
  const name = (e) => (e && e.tagName ? e.tagName.toLowerCase() + (e.id ? "#" + e.id : e.classList.length ? "." + e.classList[0] : "") : "?");

  // How long the page's own frame code takes.
  const raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (f) => raf((t) => { const a = performance.now(); try { f(t); } finally { work += performance.now() - a; } });
  const tick = (t) => {
    if (last && !document.hidden) frames.push([at(t), Math.round((t - last) * 10) / 10, Math.round(scrollY), Math.round(work * 10) / 10]);
    last = document.hidden ? 0 : t; work = 0; raf(tick);
  };
  raf(tick);

  addEventListener("error", (e) => event("error", { text: e.message || "cannot load " + (e.target.src || e.target.href || name(e.target)), line: e.lineno }), true);
  addEventListener("unhandledrejection", (e) => event("error", { text: "promise: " + e.reason }));
  addEventListener("resize", () => event("resize", { w: innerWidth, h: innerHeight }));
  addEventListener("touchstart", (e) => event("touch", { on: name(e.target), y: Math.round(scrollY) }), { passive: true, capture: true });

  // Every quarter of a second: did something move in the page, did a canvas change or vanish?
  const look = () => {
    const note = (key, value, far) => { const was = old[key]; if (was !== undefined && far(was, value)) event("changed", { what: key, from: was, to: value }); old[key] = value; };
    note("page height", document.documentElement.scrollHeight, (a, b) => a !== b);
    document.querySelectorAll("h1,h2,footer").forEach((e, i) => note(`${name(e)} ${i} "${e.textContent.trim().slice(0, 24)}"`, Math.round(e.getBoundingClientRect().top + scrollY), (a, b) => Math.abs(a - b) > 1));
    document.querySelectorAll("canvas").forEach((e) => { note(name(e) + " size", `${e.width}x${e.height}`, (a, b) => a !== b); note(name(e) + " opacity", Math.round(getComputedStyle(e).opacity * 10) / 10, (a, b) => a !== b); });
  };
  const describe = () => ({
    w: innerWidth, h: innerHeight, dpr: devicePixelRatio, agent: navigator.userAgent, dark: matchMedia("(prefers-color-scheme: dark)").matches,
    parts: [...document.querySelectorAll("section,footer")].map((e) => [(e.querySelector("h1,h2") || e).textContent.trim().replace(/\s+/g, " ").slice(0, 30) || name(e), Math.round(e.getBoundingClientRect().top + scrollY)]),
  });
  // Rows that scroll sideways may hold on to a finger that wants to go up or down.
  const strips = () => [...document.querySelectorAll("body *")].filter((e) => e.scrollWidth > e.clientWidth + 20 && /auto|scroll/.test(getComputedStyle(e).overflowX))
    .map((e) => { const r = e.getBoundingClientRect(); return { on: name(e), top: Math.round(r.top + scrollY), height: Math.round(r.height) }; });
  let rows = null;
  const send = () => {
    if (document.hidden) return;
    if (document.readyState === "complete") { look(); if (!info) { info = describe(); rows = strips(); } }
    const state = { ready: !!info, y: Math.round(scrollY), max: Math.round(document.documentElement.scrollHeight - innerHeight), h: innerHeight, strips: rows || [] };
    const body = JSON.stringify({ page, frames, events, state, info }); frames = []; events = [];
    fetch("/__log", { method: "POST", body }).then((r) => r.json()).then((d) => { if (d.goto !== undefined) scrollTo(0, d.goto); }).catch(() => {});
  };
  setInterval(send, 250);
})();
