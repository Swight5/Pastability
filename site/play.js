'use strict';
/* Three things to play with (the color wall, the quiz, the keyboard) and the downloads. Uses helpers from app.js and motion.js. */

const make = (tag, props = {}, ...children) => { const el = Object.assign(document.createElement(tag), props); el.append(...children); return el; };
const sticker = (name, size) => make('span', { className: 'sticker', innerHTML: doodle(name, { size }) });
/** Runs once, when the element is `share` of the way into view. */
const onSight = (el, run, share = 0.4) => new IntersectionObserver(([e], me) => { if (e.isIntersecting) { me.disconnect(); run(); } }, { threshold: share }).observe(el);

/* The color wall ----------------------------------------------------------- */

new IntersectionObserver(([e], me) => {
  if (!e.isIntersecting) return;
  me.disconnect();
  document.body.append(make('script', { src: '/colors.js', onload: () => openWall(window.colorAtlasData) }));
}, { rootMargin: '1400px' }).observe($('wall'));

/** The ways to copy a color, written exactly like the app writes them. */
const formats = (() => {
  const parts = (hex) => hex.match(/\w\w/g).map((pair) => parseInt(pair, 16) / 255), rgb = (hex) => `rgb(${parts(hex).map((v) => Math.round(v * 255)).join(', ')})`;
  const linear = (v) => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4, shine = (hex) => { const [r, g, b] = parts(hex).map(linear); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
  const contrast = (a, b) => { const [low, high] = [shine(a), shine(b)].sort((x, y) => x - y); return (high + 0.05) / (low + 0.05); };
  const hsl = (hex) => {
    const [r, g, b] = parts(hex).map((v) => Math.round(v * 255)), high = Math.max(r, g, b), low = Math.min(r, g, b), sum = high + low, span = high - low;
    const turn = !span ? 0 : high === r ? 60 * (g - b) / span : high === g ? 60 * (b - r) / span + 120 : 60 * (r - g) / span + 240;
    return `hsl(${Math.round(turn + 360) % 360}, ${span ? Math.round(100 * span / (255 - Math.abs(sum - 255))) : 0}%, ${Math.round(sum * 100 / 510)}%)`;
  };
  const oklch = (hex) => {
    const [r, g, b] = parts(hex).map(linear), l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    const light = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, x = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s, y = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
    const strength = Math.hypot(x, y), hue = strength < 0.0005 ? 0 : (Math.atan2(y, x) * 180 / Math.PI + 360) % 360; // Grays have no hue.
    return `oklch(${(light * 100).toFixed(1)}% ${strength.toFixed(3)} ${hue.toFixed(1)})`;
  };
  const agent = (hex) => { const ink = contrast(hex, '#000000') >= contrast(hex, '#FFFFFF') ? '#000000' : '#FFFFFF'; return `${hex} (exactly this color: ${rgb(hex)}, ${hsl(hex)}, ${oklch(hex)}; text on it in ${ink}, contrast ${contrast(hex, ink).toFixed(1)}:1)`; };
  return { hex: ['Hex', (hex) => hex], rgb: ['RGB', rgb], hsl: ['HSL', hsl], oklch: ['OKLCH', oklch], agent: ['For AI', agent] };
})();

function openWall({ columns, rooms, hues, shades, named, hex }) {
  const board = $('wall-board'), canvas = $('wall-canvas'), label = $('wall-label'), pen = canvas.getContext('2d', { alpha: false });
  const colors = hex.match(/.{6}/g).map((h) => '#' + h.toUpperCase()), rows = colors.length / columns;
  const roomOf = rooms.flatMap((room) => Array.from({ length: room.rows }, (_, place) => ({ ...room, place })));
  const serial = ([col, row]) => 'PB-' + String(row * columns + col + 1).padStart(4, '0');
  const hexOf = ([col, row]) => colors[row * columns + col];
  const nameOf = ([col, row]) => {
    const { name, rows: tall, place } = roomOf[row], degrees = col * 360 / columns, slice = 360 / hues.length;
    if (name === 'Named') return named[place * columns + col];
    if (name === 'Grays') return shades[Math.floor(col * shades.length / columns)] + ['', ' Warm', ' Cool'][place] + ' Gray';
    return `${shades[Math.floor(place * shades.length / tall)]} ${name} ${hues[Math.floor((degrees + slice / 2) % 360 / slice) % hues.length]}`;
  };
  /** The closest color in the two brightest rooms. */
  const nearest = (r, g, b) => {
    let best = 0, least = Infinity;
    colors.slice(0, columns * (rooms[0].rows + rooms[1].rows)).forEach((c, i) => { const n = parseInt(c.slice(1), 16), d = (r - (n >> 16)) ** 2 + (g - (n >> 8 & 255)) ** 2 + (b - (n & 255)) ** 2; if (d < least) [best, least] = [i, d]; });
    return [best % columns, Math.floor(best / columns)];
  };

  // Columns and rows near the pointer grow, like looking through a glass. `at` is where the glass is, in cells.
  const across = { n: columns, spread: 2.6, big: 58, at: columns / 2, from: [], to: [], gap: () => 0 };
  const down = { n: rows, spread: 3.2, big: 46, at: rows / 2, from: [], to: [], gap: (i) => i + 1 < rows && roomOf[i + 1].place === 0 ? 6 : 0 };
  const lens = { strength: 0, want: 0 };
  function lay(axis, at) {
    const { n, spread, from, to, gap } = axis, k = lens.strength * Math.max(axis.big / (axis.room / n) - 1, 0);
    let sum = 0, x = 0, gaps = 0;
    for (let i = 0; i < n; i++) { sum += to[i] = 1 + k * Math.exp(-(((i + 0.5 - at) / spread) ** 2)); gaps += gap(i); }
    const each = (axis.room - gaps) / sum;
    for (let i = 0; i < n; i++) { from[i] = x; x += to[i] * each; to[i] = x; x += gap(i); }
  }
  /** Which cell to hold the glass over, so that it grows right under the pointer. */
  function under(axis, p) {
    let low = 0, high = axis.n;
    for (let i = 0; i < 16; i++) {
      const at = (low + high) / 2, cell = Math.min(Math.floor(at), axis.n - 1);
      lay(axis, at);
      if (mix(axis.from[cell], axis.to[cell], at - cell) < p) low = at; else high = at;
    }
    return (low + high) / 2;
  }
  const cellAt = (axis, p) => { const i = axis.to.findIndex((end) => p < end); return i < 0 ? axis.n - 1 : i; };

  const hand = { x: 0, y: 0, isIn: false };
  let hot = null, held = null, born = 0, frame = 0, last = 0, said = 0, isTouched = false; // `held` is a cell chosen by keys or by the demonstration
  let format = 'hex';

  function draw(now) {
    const dt = last ? Math.min((now - last) / 1000, 0.05) : 1 / 60, scale = canvas.width / across.room;
    last = now;
    const follow = calm.matches ? 1 : 1 - Math.exp(-15 * dt);
    lens.strength += (lens.want - lens.strength) * (calm.matches ? 1 : 1 - Math.exp(-9 * dt));
    const goal = hand.isIn ? [under(across, hand.x), under(down, hand.y)] : held ? [held[0] + 0.5, held[1] + 0.5] : [across.at, down.at];
    const far = Math.hypot(goal[0] - across.at, goal[1] - down.at);
    across.at += (goal[0] - across.at) * follow; down.at += (goal[1] - down.at) * follow;
    lay(across, across.at); lay(down, down.at);
    const next = hand.isIn ? [cellAt(across, hand.x), cellAt(down, hand.y)] : held;
    if (String(next) !== String(hot)) { hot = next; tell(); }

    pen.setTransform(scale, 0, 0, scale, 0, 0);
    pen.fillStyle = '#141312'; pen.fillRect(0, 0, across.room, down.room);
    const t = calm.matches ? 9 : (now - born) / 1000, px = 1 / scale, snap = (v) => Math.round(v * scale) / scale;
    for (let row = 0; row < rows; row++) {
      const y = snap(down.from[row]), tall = snap(down.to[row]) - y;
      for (let col = 0; col < columns; col++) {
        const x = snap(across.from[col]), wide = snap(across.to[col]) - x;
        pen.fillStyle = colors[row * columns + col];
        if (t > 1.5) { pen.fillRect(x, y, wide, tall); continue; }
        const s = ease.over(clamp((t - 1.05 * Math.hypot(col / columns - 0.5, (row / rows - 0.5) * 0.7)) / 0.36, 0, 1)); // the first time, it spreads from the middle
        if (s > 0) pen.fillRect(x + wide * (1 - s) / 2, y + tall * (1 - s) / 2, wide * s, tall * s);
      }
    }
    if (hot && t > 1) {
      const [col, row] = hot, x = across.from[col], y = down.from[row], w = across.to[col] - x, h = down.to[row] - y;
      for (const [grow, paint] of [[8, '#141312'], [5, '#F6F3EC'], [2.5, '#141312'], [0, hexOf(hot)]]) { pen.fillStyle = paint; pen.beginPath(); pen.roundRect(x - grow, y - grow, w + 2 * grow, h + 2 * grow, 4 + grow); pen.fill(); }
      const wide = label.offsetWidth, tall = label.offsetHeight, above = y - tall - 24;
      label.style.transform = `translate(${clamp(x + w / 2 - wide * 0.3, 12, Math.max(across.room - wide - 12, 12)).toFixed(1)}px, ${(above > 8 ? above : y + h + 26).toFixed(1)}px)`;
    }
    label.classList.toggle('on', !!hot && t > 1);
    const isBusy = t < 1.6 || far > 0.01 || Math.abs(lens.want - lens.strength) > 0.004 || hand.isIn && far > 0.002;
    frame = isBusy ? requestAnimationFrame(draw) : 0;
    if (!isBusy) last = 0;
  }
  const wake = () => { if (born && !frame) frame = requestAnimationFrame(draw); };

  function tell(copied) {
    clearTimeout(said);
    label.classList.toggle('got', !!copied);
    if (!hot) return;
    const [swatch, name, number, code] = label.children;
    swatch.style.background = hexOf(hot);
    name.textContent = copied ?? nameOf(hot); number.textContent = serial(hot); code.textContent = formats[format === 'agent' ? 'hex' : format][1](hexOf(hot));
    if (copied) said = setTimeout(tell, 1700);
  }
  async function copy(cell) {
    if (!cell) return;
    hot = cell;
    const words = formats[format][1](hexOf(cell));
    let isCopied = true;
    try { await navigator.clipboard.writeText(words); } catch { isCopied = false; }
    $('wall-words').textContent = words;
    if (!isCopied) return tell('Your browser said no');
    const at = make('span', { className: 'wall-hit' }), [col, row] = cell;
    // The label is above the color and the pointer to its right, so the burst goes to the left.
    at.style.transform = `translate(${clamp(across.from[col] - 74, 84, across.room - 84).toFixed(1)}px, ${clamp(down.to[row] + 44, 60, down.room - 60).toFixed(1)}px)`;
    board.append(at); bang(at); setTimeout(() => at.remove(), 900);
    tell(format === 'agent' ? 'Copied for AI!' : 'Copied!');
    $('wall-said').textContent = `${nameOf(cell)}, ${serial(cell)}. Copied ${words}`;
  }

  // What a click copies.
  const ways = $('wall-ways');
  ways.append(...Object.entries(formats).map(([key, [title]]) => {
    const b = make('button', { type: 'button', textContent: title, onclick: () => { format = key; for (const each of ways.children) each.setAttribute('aria-pressed', each === b); show(); } });
    b.setAttribute('aria-pressed', key === format);
    return b;
  }));
  const example = hexOf(nearest(232, 126, 36)), show = () => { $('wall-words').textContent = formats[format][1](hot ? hexOf(hot) : example); tell(); };
  show();

  const point = (e) => { const r = canvas.getBoundingClientRect(); isTouched = true; Object.assign(hand, { x: e.clientX - r.left, y: e.clientY - r.top, isIn: true }); held = null; lens.want = 1; wake(); };
  canvas.addEventListener('pointermove', (e) => { if (e.pointerType === 'mouse') point(e); });
  let pressed = null; // the color you came down on, even when the glass is still on its way there
  canvas.addEventListener('pointerdown', (e) => {
    start();
    const r = canvas.getBoundingClientRect();
    pressed = [cellAt(across, e.clientX - r.left), cellAt(down, e.clientY - r.top)];
    if (e.pointerType === 'mouse') return point(e);
    // A finger covers what is under it, so the glass stays on the color it came down on.
    isTouched = true; hand.isIn = false; held = pressed; lens.want = 1; wake();
  });
  canvas.addEventListener('pointerleave', (e) => { hand.isIn = false; if (e.pointerType === 'mouse') lens.want = 0; else held = hot; wake(); });
  canvas.addEventListener('click', () => copy(pressed));
  canvas.addEventListener('keydown', (e) => {
    const step = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key], by = e.shiftKey ? 6 : 1;
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); return copy(held ?? hot); }
    if (!step) return;
    e.preventDefault();
    const [col, row] = held ?? hot ?? [columns >> 1, rows >> 1];
    isTouched = true; hand.isIn = false; lens.want = 1;
    held = [clamp(col + step[0] * by, 0, columns - 1), clamp(row + step[1] * by, 0, rows - 1)];
    wake();
    clearTimeout(said); said = setTimeout(() => { $('wall-said').textContent = `${nameOf(held)}, ${serial(held)}`; }, 350);
  });
  canvas.addEventListener('blur', () => { if (!hand.isIn) { held = null; lens.want = 0; wake(); } });

  new ResizeObserver(() => {
    const scale = Math.min(devicePixelRatio || 1, 2.5);
    across.room = canvas.clientWidth; down.room = canvas.clientHeight;
    canvas.width = Math.round(across.room * scale); canvas.height = Math.round(down.room * scale);
    if (born) { cancelAnimationFrame(frame); draw(performance.now()); }
  }).observe(canvas);

  function start() {
    if (born) return;
    born = performance.now();
    lay(across, across.at); lay(down, down.at);
    wake();
  }
  onSight(board, async () => {
    start();
    // It shows you once how it works: the glass finds the app's own orange.
    const wait = (ms) => new Promise((r) => setTimeout(r, ms)), orange = nearest(232, 126, 36);
    await wait(calm.matches ? 0 : 1250);
    if (isTouched) return;
    held = [orange[0] + 16, orange[1] + 14]; lens.want = 1; [across.at, down.at] = [columns * 0.6, rows * 0.7]; wake();
    await wait(calm.matches ? 0 : 520);
    if (isTouched) return;
    held = orange; wake();
  }, 0.12);
}

