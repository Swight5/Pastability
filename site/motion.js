'use strict';
/* Pencil lines, the comic strip and the orange cursor. Uses $, calm, clamp, Glide, clips and card from app.js. */

const SVG = 'http://www.w3.org/2000/svg';
const wide = matchMedia('(min-width: 861px)');
const seg = (p, a, b) => clamp((p - a) / (b - a), 0, 1);
const mix = (a, b, t) => a + (b - a) * t;
const ease = {
  in: (t) => t * t * t,
  out: (t) => 1 - (1 - t) ** 3,
  both: (t) => t < 0.5 ? 4 * t * t * t : 1 - (2 - 2 * t) ** 3 / 2,
  over: (t) => 1 + 2.4 * (t - 1) ** 3 + 1.4 * (t - 1) ** 2,
};
const random = (seed) => () => { // mulberry32: the same wobble on every visit
  seed = seed + 0x6D2B79F5 | 0;
  let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
  return ((t ^ t >>> 14) >>> 0) / 4294967296;
};

/* Pencil lines ----------------------------------------------------------- */

const probe = document.createElementNS(SVG, 'path');

/** Redraws a clean path the way a hand would: slightly off, never twice the same. */
function rough(d, amount, seed, step = 9) {
  const next = random(seed);
  return d.match(/M[^M]*/g).map((part) => {
    probe.setAttribute('d', part);
    const length = probe.getTotalLength(), n = Math.max(2, Math.round(length / step));
    const knots = Array.from({ length: Math.ceil(n / 5) + 2 }, () => [next() - 0.5, next() - 0.5]);
    let out = '';
    for (let i = 0; i <= n; i++) {
      const p = probe.getPointAtLength(length * i / n), k = Math.floor(i / 5), f = (i % 5) / 5, s = f * f * (3 - 2 * f);
      const x = p.x + mix(knots[k][0], knots[k + 1][0], s) * 2 * amount, y = p.y + mix(knots[k][1], knots[k + 1][1], s) * 2 * amount;
      out += `${i ? 'L' : 'M'}${x.toFixed(1)} ${y.toFixed(1)}`;
    }
    return out;
  }).join('');
}

/** Turns an SVG's paths into pencil, and gives back a function that draws them from 0 to 1. */
function sketch(svg, { amount = 2.2, seed = 7, again = true } = {}) {
  const lines = [];
  [...svg.querySelectorAll('path')].filter((p) => !p.closest('defs') && !p.matches('.real')).forEach((p, i) => {
    const d = p.getAttribute('d');
    p.setAttribute('d', rough(d, amount, seed + i));
    if (p.matches('.wash, .sheet, .base')) return p.classList.add('fills');
    p.setAttribute('pathLength', 1);
    lines.push([p]);
    if (p.classList.contains('paper')) { // the fill waits for the line around it
      const fill = p.cloneNode();
      fill.removeAttribute('pathLength');
      fill.setAttribute('class', 'fills blank');
      p.before(fill);
    }
    if (again && !p.matches('.thin')) {
      const second = p.cloneNode();
      second.setAttribute('d', rough(d, amount * 1.3, seed + i + 90));
      second.classList.add('again');
      p.after(second);
      lines.at(-1).push(second);
    }
  });
  const later = [...svg.querySelectorAll('.fills, text, .hero-arrow')];
  const span = 0.34, last = Math.max(lines.length - 1, 1);
  return (p) => {
    lines.forEach((pair, i) => {
      const from = i / last * (1 - span), t = ease.both(seg(p, from, from + span));
      for (const line of pair) { line.style.strokeDashoffset = 1 - t; line.style.visibility = t > 0.004 ? '' : 'hidden'; }
    });
    later.forEach((el, i) => { el.style.opacity = seg(p, 0.25 + 0.5 * i / later.length, 0.45 + 0.5 * i / later.length); });
  };
}

