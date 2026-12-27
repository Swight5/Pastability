'use strict';
const $ = (id) => document.getElementById(id);
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const clamp = (v, a, b) => Math.min(Math.max(v, a), b);
// Which app you'd download, and which shortcuts to show. Phones see the Mac's.
const told = navigator.userAgentData?.platform || navigator.platform || '';
const system = /^win/i.test(told) ? 'windows' : /^linux|^chrome ?os/i.test(told) && !/android/i.test(navigator.userAgent) ? 'linux' : 'mac';
document.documentElement.classList.toggle('pc', system !== 'mac');
const quick = (n) => n > 0 && n < 10 ? (system === 'mac' ? '⌃⌘' : 'Alt ⇧ ') + n : '';

/* Sample clips. All made up. ------------------------------------------- */

const boat = `<svg viewBox="0 0 190 132" preserveAspectRatio="xMidYMid slice" width="760" height="528" xmlns="http://www.w3.org/2000/svg"><rect width="190" height="132" fill="#9C8B8E"/><circle cx="132" cy="58" r="27" fill="#E87E24" stroke="#141312" stroke-width="4"/><path d="M-5 84h200v55H-5Z" fill="#2473D8" stroke="#141312" stroke-width="4"/><path d="M34 78h66l-11 20H46Z" fill="#C9372C" stroke="#141312" stroke-width="4" stroke-linejoin="round"/><path d="M66 24v52M66 26l28 44H66" fill="#F6F3EC" stroke="#141312" stroke-width="4" stroke-linejoin="round"/><path d="M18 114q9-8 18 0t18 0M112 110q9-8 18 0t18 0" fill="none" stroke="#F6F3EC" stroke-width="4" stroke-linecap="round"/></svg>`;
const bowl = `<svg viewBox="0 0 190 132" preserveAspectRatio="xMidYMid slice" width="760" height="528" xmlns="http://www.w3.org/2000/svg"><rect width="190" height="132" fill="#E87E24"/><path d="M118 14 86 72M134 18 96 74" stroke="#141312" stroke-width="7" stroke-linecap="round"/><ellipse cx="95" cy="68" rx="58" ry="15" fill="#F6F3EC" stroke="#141312" stroke-width="4"/><circle cx="76" cy="66" r="9" fill="#fff" stroke="#141312" stroke-width="3.5"/><circle cx="76" cy="66" r="3" fill="#E87E24"/><path d="M96 70q8-8 16 0t16 0" fill="none" stroke="#141312" stroke-width="3.5" stroke-linecap="round"/><path d="M37 70c2 28 20 46 38 48h40c18-2 36-20 38-48-20 16-96 16-116 0Z" fill="#2473D8" stroke="#141312" stroke-width="4" stroke-linejoin="round"/></svg>`;
const paper = `<svg viewBox="0 0 64 78" aria-hidden="true"><path d="M6 3h34l18 18v50a4 4 0 0 1-4 4H6a4 4 0 0 1-4-4V7a4 4 0 0 1 4-4Z" fill="#F6F3EC" stroke="#141312" stroke-width="4" stroke-linejoin="round"/><path d="M40 3v14a4 4 0 0 0 4 4h14Z" fill="#E87E24" stroke="#141312" stroke-width="4" stroke-linejoin="round"/><rect x="13" y="50" width="26" height="9" rx="3" fill="#C9372C" stroke="#141312" stroke-width="3"/></svg>`;

const app = { mail: '#3E8BFF', notes: '#F2C230', web: '#35A7E8', code: '#5C6BC0', finder: '#4CB3F0', chat: '#43B85C', draw: '#C9372C' };
const text = (body) => `<div class="what">${body}</div>`;
const link = (host, path) => `<div class="what"><span class="site">${host[0].toUpperCase()}</span><span class="host">${host}</span><span class="small">${path}</span></div>`;
const code = (tag, body) => `<div class="what"><span class="tag">${tag}</span><pre>${body}</pre></div>`;
const color = (hex, rgb) => `<div class="what"><span class="big">${hex}</span><span class="small">${rgb}</span></div>`;
const file = (name, size) => `<div class="what doc">${paper}<b>${name}</b><span class="small">${size}</span></div>`;
const picture = (svg) => `<div class="what pic">${svg.replace('<svg ', '<svg aria-hidden="true" ')}</div>`;

