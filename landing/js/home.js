/* NeoRecall landing page: sound turns into words, and the words that matter stay.
   Uses anime.js v4 (MIT) for tweens and text splitting. */
(function () {
  'use strict';
  const A = window.anime;
  if (!A) {
    document.documentElement.classList.add('rm');
    document.querySelectorAll('[data-odo]').forEach((el) => { el.textContent = el.dataset.odo; });
    return;
  }
  const E = A.eases;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const lerp = (a, b, t) => a + (b - a) * t;
  // progress of p inside [a, b], optionally eased
  const seg = (p, a, b, ease) => { const t = clamp((p - a) / (b - a), 0, 1); return ease ? ease(t) : t; };
  const rnd = (n) => { const x = Math.sin(n * 127.1 + 11.7) * 43758.5453; return x - Math.floor(x); }; // always the same for the same n
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (reduced) document.documentElement.classList.add('rm');

  /* ---------- colours: the canvases read the same tokens as the CSS ---------- */
  const lightMq = matchMedia('(prefers-color-scheme: light)');
  const T = {};
  function readTheme() {
    const cs = getComputedStyle(document.documentElement);
    const rgb = (n) => cs.getPropertyValue(n).trim().split(/\s+/).join(',');
    const gold = rgb('--gold-rgb');
    T.ink = `rgb(${rgb('--ink-rgb')})`; T.gold = `rgb(${gold})`; T.goldA = (a) => `rgba(${gold},${a})`;
    T.ink3 = cs.getPropertyValue('--ink3'); T.light = lightMq.matches;
  }
  readTheme();

  function board(id) {
    const el = $(id), cx = el.getContext('2d'), b = { el, cx, w: 0, h: 0, dpr: 1 };
    b.fit = () => { b.dpr = Math.min(devicePixelRatio || 1, 2); b.w = el.clientWidth; b.h = el.clientHeight; el.width = b.w * b.dpr; el.height = b.h * b.dpr; };
    b.clear = () => { cx.setTransform(b.dpr, 0, 0, b.dpr, 0, 0); cx.globalAlpha = 1; cx.clearRect(0, 0, b.w, b.h); };
    b.fit();
    return b;
  }
  const line = (path, x, y, h) => { path.moveTo(x, y - h / 2); path.lineTo(x, y + h / 2); };

  /* =============== HERO: six conversations at once. *Marked* words are the ones worth keeping =============== */
  const LANES = [
    { s: 25, v: 34, a: .5, who: 'Helena, 11:05', text: "Did you sleep at all? Not really, the neighbours again. The heater is loud but it works. Keep the receipt, please. *I'll pay the heater back with the rent.* Perfect, thank you. " },
    { s: 46, v: 58, a: .8, who: 'Jonas, 10:20', text: "So we cut the beta at six and run the tests overnight. *Firmware freeze on Thursday evening.* Release notes go out on Friday. " },
    { s: 74, v: 84, a: 1, who: 'Sam, 11:07', text: "When can they come? *Wednesday at two works.* I will be home. " },
    { s: 33, v: 44, a: .6, who: 'Priya, 18:14', text: "The local lab takes three weeks and a retest is included. *Samples have to be there by November 16.* The other one is cheaper but needs five. " },
    { s: 56, v: 68, a: .88, who: 'Mum, 13:30', text: "Is everyone coming on Sunday? *Book the table by the window.* Your father likes to see the boats. " },
    { s: 24, v: 30, a: .48, who: 'Sam, 9:30', text: "Could somebody look at the onboarding text before lunch? *I'll send Maya the review by noon.* Great, then we can finally ship it. What else is open? " },
  ];
  const hero = board('#wave'), heroEl = $('#hero'), heroUI = $('#hero-ui'), keepH = $('#keep-h');
  let heroP = 0, clock = 0, headX = innerWidth * 1.05, born = reduced ? 1 : 0, locked = false;
  const pointer = { x: 0, on: false }, shout = { x: 0, t: 9 };
  const list = { x: 0, size: 0 };
  function layoutHero() {
    const { cx, w, h } = hero, top = w < 900 ? 96 : 104, room = h - (w < 900 ? 100 : 118) - top, sum = LANES.reduce((a, l) => a + l.s, 0);
    const k = Math.min(room / (sum * 1.5), w < 900 ? 1.25 : 2.2), lead = room / (sum * k); // the lanes fill the screen
    let y = top;
    LANES.forEach((l, n) => {
      l.size = l.s * k; l.y = y + l.size * lead / 2; y += l.size * lead;
      l.font = `340 ${l.size}px Geist, sans-serif`; cx.font = l.font;
      l.chars = []; let x = 0, gold = false, i = 0;
      for (const ch of l.text) {
        if (ch === '*') { gold = !gold; continue; }
        const cw = cx.measureText(ch).width - l.size * .03;
        l.chars.push({ ch, x, w: cw, gold, r: rnd(i + n * 400), loud: ch === ' ' ? .05 : /[.,?]/.test(ch) ? .12 : (/[aeiou]/i.test(ch) ? .75 : .42) + rnd(i * 3 + n) * .35 });
        x += cw; i++;
      }
      l.len = x;
      const g = l.chars.filter((c) => c.gold); l.gx = g[0].x; l.gw = g[g.length - 1].x + g[g.length - 1].w - l.gx;
      if (l.o === undefined) l.o = rnd(n + 5) * x;
    });
    const wrapL = Math.max(20, (w - 1240) / 2 + 32);
    list.x = w < 900 ? 20 : Math.max(w * .47, wrapL);
    const roomX = w - list.x - (w < 900 ? 20 : wrapL);
    list.size = Math.min(w < 900 ? 30 : 46, roomX / Math.max(...LANES.map((l) => l.gw / l.size)));
    list.gap = Math.min((h * (w < 900 ? .62 : .72)) / LANES.length, list.size * (w < 900 ? 3.5 : 2.5));
    list.y = (w < 900 ? h * .59 : h * .52) - list.gap * (LANES.length - 1) / 2;
    locked = false;
  }
  function drawHero(dt) {
    const { cx, w, h } = hero, p = heroP;
    hero.clear();
    clock += dt; shout.t += dt; born = Math.min(1, born + dt / 2.2);
    const live = 1 - seg(p, .02, .12), settle = seg(p, .05, .2), open = E.outExpo(born);
    const want = pointer.on && p < .05 ? pointer.x : w * (.56 + .13 * Math.sin(clock * .45));
    headX += (clamp(want, w * .08, w * .94) - headX) * Math.min(1, dt * (pointer.on ? 7 : 2.2));
    if (reduced) headX = w * .6;
    if (p < .12) locked = false;
    else if (!locked) { // the sentence nearest to the middle is the one that stays
      locked = true;
      LANES.forEach((l) => { const base = -(l.o % l.len); l.pick = Math.max(0, Math.round((w / 2 - base - l.gx - l.gw / 2) / l.len)); });
    }
    cx.textBaseline = 'middle'; cx.lineCap = 'round';
    LANES.forEach((l, n) => {
      l.o += l.v * dt * live * (w < 900 ? .7 : 1);
      const base = -(l.o % l.len), ink = new Path2D(), gold = new Path2D();
      const fly = E.inOutCubic(seg(p, .34 + n * .022, .56 + n * .022)), size = l.size;
      cx.font = l.font;
      for (let rep = 0; base + rep * l.len < w + 80; rep++) {
        const kept = locked && rep === l.pick;
        for (const c of l.chars) {
          let x = base + rep * l.len + c.x + c.w / 2;
          const stay = kept && c.gold;
          if (!stay && (x < -70 || x > w + 70)) continue;
          const d = x - headX, t = Math.max(clamp(.5 - d / 56, 0, 1), settle), near = Math.exp(-d * d / 15000) * (1 - settle);
          x += 30 * Math.tanh(d / 108) * (1 - settle); // like under a magnifying glass: bigger, with room between the letters
          let y = l.y + Math.sin(x * .004 + clock * .6 + n * 1.7) * size * .07 * live;
          const rise = seg(open * 1.5 - clamp(x / w, 0, 1) * .5, 0, 1);
          if (t < 1) { // still sound
            const far = (Math.abs(x - shout.x) - shout.t * 900) / 130, boost = shout.t < 2 ? Math.exp(-far * far) * 1.1 : 0;
            for (let b = 0; b < 2; b++) {
              const beat = .4 + .6 * Math.abs(Math.sin(clock * (2.2 + c.r * 3.4) + c.r * 40 + b * 1.9));
              line(c.gold ? gold : ink, x + (b - .5) * c.w * .5, y, Math.max(.1, size * 1.25 * c.loud * beat * (1 - t) * (1 + near * .5 + boost) * rise));
            }
          }
          if (t <= 0 || c.ch === ' ') continue;
          const out = stay ? 0 : seg(p, .2 + c.r * .12, .28 + c.r * .14);
          if (out >= 1) continue;
          let sc = (1 + near * .26) * lerp(.55, 1, E.outBack(1.8)(t)), al = Math.min(1, t * 1.5) * rise;
          if (stay && fly > 0) {
            const s = lerp(size, list.size, fly) / size;
            x = lerp(base + rep * l.len + l.gx, list.x, fly) + (c.x - l.gx + c.w / 2) * s;
            y = lerp(y, list.y + n * list.gap, fly); sc *= s;
          }
          y += out * out * size * (1.2 + c.r * 2.4); x += out * (c.r - .5) * 60;
          cx.setTransform(hero.dpr * sc, 0, 0, hero.dpr * sc, x * hero.dpr, y * hero.dpr);
          if (out) cx.rotate((c.r - .5) * out * 1.6);
          cx.fillStyle = c.gold ? T.gold : T.ink;
          cx.globalAlpha = al * (1 - out) * (c.gold ? 1 : l.a * (T.light ? .92 : .85));
          cx.fillText(c.ch, -c.w / 2, 0);
          if (near > .06 && !c.gold) { cx.fillStyle = T.gold; cx.globalAlpha = al * near * .35; cx.fillText(c.ch, -c.w / 2, 0); }
        }
      }
      cx.setTransform(hero.dpr, 0, 0, hero.dpr, 0, 0);
      cx.lineWidth = Math.max(1.4, size * .055);
      cx.globalAlpha = l.a * .75; cx.strokeStyle = T.ink; cx.stroke(ink);
      cx.globalAlpha = 1; cx.strokeStyle = T.gold; cx.stroke(gold);
      const said = seg(p, .58 + n * .02, .66 + n * .02);
      if (said > 0) { cx.globalAlpha = said; cx.fillStyle = T.ink3; cx.font = `400 ${w < 900 ? 13 : 15}px Geist, sans-serif`; cx.fillText(l.who, list.x + 1, list.y + n * list.gap + list.size * .88); }
    });
    // the line where sound turns into words
    const show = (1 - settle) * open;
    if (show > 0) {
      const a = LANES[0].y - LANES[0].size, z = LANES[5].y + LANES[5].size, g = cx.createLinearGradient(0, a, 0, z);
      g.addColorStop(0, T.goldA(0)); g.addColorStop(.12, T.goldA(1)); g.addColorStop(.88, T.goldA(1)); g.addColorStop(1, T.goldA(0));
      cx.globalAlpha = show; cx.fillStyle = g; cx.fillRect(headX - .75, a, 1.5, z - a);
      const halo = cx.createRadialGradient(headX, 0, 0, headX, 0, 190); halo.addColorStop(0, T.goldA(T.light ? .13 : .11)); halo.addColorStop(1, T.goldA(0));
      cx.save(); cx.translate(0, (a + z) / 2); cx.scale(1, 1.7); cx.fillStyle = halo; cx.fillRect(headX - 190, -190, 380, 380); cx.restore();
    }
    cx.globalAlpha = 1;
  }
  function renderHero() {
    if (!reduced) heroP += (progressOf(heroEl) - heroP) * .14;
    const u = seg(heroP, .02, .14);
    heroUI.style.opacity = 1 - u; heroUI.style.transform = `translateY(${-u * 80}px)`; heroUI.style.visibility = u < 1 ? 'visible' : 'hidden';
    const k = seg(heroP, .56, .7, E.outCubic);
    keepH.style.opacity = k; keepH.style.transform = `translateY(${lerp(40, 0, k)}px)`;
  }
  // a click is a loud word: it runs through the sound as a wave
  $('.hero-pin').addEventListener('pointerdown', (e) => { if (!e.target.closest('a')) { shout.x = e.clientX; shout.t = 0; } });
  $('.hero-pin').addEventListener('pointermove', (e) => { if (e.pointerType === 'mouse') { pointer.x = e.clientX; pointer.on = true; } }, { passive: true });
  $('.hero-pin').addEventListener('pointerleave', () => { pointer.on = false; });

  /* =============== SCROLL SCENES =============== */
  function progressOf(el) {
    const r = el.getBoundingClientRect(), total = r.height - innerHeight;
    return total > 0 ? clamp(-r.top / total, 0, 1) : 1;
  }
  const onScreen = (el) => { const r = el.getBoundingClientRect(); return r.bottom > -50 && r.top < innerHeight + 50; };
  const scenes = $$('[data-scene]').map((el) => ({ el, name: el.dataset.scene, cur: 0, last: -1, caps: $$('.caps li', el), bar: $('[data-bar]', el) }));
  const sceneOf = (name) => scenes.find((s) => s.name === name);
  function caps(s, p, cuts) {
    let idx = 0; cuts.forEach((c, i) => { if (p >= c) idx = i + 1; });
    s.caps.forEach((li, i) => li.classList.toggle('on', i === idx));
    if (s.bar) s.bar.style.transform = 'scaleX(' + p + ')';
  }

  /* ---- the statement: words light up as you scroll ---- */
  const sayEl = $('#say'), sayActions = $('#say-actions'), introEl = $('#intro'), sayWords = [];
  (function wrap(node) {
    Array.from(node.childNodes).forEach((n) => {
      if (n.nodeType !== 3) { wrap(n); return; }
      const f = document.createDocumentFragment();
      n.textContent.split(/(\s+)/).forEach((t) => {
        if (!t.trim()) { f.append(t); return; }
        const w = document.createElement('span'); w.textContent = t; sayWords.push(w); f.append(w);
      });
      n.replaceWith(f);
    });
  })(sayEl);
  function renderSay(p) {
    sayWords.forEach((w, i) => { const a = .12 + i / sayWords.length * .5; w.style.opacity = lerp(.14, 1, seg(p, a, a + .06)); });
    const b = seg(p, .64, .74, E.outCubic);
    sayActions.style.opacity = b; sayActions.style.transform = `translateY(${lerp(16, 0, b)}px)`; sayActions.style.visibility = b > 0 ? 'visible' : 'hidden';
  }
  function introProgress() {
    const r = introEl.getBoundingClientRect(), lead = innerHeight * .6;
    return clamp((lead - r.top) / (r.height - innerHeight + lead), 0, 1);
  }
  if (!reduced) $('#down').addEventListener('click', (e) => { e.preventDefault(); scrollTo({ top: (heroEl.offsetHeight - innerHeight) * .8, behavior: 'smooth' }); });

  /* ---- one talk ---- */
  const talk = board('#talk-cv'), whoA = $('#who-a'), whoB = $('#who-b'), script = $$('#script li'), memo = $('#memo'), memoLi = $$('#memo li'), ticks = $$('#memo li path');
  const TURNS = [[0, .28, 0], [.25, .46, 1], [.44, .8, 0], [.77, 1, 1]]; // start, end, voice: people do talk over each other
  ticks.forEach((t) => { t.style.strokeDasharray = 16; });
  function renderTalk(p, s) {
    caps(s, p, [.15, .33, .6, .78]);
    const apart = seg(p, .15, .3, E.inOutCubic), done = seg(p, .58, .68, E.inCubic);
    [whoA, whoB].forEach((el, i) => { el.style.opacity = apart * (1 - done); el.style.top = talk.h * (i ? .75 : .25) - 10 + 'px'; });
    script.forEach((li, i) => {
      const on = seg(p, .33 + i * .055, .38 + i * .055, E.outCubic), off = seg(p, .57 + i * .012, .65 + i * .012, E.inCubic);
      li.style.opacity = on * (1 - off); li.style.transform = `translateY(${lerp(22, 0, on) - off * (50 + i * 34)}px) scale(${1 - off * .2})`;
    });
    const m = seg(p, .63, .72, E.outExpo);
    memo.style.opacity = m; memo.style.visibility = m > 0 ? 'visible' : 'hidden'; memo.style.transform = `translateY(${lerp(50, 0, m)}px) scale(${lerp(.9, 1, m)})`;
    memoLi.forEach((li, i) => {
      const k = seg(p, .78 + i * .05, .84 + i * .05, E.outCubic);
      li.style.opacity = k; li.style.transform = `translateX(${lerp(-18, 0, k)}px)`; ticks[i].style.strokeDashoffset = 16 * (1 - k);
    });
  }
  function drawTalk() {
    const p = sceneOf('talk').cur, { cx, w, h } = talk; talk.clear();
    const apart = seg(p, .15, .3, E.inOutCubic), drawn = seg(p + .05, 0, .16), done = seg(p, .58, .68, E.inCubic);
    if (done >= 1) return;
    const left = apart * 72, n = Math.floor((w - left) / 6), a = new Path2D(), b = new Path2D();
    for (let i = 0; i < n; i++) {
      const u = i / n; if (u > drawn) break;
      for (const [from, to, v] of TURNS) {
        if (u < from || u > to) continue;
        const shape = Math.pow(Math.sin((u - from) / (to - from) * Math.PI), .4), syll = .35 + .65 * Math.abs(Math.sin(u * 90 + v * 2)), beat = .65 + .35 * Math.sin(clock * (3 + rnd(i) * 4) + i);
        const amp = h * lerp(.7, .4, apart) * shape * syll * (.35 + rnd(i + v * 900) * .65) * beat * (1 - done);
        const x = left + u * (w - left) + (v ? 1.5 : 0);
        line(v ? b : a, lerp(x, w / 2, done), h * (.5 + (v ? .25 : -.25) * apart), Math.max(2, amp));
      }
    }
    cx.lineWidth = 2.4; cx.lineCap = 'round'; cx.globalAlpha = (1 - done) * .85;
    cx.strokeStyle = T.ink; cx.stroke(a); cx.stroke(b);
    cx.globalAlpha = (1 - done) * apart; cx.strokeStyle = T.gold; cx.stroke(b);
  }

  /* ---- ask ---- */
  const DAY = [[8.2, .2], [9.5, .35], [10.33, .25], [11.08, .3], [12.3, .5], [13.5, .4], [15, .55], [16.4, .25], [18.23, .4], [19.4, .3]];
  const ASKS = [
    { q: 'What did I agree to this morning?', a: [['Send Maya the review before noon.', 1, '9:30'], ['Freeze the firmware on Thursday evening.', 2, '10:20'], ['Be home on Wednesday at two.', 3, '11:05']] },
    { q: 'When does the technician come?', a: [['Wednesday at 14:00.', 3, '11:05'], ['You wanted to clear the cupboard the evening before.', 3, '11:05']] },
    { q: 'Which lab did we want?', a: [['The local one. It includes a retest.', 8, '18:14'], ['Samples have to be there by November 16.', 8, '18:14']] },
  ];
  const day = board('#ask-cv'), qEl = $('#q'), ansEl = $('#answers'), qBtns = [];
  const askS = { i: -1, ph: 0, own: null, at: 0 };
  const glowAt = DAY.map(() => 0);
  function setQuestion(i) {
    if (askS.i === i) return; askS.i = i;
    ansEl.innerHTML = ''; ASKS[i].a.forEach(([t, , time]) => { const li = document.createElement('li'), s = document.createElement('span'); li.textContent = t; s.textContent = time; li.append(s); ansEl.append(li); });
    qBtns.forEach((b, k) => b.setAttribute('aria-pressed', String(k === i)));
  }
  ASKS.forEach((x, i) => {
    const b = document.createElement('button'); b.type = 'button'; b.textContent = x.q; qBtns.push(b); $('#qs').append(b);
    b.addEventListener('click', () => {
      setQuestion(i);
      if (reduced) { askS.ph = 1; renderAsk(1); drawAsk(); return; }
      askS.own = { v: 0 }; A.animate(askS.own, { v: 1, duration: 3200, ease: 'linear' });
    });
  });
  setQuestion(0);
  function renderAsk(p) {
    // scrolling back to the start resets a picked question; picking one there does not
    if (p < .04 && askS.at >= .04 && askS.own) { askS.own = null; setQuestion(0); }
    askS.at = p;
    const ph = askS.ph = askS.own ? askS.own.v : seg(p, .1, .8), text = ASKS[askS.i].q, shown = text.slice(0, Math.round(seg(ph, 0, .25) * text.length));
    if (qEl.textContent !== shown) qEl.textContent = shown;
    Array.from(ansEl.children).forEach((li, i) => { const k = seg(ph, .62 + i * .09, .74 + i * .09, E.outCubic); li.style.opacity = k; li.style.transform = `translateY(${lerp(18, 0, k)}px)`; });
  }
  function drawAsk() {
    const { cx, w, h } = day, s = sceneOf('ask'); day.clear();
    if (askS.own) renderAsk(s.cur);
    const ph = askS.ph, pad = Math.max(20, (w - 1240) / 2 + 32), span = w - pad * 2, y = h - Math.min(h * .17, 150), tall = Math.min(h * .2, 170);
    const X = (hour) => pad + (hour - 8) / 12 * span, step = 4;
    const grown = reduced ? 1 : seg(1 - s.el.getBoundingClientRect().top / innerHeight, .4, 1.3, E.outCubic);
    const beam = seg(ph, .25, .6, E.inOutSine), bx = pad + beam * span, beaming = ph > .25 && ph < .62;
    const hits = new Set(ASKS[askS.i].a.map((a) => a[1]));
    DAY.forEach((m, i) => { const on = hits.has(i) && ph > .25 && bx >= X(m[0] + m[1] / 2) ? 1 : 0; glowAt[i] = reduced ? on : glowAt[i] + (on - glowAt[i]) * .12; });
    const quiet = new Path2D(), near = new Path2D(), lit = DAY.map(() => new Path2D());
    for (let x = pad, i = 0; x <= pad + span; x += step, i++) {
      const hour = 8 + (x - pad) / span * 12, k = DAY.findIndex((m) => hour >= m[0] && hour <= m[0] + m[1]);
      let amp = 2;
      if (k >= 0) { const u = (hour - DAY[k][0]) / DAY[k][1]; amp = 5 + tall * Math.pow(Math.sin(u * Math.PI), .5) * (.22 + rnd(i) * .78) * (1 + glowAt[k] * .3 * Math.sin(clock * 5 + i)) ; }
      amp *= seg(grown * 1.4 - (x - pad) / span * .4, 0, 1);
      line(quiet, x, y, amp);
      if (k >= 0) line(lit[k], x, y, amp * (1 + glowAt[k] * .1));
      if (beaming && Math.abs(x - bx) < 46) line(near, x, y, amp + 6);
    }
    cx.lineWidth = 2; cx.lineCap = 'round'; cx.strokeStyle = T.ink; cx.globalAlpha = .36; cx.stroke(quiet);
    cx.strokeStyle = T.gold; lit.forEach((path, i) => { if (glowAt[i] > .01) { cx.globalAlpha = glowAt[i]; cx.stroke(path); } });
    if (beaming) {
      cx.globalAlpha = .7; cx.stroke(near);
      const g = cx.createLinearGradient(bx - 150, 0, bx, 0); g.addColorStop(0, T.goldA(0)); g.addColorStop(1, T.goldA(.16));
      cx.globalAlpha = 1; cx.fillStyle = g; cx.fillRect(bx - 150, y - tall * .75, 150, tall * 1.5); cx.fillStyle = T.gold; cx.fillRect(bx, y - tall * .75, 1.5, tall * 1.5);
    }
    cx.fillStyle = T.ink3; cx.font = '400 13px Geist, sans-serif'; cx.textAlign = 'center';
    for (let t = 8; t <= 20; t += w < 900 ? 4 : 2) { cx.globalAlpha = grown; cx.textAlign = t === 8 ? 'left' : t === 20 ? 'right' : 'center'; cx.fillText(t + ':00', X(t), y + tall * .5 + 30); }
    // a thread from every line of the answer to the moment it was said
    if (w >= 900) {
      const at = day.el.getBoundingClientRect();
      Array.from(ansEl.children).forEach((li, i) => {
        const k = seg(ph, .66 + i * .09, .86 + i * .05, E.inOutCubic); if (!k) return;
        const r = li.getBoundingClientRect(), m = DAY[ASKS[askS.i].a[i][1]];
        const x0 = X(m[0] + m[1] / 2) + (hits.size === 1 ? (i - .5) * 10 : 0), y0 = y - tall * .56, x1 = r.left - at.left - 16, y1 = r.top - at.top + r.height / 2, mid = x1 - 26 - i * 12;
        const path = new Path2D(); path.moveTo(x0, y0); path.bezierCurveTo(x0, y0 - 90, mid, y0 + 10, mid, (y0 + y1) / 2); path.bezierCurveTo(mid, y1 + 10, x1 - 16, y1, x1, y1);
        const len = 1600; cx.setLineDash([len * k, len]); cx.globalAlpha = .75 * Math.min(1, k * 3); cx.lineWidth = 1.4; cx.strokeStyle = T.gold; cx.stroke(path); cx.setLineDash([]);
        if (k > .98) { cx.globalAlpha = 1; cx.fillStyle = T.gold; cx.beginPath(); cx.arc(x1, y1, 3.5, 0, 6.2832); cx.fill(); }
      });
    }
    cx.globalAlpha = 1;
  }

  /* ---- the sound goes ---- */
  const dust = board('#gone-cv'), staysEl = $('#stays'), steps = $$('#gone .hours li'), letters = [];
  staysEl.setAttribute('aria-label', staysEl.textContent);
  staysEl.innerHTML = staysEl.textContent.split(' ').map((word) => `<span style="opacity:1;white-space:nowrap" aria-hidden="true">${Array.from(word).map((c) => `<span>${c}</span>`).join('')}</span>`).join(' ');
  $$('#stays span span').forEach((s) => letters.push(s));
  function renderGone(p) {
    const front = seg(p, .22, .74);
    letters.forEach((s, i) => { s.style.opacity = lerp(.14, 1, seg(p, .04 + i / letters.length * .16, .1 + i / letters.length * .16)); });
    const i = p < .24 ? 0 : p < .62 ? 1 : 2;
    steps.forEach((li, k) => li.classList.toggle('on', k === i));
    dust.front = front;
  }
  function drawDust() {
    const { cx, w, h } = dust, p = sceneOf('gone').cur; dust.clear();
    const front = seg(p, .22, .78) * 1.5, step = w < 900 ? 6 : 8, solid = new Path2D(), cool = [1, 2, 3, 4, 5].map(() => new Path2D());
    const words = [.03, .25, .31, .42, .56, .6, .72, .78, .97]; // the rhythm of the sentence below
    for (let x = 0, i = 0; x < w; x += step, i++) {
      const u = x / w; let k = 0; while (k < words.length - 2 && u > words[k + 1]) k++;
      const inside = clamp((u - words[k]) / (words[k + 1] - words[k]), 0, 1), amp = u < .03 || u > .97 ? 3 : 5 + h * .86 * Math.pow(Math.sin(inside * Math.PI), .55) * (.28 + rnd(i) * .72) * (.86 + .14 * Math.sin(clock * 4 + i * .7));
      const age = (front - u) / .5;
      if (age <= 0) { line(solid, x, h / 2, amp); continue; }
      if (age >= 1) continue;
      // each bar falls apart into grains that drift off to the right
      for (let g = 0, n = Math.max(1, Math.round(amp / 7)); g < n; g++) {
        const r1 = rnd(i * 31 + g), r2 = rnd(i * 17 + g * 3), a = clamp(age * (1 + r1 * .9) - r2 * .15, 0, 1), q = Math.min(4, Math.floor((1 - a) * 5));
        if (a >= 1) continue;
        const gx = x + a * a * (90 + r1 * 340), gy = h / 2 + (g - (n - 1) / 2) * 7 + a * (r2 - .6) * h * .9 + Math.sin(a * 7 + r1 * 6) * 16 * a, rr = lerp(1.9, .7, a);
        cool[q].moveTo(gx + rr, gy); cool[q].arc(gx, gy, rr, 0, 6.2832);
      }
    }
    cx.lineWidth = 3; cx.lineCap = 'round'; cx.strokeStyle = T.ink; cx.globalAlpha = .8; cx.stroke(solid);
    cx.fillStyle = T.gold; cool.forEach((path, q) => { cx.globalAlpha = (q + 1) / 5; cx.fill(path); });
    cx.globalAlpha = 1;
  }

  const renders = { say: renderSay, talk: renderTalk, ask: renderAsk, gone: renderGone };

  /* ---- setup track ---- */
  const track = $('#track'), trk = $('#trk'), sli = $$('.slist li');
  function renderTrack() {
    const r = track.getBoundingClientRect(), p = clamp((innerHeight * .75 - r.top) / (r.height + innerHeight * .2), 0, 1);
    trk.style.strokeDashoffset = 1000 - p * 1000;
    sli.forEach((li, i) => li.classList.toggle('on', p >= i * .4 + .02));
  }

  /* ---- marquee: drifts, speeds up and leans with scroll velocity ---- */
  const mqRows = $$('[data-mq]').map((el) => ({ el, dir: +el.dataset.mq, x: 0 }));
  let lastY = scrollY, vel = 0;
  function renderMarquee(dt) {
    vel += (scrollY - lastY - vel) * .1; lastY = scrollY;
    mqRows.forEach((r) => {
      const half = r.el.scrollWidth / 2;
      r.x -= r.dir * (40 + Math.abs(vel) * 18) * dt;
      if (r.x < -half) r.x += half; if (r.x > 0) r.x -= half;
      r.el.style.transform = `translate3d(${r.x}px,0,0) skewX(${clamp(-vel * .4, -12, 12)}deg)`;
    });
  }

  /* ---- numbers roll in ---- */
  function odometers() {
    $$('[data-odo]').forEach((el) => {
      const txt = el.dataset.odo, cols = []; el.setAttribute('aria-label', txt); el.textContent = '';
      for (const ch of txt) {
        const col = document.createElement('span'); col.className = 'col'; col.setAttribute('aria-hidden', 'true');
        const add = (v) => { const s = document.createElement('span'); s.textContent = v; col.append(s); };
        if (/\d/.test(ch)) { for (let k = 0; k < 30; k++) add(k % 10); col.dataset.to = 20 + +ch; cols.push(col); } else add(ch);
        el.append(col);
      }
      new IntersectionObserver((es, o) => {
        if (!es[0].isIntersecting) return; o.disconnect();
        cols.forEach((c, i) => A.animate(c, { y: ['0em', `-${c.dataset.to}em`], duration: 2200 + i * 250, ease: 'outExpo', delay: i * 90 }));
      }, { threshold: .6 }).observe(el);
    });
  }

  /* ---- headings rise in, letter by letter ---- */
  function headingReveals() {
    $$('main h2:not([data-plain])').forEach((h) => {
      h.setAttribute('aria-label', h.innerText.replace(/\s+/g, ' ').trim());
      const sp = A.splitText(h, { chars: { wrap: 'clip' } });
      A.utils.set(sp.chars, { y: '110%' });
      new IntersectionObserver((es, o) => {
        if (!es[0].isIntersecting) return; o.disconnect();
        A.animate(sp.chars, { y: ['110%', '0%'], duration: 1100, delay: A.stagger(14), ease: 'outExpo' })
          .then(() => sp.chars.forEach((c) => { c.parentElement.style.overflow = 'visible'; }));
      }, { threshold: .4 }).observe(h);
    });
  }

  function magnets() {
    if (!matchMedia('(hover: hover) and (pointer: fine)').matches) return;
    $$('.mag').forEach((b) => {
      b.addEventListener('pointermove', (e) => { const r = b.getBoundingClientRect(); b.style.transform = `translate(${(e.clientX - r.left - r.width / 2) * .25}px,${(e.clientY - r.top - r.height / 2) * .35}px)`; });
      b.addEventListener('pointerleave', () => { b.style.transform = ''; });
    });
  }

  /* ---- small looping pictures, played only while visible ---- */
  function whenVisible(el, anim) {
    anim.pause();
    new IntersectionObserver((es) => { es[0].isIntersecting ? anim.play() : anim.pause(); }, { threshold: .3 }).observe(el);
  }
  const bits = [];
  for (let i = 0; i < 6; i++) {
    const r = document.createElementNS('http://www.w3.org/2000/svg', 'rect');
    Object.entries({ class: 'bit', width: 14, height: 14, rx: 4 }).forEach(([k, v]) => r.setAttribute(k, v)); $('#v-bits').append(r); bits.push(r);
  }
  const bitAt = (i, right) => [(right ? 219 : 27) + (i % 3) * 20, 53 + Math.floor(i / 3) * 20];
  function placeBits(v) { // 0..1 recording piles up, 1..2 the line is back and everything moves over
    bits.forEach((b, i) => {
      const on = seg(v, i / 8, i / 8 + .1, E.outCubic), go = seg(v, 1.15 + i * .1, 1.4 + i * .1, E.inOutCubic), a = bitAt(i, false), z = bitAt(i, true);
      b.setAttribute('x', lerp(a[0], z[0], go)); b.setAttribute('y', lerp(a[1], z[1], go) + Math.sin(go * Math.PI) * (63 - a[1])); b.style.opacity = on;
    });
    $('#v-wire').style.strokeDasharray = v < 1.08 ? '3 9' : 'none'; $('#v-wire').style.stroke = v < 1.08 ? '' : 'var(--gold)';
  }
  function vignettes() {
    const time = $('#v-time'), sec = { v: 0 }, rec = A.createTimeline({ loop: true });
    rec.add('#v-call', { opacity: [0, 1], y: [24, 0], scale: [.94, 1], duration: 800, ease: 'outExpo' }, 200)
      .add('#v-yes', { scale: [1, .88, 1], duration: 420, ease: 'inOutSine' }, 1900)
      .add('#v-call', { opacity: 0, scale: .9, duration: 350, ease: 'inQuad' }, 2300)
      .add('#v-run', { opacity: [0, 1], scale: [.9, 1], duration: 600, ease: 'outExpo' }, 2600)
      .add(sec, { v: [0, 5], duration: 5000, ease: 'linear', onUpdate: () => { time.textContent = '0:0' + Math.floor(sec.v); } }, 2700)
      .add('.bars i', { scaleY: [.15, .9, .3, 1, .4, .8, .15], duration: 2400, delay: A.stagger(130), loop: 1, ease: 'inOutSine' }, 2700)
      .add('#v-run', { opacity: 0, duration: 400, ease: 'inQuad' }, 7900);
    whenVisible($('#viz-rec'), rec);

    const st = { v: 0 }, send = A.createTimeline({ loop: true, loopDelay: 900 });
    send.add(st, { v: [0, 2.1], duration: 6200, ease: 'linear', onUpdate: () => placeBits(st.v) }, 0);
    whenVisible($('#viz-line'), send);

    const app = $('#v-app'), names = ['Claude', 'NeoAgent', 'ChatGPT', 'Cursor'], ai = A.createTimeline({ loop: true });
    names.forEach((nm, i) => ai.call(() => { A.animate(app, { opacity: [1, 0], duration: 180 }).then(() => { app.textContent = nm; A.animate(app, { opacity: [0, 1], duration: 400 }); }); }, 200 + i * 1800));
    ai.add({}, { duration: 1 }, names.length * 1800);
    whenVisible($('#viz-ai'), ai);

    const modes = $$('#modes span'), pill = $('#modes .pill'), mt = A.createTimeline({ loop: true });
    modes.forEach((m, i) => mt.call(() => {
      A.animate(pill, { x: m.offsetLeft - 4, width: m.offsetWidth, duration: 700, ease: 'outElastic(1, .7)' });
      modes.forEach((el) => el.classList.toggle('on', el === m));
    }, i * 1500));
    mt.add({}, { duration: 1 }, modes.length * 1500);
    whenVisible($('#modes'), mt);

    // the mark listens: the arcs answer the microphone, and the gold dot drops in
    const mk = A.createTimeline({ loop: true, loopDelay: 500 });
    ['#m-in', '#m-out', '#m-mic', '#m-dot'].forEach((s) => { $(s).style.transformOrigin = '50px 51px'; });
    mk.add('#m-dot', { y: [0, -16, 0], duration: 1100, ease: 'inOutQuad' }, 0)
      .add('#m-mic', { scaleY: [1, .8, 1.08, 1], duration: 900, ease: 'outQuad' }, 980)
      .add('#m-in', { scale: [1, 1.16, 1], duration: 1000, ease: 'outElastic(1, .5)' }, 1080)
      .add('#m-out', { scale: [1, 1.12, 1], duration: 1200, ease: 'outElastic(1, .5)' }, 1220);
    whenVisible($('#mark'), mk);
  }

  const copyBtn = $('#copy');
  copyBtn.addEventListener('click', async () => {
    try { await navigator.clipboard.writeText($('#cmd').textContent); copyBtn.textContent = 'Copied'; }
    catch (e) { getSelection().selectAllChildren($('#cmd')); copyBtn.textContent = 'Selected'; }
    setTimeout(() => { copyBtn.textContent = 'Copy'; }, 1800);
  });

  function intro() { A.animate('.intro-fade', { opacity: [0, 1], y: [18, 0], duration: 1100, delay: 1500, ease: 'outExpo' }); }

  /* =============== MAIN LOOP =============== */
  const drawers = [[heroEl, drawHero], [$('#talk'), drawTalk], [$('#ask'), drawAsk], [$('#gone'), drawDust]];
  let lastT = performance.now(), rafId = 0;
  function frame(now) {
    rafId = 0;
    if (document.hidden) return;
    const dt = clamp((now - lastT) / 1000, 0, .04); lastT = now; // the first frame can carry a time from before this script ran
    renderHero();
    if (!onScreen(heroEl)) clock += dt;
    scenes.forEach((s) => {
      const tgt = s.name === 'say' ? introProgress() : progressOf(s.el);
      s.cur += (tgt - s.cur) * .14;
      if (Math.abs(tgt - s.cur) < .0005) s.cur = tgt;
      if (s.cur !== s.last) { renders[s.name](s.cur, s); s.last = s.cur; }
    });
    drawers.forEach(([el, draw]) => { if (onScreen(el)) draw(dt); });
    renderMarquee(dt); renderTrack();
    rafId = requestAnimationFrame(frame);
  }
  function scheduleFrame() {
    if (!reduced && !document.hidden && !rafId) {
      lastT = performance.now();
      rafId = requestAnimationFrame(frame);
    }
  }
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && rafId) { cancelAnimationFrame(rafId); rafId = 0; }
    else scheduleFrame();
  });

  /* =============== BOOT =============== */
  const boards = [hero, talk, day, dust];
  function boot() {
    layoutHero();
    if (reduced) {
      // every scene in its finished state, drawn once
      const still = () => { drawHero(0); drawAsk(); };
      scenes.forEach((s) => { s.cur = 1; renders[s.name](1, s); });
      sceneOf('gone').cur = 0; drawDust();
      trk.style.strokeDashoffset = 0; sli.forEach((li) => li.classList.add('on'));
      $$('[data-odo]').forEach((el) => { el.textContent = el.dataset.odo; });
      $('#modes span').classList.add('on'); $('#modes .pill').style.width = $('#modes span').offsetWidth + 'px'; placeBits(1);
      still(); redraw = () => { still(); drawDust(); };
      return;
    }
    intro(); vignettes(); odometers(); headingReveals(); magnets();
    scheduleFrame();
  }
  let redraw = () => {};
  addEventListener('resize', () => { boards.forEach((b) => b.fit()); layoutHero(); scenes.forEach((s) => { s.last = -1; }); redraw(); });
  lightMq.addEventListener('change', () => { readTheme(); redraw(); });
  // the hero measures letters, so it needs the real font first
  Promise.race([Promise.all(['300 40px Geist', '400 20px Geist'].map((f) => document.fonts.load(f))), new Promise((r) => setTimeout(r, 2500))]).then(boot, boot);
})();
