'use strict';
/* The logo's story: a screen of messy code, every p in it, one white P, a plane, a paper portal,
   and the paper airplane that finishes the logo. `story.paint` draws any moment from plain numbers.
   The page turns scrolling into those numbers further down. Uses the helpers from app.js and motion.js. */

const story = (() => {
  const INK = '#141312', PAPER = '#F6F3EC', COBALT = '#2473D8', ORANGE = '#E87E24', CRIMSON = '#C9372C';
  const rig = $('rig'), screenEl = $('scene-screen'), canvas = $('code'), pen = canvas.getContext('2d', { alpha: false });
  const size = { w: 0, h: 0, dpr: 1, unit: 1, x: 0, y: 0 }; // the screen, and where the logo's own drawing units sit in it

  /* The mess -------------------------------------------------------------- */

  const SCRAPS = [
    '// don’t touch. nobody knows why this works', 'const tmp2_FINAL_final = clipboard.pop() ?? prompt;', 'if (paste != paste) { paste = paste }', 'let pasted = copy(copy(copy(clip)));',
    '} else if (!isPasted && wasPasted !== maybePasted) {', 'steps.push(prev, prev, prev)', '// TODO: put the old clip back (2019)', 'for (let p = 0; p < p; p++) pop(p);',
    'return typeof paper === "undefined" ? paper : "paper"', 'while (oops) { oops = paste(wrongThing) }', 'export default app.props.app.props.app;', 'try { replace(clip, clip2) } catch { /* shrug */ }',
    'const address = null; // it was here a minute ago', 'await sleep(5000); // please', '#menu > ul > li > span > span { top: -9999px !important }', 'function copyPaste(copy, paste, copyPaste) {',
    'SELECT * FROM clipboard WHERE copied_at = "just now"', '0xDEADBEEF, 0xC0FFEE, 0xFEED,', '</div></div></div></div></div></div>', '"Kitchen door, 14 Harbour Lane" /* IMPORTANT */',
    'console.log("here"); console.log("here 2");', 'const shape = opts?.map?.(p => p?.p?.p)', '// copied from a forum, do not ask', 'const pi = 3; // close enough', 'pipe(grep, sort, uniq, hope)',
    '}}}}))));', 'var that = this, self = that, me = self;', 'if (user.isHappy()) stop()', '// works on my computer', 'setTimeout(setTimeout, setTimeout)', 'temp.temp.temp = temp', 'npm_oops && npm_oops()',
    'open(open(open("wrapper")))', '[..."chopstick"].reverse()', 'new Promise(() => {}) // broken promise', 'grid-template: "why" 1fr "why" 2fr / 3px;', '/* the good version is in the other file */', 'let x = 1, x2 = 2, x2b = 2.5;',
    'goto shop; // buy milk', 'clip = clip || clip || clip || null', 'return !!!done', 'uppercase(lowercase(uppercase(p)))',
  ];
  const TOKENS = /(\/\/.*|\/\*.*?\*\/)|("[^"]*")|\b(const|let|var|if|else|return|function|for|while|new|await|try|catch|export|default|null|typeof|goto|SELECT|FROM|WHERE)\b/g;
  const TINTS = ['#C9C2B8', '#7D736D', '#8FA9CF', '#BE9FA6']; // plain, notes, strings, words
  const FAR = 118; // lines that rush by before it stops
  const mess = { lines: [], letters: [], font: 16, wide: 10, tall: 24, rows: 0 };

  function layOut() {
    const { w, h } = size, next = random(41);
    mess.font = clamp(w / 84, 12.5, 25);
    pen.font = `500 ${mess.font}px Menlo, Consolas, "DejaVu Sans Mono", monospace`;
    mess.wide = pen.measureText('p').width; mess.tall = mess.font * 1.48;
    mess.rows = Math.ceil(h / mess.tall) + 1;
    const cols = Math.ceil(w / mess.wide) + 1;
    mess.lines = Array.from({ length: FAR + mess.rows }, () => {
      const layers = TINTS.map(() => []);
      let at = Math.floor(next() * 5) * 2;
      while (at < cols) {
        const scrap = SCRAPS[Math.floor(next() * SCRAPS.length)], tint = new Uint8Array(scrap.length);
        for (const m of scrap.matchAll(TOKENS)) tint.fill(m[1] ? 1 : m[2] ? 2 : 3, m.index, m.index + m[0].length);
        [...scrap].forEach((c, i) => { layers[tint[i] ?? 0][at + i] = c; });
        at += scrap.length + (next() < 0.8 ? 1 : 5);
      }
      const text = layers.map((l) => Array.from(l, (c) => c ?? ' ').join('').slice(0, cols));
      return { text, bare: text.map((t) => t.replace(/p/gi, ' ')), drop: 0.5 + next() * 0.9 };
    });
    // Every p on the screen where it stops.
    mess.letters = [];
    for (let row = 0; row < mess.rows; row++) for (const t of mess.lines[FAR + row].text) for (const m of t.matchAll(/p/gi)) {
      const x = (m.index + 0.5) * mess.wide, y = (row + 0.5) * mess.tall;
      if (x < w && y < h) mess.letters.push({ x, y, isBig: m[0] === 'P', far: Math.hypot(x - w / 2, y - h * 0.1) / Math.hypot(w / 2, h), wait: next() });
    }
    mess.letters.forEach((l, i, all) => { // a spot in the swarm, spread evenly over a ball
      const y = 1 - 2 * (i + 0.5) / all.length, a = i * 2.39996, r = Math.sqrt(1 - y * y), out = 0.42 + 0.58 * Math.cbrt(next());
      Object.assign(l, { bx: r * Math.cos(a) * out, by: y * out, bz: r * Math.sin(a) * out });
    });
  }

  const box = (x, y, w, h, r) => { pen.beginPath(); pen.roundRect(x, y, w, h, r); };

  function paintMess({ code, find, swarm, caps, merge, clock }) {
    const { w, h, dpr } = size, { lines, letters, font, wide, tall, rows } = mess, face = 'Menlo, Consolas, "DejaVu Sans Mono", monospace';
    pen.setTransform(dpr, 0, 0, dpr, 0, 0);
    pen.fillStyle = INK; pen.fillRect(0, 0, w, h);
    pen.textBaseline = 'middle'; pen.textAlign = 'left'; pen.font = `500 ${font}px ${face}`;
    const top = code * FAR * tall, first = Math.max(Math.floor(top / tall), 0), fall = ease.in(seg(swarm, 0, 0.75));
    if (fall < 1) TINTS.forEach((tint, k) => {
      pen.fillStyle = tint;
      for (let i = first; i <= Math.min(first + rows, lines.length - 1); i++) {
        const l = lines[i];
        pen.globalAlpha = mix(1, 0.3, find) * (1 - fall);
        pen.fillText(find > 0 ? l.bare[k] : l.text[k], 0, (i + 0.5) * tall - top + fall * h * l.drop);
      }
    });
    pen.globalAlpha = 1;
    if (!find) return;

    const cx = size.x + 355 * size.unit, cy = size.y + 394 * size.unit, reach = Math.min(w * 0.42, h * 0.36), pull = ease.in(merge);
    pen.textAlign = 'center';
    const all = letters.map((l) => {
      const spot = ease.over(seg(find, l.far * 0.62, l.far * 0.62 + 0.3)), go = ease.both(seg(swarm, l.wait * 0.4, l.wait * 0.4 + 0.6));
      const a = clock * 1.7 + l.by * 1.5 + pull * 3.4 + swarm * 2.4, x = l.bx * Math.cos(a) - l.bz * Math.sin(a), z = l.bx * Math.sin(a) + l.bz * Math.cos(a);
      const y = l.by * Math.cos(0.5) - z * Math.sin(0.5), near = l.by * Math.sin(0.5) + z * Math.cos(0.5), r = reach * (1 - pull) * (1 + 0.09 * Math.sin(clock * 2.6 + l.by * 5));
      const curl = Math.sin(Math.PI * go) * reach * 0.34 * (l.wait - 0.5);
      return {
        l, near, spot, go,
        x: mix(l.x, cx + x * 1.42 * r + Math.sin(clock * 0.9) * reach * 0.08 * (1 - pull), go) + curl,
        y: mix(l.y, cy + y * r, go) - Math.abs(curl) * 0.7,
        big: mix(1, (1.75 + near * 0.62) * mix(1, 1.5, pull), go),
      };
    }).sort((a, b) => a.near * a.go - b.near * b.go);
    for (const { l, near, spot, go, x, y, big } of all) {
      if (!spot) continue;
      const turn = l.isBig ? 1 : seg(caps, l.wait * 0.55, l.wait * 0.55 + 0.45), isUp = l.isBig || turn > 0.5, open = seg(caps, l.wait * 0.55, l.wait * 0.55 + 0.45);
      const flat = l.isBig ? Math.abs(Math.cos(Math.PI * open)) : Math.abs(Math.cos(Math.PI * turn)), s = dpr * big * (0.35 + 0.65 * spot), lean = (l.wait - 0.5) * 0.9 * go * (1 - pull);
      pen.setTransform(s * Math.max(flat, 0.04) * Math.cos(lean), s * Math.sin(lean) * Math.max(flat, 0.04), -s * Math.sin(lean), s * Math.cos(lean), x * dpr, y * dpr);
      if (open < 0.5) { // still a highlighted scrap
        box(-wide * 0.72, -tall * 0.46, wide * 1.44, tall * 0.92, font * 0.2);
        pen.fillStyle = near < -0.2 && go > 0.5 ? '#C4661A' : ORANGE; pen.fill();
        pen.lineWidth = font * 0.1; pen.strokeStyle = INK; pen.stroke();
      }
      pen.font = `800 ${font * (open < 0.5 ? 1.05 : 1.5)}px ${face}`;
      pen.fillStyle = open < 0.5 ? INK : near < -0.2 && go > 0.5 ? '#B9B1A6' : PAPER;
      pen.fillText(isUp ? 'P' : 'p', 0, font * 0.06);
    }
  }

  /* From a letter to the logo's paper --------------------------------------- */

  // The same moves with different numbers, so any point in between is a clean shape too.
  const SHAPES = {
    ops: 'MLCLCLLCLCLCZMLCLCLCLCZ',
    letter: [300, 250, 560, 250, 660, 250, 724, 322, 724, 425, 724, 425, 724, 528, 660, 600, 560, 600, 434, 600, 434, 800, 434, 800, 434, 800, 434, 800, 300, 800, 300, 800, 300, 800, 300, 800, 300, 250, 300, 250, 300, 250, 300, 250,
      434, 364, 540, 364, 576, 364, 598, 390, 598, 425, 598, 425, 598, 460, 576, 486, 540, 486, 434, 486, 434, 486, 434, 486, 434, 486, 434, 364, 434, 364, 434, 364, 434, 364],
    paper: [314, 252, 592, 252, 640, 300, 688, 348, 736, 396, 736, 512, 736, 558, 698, 596, 652, 596, 474, 596, 474, 756, 474, 778, 456, 796, 434, 796, 314, 796, 292, 796, 274, 778, 274, 756, 274, 292, 274, 270, 292, 252, 314, 252,
      464, 376, 554, 376, 567, 376, 578, 387, 578, 400, 578, 458, 578, 471, 567, 482, 554, 482, 464, 482, 451, 482, 440, 471, 440, 458, 440, 400, 440, 387, 451, 376, 464, 376],
  };
  const STEPS = { M: 2, L: 2, C: 6, Z: 0 };
  function shape(t) {
    let at = 0, d = '';
    for (const op of SHAPES.ops) { d += op; for (let i = 0; i < STEPS[op]; i++, at++) d += (i ? ' ' : '') + mix(SHAPES.letter[at], SHAPES.paper[at], t).toFixed(1); }
    return d;
  }

  /* The paper airplane: five points in space -------------------------------- */

  const DART = { nose: [64, 0, 0], tail: [-30, 0, 0], far: [-54, 9, -38], near: [-54, 9, 38], keel: [-24, -27, 0] };
  /** Where each point lands on the page: rolled about its own length, then turned the way it flies. */
  function pose({ x, y, angle, roll, big }) {
    const a = roll + 0.56, c = Math.cos(angle), s = Math.sin(angle), out = {};
    for (const [name, [px, py, pz]] of Object.entries(DART)) {
      const up = py * Math.cos(a) - pz * Math.sin(a);
      out[name] = [x + (px * c + up * s) * big, y + (px * s - up * c) * big, py * Math.sin(a) + pz * Math.cos(a)];
    }
    return out;
  }
  const between = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t)];
  /** A closed shape with softened corners. */
  function round(points, r) {
    const n = points.length, toward = (a, b) => { const l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return between(a, b, Math.min(r / l, 0.5)); };
    return points.map((p, i) => { const a = toward(p, points[(i + n - 1) % n]), b = toward(p, points[(i + 1) % n]); return `${i ? 'L' : 'M'}${a[0].toFixed(1)} ${a[1].toFixed(1)}Q${p[0].toFixed(1)} ${p[1].toFixed(1)} ${b[0].toFixed(1)} ${b[1].toFixed(1)}`; }).join('') + 'Z';
  }
  const isFlipped = ([a, b, c]) => (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) > 0;

  const flight = { points: [], cross: 0.5, px: 0, py: 0 };
  const FLOOR = 235, LAND = { x: 476, y: FLOOR - 22.9 * 2.7, big: 2.7 }, END = 0.8; // END: how big the finished logo is beside the letter

  /** In from the left behind the P, through the portal, up, over the top, back down and onto the logo. */
  function plan() {
    const left = 150 - size.x / size.unit, right = left + size.w / size.unit, top = 130 - size.y / size.unit;
    const px = flight.px = Math.min(mix(736, right, 0.52), 1330), py = flight.py = 430, over = Math.max(top + 120, -460), room = Math.min(right - px + 70, 330);
    const stops = [ // x, y, and the way it is heading there
      [left - 260, 690, 900, -40], [px, py, 700, -70], [px + room, mix(py, over, 0.55), 0, -520], [px - 120, over, -820, 0], [mix(left, 274, 0.62), mix(over, LAND.y, 0.5), 0, 420], [LAND.x, LAND.y, 520, 26],
    ];
    let d = `M${stops[0][0]} ${stops[0][1]}`;
    stops.slice(1).forEach(([x, y, dx, dy], i) => { const [ax, ay, adx, ady] = stops[i]; d += `C${ax + adx / 2} ${ay + ady / 2} ${x - dx / 2} ${y - dy / 2} ${x} ${y}`; });
    probe.setAttribute('d', d);
    const long = probe.getTotalLength(), n = 320;
    let turned = 0;
    flight.points = Array.from({ length: n + 1 }, (_, i) => { const p = probe.getPointAtLength(long * i / n); return { x: p.x, y: p.y }; });
    flight.points.forEach((p, i, all) => {
      const a = all[Math.max(i - 1, 0)], b = all[Math.min(i + 1, n)], angle = Math.atan2(b.y - a.y, b.x - a.x);
      p.angle = i ? all[i - 1].angle + Math.atan2(Math.sin(angle - all[i - 1].angle), Math.cos(angle - all[i - 1].angle)) : angle;
    });
    flight.cross = flight.points.findIndex((p) => p.x >= px) / n;
    flight.turns = [flight.points.findIndex((p) => p.angle < -2.6) / n, 0.86]; // where it rolls upright again
  }
  function along(s) {
    const at = clamp(s, 0, 1) * (flight.points.length - 1), i = Math.min(Math.floor(at), flight.points.length - 2), a = flight.points[i], b = flight.points[i + 1], t = at - i;
    return { x: mix(a.x, b.x, t), y: mix(a.y, b.y, t), angle: mix(a.angle, b.angle, t) };
  }

  /* Setting the stage ------------------------------------------------------- */

  const make = (parent, name, attrs) => { const el = document.createElementNS(SVG, name); for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v); parent.append(el); return el; };
  const show = (el, isOn) => { el.style.display = isOn ? '' : 'none'; };
  const ink = { stroke: INK, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' };

  const behind = $('behind'), above = $('above');
  const paperLow = make(behind, 'g', {}), trail = make(behind, 'path', { fill: 'none', stroke: PAPER, 'stroke-width': 9, 'stroke-linecap': 'round' });
  const portal = make(behind, 'g', {}), planeCut = make(behind, 'g', { 'clip-path': 'url(#cut-in)' }), plane = make(planeCut, 'g', {});
  const paperHigh = make(above, 'g', {}), taps = make(above, 'path', { fill: 'none', ...ink, 'stroke-width': 11 });
  const cuts = make(behind, 'defs', {}), before = make(make(cuts, 'clipPath', { id: 'cut-in' }), 'rect', { x: -9000, y: -9000, width: 1, height: 18000 }), after = make(make(cuts, 'clipPath', { id: 'cut-out' }), 'rect', { x: 0, y: -9000, width: 9000, height: 18000 });
  const facets = Object.fromEntries([paperLow, paperHigh].map((g, i) => [i ? 'high' : 'low', Array.from({ length: 4 }, () => make(g, 'path', { ...ink }))]));

  // A stubby little plane, nose to the right. (0, 0) is its middle.
  plane.innerHTML = `<g stroke="${INK}" stroke-width="7" stroke-linejoin="round" stroke-linecap="round">
    <path d="M-4 -22 L-30 -56 H-10 L30 -20 Z" fill="#1B57A6"/><path d="M-66 -8 L-88 -48 H-66 L-34 -14 Z" fill="${COBALT}"/>
    <path d="M-80 2 C-78 -16 -54 -22 -30 -23 H28 C58 -23 80 -10 82 4 C82 18 60 26 30 26 H-30 C-60 26 -80 18 -80 2 Z" fill="${PAPER}"/>
    <path d="M-79 6 C-40 14 40 14 81 6 C78 20 56 26 30 26 H-30 C-58 26 -77 18 -79 6 Z" fill="${CRIMSON}" stroke="none"/><path d="M-80 2 C-78 -16 -54 -22 -30 -23 H28 C58 -23 80 -10 82 4 C82 18 60 26 30 26 H-30 C-60 26 -80 18 -80 2 Z" fill="none"/>
    <path d="M36 -22 C52 -20 66 -12 71 -3 H40 Q35 -3 35 -8 Z" fill="#A9CDF5" stroke-width="6"/><circle cx="-34" cy="-6" r="6.5" fill="#A9CDF5" stroke-width="5"/><circle cx="-12" cy="-6" r="6.5" fill="#A9CDF5" stroke-width="5"/><circle cx="10" cy="-6" r="6.5" fill="#A9CDF5" stroke-width="5"/>
    <path d="M12 12 L-26 56 H-2 L42 14 Z" fill="${COBALT}"/><ellipse class="prop" cx="88" cy="4" rx="5" ry="30" fill="${PAPER}" stroke-width="5"/><circle cx="86" cy="4" r="8" fill="${ORANGE}" stroke-width="6"/></g>`;
  const prop = plane.querySelector('.prop');

  // Rings of torn orange paper, darker the deeper you look.
  const rings = [[214, ORANGE, 11], [172, '#F3B27B', 7], [134, '#C4661A', 7], [96, '#7C3A0C', 6], [60, INK, 0]].map(([r, fill, line], i) => {
    const next = random(70 + i), n = 30 - i * 3;
    return { r, el: make(portal, 'path', { ...ink, fill, 'stroke-width': line }), spin: i % 2 ? -1 : 1, jag: Array.from({ length: n }, (_, k) => 1 + (k % 2 ? 0.07 : -0.06) + (next() - 0.5) * 0.1) };
  });
  // Scraps that fly off when something goes through.
  const bits = Array.from({ length: 12 }, (_, i) => { const next = random(300 + i); return { el: make(portal, 'path', { ...ink, fill: i % 3 ? ORANGE : '#F3B27B', 'stroke-width': 6 }), a: next() * 6.283, far: 150 + next() * 260, big: 12 + next() * 20, turn: next() * 9 }; });

  const part = (name) => [...$('color').querySelectorAll('.' + name)];
  const sheets = { tile: part('tile')[0], shadow: part('shadow')[0], back: part('back')[0], rims: part('rim'), front: part('front')[0], fold: part('fold')[0], dash: part('dash')[0] };
  const letter = $('letter'), pane = $('pane'), world = $('world'), turnEl = $('turn'), slabs = [...document.querySelectorAll('.slab')];

  // The lines that rush toward the action in a comic.
  $('focus').innerHTML = (() => {
    const next = random(3);
    return `<path d="${Array.from({ length: 120 }, (_, i) => {
      const a = (i + next() * 0.9) / 120 * 2 * Math.PI, w = 0.004 + next() * 0.016, r = 40 + next() * 26, at = (r, a) => `${(r * Math.cos(a)).toFixed(1)} ${(r * Math.sin(a)).toFixed(1)}`;
      return `M${at(r, a)}L${at(190, a - w)}L${at(190, a + w)}Z`;
    }).join('')}"/>`;
  })();
  $('boom').innerHTML = (() => {
    const next = random(12), points = Array.from({ length: 36 }, (_, i) => {
      const a = i / 36 * 2 * Math.PI, r = i % 2 ? 144 + next() * 10 : 184 + next() * 34;
      return `${(220 + r * Math.cos(a)).toFixed(1)},${(220 + r * Math.sin(a)).toFixed(1)}`;
    }).join(' ');
    return `<svg viewBox="0 0 440 440"><defs><pattern id="dots" width="11" height="11" patternUnits="userSpaceOnUse"><circle cx="5.5" cy="5.5" r="3" fill="#F3B27B"/></pattern><radialGradient id="fade"><stop offset=".55" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff"/></radialGradient><mask id="rim"><rect width="440" height="440" fill="url(#fade)"/></mask></defs><polygon points="${points}" transform="translate(-10 11)" fill="#141312" stroke="#141312" stroke-width="7" stroke-linejoin="round"/><polygon points="${points}" fill="#E87E24"/><polygon points="${points}" fill="url(#dots)" mask="url(#rim)"/><polygon points="${points}" fill="none" stroke="#141312" stroke-width="7" stroke-linejoin="round"/></svg>`;
  })();
  const CLOUD = 'M22 62 C-2 64 -6 34 18 31 C16 6 50 0 60 21 C74 2 106 12 102 35 C128 34 128 64 102 62 Z';
  const clouds = [[0.09, 0.2, 2.1, 0.5], [0.29, 0.86, 1.5, 0.8], [0.67, 0.13, 1.3, 0.35], [0.93, 0.8, 2.5, 1], [0.02, 0.64, 1.1, 0.4], [0.8, 0.46, 1, 0.3]].map(([x, y, big, deep]) => ({ x, y, big, deep, el: make($('clouds'), 'path', { d: CLOUD, ...ink, fill: PAPER, 'stroke-width': 4.5 }) }));

  /* One moment --------------------------------------------------------------- */

  const START = { code: 0, find: 0, swarm: 0, caps: 0, merge: 0, clock: 0, pop: 0, shape: 0, fly: 0, portal: 0, touch: 0, world: 0, back: 0, shadow: 0, dash: 0, fold: 0, apart: 0, look: 0, slam: 0, boom: 0, spin: 0 };

  function paint(now) {
    const s = { ...START, ...now }, { w, h, unit } = size, px = (n) => n.toFixed(1) + 'px';

    const isCode = s.pop < 1;
    show(canvas, isCode);
    if (isCode && s.merge < 1) paintMess(s);
    else if (isCode) { pen.setTransform(1, 0, 0, 1, 0, 0); pen.fillStyle = INK; pen.fillRect(0, 0, canvas.width, canvas.height); }

    // The sky opens out of the new letter.
    const isSky = s.merge === 1, wipe = ease.both(seg(s.pop, 0.12, 1)), middle = [size.x + 355 * unit, size.y + 394 * unit];
    show($('sky'), isSky);
    $('sky').style.clipPath = wipe < 1 ? `circle(${px(wipe * Math.hypot(w, h) * 0.62)} at ${px(middle[0] + 16)} ${px(middle[1] + 16)})` : 'none';
    const flash = seg(s.pop, 0, 0.25) * (1 - seg(s.pop, 0.45, 1)), hit = s.boom * (1 - seg(s.boom, 0.55, 1));
    $('focus').style.opacity = Math.max(flash, hit, 0.1 * wipe).toFixed(3);
    $('focus').style.transform = `scale(${(1.5 - 0.4 * wipe + 0.5 * hit).toFixed(3)}) rotate(${(s.fly * 14 + s.slam * 20).toFixed(2)}deg)`;
    for (const c of clouds) {
      const x = (c.x - s.fly * 0.34 * c.deep + 1.2) % 1.2 - 0.6, y = c.y - 0.5, push = 1 + 0.9 * ease.out(s.boom) / (Math.hypot(x, y) || 1); // the last bang blows them away
      c.el.setAttribute('transform', `translate(${((0.5 + x * push) * w).toFixed(1)} ${((0.5 + y * push) * h).toFixed(1)}) scale(${(c.big * clamp(w / 1000, 0.55, 1.3) * ease.over(seg(s.pop, 0.35, 0.9))).toFixed(3)}) translate(-60 -34)`);
    }

    // The letter, and the paper it turns into
    const isOut = s.merge === 1, slam = ease.in(s.slam), open = ease.both(s.apart) * (1 - slam);
    const grown = mix(0.35, mix(1.42, 1, ease.both(s.shape)), ease.over(seg(s.pop, 0, 0.6))) * mix(1, END, slam);
    show($('flip'), isOut);
    letter.setAttribute('d', shape(ease.both(s.shape)));
    const squash = Math.sin(Math.PI * Math.min(s.touch * 1.6, 1)) * 0.09 - Math.sin(Math.PI * seg(s.touch, 0.6, 1)) * 0.03;
    const y = open * mix(14, 34, s.look) + 360 * ease.both(s.slam) + s.spin, tilt = 13 * open - 12 * Math.sin(Math.PI * s.slam), isFront = Math.cos(y * Math.PI / 180) > 0;
    turnEl.style.transform = `rotateX(${tilt.toFixed(2)}deg) rotateY(${y.toFixed(2)}deg) scale(${(grown * (1 + 0.05 * squash + 0.16 * Math.sin(Math.PI * s.slam) - 0.05 * open)).toFixed(4)}, ${(grown * (1 - squash + 0.16 * Math.sin(Math.PI * s.slam) - 0.05 * open)).toFixed(4)})`;
    show($('color'), isFront); show($('paper-side'), !isFront); show(pane, s.back === 1);

    const place = (el, x, down, near, far, dx = 0, dy = 0) => { el.style.transform = `translate3d(${px((x + dx * open) * unit)}, ${px((down + dy * open) * unit)}, ${px(mix(near, far, open) * unit * 1.35)})`; };
    const slid = ease.both(seg(s.back, 0.42, 1)), dropped = ease.both(seg(s.shadow, 0.42, 1)), isWhole = s.slam === 1;
    place(sheets.shadow, 42 * dropped, 40 * dropped, -26, -26); sheets.shadow.style.opacity = dropped && (!open && (!s.slam || isWhole)) ? 1 : 0; // a shadow needs something to fall on
    place(sheets.back, -54 * slid, -36 * slid, -20, -250, -70, -6); sheets.back.style.opacity = slid ? 1 : 0;
    sheets.rims.forEach((el, i) => { place(el, 0, 0, -3 * (4 - i), -3 * (4 - i)); el.style.opacity = s.back === 1 ? 1 : 0; }); // solid, so not while you can still see through the letter
    place(sheets.front, 0, 0, 0, 0);
    place(sheets.fold, 0, 0, 1.5, 230, 40, -44); sheets.fold.style.opacity = s.fold === 1 ? 1 : 0;
    place(sheets.dash, 0, 0, 1.5, 300, -60, 40); sheets.dash.style.opacity = s.dash === 1 ? 1 : 0;
    // Once it has landed, the tile turns with everything else.
    sheets.tile.style.opacity = isWhole ? 1 : 0;
    sheets.tile.style.transform = `translateZ(${px(-40 * unit)}) scale(${(1 + 40 * unit / 1500).toFixed(4)})`;
    $('tile-back').style.opacity = isWhole ? 1 : 0;
    slabs.forEach((el, i) => { el.style.transform = `translateZ(${px(-3.5 * (i + 1) * unit)})`; el.style.opacity = isWhole ? 0 : 1; });

    // The world around it: opens where the airplane lands, and shrinks into the tile at the end.
    const cover = 1.2 * Math.max(w, h * 1.1) / 2 / (350 * unit), opened = ease.both(s.world);
    show(world, isOut && s.world > 0 && !isWhole);
    // It ends exactly where the tile does: the logo shrinks toward its own foot, a little below the tile's middle.
    world.style.transform = `translate(${(-1.71 * (1 - END) * slam).toFixed(3)}%, ${(38.38 * (1 - END) * slam).toFixed(3)}%) scale(${mix(cover, END, slam).toFixed(4)})`; $('grain').style.opacity = 1 - slam;
    world.style.clipPath = opened < 1 ? `circle(${px(opened * Math.hypot(w, h) * 0.75 / cover)} at 47% 38%)` : 'none';
    $('boom').style.transform = `translate(-50%, -50%) scale(${(s.boom ? ease.over(seg(s.boom, 0, 0.55)) : 0).toFixed(4)}) rotate(${(-26 + 26 * ease.out(s.boom)).toFixed(2)}deg)`;

    paintAir(s);
  }

  function paintAir(s) {
    const isFlying = s.fly > 0 && s.fold < 1 && s.merge === 1;
    for (const el of [behind, above]) show(el, isFlying);
    if (!isFlying) return;
    const at = along(s.fly), { px, py, cross } = flight, t = s.fly * 60;

    // The little plane, cut off where the portal swallows it
    const isIn = at.x < px + 120 && s.fly < cross + 0.1;
    show(planeCut, isIn);
    before.setAttribute('width', px + 9000); after.setAttribute('x', px);
    if (isIn) { plane.setAttribute('transform', `translate(${at.x.toFixed(1)} ${at.y.toFixed(1)}) rotate(${(at.angle * 57.3 + 3 * Math.sin(t)).toFixed(2)}) scale(1.36)`); prop.setAttribute('ry', (4 + 27 * Math.abs(Math.cos(t * 5))).toFixed(1)); }

    // The portal
    const wide = ease.over(s.portal);
    show(portal, s.portal > 0);
    if (s.portal > 0) {
      const spin = s.fly * 9 + s.clock * 0.5, through = Math.exp(-(((s.fly - cross) / 0.035) ** 2)), ripped = seg(s.fly, cross - 0.01, cross + 0.13);
      rings.forEach(({ r, el, spin: way, jag }, i) => {
        const big = r * wide * (1 + 0.13 * through);
        el.setAttribute('d', jag.map((k, n) => { const a = n / jag.length * 6.2832 + spin * way * (0.5 + i * 0.25); return `${n ? 'L' : 'M'}${(px + i * 9 * wide + big * k * Math.cos(a) * 0.52).toFixed(1)} ${(py + big * k * Math.sin(a)).toFixed(1)}`; }).join('') + 'Z');
      });
      for (const { el, a, far, big, turn } of bits) {
        const out = ease.out(ripped) * far + 110, x = px + Math.cos(a) * out * 0.8, y = py + Math.sin(a) * out + ripped * ripped * 150, k = big * (ripped > 0 ? 1 - ripped : 0), r = turn + ripped * 7;
        el.setAttribute('d', k < 1.5 ? '' : [0, 2.1, 4].map((q, n) => `${n ? 'L' : 'M'}${(x + k * Math.cos(q + r)).toFixed(1)} ${(y + k * Math.sin(q + r)).toFixed(1)}`).join('') + 'Z');
      }
    }

    // A dashed line where it has been
    let d = '';
    const n = flight.points.length - 1;
    for (let i = Math.max(Math.ceil((s.fly - 0.34) * n / 5) * 5, 0); i < s.fly * n - 9; i += 5) {
      const a = flight.points[i], b = flight.points[Math.min(i + 2, n)], isGap = a.x > px - 70 && a.x < px + 130 && Math.abs(i / n - cross) < 0.1;
      if (!isGap) d += `M${a.x.toFixed(0)} ${a.y.toFixed(0)}L${b.x.toFixed(0)} ${b.y.toFixed(0)}`;
    }
    trail.setAttribute('d', s.world ? '' : d);

    // Paper from here on. It is five points in space until it lands, then every piece finds its place in the logo.
    const isPaper = s.fly > cross - 0.06;
    for (const g of [paperLow, paperHigh]) show(g, isPaper);
    if (!isPaper) return;
    const [up, down] = flight.turns, roll = Math.PI * (ease.both(seg(s.fly, up, up + 0.13)) + ease.both(seg(s.fly, down - 0.02, down + 0.1)));
    const level = seg(s.fly, 0.94, 1), landed = at.angle + Math.PI * 2, q = pose({ x: at.x, y: at.y, angle: mix(landed, 0, level * level), roll: roll + 0.72 * ease.both(seg(s.back, 0, 0.8)), big: mix(1.5, LAND.big, ease.both(seg(s.fly, cross + 0.05, 1))) });
    if (s.fly === 1) { const rest = FLOOR - Math.max(...Object.values(q).map((p) => p[1])); for (const p of Object.values(q)) p[1] += rest; } // it stays on the P while the wing opens toward you
    const isLeaving = s.fly < cross + 0.09;
    paperLow.setAttribute('clip-path', isLeaving ? 'url(#cut-out)' : 'none');

    const wing = (tip, goal, t, lift) => {
      const e = ease.both(t), up = Math.sin(Math.PI * e) * lift;
      return [q.nose, q.tail, tip].map((p, i) => { const [x, y] = between(p, goal[i], e); return [x, y - up]; });
    };
    const blue = wing(q.far, [[700, 410], [300, 300], [400, 640]], seg(s.back, 0, 0.6), 36), dark = wing(q.keel, [[690, 430], [310, 330], [430, 700]], seg(s.shadow, 0, 0.6), 0);
    const orange = wing(q.near, [[736, 396], [592, 252], [592, 396]], s.fold, 90);
    const strip = [[0.08, 'tail'], [0.23, 'tail'], [0.23, 'near'], [0.08, 'near']].map(([t, name], i) => {
      const e = ease.both(s.dash), [x, y] = between(between(q[name], q.nose, t), [[334, 688], [414, 688], [414, 724], [334, 724]][[0, 1, 2, 3][i]], e);
      return [x - Math.sin(Math.PI * e) * 210, y];
    });
    const depth = (...names) => names.reduce((sum, name) => sum + q[name][2], 0) / names.length;
    const blueOver = isFlipped(blue) !== isFlipped([q.nose, q.tail, q.far]), line = (goal, t) => mix(6.5 * q.nose.length / 3 * 1.6, goal, ease.both(t));
    const list = [
      { d: round(blue, 3), fill: blueOver ? COBALT : '#F3A35C', line: line(20, s.back), depth: depth('far'), isLow: blueOver || seg(s.back, 0, 0.6) > 0.55, isGone: s.back >= 0.62 },
      { d: round(dark, 3), fill: s.shadow > 0.3 ? INK : '#B85A12', line: line(20, s.shadow), depth: depth('keel') * 0.5, isLow: s.shadow > 0.3, isGone: s.shadow >= 0.62 },
      { d: round(orange, mix(3, 25, s.fold)), fill: ORANGE, line: line(28, s.fold), depth: depth('near'), isLow: false, isGone: s.fold === 1 },
      { d: round(strip, mix(2, 10, s.dash)), fill: CRIMSON, line: line(18, s.dash) * (s.dash ? 1 : 0.5), depth: depth('near') + 0.1, isLow: false, isGone: s.dash === 1 || (depth('near') < 0 && !s.touch) },
    ].sort((a, b) => a.depth - b.depth);
    for (const [name, slots] of Object.entries(facets)) slots.forEach((el, i) => {
      const f = list[i], isHere = !f.isGone && (isLeaving || f.isLow ? 'low' : 'high') === name;
      show(el, isHere);
      if (isHere) { el.setAttribute('d', f.d); el.setAttribute('fill', f.fill); el.setAttribute('stroke-width', f.line.toFixed(1)); }
    });

    // Three quick lines where it touches down
    const tap = seg(s.touch, 0, 0.7);
    taps.setAttribute('d', tap > 0 && tap < 1 ? [[-1, -0.25], [-0.86, -0.7], [1, -0.25], [0.86, -0.7]].map(([x, y]) => { const a = 180 + 60 * ease.out(tap), b = a + 74 * (1 - tap); return `M${470 + x * a} ${244 + y * a * 0.5}L${470 + x * b} ${244 + y * b * 0.5}`; }).join('') : '');
  }

  function measure() {
    const all = screenEl.getBoundingClientRect(), was = rig.style.transform;
    rig.style.transform = 'none';
    const r = rig.getBoundingClientRect();
    rig.style.transform = was;
    Object.assign(size, { w: all.width, h: all.height, x: r.left - all.left, y: r.top - all.top, unit: r.width / 700 });
    size.dpr = Math.min(devicePixelRatio || 1, 2, Math.sqrt(5.2e6 / (all.width * all.height)));
    canvas.width = Math.round(all.width * size.dpr); canvas.height = Math.round(all.height * size.dpr);
    $('clouds').setAttribute('viewBox', `-16 -16 ${all.width + 32} ${all.height + 32}`); // the sky is a little bigger than the screen, so it can shake
    layOut(); plan();
  }

  return { paint, measure, size, flight, get found() { return mess.letters.length; } };
})();

