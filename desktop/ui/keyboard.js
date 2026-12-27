// Your keyboard, drawn key by key. Press the real one and it answers here.
import { ask, make, openMenu, sticker } from './kit.js'
import { actions, anyDigit, capText, codeOf, guessShape, heldOf, keyName, label, modifierCodes, modifierNames, parts, plan, shapes } from '../core/keys.js'

const space = 'http://www.w3.org/2000/svg'
const draw = (name, props, ...children) => { const el = document.createElementNS(space, name); for (const [key, value] of Object.entries(props)) if (value !== undefined) el.setAttribute(key, value); el.append(...children.filter(Boolean)); return el }

/** A key's outline. The tall Enter key has a step on its left side. */
function outline(x, y, w, h, step, r = 6) {
  if (!step) return `M${x + r} ${y}h${w - 2 * r}q${r} 0 ${r} ${r}v${h - 2 * r}q0 ${r} ${-r} ${r}h${2 * r - w}q${-r} 0 ${-r} ${-r}v${2 * r - h}q0 ${-r} ${r} ${-r}z`
  const mid = h / 2 - 2
  return `M${x + r} ${y}h${w - 2 * r}q${r} 0 ${r} ${r}v${h - 2 * r}q0 ${r} ${-r} ${r}h${2 * r - w + step}q${-r} 0 ${-r} ${-r}v${3 + r - h + mid}q0 -3 -3 -3h${3 + r - step}q${-r} 0 ${-r} ${-r}v${2 * r - mid}q0 ${-r} ${r} ${-r}z`
}

export class Keyboard {
  constructor(root) {
    Object.assign(this, { root, down: new Set(), printed: null, recording: null, message: null })
    this.name = make('h2')
    this.board = make('div.keyboard')
    this.bubble = make('div.bubble', { role: 'status' })
    this.rows = make('div.key-rows')
    this.notes = make('div.key-notes')
    root.append(make('div.key-head', {}, this.name, make('span.grow'), make('button.link', { onclick: event => this.choose(event.currentTarget) }, 'Looks different?')), this.board, this.bubble, this.rows, this.notes)
    navigator.keyboard?.getLayoutMap?.().then(map => { this.printed = map; this.draw() }, () => {})
    addEventListener('keydown', event => this.press(event), true)
    addEventListener('keyup', event => { this.down.delete(event.code); this.light(); this.rest() }, true)
    addEventListener('blur', () => { this.down.clear(); this.recording ? this.stop() : this.rest(); this.light() })
  }
  get isShown() { return !this.root.hidden }

  learn(state) {
    this.state = state
    this.draw()
  }

  /** What you told us wins over what the system says, and that over a guess. */
  get kind() {
    const { keyboard } = this.state.settings, found = this.state.computer ?? { isLaptop: false, keyboards: [] }
    const laptop = keyboard.laptop ?? (found.isLaptop && !found.keyboards.length)
    return { shape: keyboard.shape ?? guessShape(this.printed), laptop, pad: keyboard.pad ?? !laptop }
  }
  choose(at) {
    const { shape, laptop, pad } = this.kind, set = changes => ask('set', { keyboard: { ...this.state.settings.keyboard, ...changes } })
    openMenu([...Object.entries(shapes).map(([key, title]) => [title, () => set({ shape: key }), { isOn: shape === key }]), null,
      ['Laptop keyboard', () => set({ laptop: !laptop, pad: laptop }), { isOn: laptop }], ['Number pad', () => set({ pad: !pad }), { isOn: pad }], null, ['Let Pastability Guess', () => ask('set', { keyboard: {} }), { isOn: false }]], at)
  }

  draw() {
    if (!this.state) return
    const { computer, system } = this.state, kind = this.kind, { width, height, caps } = plan(kind), unit = 45
    this.name.textContent = (!kind.laptop && computer?.keyboards[0]) || (computer?.computer ? `${computer.computer} keyboard` : kind.laptop ? 'Your laptop’s keyboard' : 'Your keyboard')
    this.caps = new Map()
    const svg = draw('svg', { viewBox: `0 0 ${width * unit} ${height * unit}`, role: 'img', 'aria-label': 'Drawing of your keyboard' })
    for (const { code, x, y, w, h, step } of caps) {
      const text = capText(code, this.printed, system), isWide = text.length > 1, left = x * unit + 2, top = y * unit + 2, wide = w * unit - 4, tall = h * unit - 4
      const size = isWide ? Math.min(13, (wide - 9) / text.length / 0.58) : h < 1 ? 11 : 16
      const path = draw('path', { d: outline(left, top, wide, tall, step && step * unit, h < 1 ? 4 : 6) })
      const cap = draw('g', { class: 'cap' + (modifierCodes[code] || isWide || w > 1 ? ' dim' : ''), 'data-code': code }, path, draw('text', { x: left + wide / 2 + (step ? step * unit / 2 : 0), y: top + tall / 2 + size * 0.36, 'font-size': size.toFixed(1) }, text))
      cap.box = { left, top, wide, tall }
      svg.append(cap)
      this.caps.set(code, cap)
    }
    this.board.replaceChildren(svg)
    this.board.style.setProperty('--shape', `${width} / ${height}`)
    this.drawRows()
    this.light()
  }

