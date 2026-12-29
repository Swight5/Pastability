// Small pieces every page uses: elements, your look, printed dots, springs, bursts and menus.
import { inkOn, parseHex } from '../core/color.js'

export const ask = (...words) => window.pasta.ask(...words)
export const calm = matchMedia('(prefers-reduced-motion: reduce)')
export const $ = (selector, root = document) => root.querySelector(selector)

/** make('button.icon', { title: 'Close', onclick }, 'text or elements') */
export function make(name, props = {}, ...children) {
  const [tag, ...classes] = name.split('.'), el = document.createElement(tag || 'div')
  if (classes.length) el.className = classes.join(' ')
  if (tag === 'button') el.type = 'button'
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue
    if (key === 'html') el.innerHTML = value
    else if (key === 'style') for (const [name, each] of Object.entries(value)) el.style.setProperty(name, each)
    else if (key.startsWith('on') || ['value', 'checked', 'disabled', 'hidden'].includes(key)) el[key] = value
    else if (key === 'data') Object.assign(el.dataset, value)
    else el.setAttribute(key, value === true ? '' : value)
  }
  el.append(...children.flat().filter(child => child !== null && child !== undefined && child !== false))
  return el
}
export const doodle = (name, size = 22, options) => window.doodle(name, { size, ...options })
export const sticker = (name, size, options) => { const box = document.createElement('template'); box.innerHTML = doodle(name, size, options); return box.content.firstChild }
export const icon = paths => `<svg viewBox="0 0 20 20" aria-hidden="true">${paths}</svg>`
export const icons = {
  down: icon('<path d="m5 7.5 5 5 5-5" stroke-width="3"/>'),
  search: icon('<circle cx="8.6" cy="8.6" r="5.6"/><path d="m13 13 4 4"/>'), plus: icon('<path d="M10 3.6v12.8M3.6 10h12.8"/>'), more: icon('<path d="M4 10h.01M10 10h.01M16 10h.01" stroke-width="3.2"/>'),
  studio: icon('<rect x="3" y="3" width="5.6" height="5.6" rx="1.4"/><rect x="11.4" y="3" width="5.6" height="5.6" rx="1.4"/><rect x="3" y="11.4" width="5.6" height="5.6" rx="1.4"/><rect x="11.4" y="11.4" width="5.6" height="5.6" rx="1.4"/>'),
  back: icon('<path d="M12 4 6 10l6 6"/>'), close: icon('<path d="m5 5 10 10M15 5 5 15"/>'), closer: icon('<circle cx="8.6" cy="8.6" r="5.6"/><path d="m13 13 4 4M8.6 6.2v4.8M6.2 8.6H11"/>'), further: icon('<circle cx="8.6" cy="8.6" r="5.6"/><path d="m13 13 4 4M6.2 8.6H11"/>')
}

/** Puts your colors and sizes on a page, or on a part of it. */
export const logoFile = key => key && key !== 'original' ? `logo-${key}.svg` : 'logo.svg'
export function wear(look, root = document.documentElement) {
  if (root === document.documentElement) for (const img of document.querySelectorAll('img[src*="ui/logo"], img[src^="logo"]')) if (!img.closest('.logos')) img.src = img.getAttribute('src').replace(/logo[a-z-]*\.svg$/, logoFile(look.logo))
  const sizes = { outline: 'px', corner: 'px' }
  for (const key of ['accent', 'copy', 'dash', 'paper']) root.style.setProperty('--' + key, look[key])
  for (const [key, unit] of Object.entries(sizes)) root.style.setProperty('--' + key, look[key] + unit)
  root.style.setProperty('--on-accent', inkOn(parseHex(look.accent)))
  root.style.setProperty('--text-scale', look.textScale)
}