/* Scrolling through it ------------------------------------------------------ */

(() => {
  const section = $('parts'), screenEl = $('scene-screen');
  $('find-icon').innerHTML = doodle('magnifier', { size: 34 });
  if (calm.matches) {
    section.classList.add('still');
    sketch($('pencil'), { amount: 4, seed: 500 })(1);
    return;
  }
  sketch($('pencil'), { amount: 4, seed: 500 })(1);

  for (const g of document.querySelectorAll('#leads g')) for (const [i, p] of [...g.children].entries()) { p.setAttribute('d', rough(p.getAttribute('d'), 3, 620 + i)); p.setAttribute('pathLength', 1); }

  // The sudden things run on their own clock once you pass them, so they are sudden however slowly you scroll.
  const quick = { find: [0.13, 0.7], merge: [0.325, 0.34], pop: [0.325, 0.75], portal: [0.435, 0.4], touch: [0.625, 0.5], world: [0.63, 0.7], slam: [0.885, 0.62], boom: [0.885, 0.7] };
  const after = { pop: 'merge', boom: 'slam', world: 'touch' }; // these wait for another to finish
  const at = Object.fromEntries(Object.keys(quick).map((name) => [name, 0])), spin = { at: 0, speed: 0, goal: 0 };
  let clock = 0, isBusy = false, isHit = false, isFirst = true;

  const [taleA, taleB] = document.querySelectorAll('.tale'), [two, three] = document.querySelectorAll('.scene .line'), find = $('find'), again = document.querySelector('.again-note');
  const jobs = [...$('jobs').children].map((li) => [li, document.querySelector(`#leads [data-job="${li.dataset.job}"]`)]), say = (el, isOn) => el.classList.toggle('on', isOn);
  const JOBS = { back: [0.65, 0.7], shadow: [0.7, 0.75], dash: [0.75, 0.8], fold: [0.8, 0.85] };

  function drive(p, dt = 0) {
    isBusy = false;
    for (const [name, [from, time]] of Object.entries(quick)) {
      const first = after[name], last = Object.keys(after).find((k) => after[k] === name);
      let goal = p > from ? 1 : 0;
      if (name === 'portal' && p > 0.575) goal = 0;
      if (goal && first && at[first] < (name === 'world' ? 0.3 : 1)) goal = 0;
      if (!goal && last && at[last] > 0 && name !== 'touch') goal = 1; // backward, in the opposite order
      if (isFirst) at[name] = p > from && !(name === 'portal' && p > 0.575) ? 1 : 0;
      else if (at[name] !== goal) { at[name] = clamp(at[name] + Math.sign(goal - at[name]) * dt / time, 0, 1); isBusy = true; }
    }
    isFirst = false;
    const swarm = seg(p, 0.2, 0.325);
    if (swarm > 0 && at.merge < 1) { clock += dt; isBusy = true; }

    if (spin.at !== spin.goal) {
      spin.speed += (90 * (spin.goal - spin.at) - 15 * spin.speed) * dt; spin.at += spin.speed * dt;
      if (Math.abs(spin.goal - spin.at) < 0.1 && Math.abs(spin.speed) < 1) spin.at = spin.goal = spin.speed = 0; // a full turn is where it began
      isBusy = true;
    }

    const { cross } = story.flight, toPortal = seg(p, 0.42, 0.525), home = seg(p, 0.525, 0.625), glide = home + home ** 2 - home ** 3;
    story.paint({
      code: seg(p, 0, 0.13), find: at.find, swarm, caps: seg(p, 0.27, 0.315), merge: at.merge, clock, pop: at.pop, shape: seg(p, 0.36, 0.4),
      fly: home > 0 ? mix(cross, 1, glide) : toPortal * cross, portal: at.portal, touch: at.touch, world: at.world,
      ...Object.fromEntries(Object.entries(JOBS).map(([name, [a, b]]) => [name, seg(p, a, b)])),
      apart: seg(p, 0.855, 0.885), look: seg(p, 0.855, 0.9), slam: at.slam, boom: at.boom, spin: spin.at,
    });

    // Words come and go by themselves, so none is ever caught halfway.
    say(taleA, p > 0.02 && p < 0.125); say(taleB, at.find > 0.3 && p < 0.215);
    say(find, at.find > 0 && at.pop === 0); $('find-word').textContent = p > 0.292 ? 'P' : 'p'; $('find-count').textContent = `${story.found} found`;
    say(two, p > 0.645 && p < 0.862); say(three, at.boom > 0.3); say(again, at.boom > 0.8);
    for (const [li, lead] of jobs) { const isOn = p > JOBS[li.dataset.job][0] + 0.02 && p < 0.858; say(li, isOn); say(lead, isOn && p > JOBS[li.dataset.job][0] + 0.04); }

    const { px, py } = story.flight, { unit } = story.size, word = seg(p, 0.518, 0.56), fwip = $('fwip');
    fwip.style.opacity = word > 0 && word < 1 ? 1 : 0;
    fwip.style.transform = `translate(${Math.min((px - 230) * unit, story.size.w - story.size.x - fwip.offsetWidth * 0.56).toFixed(1)}px, ${((py - 130 - 350) * unit).toFixed(1)}px) translate(-50%, -50%) rotate(-9deg) scale(${(ease.over(seg(word, 0, 0.3)) * (1 - ease.in(seg(word, 0.75, 1)))).toFixed(3)})`;

    const isDone = at.slam === 1;
    $('flip').tabIndex = isDone ? 0 : -1; $('flip').classList.toggle('ready', isDone);
    if (isDone !== isHit) { isHit = isDone; screenEl.classList.toggle('hit', isHit); }
  }

  new ResizeObserver(() => story.measure()).observe(screenEl);
  story.measure();
  const show = new Glide(section, drive, { lead: 0.75, busy: () => isBusy });
  $('flip').onclick = () => {
    spin.goal += 360;
    screenEl.classList.remove('hit'); screenEl.offsetWidth; screenEl.classList.add('hit');
    show.wake();
  };
  document.fonts?.ready.then(() => show.wake());
})();