const clips = [
  { id: 'thanks', kind: 'text', pinned: true, app: app.mail, age: 'Monday', name: 'Text, Thanks so much', copy: 'Thanks so much for this!\nTalk soon,\nMina', html: text('Thanks so much for this!\nTalk soon,\nMina') },
  { id: 'address', kind: 'text', pinned: true, mine: true, app: app.notes, age: 'Wednesday', name: 'Text, Kitchen address', copy: 'Kitchen door\n14 Harbour Lane, Unit 3\nRing twice, the bell sticks.', html: text('Kitchen door\n14 Harbour Lane, Unit 3\nRing twice, the bell sticks.') },
  { id: 'menus', kind: 'text', mine: true, app: app.mail, age: '6m', name: 'Text, The new menus arrive on Thursday', copy: 'The new menus arrive on Thursday. Could you check the prices before we print all 200?', html: text('The new menus arrive on Thursday. Could you check the prices before we print all 200?') },
  { id: 'supplier', kind: 'link', app: app.web, age: '24m', name: 'Link, example.com', copy: 'https://example.com/noodles/thick-cut', html: link('example.com', '/noodles/thick-cut') },
  { id: 'bowl', kind: 'image', mine: true, app: app.draw, age: '40m', name: 'Image, a bowl of noodles', image: bowl, html: picture(bowl) },
  { id: 'css', kind: 'code', mine: true, app: app.code, age: '54m', name: 'Code, CSS for the menu', copy: '.menu {\n  columns: 2;\n  color: #141312;\n  /* Prices stay put */\n  break-inside: avoid;\n}', html: code('CSS', '<span class="k">.menu</span> {\n  <span class="v">columns</span>: 2;\n  <span class="v">color</span>: #141312;\n  <span class="c">/* Prices stay put */</span>\n  <span class="v">break-inside</span>: avoid;\n}') },
  { id: 'orange', kind: 'color', mine: true, app: app.draw, age: '1h', tint: '#E87E24', on: '#141312', name: 'Color, orange', copy: '#E87E24', html: color('#E87E24', 'rgb(232, 126, 36)') },
  { id: 'draft', kind: 'file', mine: true, app: app.finder, age: '2h', name: 'File, Menu draft.pdf', copy: 'Menu draft.pdf', isFile: true, html: file('Menu draft.pdf', '2.1 MB') },
  { id: 'shopping', kind: 'text', app: app.notes, age: 'Yesterday', name: 'Text, shopping list', copy: 'Spring onions\nEggs, two trays\nThe thick noodles\nMore paper bags', html: text('Spring onions\nEggs, two trays\nThe thick noodles\nMore paper bags') },
  { id: 'json', kind: 'code', app: app.code, age: 'Yesterday', name: 'Code, JSON', copy: '{\n  "dish": "shoyu",\n  "price": 14,\n  "spicy": false\n}', html: code('JSON', '{\n  <span class="v">"dish"</span>: <span class="k">"shoyu"</span>,\n  <span class="v">"price"</span>: 14,\n  <span class="v">"spicy"</span>: <span class="k">false</span>\n}') },
  { id: 'boat', kind: 'image', app: app.web, age: 'Tuesday', name: 'Image, a boat at sunset', image: boat, html: picture(boat) },
  { id: 'cobalt', kind: 'color', app: app.draw, age: 'Tuesday', tint: '#2473D8', on: '#FFFFFF', name: 'Color, blue', copy: '#2473D8', html: color('#2473D8', 'rgb(36, 115, 216)') },
  { id: 'map', kind: 'link', app: app.web, age: 'Monday', name: 'Link, example.org', copy: 'https://example.org/harbour/opening-hours', html: link('example.org', '/harbour/opening-hours') },
];
const kinds = { text: 'Text', link: 'Links', code: 'Code', image: 'Images', file: 'Files', color: 'Colors' };