/** Printed dots that grow toward one corner, like shading in a comic. `corner` is where they are largest, from 0,0 to 1,1. */
export function halftone(canvas, { color, spacing = 9, largest = 3, corner = [0.5, 1], reach = 0.75, strength = 1 }) {
  const { offsetWidth: width, offsetHeight: height } = canvas, scale = devicePixelRatio || 1
  if (!width || !height) return
  Object.assign(canvas, { width: width * scale, height: height * scale })
  const pen = canvas.getContext('2d')
  pen.scale(scale, scale)
  pen.fillStyle = color
  if (strength <= 0) return
  const far = [Math.max(corner[0], 1 - corner[0]) || 1, Math.max(corner[1], 1 - corner[1]) || 1]
  pen.beginPath()
  for (let row = 0, y = 0; y < height + spacing; y += spacing / 2, row++) {
    for (let x = row % 2 ? spacing / 2 : 0; x < width + spacing; x += spacing) {
      const near = 1 - Math.hypot((x / width - corner[0]) / far[0] * (corner[0] === 0.5 ? 0.35 : 1), (y / height - corner[1]) / far[1]) / reach
      const radius = largest * strength * Math.min(Math.max(near, 0) * 1.25, 1)
      if (radius > 0.3) { pen.moveTo(x + radius, y); pen.arc(x, y, radius, 0, 7) }
    }
  }
  pen.fill()
}
/** Draws the dots now and again whenever their place changes size. */
export function dots(canvas, options) {
  const draw = () => halftone(canvas, options())
  new ResizeObserver(draw).observe(canvas)
  return draw
}

/** An easing that moves like a spring. `bounce` goes from 0, no overshoot, to 1. */
export function spring(bounce = 0.5) {
  const damping = 1 - 0.58 * bounce, steps = 42, speed = 7.2 / Math.max(damping, 0.55), turn = speed * Math.sqrt(Math.max(1 - damping * damping, 0.0001))
  const at = t => 1 - Math.exp(-damping * speed * t) * (Math.cos(turn * t) + damping * speed / turn * Math.sin(turn * t))
  return `linear(${Array.from({ length: steps + 1 }, (_, i) => i === steps ? 1 : at(i / steps).toFixed(4)).join(', ')})`
}

const words = ['SNAG!', 'YOINK!', 'GOT IT!', 'SNIP!', 'MINE!', 'KA-CHING!']
const spikes = Array.from({ length: 28 }, (_, i) => {
  const angle = i * Math.PI / 14 - Math.PI / 2, far = i % 2 ? 0.68 : [1, 0.86, 0.95, 0.82][i / 2 % 4]
  return `${(110 + 106 * far * Math.cos(angle)).toFixed(1)},${(66 + 63 * far * Math.sin(angle)).toFixed(1)}`
}).join(' ')
let said = Math.floor(Math.random() * words.length)
/** The spiky burst comics put around a sound effect. */
export function burst(word = words[said++ % words.length]) {
  const size = Math.min(34, 190 / word.length * 1.18)
  return `<svg viewBox="0 0 220 132" aria-hidden="true"><polygon points="${spikes}" transform="translate(-7 -6)" fill="var(--copy)" stroke="#141312" stroke-width="7" stroke-linejoin="round"/><polygon points="${spikes}" fill="var(--accent)" stroke="#141312" stroke-width="7" stroke-linejoin="round"/><text x="110" y="${66 + size * 0.36}" text-anchor="middle" font-family="Display" font-size="${size}" fill="#F6F3EC" stroke="#141312" stroke-width="7" stroke-linejoin="round" paint-order="stroke">${word}</text></svg>`
}
/** Bursts open in the middle of something, says its word and is gone. */
export function bang(root, word, { x = 50, y = 46 } = {}) {
  root.querySelector(':scope > .burst')?.remove()
  const el = make('div.burst', { html: burst(word), style: { left: x + '%', top: y + '%' } })
  el.onanimationend = () => el.remove()
  root.append(el)
}