/* The logo's outfits --------------------------------------------------------- */

{
  const row = $('outfits'), worn = [...document.querySelectorAll('img[src="/logo.svg"], link[rel="icon"]')];
  const wear = (file, button) => {
    for (const each of worn) each.setAttribute(each.tagName === 'LINK' ? 'href' : 'src', file);
    for (const each of row.children) if (each.hasAttribute('aria-pressed')) each.setAttribute('aria-pressed', each === button);
  };
  const tile = (file, title) => { const b = make('button', { type: 'button' }); b.append(make('img', { src: file, alt: '', width: 124, height: 124, loading: 'lazy' }), make('span', { textContent: title })); return b; };
  for (const [key, title] of [['', 'Original'], ['-night', 'Night Shift'], ['-blueprint', 'Blueprint'], ['-sunday', 'Sunday Comic'], ['-noodle', 'Al Dente'], ['-pixel', '8-Bit']]) {
    const b = tile(`/logo${key}.svg`, title);
    b.setAttribute('aria-pressed', !key);
    b.onclick = () => wear(`/logo${key}.svg`, b);
    row.append(b);
  }
  // Something is under the sheet.
  const secret = tile('/secret-awake.svg', '???'), [face, words] = secret.children, answers = ['Not yet.', 'Still not yet.', 'Ow.', 'Next time.', 'It has a name.', '???'];
  let pokes = 0, nap = 0;
  secret.setAttribute('aria-label', 'Something that is not ready yet');
  secret.dataset.cursor = 'shh';
  secret.onclick = () => { words.textContent = answers[pokes++ % answers.length]; face.src = '/secret-asleep.svg'; clearTimeout(nap); nap = setTimeout(() => { face.src = '/secret-awake.svg'; }, 700); };
  row.append(secret);
}