/** Plays a drawing once, when it comes into view. */
function drawOnSight(svg, { time = 900, wait = 0, ...how } = {}) {
  const draw = sketch(svg, how);
  if (calm.matches) return draw(1);
  draw(0);
  new IntersectionObserver(([e], me) => {
    if (!e.isIntersecting) return;
    me.disconnect();
    let start = 0;
    const step = (now) => {
      start ||= now + wait;
      const t = clamp((now - start) / time, 0, 1);
      draw(t);
      if (t < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  }, { threshold: 0.6 }).observe(svg);
}

for (const svg of document.querySelectorAll('.scrawl')) drawOnSight(svg, { time: 800, wait: 750, amount: 3, again: false });
for (const svg of document.querySelectorAll('.hint .sketch, .free .sketch')) drawOnSight(svg, { time: 700, wait: 1300, amount: 1.2, again: false });
drawOnSight(document.querySelector('.lift'), { time: 1100, amount: 1.6, again: false });

// The line between two sections is inked across the page as you reach it.
for (const [i, block] of [...document.querySelectorAll('.block:not(.drop), .why')].entries()) {
  const edge = document.createElementNS(SVG, 'svg');
  edge.setAttribute('class', 'edge sketch');
  edge.setAttribute('viewBox', '0 0 1400 12');
  edge.setAttribute('preserveAspectRatio', 'none');
  edge.setAttribute('aria-hidden', 'true');
  edge.innerHTML = '<path d="M-4 6H1404"/>';
  block.prepend(edge);
  drawOnSight(edge, { time: 1100, amount: 2.4, seed: 30 + i, again: false });
}

/* The comic strip --------------------------------------------------------- */

const strips = [...document.querySelectorAll('.panel4')].map((li, i) => {
  const draw = sketch(li.querySelector('svg'), { seed: 11 + i * 50 });
  let best = calm.matches ? 1 : 0; // once drawn, it stays drawn
  draw(best);
  if (best) { li.classList.add('done'); return null; }
  return { li, draw, at: 0, get goal() {
    const r = li.getBoundingClientRect();
    return best = Math.max(best, clamp((innerHeight * 0.94 - r.top) / (Math.min(r.height, innerHeight) * 0.95), 0, 1));
  } };
}).filter(Boolean);

let stripFrame = 0;
function drawStrips() {
  if (stripFrame) return;
  let last = 0;
  const step = (now) => {
    const dt = last ? Math.min((now - last) / 1000, 0.05) : 1 / 60;
    last = now;
    let isBusy = false;
    for (const s of strips) {
      if (s.at === 1) continue;
      const goal = s.goal;
      if (goal === s.at) continue;
      s.at += (goal - s.at) * (1 - Math.exp(-6 * dt));
      if (goal - s.at < 0.002) s.at = goal;
      s.draw(s.at);
      if (s.at > 0.8) s.li.classList.add('done');
      isBusy = true;
    }
    stripFrame = isBusy ? requestAnimationFrame(step) : 0;
  };
  stripFrame = requestAnimationFrame(step);
}
if (strips.length) { addEventListener('scroll', drawStrips, { passive: true }); addEventListener('resize', drawStrips); drawStrips(); }

// The same story with the app: you get to send the right one.
const chat = $('chat');
chat.querySelector('.mini').innerHTML = bowl.replace('<svg ', '<svg role="img" aria-label="Picture of noodles" ');
const say = (who, html) => {
  chat.append(Object.assign(document.createElement('li'), { className: who, innerHTML: html }));
  while (chat.children.length > 4) chat.children[0].remove();
};
let reply;
for (const [id, name, bubble, answer] of [
  ['address', 'Paste the address', 'Kitchen door<br>14 Harbour Lane, Unit 3', 'Perfect. Two minutes!'],
  ['bowl', 'Paste the picture of noodles', `<span class="mini">${bowl.replace('<svg ', '<svg role="img" aria-label="Picture of noodles" ')}</span>`, 'Looks great. Which DOOR?'],
]) {
  const b = document.createElement('button');
  b.type = 'button'; b.className = 'pick'; b.dataset.cursor = 'paste';
  b.setAttribute('aria-label', name);
  const face = card(clips.find((c) => c.id === id));
  face.querySelector('.foot-row').innerHTML = `<b>${id === 'address' ? '10:02' : '10:03'}</b><span>Paste</span>`;
  face.querySelector('.pin')?.remove();
  b.append(face);
  b.onclick = () => {
    for (const other of $('after-shelf').children) other.firstChild.classList.toggle('on', other === b);
    say('you', bubble);
    clearTimeout(reply);
    reply = setTimeout(say, calm.matches ? 0 : 750, 'them', answer);
  };
  $('after-shelf').append(b);
}

/* The orange cursor -------------------------------------------------------- */

const cursor = (() => {
  const el = Object.assign(document.createElement('div'), { className: 'cursor' });
  el.setAttribute('aria-hidden', 'true');
  const arrow = 'M3 2 31 26 19 27 14 39Z';
  el.innerHTML = `<svg class="tail"><path/></svg><div class="tip"><svg viewBox="0 0 34 42"><path class="twin" d="${arrow}"/><path d="${arrow}"/></svg></div><span class="tag-note"></span>`;
  document.body.append(el);
  const tip = el.querySelector('.tip'), note = el.querySelector('.tag-note'), tail = el.querySelector('.tail path');
  const s = { x: 0, y: 0, lean: 0, leanSpeed: 0, size: 1, sizeSpeed: 0, nx: 0, ny: 0, down: false, hot: false };
  let past = [], frame = 0, last = 0;

  /** The arrow sits exactly on the pointer. Only its lean, its size and its note have springs. */
  function step(now) {
    const dt = last ? Math.min((now - last) / 1000, 0.04) : 1 / 60;
    last = now;
    past.push([s.x, s.y, now]);
    past = past.filter((p) => now - p[2] < 100);
    const from = past[0], span = Math.max(now - from[2], 16), vx = (s.x - from[0]) / span, vy = (s.y - from[1]) / span;
    const lean = clamp(vx * 9 - vy * 3, -24, 24), size = s.down ? 0.74 : s.hot ? 1.2 : 1;
    for (let i = 0; i < 2; i++) {
      s.leanSpeed += (420 * (lean - s.lean) - 26 * s.leanSpeed) * dt / 2; s.lean += s.leanSpeed * dt / 2;
      s.sizeSpeed += (620 * (size - s.size) - 28 * s.sizeSpeed) * dt / 2; s.size += s.sizeSpeed * dt / 2;
    }
    const k = 1 - Math.exp(-16 * dt);
    s.nx += (s.x - s.nx) * k; s.ny += (s.y - s.ny) * k;
    tip.style.transform = `translate3d(${s.x}px, ${s.y}px, 0) rotate(${s.lean.toFixed(2)}deg) scale(${s.size.toFixed(3)})`;
    note.style.transform = `translate3d(${(s.nx + 26).toFixed(1)}px, ${(s.ny + 34).toFixed(1)}px, 0) rotate(${(-4 + s.lean * 0.4).toFixed(1)}deg)`;
    tail.setAttribute('d', brush());
    const isStill = past.every((p) => p[0] === s.x && p[1] === s.y) && Math.abs(s.leanSpeed) < 0.5 && Math.abs(s.lean) < 0.2 && Math.abs(s.size - size) < 0.004 && Math.hypot(s.x - s.nx, s.y - s.ny) < 0.3;
    frame = isStill ? 0 : requestAnimationFrame(step);
    if (isStill) last = 0;
  }

  /** A stroke that starts thin and gets as wide as you are fast. */
  function brush() {
    const p = past.filter((a, i) => !i || a[0] !== past[i - 1][0] || a[1] !== past[i - 1][1]);
    if (p.length < 4) return '';
    const left = [], right = [];
    p.forEach(([x, y], i) => {
      const [ax, ay] = p[Math.max(i - 1, 0)], [bx, by] = p[Math.min(i + 1, p.length - 1)], l = Math.hypot(bx - ax, by - ay) || 1;
      const w = Math.min(l / 7, 4.5) * i / (p.length - 1), ox = -(by - ay) / l * w, oy = (bx - ax) / l * w;
      left.push(`${(x + 4 + ox).toFixed(1)} ${(y + 5 + oy).toFixed(1)}`); right.unshift(`${(x + 4 - ox).toFixed(1)} ${(y + 5 - oy).toFixed(1)}`);
    });
    return `M${left.join('L')}L${right.join('L')}Z`;
  }

  const wake = () => { if (!frame) frame = requestAnimationFrame(step); };
  const say = (words) => { if (words) note.textContent = words; note.classList.toggle('on', !!words); };
  function look(at) {
    const spot = at?.closest?.('[data-cursor]'), hit = at?.closest?.('a, button, .card');
    s.hot = !!(spot || hit);
    say(spot?.dataset.cursor ?? '');
    el.classList.toggle('off', !!at?.closest?.('input, textarea'));
  }
  /** Short lines that jump out from a click. */
  function snap(x, y) {
    const b = document.createElementNS(SVG, 'svg');
    b.setAttribute('class', 'snap'); b.setAttribute('viewBox', '-50 -50 100 100');
    b.innerHTML = `<path d="${[-155, -115, -75, 145, -40].map((a) => { const c = Math.cos(a * Math.PI / 180), n = Math.sin(a * Math.PI / 180); return `M${c * 16} ${n * 16}L${c * 36} ${n * 36}`; }).join('')}" pathLength="1"/>`;
    b.style.left = x + 'px'; b.style.top = y + 'px';
    b.addEventListener('animationend', () => b.remove());
    el.append(b);
  }
  return { el, s, wake, say, look, snap, clear: () => { past = []; } };
})();

$('stage').dataset.cursor = 'copy';
$('file').dataset.cursor = 'drag me';
$('flip').dataset.cursor = 'flip me';

let isYours = false;
if (!calm.matches && matchMedia('(hover: hover) and (pointer: fine)').matches) {
  const { el, s, wake, look, snap, clear } = cursor;
  let at = null;
  addEventListener('pointermove', (e) => {
    if (e.pointerType === 'touch') return;
    if (!isYours) { isYours = true; clear(); s.nx = e.clientX; s.ny = e.clientY; document.documentElement.classList.add('own-cursor'); }
    [s.x, s.y] = [e.clientX, e.clientY];
    el.classList.add('on');
    // A captured pointer reports the thing that holds it, which is what we want while dragging.
    if (e.target !== at) look(at = e.target);
    wake();
  }, { passive: true });
  addEventListener('pointerdown', (e) => { if (e.pointerType === 'touch') return; s.down = true; snap(e.clientX, e.clientY); wake(); }, { passive: true });
  for (const type of ['pointerup', 'pointercancel']) addEventListener(type, () => { s.down = false; at = null; wake(); }, { passive: true });
  document.documentElement.addEventListener('mouseleave', () => { el.classList.remove('on'); clear(); });
  // The page can move under a still pointer.
  let rest;
  addEventListener('scroll', () => { clearTimeout(rest); rest = setTimeout(() => { if (isYours && !s.down) { look(at = document.elementFromPoint(s.x, s.y)); wake(); } }, 90); }, { passive: true });
}

/* The opening: the cursor shows you how, then it's yours -------------------- */

async function opening() {
  if (calm.matches || scrollY > 40 || document.hidden) return;
  const { el, s, wake, say, snap } = cursor, wait = (ms) => new Promise((r) => setTimeout(r, ms));
  let isOver = false;
  const stop = () => { isOver = true; };
  for (const type of ['pointermove', 'pointerdown', 'keydown', 'wheel', 'touchstart']) addEventListener(type, stop, { once: true, passive: true });
  await wait(1150);
  const glide = (x1, y1, time, bend) => new Promise((done) => {
    const x0 = s.x, y0 = s.y;
    let start = 0;
    const move = (now) => {
      if (isOver) return done();
      start ||= now;
      const t = clamp((now - start) / time, 0, 1), e = ease.both(t), b = Math.sin(Math.PI * e) * bend;
      s.x = mix(x0, x1, e) + b; s.y = mix(y0, y1, e) - b * 0.6;
      wake();
      t < 1 ? requestAnimationFrame(move) : done();
    };
    requestAnimationFrame(move);
  });
  if (!isOver) {
    [s.x, s.y] = [innerWidth * 0.86, innerHeight + 40]; [s.nx, s.ny] = [s.x, s.y];
    el.classList.add('on');
    const next = stage.cards[stage.index + 1], r = next.getBoundingClientRect();
    await glide(Math.min(r.left + r.width * 0.55, innerWidth - 46), r.top + r.height * 0.55, 950, 60);
    if (!isOver) { s.down = true; wake(); await wait(110); s.down = false; snap(s.x, s.y); stage.go(stage.index + 1); wake(); await wait(620); }
    if (!isOver) { const m = stageEl.getBoundingClientRect(); await glide(m.left + m.width / 2 + 40, m.top + m.height * 0.62, 520, 14); }
    if (!isOver) { say('your turn'); wake(); await wait(1700); }
  }
  if (!isYours) { el.classList.remove('on'); say(''); }
}
opening();