function card(clip, key) {
  const el = document.createElement('div');
  el.className = 'card' + (clip.tint ? ' tint' : '');
  if (clip.tint) { el.style.setProperty('--tint', clip.tint); el.style.setProperty('--on', clip.on); }
  el.innerHTML = `<div class="face">${clip.html}<div class="foot-row"><i style="--app:${clip.app}"></i><b>${clip.age}</b><span>${quick(key)}</span></div>${clip.pinned ? '<span class="pin"></span>' : ''}</div>`;
  return el;
}

/* The stage ------------------------------------------------------------- */

/** A row of cards with a large one in the middle. Same sizes and spring as the Mac app. */
class Stage {
  constructor(el, { side = 0.56, reach = 2, gap = 12, turn = 0, lean = 0, onArrive = () => {} } = {}) {
    Object.assign(this, { el, side, reach, gap, turn, lean, onArrive, cards: [], pos: 0, index: 0, speed: 0, spread: 1, frame: 0 });
    new ResizeObserver(() => { this.measure(); this.draw(); }).observe(el);
  }

  show(cards, index) {
    this.cards = cards;
    this.el.replaceChildren(...cards);
    this.index = this.pos = clamp(index, 0, Math.max(cards.length - 1, 0));
    this.speed = 0;
    this.measure();
    this.deal();
    this.mark();
  }

  measure() {
    this.width = this.cards[0]?.offsetWidth || 236;
    this.pitch = this.width * this.side + this.gap;
  }

  /** Cards start gathered behind the middle one and slide out to the sides. */
  deal() {
    this.spread = calm.matches ? 1 : 0;
    this.run();
  }

  go(index) {
    index = clamp(index, 0, this.cards.length - 1);
    if (index !== this.index) { this.index = index; this.mark(); }
    if (calm.matches) { this.pos = index; this.draw(); } else this.run();
  }

  /** Follows a finger, and picks whichever card is nearest. */
  hold(pos) {
    cancelAnimationFrame(this.frame); this.frame = 0;
    this.speed = 0; this.spread = 1;
    this.pos = clamp(pos, -0.35, this.cards.length - 0.65);
    const near = clamp(Math.round(this.pos), 0, this.cards.length - 1);
    if (near !== this.index) { this.index = near; this.mark(); }
    this.draw();
  }

  mark() {
    this.cards.forEach((c, i) => c.classList.toggle('on', i === this.index));
    this.onArrive(this.index);
  }

  run() {
    if (this.frame) return;
    let last = 0;
    const step = (now) => {
      const dt = last ? Math.min((now - last) / 1000, 0.05) : 1 / 120;
      last = now;
      for (let i = 0; i < 4; i++) {
        this.speed += (270 * (this.index - this.pos) - 27 * this.speed) * dt / 4;
        this.pos += this.speed * dt / 4;
      }
      this.spread += (1 - this.spread) * (1 - Math.exp(-9 * dt));
      const isDone = Math.abs(this.index - this.pos) < 0.002 && Math.abs(this.speed) < 0.02 && this.spread > 0.998;
      if (isDone) { this.pos = this.index; this.speed = 0; this.spread = 1; }
      this.frame = isDone ? 0 : requestAnimationFrame(step);
      this.draw();
    };
    this.frame = requestAnimationFrame(step);
  }

  draw() {
    const { side, reach, width, pitch, turn, lean } = this;
    this.cards.forEach((c, i) => {
      const d = i - this.pos, far = Math.min(Math.abs(d), reach), near = clamp(d, -reach, reach);
      const scale = side + (1 - side) * (1 + Math.cos(Math.PI * far / reach)) / 2;
      const shift = width * (1 - side) / 2 * (near + reach / Math.PI * Math.sin(Math.PI * near / reach));
      c.style.transform = `translateX(${((d * pitch + shift) * this.spread).toFixed(2)}px) scale(${scale.toFixed(4)})${turn ? ` rotateY(${(-turn * clamp(d, -1, 1)).toFixed(2)}deg)` : ''}${lean ? ` rotate(${(lean * clamp(d, -2, 2)).toFixed(2)}deg)` : ''}`;
      c.style.opacity = (1 - 0.72 * clamp((Math.abs(d) - 0.7) / 2.3, 0, 1)).toFixed(3);
      c.style.zIndex = 100 - Math.round(Math.abs(d) * 10);
    });
  }
}