/* The quiz ------------------------------------------------------------------ */

{
  // The same rules as in the app: what you do decides what comes first, and you get a gallery for it.
  const uses = {
    writing: ['Writing', 'pencil', ['text', 'link', 'file'], 'Drafts', '#C9372C'],
    coding: ['Coding', 'robot', ['code', 'text', 'link'], 'Dev', '#E87E24'],
    design: ['Design', 'palette', ['color', 'image', 'link'], 'Inspiration', '#8A63D2'],
    work: ['Office work', 'briefcase', ['text', 'file', 'link'], 'Work', '#A8703F'],
    research: ['Research', 'magnifier', ['link', 'text', 'file'], 'Research', '#3FA7D6'],
    fun: ['Just for fun', 'gamepad', ['image', 'link', 'text'], 'Fun', '#8A63D2'],
  };
  const looks = [
    ['Original', '#E87E24', '#2473D8', '#C9372C', '#F6F3EC', 14, 2],
    ['Bubblegum', '#FF6FA5', '#7A5CFF', '#FFB400', '#FFF4F8', 20, 3],
    ['Sunday Paper', '#E5483A', '#F2B632', '#2A6FBB', '#FFF8E3', 6, 2.5],
    ['Mint Condition', '#1FBF8F', '#FF7A59', '#6B4EE6', '#F2FBF6', 18, 1.5],
    ['Blueprint', '#5BA7FF', '#1F4FA8', '#FFD23F', '#F1F6FF', 8, 0],
    ['Grape Soda', '#A06BFF', '#27C2C9', '#FF5C8A', '#F8F4FF', 16, 3],
  ];
  const tabs = { all: ['All', 'stack'], pinned: ['Pinned', 'pin'], text: ['Text', 'note'], link: ['Links', 'chain'], code: ['Code', 'code'], image: ['Images', 'photo'], file: ['Files', 'folder'], color: ['Colors', 'palette'] };
  const shelfEl = $('yours-shelf'), strip = $('yours-strip'), row = new Stage($('yours-stage'), { gap: 10, lean: 2 });
  const chips = Object.fromEntries(Object.entries(tabs).map(([key, [title, name]]) => [key, make('span', {}, sticker(name, 20), title)]));
  const mine = make('span', { className: 'fresh' });

  function arrange(kindsFirst, gallery) {
    const all = ['text', 'link', 'code', 'image', 'file', 'color'], order = [...kindsFirst, ...all.filter((k) => !kindsFirst.includes(k))];
    const before = new Map([...strip.children].map((c) => [c, c.offsetLeft]));
    if (gallery) mine.replaceChildren(sticker(gallery[1], 20), gallery[3]);
    strip.replaceChildren(...['all', ...order.slice(0, 2), 'pinned', ...order.slice(2)].map((k) => chips[k]), ...(gallery ? [mine] : []));
    if (!calm.matches) for (const chip of strip.children) {
      const from = before.has(chip) ? before.get(chip) - chip.offsetLeft : 0;
      if (from) chip.animate([{ transform: `translateX(${from}px)` }, { transform: 'none' }], { duration: 480, easing: 'cubic-bezier(.2, 1.25, .4, 1)' });
    }
    if (gallery && !calm.matches) mine.animate([{ transform: 'scale(0) rotate(-14deg)' }, { transform: 'none' }], { duration: 420, delay: 160, fill: 'backwards', easing: 'cubic-bezier(.2, 1.7, .4, 1)' });
    // What you copy most is the big one in the middle, and the rest line up beside it.
    const best = [...clips].filter((c) => !c.pinned).sort((a, b) => order.indexOf(a.kind) - order.indexOf(b.kind)).slice(0, 7), shown = [];
    best.forEach((c, i) => i % 2 ? shown.push(c) : shown.unshift(c));
    row.show(shown.map((c) => card(c, best.indexOf(c) + 1)), shown.indexOf(best[0]));
  }
  function choose(group, button) { for (const b of group.children) b.setAttribute('aria-pressed', b === button); }

  for (const [key, use] of Object.entries(uses)) {
    const b = make('button', { type: 'button', onclick: () => { choose($('answers'), b); shelfEl.style.setProperty('--fresh', use[4]); arrange(use[2], use); } }, sticker(use[1], 54), use[0]);
    b.setAttribute('aria-pressed', false); b.dataset.cursor = 'me'; b.dataset.use = key;
    $('answers').append(b);
  }
  function wear([, accent, copy, dash, paper, corner, lean]) {
    for (const [name, value] of Object.entries({ orange: accent, cobalt: copy, crimson: dash, paper })) shelfEl.style.setProperty('--' + name, value);
    $('corners').value = corner; $('corners').oninput(); row.lean = lean; row.draw();
  }
  $('corners').oninput = () => shelfEl.style.setProperty('--corner', `${($('corners').value / 14 * 1.08).toFixed(3)}em`);
  $('sides').oninput = () => { row.side = $('sides').value / 100; row.measure(); row.draw(); };
  for (const look of looks) {
    const b = make('button', { type: 'button', onclick: () => { choose($('looks'), b); wear(look); } }, make('span', { className: 'inks', innerHTML: [1, 2, 3].map((i) => `<i style="background:${look[i]}"></i>`).join('') }), look[0]);
    b.setAttribute('aria-pressed', look === looks[0]);
    $('looks').append(b);
  }
  arrange(['text', 'link']);
  onSight($('yours-shelf'), () => { if (!calm.matches && !$('answers').querySelector('[aria-pressed="true"]')) $('answers').children[1].click(); }, 0.6);
}