/** A short menu. `items` are [title, run, { key, warn, sticker, isOn }] or null for a line. */
export function openMenu(items, at, { onClose = () => {} } = {}) {
  closeMenu()
  const run = action => () => { closeMenu(); action() }
  const hasChecks = items.some(item => item?.[2]?.isOn !== undefined)
  const menu = make('div.menu', { role: 'menu' }, items.map(item => item ? make('button', { role: 'menuitem', class: undefined, onclick: run(item[1]) }, hasChecks && make('span.check', {}, item[2]?.isOn ? '✓' : ''), item[2]?.sticker && sticker(item[2].sticker, 20, { edge: false }), make('span', {}, item[0]), item[2]?.key && make('kbd', {}, item[2].key)) : make('hr')))
  items.forEach((item, i) => { if (item?.[2]?.warn) menu.children[i].classList.add('warn') })
  document.body.append(menu)
  const { offsetWidth: width, offsetHeight: height } = menu, edge = 8
  const box = at instanceof Element ? at.getBoundingClientRect() : { left: at.x, right: at.x, bottom: at.y, top: at.y, width: 0 }
  const left = Math.min(Math.max(at instanceof Element ? box.right - width : box.left, edge), innerWidth - width - edge)
  const below = box.bottom + 6 + height <= innerHeight - edge, top = below ? box.bottom + 6 : Math.max(box.top - height - 6, edge)
  Object.assign(menu.style, { left: left + 'px', top: top + 'px' })
  menu.style.setProperty('--from', `${(box.left + box.width / 2 - left) / width * 100}% ${below ? 0 : 100}%`)
  const back = document.activeElement, outside = event => { if (!menu.contains(event.target)) { event.preventDefault(); event.stopPropagation(); closeMenu() } }
  const keys = event => {
    const all = [...menu.querySelectorAll('button')], now = all.indexOf(document.activeElement)
    if (event.key === 'Escape' || event.key === 'Tab') closeMenu()
    else if (event.key === 'ArrowDown') all[(now + 1) % all.length].focus()
    else if (event.key === 'ArrowUp') all[(now - 1 + all.length) % all.length].focus()
    else if (event.key !== 'Enter' && event.key !== ' ') return
    else return
    event.preventDefault(); event.stopPropagation()
  }
  addEventListener('pointerdown', outside, true)
  addEventListener('keydown', keys, true)
  menu.querySelector('button')?.focus({ focusVisible: false })
  shut = () => { removeEventListener('pointerdown', outside, true); removeEventListener('keydown', keys, true); menu.remove(); back?.focus?.({ focusVisible: false }); onClose() }
  return menu
}
let shut = null
export function closeMenu() { const run = shut; shut = null; run?.() }
export const isMenuOpen = () => Boolean(shut)

/** A row of choices where one is on. */
export function choice(options, value, onPick, name) {
  const row = make('div.choice', { role: 'radiogroup', 'aria-label': name })
  const draw = now => row.replaceChildren(...options.map(([key, title]) => make('button', { role: 'radio', 'aria-checked': String(key === now), onclick: () => { draw(key); onPick(key) } }, title)))
  draw(value)
  row.set = draw
  return row
}
export function toggle(isOn, onChange, name) {
  const button = make('button.toggle', { role: 'switch', 'aria-checked': String(isOn), 'aria-label': name }, make('i'))
  button.set = value => button.setAttribute('aria-checked', String(value))
  button.onclick = () => { const next = button.getAttribute('aria-checked') !== 'true'; button.set(next); onChange(next) }
  return button
}
/** A slider with its value beside it. */
export function slider({ low, high, value, step = (high - low) / 100, name, show = v => Math.round(v), onInput }) {
  const input = make('input.slider', { type: 'range', min: low, max: high, step, 'aria-label': name }), output = make('output', {}, String(show(value)))
  const paint = () => input.style.setProperty('--at', (input.value - low) / (high - low) * 100 + '%')
  input.value = value
  input.oninput = () => { paint(); output.textContent = show(Number(input.value)); onInput(Number(input.value)) }
  paint()
  const box = make('div.slide', {}, input, output)
  box.set = next => { input.value = next; output.textContent = show(next); paint() }
  return box
}