/* Scenes that follow the scroll ------------------------------------------- */

/**
 * Follows the page's scroll with a little weight, so a mouse wheel's steps come out as one smooth move.
 * `draw` gets 0 to 1. `lead` starts it early, in screens, while the scene is still rising into view.
 */
class Glide {
  constructor(el, draw, { lead = 0, busy = () => false } = {}) {
    Object.assign(this, { el, draw, lead, busy, at: -1, frame: 0 });
    this.wake = this.wake.bind(this);
    addEventListener('scroll', this.wake, { passive: true });
    new ResizeObserver(() => { this.measure(); this.wake(); }).observe(document.body);
    this.measure();
    this.wake();
  }

  measure() {
    this.top = this.el.getBoundingClientRect().top + scrollY;
    this.room = this.el.offsetHeight - innerHeight;
  }

  get goal() {
    const early = this.lead * innerHeight;
    return clamp((scrollY - this.top + early) / (this.room + early), 0, 1);
  }

  wake() {
    if (this.frame) return;
    let last = 0;
    const step = (now) => {
      const dt = last ? Math.min((now - last) / 1000, 0.05) : 1 / 60, goal = this.goal;
      last = now;
      this.at = this.at < 0 || calm.matches ? goal : this.at + (goal - this.at) * (1 - Math.exp(-10 * dt));
      const isDone = Math.abs(goal - this.at) < 0.0002;
      if (isDone) this.at = goal;
      this.draw(this.at, dt);
      this.frame = isDone && !this.busy() ? 0 : requestAnimationFrame(step);
    };
    this.frame = requestAnimationFrame(step);
  }
}

/* The shelf ------------------------------------------------------------- */

const shelf = { gallery: 'all', query: '', shown: [], onClipboard: null };
const stageEl = $('stage'), hint = $('hint'), search = $('search');
const stage = new Stage(stageEl, { onArrive: (i) => {
  [...stageEl.children].forEach((c, n) => c.setAttribute('aria-selected', n === i));
  const at = stageEl.children[i];
  at ? stageEl.setAttribute('aria-activedescendant', at.id) : stageEl.removeAttribute('aria-activedescendant');
} });
stageEl.setAttribute('role', 'listbox');

const galleries = [
  ['all', 'All', () => true],
  ['pinned', 'Pinned', (c) => c.pinned],
  ...Object.entries(kinds).map(([k, title]) => [k, title, (c) => c.kind === k]),
  ['mine', 'New menu', (c) => c.mine],
];
const inGallery = (id) => clips.filter(galleries.find((g) => g[0] === id)[2]);
const newest = clips.filter((c) => !c.pinned);

function showShelf() {
  const words = shelf.query.toLowerCase().split(/\s+/).filter(Boolean);
  shelf.shown = inGallery(shelf.gallery).filter((c) => {
    const hay = `${c.name} ${c.copy ?? ''} ${kinds[c.kind]}`.toLowerCase();
    return words.every((w) => hay.includes(w));
  });
  const cards = shelf.shown.map((c) => {
    const key = newest.indexOf(c) + 1;
    const el = card(c, key > 0 && key < 10 ? key : 0);
    el.id = 'clip-' + c.id;
    el.setAttribute('role', 'option');
    el.setAttribute('aria-label', c.name + (c.pinned ? ', pinned' : ''));
    if (c.id === shelf.onClipboard) markCopied(el);
    return el;
  });
  const start = shelf.shown.findIndex((c) => !c.pinned);
  stage.show(cards, Math.max(start, 0));
  $('nothing').hidden = cards.length > 0;
  for (const b of $('strip').children) {
    const isOn = b.dataset.id === shelf.gallery;
    b.setAttribute('aria-pressed', isOn);
    b.querySelector('span').textContent = isOn ? inGallery(b.dataset.id).length : '';
  }
}