/* The keyboard ---------------------------------------------------------------- */

{
  const isMac = system === 'mac', board = $('board'), acts = $('acts'), hold = isMac ? ['ControlLeft', 'MetaLeft'] : ['AltLeft', 'ShiftLeft'];
  const printed = { Backquote: '`', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', IntlBackslash: '<', Escape: 'esc', Backspace: isMac ? 'delete' : '⌫', Tab: 'tab', CapsLock: 'caps', Enter: isMac ? 'return' : 'Enter', ShiftLeft: 'shift', ShiftRight: 'shift', ControlLeft: isMac ? '⌃' : 'Ctrl', ControlRight: 'Ctrl', AltLeft: isMac ? '⌥' : 'Alt', AltRight: isMac ? '⌥' : 'Alt', MetaLeft: isMac ? '⌘' : '⊞', MetaRight: '⌘', Fn: 'fn', Space: '', ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→', Delete: 'Del', Power: '' };
  const letters = (s, before = 'Key') => [...s].map((k) => [before + k]);

  /** Every key with its place, where 1 is an ordinary letter. */
  function plan(isTall) {
    const caps = [], row = (y, keys) => { let x = 0; for (const [code, w = 1] of keys) { caps.push({ code, x, y, w, h: 1 }); x += w; } };
    row(0, [['Escape', 1.5], ...Array.from({ length: 12 }, (_, i) => ['F' + (i + 1)]), [isMac ? 'Power' : 'Delete']]);
    row(1, [['Backquote'], ...letters('1234567890', 'Digit'), ['Minus'], ['Equal'], ['Backspace', 1.5]]);
    row(2, [['Tab', 1.5], ...letters('QWERTYUIOP'), ['BracketLeft'], ['BracketRight'], ...(isTall ? [] : [['Backslash']])]);
    row(3, [['CapsLock', 1.75], ...letters('ASDFGHJKL'), ['Semicolon'], ['Quote'], ...(isTall ? [['Backslash', 0.95]] : [['Enter', 1.75]])]);
    if (isTall) caps.push({ code: 'Enter', x: 13.7, y: 2, w: 0.8, h: 2 });
    row(4, [...(isTall ? [['ShiftLeft', 1.25], ['IntlBackslash']] : [['ShiftLeft', 2.25]]), ...letters('ZXCVBNM'), ['Comma'], ['Period'], ['Slash'], ['ShiftRight', 2.25]]);
    row(5, isMac ? [['Fn'], ['ControlLeft'], ['AltLeft'], ['MetaLeft', 1.25], ['Space', 5], ['MetaRight', 1.25], ['AltRight']] : [['ControlLeft', 1.25], ['Fn'], ['MetaLeft'], ['AltLeft', 1.25], ['Space', 4.75], ['AltRight', 1.25], ['ControlRight']]);
    caps.push({ code: 'ArrowLeft', x: 11.5, y: 5.5, w: 1, h: 0.5 }, { code: 'ArrowUp', x: 12.5, y: 5, w: 1, h: 0.5 }, { code: 'ArrowDown', x: 12.5, y: 5.5, w: 1, h: 0.5 }, { code: 'ArrowRight', x: 13.5, y: 5.5, w: 1, h: 0.5 });
    return caps;
  }

  const caps = new Map(), unit = 60;
  function drawBoard(layout) {
    const q = layout?.get('KeyQ') ?? 'q', isTall = !!layout && layout.get('BracketLeft') !== '[' && q !== "'";
    const named = (code) => { const k = layout?.get(code); return k && !printed[code]?.match(/^[a-zA-Z⌃-⎋]{2,}/) && k.length === 1 ? k.toUpperCase() : printed[code] ?? code.replace(/^(Key|Digit)/, ''); };
    board.innerHTML = `<svg viewBox="-16 -16 ${14.5 * unit + 32} ${6 * unit + 40}" role="img" aria-label="Drawing of a ${isMac ? 'Mac' : 'PC'} keyboard"><rect class="case" x="-12" y="-12" width="${14.5 * unit + 24}" height="${6 * unit + 26}" rx="26"/>${plan(isTall).map(({ code, x, y, w, h }) => {
      const text = named(code), size = text.length > 1 ? 15 : h < 1 ? 15 : 23, left = x * unit + 3, top = y * unit + 3, wide = w * unit - 6, tall = h * unit - (h < 1 ? 5 : 9);
      return `<g data-code="${code}"><rect class="base" x="${left}" y="${top + 3}" width="${wide}" height="${tall + (h < 1 ? 0 : 3)}" rx="${h < 1 ? 6 : 10}"/><g class="key"><rect x="${left}" y="${top}" width="${wide}" height="${tall}" rx="${h < 1 ? 6 : 10}"/><text x="${left + wide / 2}" y="${top + tall / 2 + size * 0.36}" font-size="${size}">${text.replace('<', '&lt;')}</text></g></g>`;
    }).join('')}</svg>`;
    caps.clear();
    for (const g of board.querySelectorAll('[data-code]')) caps.set(g.dataset.code, g);
  }
  drawBoard();
  navigator.keyboard?.getLayoutMap?.().then(drawBoard, () => {});

  const keysOf = (list) => list.map((code) => printed[code] === 'shift' ? '⇧' : printed[code] ?? code.replace(/^(Key|Digit)/, ''));
  const actions = [
    ['Open the shelf', 'stack', '#F5B667', 'KeyV'],
    ['Paste one of the last nine', 'bolt', '#FFD95E', '1–9'],
    ['Copy a color from the screen', 'dropper', '#FF9C93', 'KeyP'],
    ...(isMac ? [['Copy text off the screen', 'scissors', '#FF9FC2', 'KeyT'], ['Paste the next in line', 'plane', '#9BE0B8', 'KeyB']] : []),
    ['Open the big window', 'eye', '#9CC8FF', 'KeyG'],
  ].map(([title, art, tint, key]) => {
    const b = make('button', { type: 'button' }, sticker(art, 34), make('span', { textContent: title }), make('span', { className: 'combo', innerHTML: [...keysOf(hold), key === '1–9' ? key : key.slice(3)].map((k) => `<kbd>${k}</kbd>`).join('') }));
    b.style.setProperty('--tint', tint);
    acts.append(b);
    return { b, key, tint };
  });

  let shown = null, rolling = 0;
  /** Lights the keys of one shortcut. For the nine clips, the numbers light up one after another. */
  function show(action) {
    clearInterval(rolling);
    shown = action;
    for (const g of caps.values()) g.classList.remove('lit');
    for (const each of actions) each.b.classList.toggle('on', each === action);
    if (!action) return;
    board.style.setProperty('--tint', action.tint);
    for (const code of hold) caps.get(code)?.classList.add('lit');
    if (action.key !== '1–9') return caps.get(action.key)?.classList.add('lit');
    let n = 0;
    const next = () => { caps.get('Digit' + n)?.classList.remove('lit'); n = n % 9 + 1; caps.get('Digit' + n)?.classList.add('lit'); };
    next();
    if (!calm.matches) rolling = setInterval(next, 170); else for (let i = 1; i < 10; i++) caps.get('Digit' + i)?.classList.add('lit');
  }
  for (const action of actions) {
    action.b.onpointerenter = action.b.onfocus = () => show(action);
    action.b.onclick = () => { show(action); for (const code of [...hold, action.key === '1–9' ? 'Digit1' : action.key]) { const g = caps.get(code); g?.classList.add('down'); setTimeout(() => g?.classList.remove('down'), 160); } };
  }

  // Your own keys. A pressed key makes a small noise, on paper only.
  const noises = ['tk', 'TAP', 'clack', 'tok', 'click', 'THOCK'], down = new Set();
  let count = 0, played = 0, isNear = false;
  new IntersectionObserver(([e]) => { isNear = e.isIntersecting; }, { threshold: 0.3 }).observe(board);
  addEventListener('keydown', (e) => {
    if (!isNear || e.target.matches?.('input')) return;
    const g = caps.get(e.code);
    if (!g) return;
    if (/^(Key|Digit)/.test(e.code)) played = e.timeStamp;
    else if ((e.code === 'Space' || e.code === 'Slash' || e.code === 'Quote') && e.timeStamp - played < 2500 && !e.target.matches?.('button, a')) e.preventDefault(); // you're typing on the drawing, not scrolling
    if (e.repeat) return;
    down.add(e.code);
    g.classList.add('down');
    if (e.key.length === 1 && /^Key/.test(e.code) && !e.altKey) g.querySelector('text').textContent = e.key.toUpperCase();
    if (!calm.matches && !/^(Shift|Control|Alt|Meta)/.test(e.code)) {
      const at = g.getBoundingClientRect(), all = board.getBoundingClientRect(), word = make('span', { className: 'noise', textContent: noises[count++ % noises.length] });
      word.style.cssText = `left:${at.left + at.width / 2 - all.left}px;top:${at.top - all.top}px;--r:${count % 2 ? -9 : 8}deg`;
      word.onanimationend = () => word.remove();
      board.append(word);
    }
    const isHeld = isMac ? e.ctrlKey && e.metaKey : e.altKey && e.shiftKey;
    if (isHeld) { const hit = actions.find((a) => a.key === e.code || a.key === '1–9' && /^Digit[1-9]$/.test(e.code)); if (hit) show(hit); }
  });
  const up = (code) => { down.delete(code); caps.get(code)?.classList.remove('down'); };
  addEventListener('keyup', (e) => { up(e.code); if (e.key === 'Meta') for (const code of [...down]) up(code); }); // macOS doesn't report letters let go while ⌘ is down
  addEventListener('blur', () => { for (const code of [...down]) up(code); });
  onSight(board, () => { if (!shown) show(actions[1]); }, 0.6);
}