  drawRows() {
    const { settings: { keys }, problems, system, isWayland } = this.state
    this.rows.replaceChildren(...Object.entries(actions).map(([action, { title, sticker: name, hex }]) => {
      const isOn = this.recording === action, combo = keys[action]
      return make('button.key-row' + (isOn ? '.on' : ''), { style: { '--tint': hex }, 'aria-pressed': String(isOn), onclick: () => isOn ? this.stop() : this.record(action) }, sticker(name, 25), make('span', {}, title, problems[action] && !isWayland && make('small', {}, 'Another app has these keys. Pick others.')), make('span.caps', {}, isOn ? make('em', {}, 'Press keys') : combo ? parts(combo, system).map(part => make('kbd', {}, part)) : make('em', {}, 'No keys')))
    }))
    const reset = make('button.link', { onclick: async () => { await ask('set', { keys: null }); this.say('All shortcuts are back to how they came.', 'star') } }, 'Reset All Shortcuts')
    this.notes.replaceChildren(...[isWayland && make('p', {}, 'On Wayland, only your desktop can listen for keys while another app is in front. In your desktop’s keyboard settings, add shortcuts that run ', make('code', {}, 'pastability --shelf'), ', ', make('code', {}, '--studio'), ', ', make('code', {}, '--pick'), ' or ', make('code', {}, '--paste=1'), '.'), make('span.grow'), reset].filter(Boolean))
  }

  /** Lights the keys you hold, and marks the ones that do something. */
  light() {
    if (!this.caps || !this.isShown) return
    const { keys } = this.state.settings, held = { ctrl: false, alt: false, shift: false, meta: false }
    for (const code of this.down) if (modifierCodes[code]) held[modifierCodes[code]] = true
    const isHolding = Object.values(held).some(Boolean)
    for (const cap of this.caps.values()) { cap.classList.toggle('down', this.down.has(cap.dataset.code)); cap.classList.remove('mark'); cap.querySelector('svg')?.remove() }
    for (const [action, combo] of Object.entries(keys)) {
      if (!combo || (isHolding && Object.keys(held).some(key => held[key] && !combo[key]))) continue
      for (const key of combo.key === anyDigit ? [...'123456789'] : [combo.key]) {
        const cap = this.caps.get(codeOf(key, this.printed))
        if (!cap) continue
        const { left, top, wide, tall } = cap.box, picture = sticker(actions[action].sticker, 26, { edge: false })
        cap.classList.add('mark')
        cap.style.setProperty('--tint', actions[action].hex)
        for (const [name, value] of [['x', left + wide - 27], ['y', top + tall - 26], ['width', 25], ['height', 25]]) picture.setAttribute(name, value)
        cap.append(picture)
      }
    }
    if (!this.recording && !this.message) this.say()
  }

  say(text, name = 'keyboard', isBad = false) {
    clearTimeout(this.quiet)
    this.message = text ?? null
    const { system } = this.state, { ctrl, alt, shift } = modifierNames(system)
    this.bubble.classList.toggle('bad', isBad)
    this.bubble.replaceChildren(sticker(isBad ? 'lock' : name, 24, { edge: false }), make('b', {}, text ?? `Hold ${ctrl}, ${alt} or ${shift} to see what they do. Click a shortcut below to change it.`), this.recording && make('small', {}, 'Esc cancels, ⌫ clears') || '')
    if (text && !this.recording) this.quiet = setTimeout(() => { this.message = null; this.say() }, 5200)
  }

  record(action) {
    this.recording = action
    this.hears = true
    ask('hearKeys', true)
    this.drawRows()
    this.say(action === 'quickPaste' ? 'Press the keys to hold, and any number from 1 to 9.' : `Press the new keys for “${actions[action].title}”.`, actions[action].sticker)
  }
  /** Shortcuts wake up once every key is up again, so the ones you just chose don't fire right away. */
  rest() {
    if (!this.hears || this.recording || this.down.size) return
    this.hears = false
    ask('hearKeys', false)
  }
  stop() {
    this.recording = null
    this.rest()
    // Some systems never tell when a key goes up.
    setTimeout(() => { if (!this.recording) { this.down.clear(); this.rest(); this.light() } }, 1500)
    this.drawRows()
    this.message = null
    this.say()
  }

  async press(event) {
    if (!this.isShown || (event.target.matches?.('input, textarea') && !this.recording)) return
    this.down.add(event.code)
    this.light()
    if (!this.recording) return
    event.preventDefault()
    event.stopPropagation()
    if (event.repeat || modifierCodes[event.code]) return
    const action = this.recording, held = heldOf(event), isPlain = !Object.values(held).some(Boolean)
    if (event.code === 'Escape' && isPlain) return this.stop()
    if (['Backspace', 'Delete'].includes(event.code) && isPlain) { await ask('setKeys', action, null); this.stop(); return this.say(`“${actions[action].title}” has no keys now.`, 'star') }
    const key = keyName(event.code, this.printed?.get(event.code) ?? event.key)
    if (!key) return this.say('That key can’t be used in a shortcut. Try a letter, a number or F1 to F12.', 'lock', true)
    const combo = { key, ...held }, { outcome, note, isTaken } = await ask('setKeys', action, combo)
    if (outcome === 'refused') return this.say(note, 'lock', true)
    this.stop()
    this.say(isTaken ? 'Another app already uses these keys. Pick others.' : note ?? `Saved. ${label(this.state.settings.keys[action] ?? combo, this.state.system)} works everywhere now.`, 'star', isTaken)
  }
}