function openGallery(id) {
  shelf.gallery = id; shelf.query = search.value = '';
  showShelf();
  const b = $('strip').querySelector(`[data-id="${id}"]`), room = $('strip');
  room.scrollTo({ left: b.offsetLeft - room.offsetLeft - (room.clientWidth - b.offsetWidth) / 2, behavior: calm.matches ? 'auto' : 'smooth' });
}

for (const [id, title] of galleries) {
  const b = document.createElement('button');
  b.type = 'button'; b.dataset.id = id;
  b.innerHTML = `${id === 'mine' ? '<i></i>' : ''}${title}<span></span>`;
  b.onclick = () => openGallery(id);
  $('strip').append(b);
}

function markCopied(el) {
  el.classList.add('has');
  el.querySelector('.foot-row b').textContent = 'On clipboard';
  el.querySelector('.foot-row span').textContent = '';
}

const burst = (() => {
  const points = Array.from({ length: 28 }, (_, i) => {
    const a = i / 28 * 2 * Math.PI, r = i % 2 ? 0.76 : i % 4 ? 0.94 : 1;
    return `${(110 + 104 * r * Math.cos(a)).toFixed(1)},${(66 + 62 * r * Math.sin(a)).toFixed(1)}`;
  }).join(' ');
  return `<svg viewBox="0 0 220 132" aria-hidden="true"><polygon points="${points}" transform="translate(-7 -6)" fill="#2473D8" stroke="#141312" stroke-width="7" stroke-linejoin="round"/><polygon points="${points}" fill="#E87E24" stroke="#141312" stroke-width="7" stroke-linejoin="round"/><text x="110" y="77" text-anchor="middle" font-family="Dela Gothic One, Arial Black, sans-serif" font-size="29" fill="#141312">Copied!</text></svg>`;
})();

function png(svg) {
  return new Promise((done, fail) => {
    const img = new Image();
    img.onload = () => {
      const c = Object.assign(document.createElement('canvas'), { width: 760, height: 528 });
      c.getContext('2d').drawImage(img, 0, 0, 760, 528);
      c.toBlob((b) => b ? done(b) : fail(new Error('No picture')), 'image/png');
    };
    img.onerror = fail;
    img.src = 'data:image/svg+xml,' + encodeURIComponent(svg);
  });
}

function bang(el) {
  el.querySelector('.burst')?.remove();
  const b = Object.assign(document.createElement('div'), { className: 'burst', innerHTML: burst });
  b.onanimationend = () => b.remove();
  el.append(b);
}

async function copy(index) {
  const clip = shelf.shown[index];
  if (!clip) return;
  try {
    if (clip.image) await navigator.clipboard.write([new ClipboardItem({ 'image/png': png(clip.image) })]);
    else await navigator.clipboard.writeText(clip.copy);
  } catch {
    hint.textContent = 'Your browser didn’t allow copying here. In the app it just works.';
    return;
  }
  for (const [i, el] of [...stageEl.children].entries()) {
    if (!el.classList.contains('has')) continue;
    const old = shelf.shown[i], key = newest.indexOf(old) + 1;
    el.classList.remove('has');
    el.querySelector('.foot-row b').textContent = old.age;
    el.querySelector('.foot-row span').textContent = quick(key);
  }
  shelf.onClipboard = clip.id;
  const el = $('clip-' + clip.id);
  if (el) {
    markCopied(el);
    bang(el);
  }
  hint.textContent = clip.isFile ? 'Copied its name. The app copies the file itself.' : 'Copied. Now paste it anywhere.';
}

function handleKeys(e) {
  const n = shelf.shown.length - 1;
  const to = { ArrowLeft: stage.index - 1, ArrowRight: stage.index + 1, Home: 0, End: n }[e.key];
  if (to !== undefined) { e.preventDefault(); stage.go(to); }
  if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); copy(stage.index); }
}
stageEl.addEventListener('keydown', handleKeys);
search.addEventListener('input', () => { shelf.query = search.value; showShelf(); });
search.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); copy(stage.index); } });