/* The downloads --------------------------------------------------------------- */

{
  const home = 'https://github.com/Swight5/Pastability', file = (name) => `${home}/releases/download/v6.0.0/Pastability-6.0.0-${name}`;
  const isNew = `<p class="note">This is its first version here. Text from the screen, snippets and the paste queue are only on the Mac so far. Something looks odd? <a href="${home}/issues">Tell me</a>.</p>`;
  const systems = {
    mac: ['Mac', file('macOS.zip'), 'For macOS 14 or later, on Apple silicon and Intel. No notch? It hangs from the top edge.', '',
      ['<b>Unzip it</b> and move Pastability to Applications.', '<b>Open it.</b> If macOS stops you, go to System Settings, Privacy &amp; Security, and choose Open Anyway.', '<b>Allow Accessibility</b> when it asks, so it can paste for you.']],
    windows: ['Windows', file('windows-x64-setup.exe'), `For Windows 10 and 11. Also <a href="${file('windows-arm64-setup.exe')}">for ARM</a>, or as a zip for <a href="${file('windows-x64.zip')}">x64</a> and <a href="${file('windows-arm64.zip')}">ARM</a>.`, isNew,
      ['<b>Run the setup.</b> It takes a few seconds and asks nothing.', '<b>If Windows stops you,</b> choose More info, then Run anyway. The app isn’t signed yet.', '<b>Copy something,</b> then push the pointer to the middle of the top edge.']],
    linux: ['Linux', file('linux-x86_64.AppImage'), `An AppImage for x86-64. Also <a href="${file('linux-amd64.deb')}">as a .deb</a>, and for ARM as an <a href="${file('linux-arm64.AppImage')}">AppImage</a> or <a href="${file('linux-arm64.deb')}">.deb</a>.`, isNew,
      ['<b>Let it run:</b> right-click the file, Properties, and allow running it as a program. The .deb installs as usual.', '<b>Copy something,</b> then push the pointer to the middle of the top edge.', '<b>On Wayland,</b> give the command <code>pastability --shelf</code> a shortcut in your keyboard settings.']],
  };
  const show = (key, isAsked) => {
    const [name, href, about, note, steps] = systems[key];
    for (const tab of $('systems').children) { tab.setAttribute('aria-selected', tab.dataset.key === key); tab.tabIndex = tab.dataset.key === key ? 0 : -1; if (isAsked && tab.dataset.key === key) tab.focus({ preventScroll: true }); }
    $('system').innerHTML = `<a class="button ink" data-cursor="get it" href="${href}">Download for ${name}</a><p class="note">${about}</p>${note}`;
    $('steps').innerHTML = steps.map((s) => `<li><span>${s}</span></li>`).join('');
  };
  const keys = Object.keys(systems);
  for (const key of keys) {
    const tab = make('button', { type: 'button', textContent: systems[key][0], onclick: () => show(key) });
    tab.setAttribute('role', 'tab'); tab.setAttribute('aria-controls', 'system'); tab.dataset.key = key;
    tab.onkeydown = (e) => { const by = { ArrowLeft: -1, ArrowRight: 1 }[e.key]; if (by) show(keys[(keys.indexOf(key) + by + keys.length) % keys.length], true); };
    $('systems').append(tab);
  }
  show(system);
  $('your-system').textContent = systems[system][0];
  $('star').innerHTML = doodle('star', { size: 30 });
}
