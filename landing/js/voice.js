/* The sound band on the status and 404 pages. On the status page it talks while
   the server works and goes flat when it is down; on the 404 page it speaks the
   address that does not exist, and the gold line writes it down. */
(function () {
  'use strict';
  const el = document.getElementById('voice');
  const cx = el.getContext('2d');
  const text = el.dataset.say === 'path' ? readPath() : '';
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const CELL = 22, SPEED = 46;
  // how loud it is, how often it drops out, and its colour
  const MOODS = {
    operational: { loud: 1, gaps: 0, color: '--gold' },
    degraded: { loud: .6, gaps: .45, color: '--gold' },
    unavailable: { loud: 0, gaps: 0, color: '--rust' },
    unknown: { loud: .12, gaps: 0, color: '--ink3' },
  };
  let mood = text ? MOODS.operational : MOODS.unknown;
  let loud = mood.loud, gaps = mood.gaps;
  let w = 0, h = 0, colors = {}, visible = true, frame = 0, last = 0, moved = 0;

  function readPath() {
    let path = location.pathname;
    try { path = decodeURI(path); } catch { /* show it as it was sent */ }
    return Array.from(path).slice(0, 48).join('') + '    ';
  }
  const noise = (n) => { const x = Math.sin(n * 127.1 + 11.7) * 43758.5453; return x - Math.floor(x); };
  const mod = (n, m) => ((n % m) + m) % m;

  function readColors() {
    const css = getComputedStyle(document.documentElement);
    colors = {};
    for (const name of ['--gold', '--rust', '--ink', '--ink3']) colors[name] = css.getPropertyValue(name).trim();
  }
  function fit() {
    const dpr = Math.min(devicePixelRatio || 1, 2);
    w = el.clientWidth; h = el.clientHeight;
    el.width = w * dpr; el.height = h * dpr;
    cx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }
  // loudness of bar n: words with short pauses between them
  function level(n) {
    if (text) return text[mod(Math.floor(n / 4), text.length)] === ' ' ? 0 : .3 + .7 * noise(n);
    const word = Math.max(0, Math.sin(n * .11) * .6 + Math.sin(n * .047 + 2) * .5 + .25);
    const gap = noise(Math.floor(n / 14)) < gaps ? 0 : 1;
    return Math.min(1, word) * (.35 + .65 * noise(n)) * gap;
  }
  const edge = (x) => Math.min(1, x / (w * .16), (w - x) / (w * .16));

  function draw() {
    cx.clearRect(0, 0, w, h);
    const mid = h / 2, step = CELL / 4, at = text ? w * .5 : 0;
    cx.lineWidth = 2; cx.lineCap = 'round';
    cx.strokeStyle = text ? colors['--ink3'] : colors[mood.color];
    for (let n = Math.ceil((at + moved) / step); n * step - moved < w; n++) {
      const x = n * step - moved, tall = Math.max(2, level(n) * loud * h * .82);
      cx.globalAlpha = Math.max(0, edge(x));
      cx.beginPath(); cx.moveTo(x, mid - tall / 2); cx.lineTo(x, mid + tall / 2); cx.stroke();
    }
    if (text) {
      cx.font = '500 28px "Geist Mono", ui-monospace, monospace';
      cx.textAlign = 'center'; cx.textBaseline = 'middle';
      cx.fillStyle = colors['--ink'];
      for (let i = Math.floor(moved / CELL) - 1; (i + .5) * CELL - moved < at; i++) {
        const x = (i + .5) * CELL - moved;
        cx.globalAlpha = Math.max(0, Math.min(edge(x), (at - x) / CELL));
        cx.fillText(text[mod(i, text.length)], x, mid);
      }
      cx.globalAlpha = 1; cx.strokeStyle = colors['--gold'];
      cx.beginPath(); cx.moveTo(at, 4); cx.lineTo(at, h - 4); cx.stroke();
    }
    cx.globalAlpha = 1;
  }
  function tick(now) {
    frame = 0;
    if (document.hidden || !visible) return;
    const dt = Math.min(.05, (now - last) / 1000);
    last = now;
    moved += dt * SPEED;
    const ease = 1 - Math.exp(-dt * 4);
    loud += (mood.loud - loud) * ease; gaps += (mood.gaps - gaps) * ease;
    draw();
    frame = requestAnimationFrame(tick);
  }
  function schedule() {
    if (!still && visible && !document.hidden && !frame) {
      last = performance.now();
      frame = requestAnimationFrame(tick);
    }
  }
  function redraw() {
    if (still) { loud = mood.loud; gaps = mood.gaps; draw(); }
  }

  readColors(); fit();
  new ResizeObserver(() => { fit(); draw(); }).observe(el);
  matchMedia('(prefers-color-scheme: light)').addEventListener('change', () => { readColors(); draw(); });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && frame) { cancelAnimationFrame(frame); frame = 0; }
    else schedule();
  });
  document.fonts.load('500 28px "Geist Mono"').then(redraw);
  if (still) redraw();
  else new IntersectionObserver((entries) => {
    visible = entries[0].isIntersecting;
    if (visible) schedule();
    else if (frame) { cancelAnimationFrame(frame); frame = 0; }
  }).observe(el);

  window.NeoVoice = { setMood(name) { mood = MOODS[name] || MOODS.unknown; redraw(); } };
})();