// Dragging with a finger or the mouse. A press that doesn't move is a click.
let grip = null;
stageEl.addEventListener('pointerdown', (e) => {
  if (e.button) return;
  grip = { x: e.clientX, pos: stage.pos, last: e.clientX, time: e.timeStamp, speed: 0, moved: false };
});
stageEl.addEventListener('pointermove', (e) => {
  if (!grip) return;
  if (!grip.moved && Math.abs(e.clientX - grip.x) < 6) return;
  if (!grip.moved) { grip.moved = true; stageEl.setPointerCapture(e.pointerId); stageEl.classList.add('held'); }
  grip.speed = (e.clientX - grip.last) / Math.max(e.timeStamp - grip.time, 1);
  grip.last = e.clientX; grip.time = e.timeStamp;
  stage.hold(grip.pos - (e.clientX - grip.x) / stage.pitch);
});
function letGo(e) {
  if (!grip) return;
  const { moved, speed } = grip;
  grip = null;
  stageEl.classList.remove('held');
  if (moved) return stage.go(Math.round(stage.pos - speed * 130 / stage.pitch));
  if (e.type !== 'pointerup') return;
  const hit = [...stageEl.children].indexOf(e.target.closest('.card'));
  if (hit >= 0) { stage.go(hit); copy(hit); }
}
stageEl.addEventListener('pointerup', letGo);
stageEl.addEventListener('pointercancel', letGo);

// Sideways swipes move the cards. Up and down still scrolls the page.
let wheelRest;
stageEl.addEventListener('wheel', (e) => {
  if (Math.abs(e.deltaX) <= Math.abs(e.deltaY)) return;
  e.preventDefault();
  stage.hold(stage.pos + e.deltaX / stage.pitch);
  clearTimeout(wheelRest);
  wheelRest = setTimeout(() => stage.go(stage.index), 90);
}, { passive: false });

showShelf();

/* The tour: scrolling the page moves the row ----------------------------- */

const tour = [
  ['menus', 'Text', 'Search finds it weeks later, even with a typo.'],
  ['supplier', 'Links', 'One shortcut strips the tracking codes before you paste.'],
  ['css', 'Code', 'Colored by language, and tidied up when it needs it.'],
  ['bowl', 'Images', 'You can search for the words inside a picture.'],
  ['draft', 'Files', 'Drop one on the notch now and drag it out later.'],
  ['orange', 'Colors', 'Copy a color code and the card becomes that color.'],
];
const tourEl = $('tour');
const tourStage = new Stage($('tour-stage'), { gap: 18, turn: 26, onArrive: (i) => {
  [...$('tour-text').children].forEach((p, n) => p.classList.toggle('on', n === i));
  const strip = $('tour-strip'), at = strip.children[i];
  [...strip.children].forEach((b, n) => b.setAttribute('aria-pressed', n === i));
  if (at) strip.scrollTo({ left: at.offsetLeft - strip.offsetLeft - (strip.clientWidth - at.offsetWidth) / 2, behavior: calm.matches ? 'auto' : 'smooth' });
} });
for (const [i, [, title, line]] of tour.entries()) {
  $('tour-text').append(Object.assign(document.createElement('p'), { textContent: line }));
  const b = Object.assign(document.createElement('button'), { type: 'button', textContent: title });
  b.onclick = () => scrollTo({ top: tourEl.offsetTop + i / (tour.length - 1) * (tourEl.offsetHeight - innerHeight), behavior: calm.matches ? 'auto' : 'smooth' });
  $('tour-strip').append(b);
}
tourStage.show(tour.map(([id]) => card(clips.find((c) => c.id === id))), 0);
tourStage.spread = 1;

new Glide(tourEl, (p) => {
  const at = p * (tour.length - 1);
  // Each card rests in the middle for a while before the next one takes over.
  const f = clamp((at % 1 - 0.28) / 0.44, 0, 1);
  const pos = Math.floor(at) + f * f * (3 - 2 * f);
  tourStage.hold(calm.matches ? Math.round(pos) : pos);
});

/* Dragging a file to the notch ------------------------------------------ */

const fileEl = $('file'), panels = [...document.querySelectorAll('.panel')], said = $('drop-said');
let carry = null;
function drop(panel) {
  panels.forEach((p) => p.classList.toggle('got', p === panel));
  said.textContent = panel.dataset.said;
}
panels.forEach((p) => { p.onclick = () => drop(p); });
const over = (e) => panels.find((p) => { const r = p.getBoundingClientRect(); return e.clientX > r.left && e.clientX < r.right && e.clientY > r.top && e.clientY < r.bottom; });

fileEl.addEventListener('pointerdown', (e) => {
  if (e.button) return;
  carry = { x: e.clientX, y: e.clientY, moved: false };
  fileEl.setPointerCapture(e.pointerId);
  fileEl.classList.remove('home');
});
fileEl.addEventListener('pointermove', (e) => {
  if (!carry) return;
  const x = e.clientX - carry.x, y = e.clientY - carry.y;
  if (!carry.moved && Math.hypot(x, y) < 5) return;
  if (!carry.moved) { carry.moved = true; panels.forEach((p) => p.classList.remove('got')); }
  fileEl.classList.add('held');
  $('panels').classList.add('dragging');
  fileEl.style.transform = `translate(${x}px, ${y}px) rotate(${clamp(x / 40, -7, 7)}deg)`;
  const target = over(e);
  panels.forEach((p) => p.classList.toggle('over', p === target));
});
function release(e) {
  if (!carry) return;
  const { moved } = carry;
  carry = null;
  fileEl.classList.remove('held');
  $('panels').classList.remove('dragging');
  panels.forEach((p) => p.classList.remove('over'));
  const target = moved && e.type === 'pointerup' ? over(e) : null;
  if (target) {
    // The panel swallows it, then a fresh copy waits below.
    drop(target);
    fileEl.classList.add('home');
    fileEl.style.transform += ' scale(.2)';
    fileEl.style.opacity = 0;
    setTimeout(() => { fileEl.classList.remove('home'); fileEl.style.transform = 'translateY(16px)'; fileEl.offsetWidth; fileEl.classList.add('home'); fileEl.style.transform = fileEl.style.opacity = ''; }, 380);
  } else {
    fileEl.classList.add('home');
    fileEl.style.transform = '';
  }
}
fileEl.addEventListener('pointerup', release);
fileEl.addEventListener('pointercancel', release);
fileEl.addEventListener('click', (e) => { if (!e.detail) { panels[0].focus(); said.textContent = 'Now pick a panel.'; } });

/* Galleries as stacks ---------------------------------------------------- */

for (const [id, title, top, below] of [
  ['link', 'Links', 'supplier', ['#2473D8', '#141312']],
  ['image', 'Images', 'bowl', ['#9C8B8E', '#2473D8']],
  ['code', 'Code', 'css', ['#E87E24', '#141312']],
  ['color', 'Colors', 'orange', ['#2473D8', '#C9372C']],
  ['file', 'Files', 'draft', ['#C9372C', '#2473D8']],
  ['mine', 'New menu', 'menus', ['#E87E24', '#9C8B8E']],
]) {
  const b = document.createElement('button');
  const count = inGallery(id).length;
  b.type = 'button'; b.className = 'stack'; b.dataset.cursor = 'open';
  b.setAttribute('aria-label', `Open ${title} in the shelf, ${count} ${count === 1 ? 'clip' : 'clips'}`);
  const sheets = below.slice(0, Math.max(count - 1, 0)).map((c, i) => {
    const s = document.createElement('div');
    s.className = 'card';
    s.style.cssText = `--r:${i ? 4 : -5}deg;--x:${i ? 14 : -14}px;--y:${i ? -5 : -9}px`;
    s.innerHTML = `<div class="face blank" style="--b:${c}"></div>`;
    return s;
  });
  const front = card(clips.find((c) => c.id === top));
  front.classList.add('on');
  front.style.cssText += '--r:-1deg;--x:0px;--y:4px';
  front.querySelector('.foot-row').innerHTML = `${id === 'mine' ? '<i style="--app:#E87E24"></i>' : ''}<b>${title}</b><span>${count}</span>`;
  b.append(...sheets, front);
  b.onclick = () => { scrollTo({ top: 0, behavior: calm.matches ? 'auto' : 'smooth' }); openGallery(id); stageEl.focus({ preventScroll: true }); };
  $('stacks').append(b);
}
