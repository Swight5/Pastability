// The wall: 5,400 colors in one picture you can walk up to, your own pins on top, and a mixer for new ones.
import { Atlas, clamp, companions, contrast, fromLch, hexOf, hslOf, inkOn, lch, mostChroma, oklchOf, parseHex, pinSerial, rgbOf } from '../core/color.js'
import { age } from '../core/clips.js'
import { ask, bang, calm, choice, icons, make, openMenu, slider, sticker } from './kit.js'

const air = 0.6 // Space between two rooms, in rows.
const closest = 14
const white = parseHex('#FFFFFF'), black = parseHex('#000000')
const pinPicture = size => { const image = new Image(size, size); image.src = 'data:image/svg+xml,' + encodeURIComponent(window.doodle('mappin', { size }).replace('<svg', '<svg xmlns="http://www.w3.org/2000/svg"')); return image }

export class Wall {
  constructor(root, { onSize = () => {}, onBusy = () => {} } = {}) {
    Object.assign(this, { root, onSize, onBusy, says: () => {}, view: 'wall', picked: null, found: null, query: '', isDropping: false, isMixing: false, zoom: 1, x: 0, y: 0, pins: [], copied: [], places: new Map() })
    this.atlas = new Atlas(window.colorAtlasData)
    this.tops = Array.from({ length: this.atlas.rows }, (_, row) => row + this.atlas.rooms.indexOf(this.atlas.roomOf(row)) * air)
    this.tall = this.atlas.rows + (this.atlas.rooms.length - 1) * air
    this.pin = pinPicture(24)
    this.pin.onload = () => this.draw()
    this.build()
  }

  build() {
    const tool = (name, title, run, hint) => make('button.button.small', { title: hint, onclick: run }, sticker(name, 20, { edge: false }), title)
    this.tabs = choice([['wall', 'Wall'], ['mine', 'Mine'], ['copied', 'Copied']], 'wall', view => this.show(view), 'Which colors')
    this.drop = tool('mappin', 'Drop a Pin', () => this.dropping(!this.isDropping), 'Click it, then click a color on the wall')
    this.out = make('button.icon', { title: 'Further away', html: icons.further, onclick: () => this.zoomTo(this.zoom / 1.8) })
    this.in = make('button.icon', { title: 'Closer', html: icons.closer, onclick: () => this.zoomTo(this.zoom * 1.8) })
    this.canvas = make('canvas.colors', { tabindex: '0', role: 'application', 'aria-label': 'Wall of 5,400 colors. Arrow keys move, Enter copies, P pins.' })
    this.board = make('div.board', {}, this.canvas)
    this.list = make('div.mine-list', { hidden: true })
    this.details = make('div.details', { 'aria-live': 'polite' })
    this.main = make('div.wall', {}, make('div.wall-bar', {}, this.tabs, make('span.grow'), this.drop, tool('dropper', 'From Screen', () => ask('pickColor'), 'Point at any color on your screen'), tool('brush', 'Mix', () => this.mix(), 'Make a color of your own'), this.out, this.in), this.board, this.list, this.details)
    this.mixer = make('div.mixer', { hidden: true })
    this.root.replaceChildren(this.main, this.mixer)
    new ResizeObserver(() => { this.settle(); this.draw(); this.onSize() }).observe(this.canvas)
    this.listen()
    this.describe()
  }

  learn(state) {
    this.state = state
    this.pins = state.colors.pins
    for (const { hex } of this.pins) if (!this.places.has(hex)) this.places.set(hex, this.atlas.nearest(parseHex(hex)))
    const mine = this.tabs.children[1]
    mine.textContent = this.pins.length ? `Mine ${this.pins.length}` : 'Mine'
    if (this.view !== 'wall') this.fill()
    this.describe()
    this.draw()
  }

  /** `pin` opens one of your colors, so you can name it right after picking it from the screen. */
  async open({ pin } = {}) {
    this.query = ''; this.found = null
    this.closeMixer()
    this.show('wall')
    const mine = this.pins.find(each => each.id === pin)
    if (mine) this.edit(mine)
  }
  show(view) {
    this.view = view
    this.tabs.set(view)
    this.dropping(false)
    this.board.hidden = view !== 'wall'
    this.list.hidden = view === 'wall'
    this.details.hidden = view !== 'wall'
    for (const el of [this.drop, this.out, this.in]) el.hidden = view !== 'wall'
    if (view === 'copied') ask('page', { gallery: 'color' }).then(({ clips }) => { this.copied = clips; this.fill() })
    if (view !== 'wall') this.fill()
    this.describe()
    this.draw()
  }

  // Finding ------------------------------------------------------------------

  find(query) {
    this.query = query.trim()
    this.found = this.atlas.matches(query)
    if (this.view !== 'wall') this.fill()
    if (this.found?.size === 1) this.pick([...this.found][0])
    else { this.picked = null; if (this.found) this.zoomTo(1); this.describe(); this.draw() }
  }

  pick(number, { reveals = true } = {}) {
    this.picked = number
    if (reveals && number) this.bring(number)
    this.describe()
    this.draw()
  }

  /** The strip under the wall: what a color is called, its number, and its values to copy. */
  describe() {
    const { picked, details } = this
    if (!picked) {
      const [title, more] = this.found ? [this.found.size ? `${this.found.size.toLocaleString('en')} colors match “${this.query}”` : `Nothing matches “${this.query}”`, this.found.size ? 'Click one to pick it.' : 'Try a hue like teal, a serial like PB-0427, or a code like #E87E24.']
        : this.isDropping ? ['Now click a color', 'It gets a pin and a number of your own. Esc cancels.'] : ['5,400 colors, each with its own number', 'Click one to pick it. Double-click to copy it. Pinch or scroll to come closer.']
      return details.replaceChildren(sticker(this.isDropping ? 'mappin' : 'palette', 34), make('div', {}, make('b', {}, title), make('p', {}, more)))
    }
    const hex = this.atlas.hex(picked), color = parseHex(hex), mine = this.pins.find(pin => pin.hex === hex)
    const chip = text => make('button.value', { title: 'Copy', onclick: () => this.copy(text) }, text)
    details.replaceChildren(make('span.swatch', { style: { '--color': hex } }),
      make('div', {}, make('p.name', {}, make('b', {}, this.atlas.name(picked)), make('button.serial', { title: 'Copy the serial number', onclick: () => this.copy(Atlas.serial(picked)) }, Atlas.serial(picked))), make('p.values', {}, chip(hex), chip(rgbOf(color)), chip(hslOf(color)), chip(oklchOf(color)))),
      make('span.grow'), mine ? make('button.button', { onclick: () => this.edit(mine) }, pinSerial(mine)) : make('button.button.main', { onclick: () => this.pinIt(picked) }, 'Pin It'))
  }

  async copy(text, at) {
    await ask('copyText', text)
    if (this.state?.settings.look.bursts) bang(at ? this.board : this.details, 'SNAG!', at ?? { x: 50, y: 40 })
    this.says(`Copied ${text}`)
  }

  // Pins -----------------------------------------------------------------------

  dropping(isOn) {
    this.isDropping = isOn
    this.board.classList.toggle('dropping', isOn)
    this.drop.classList.toggle('held', isOn)
    if (isOn) this.picked = null
    this.describe()
    this.draw()
  }
  async pinIt(number) {
    const hex = this.atlas.hex(number), had = this.pins.find(pin => pin.hex === hex)
    this.dropping(false)
    this.pick(number)
    if (had) return this.says(`Already yours, as ${pinSerial(had)}.`)
    const pin = await ask('addColor', { hex, name: this.atlas.suggestedName(parseHex(hex)), origin: 'wall' })
    const box = this.cell(number), falling = make('div.falling', { style: { left: box.x + box.w / 2 + 'px', top: box.y + box.h / 2 + 'px' } }, sticker('mappin', 40))
    this.board.append(falling)
    falling.onanimationend = () => falling.remove()
    if (calm.matches) falling.remove()
    this.says(`Pinned as ${pin.serial}.`, ['Name It', () => this.edit(this.pins.find(each => each.id === pin.id))])
  }

  /** Your own colors, or the ones you copied, as cards. */
  fill() {
    const words = this.query.toLowerCase(), has = (...texts) => !words || texts.some(text => text?.toLowerCase().includes(words))
    const isMine = this.view === 'mine'
    const cards = isMine ? this.pins.filter(pin => has(pin.name, pin.note, pin.hex, pinSerial(pin))).map(pin => this.swatchCard(pin.hex, pin.name || pin.hex, pinSerial(pin), pin.note || this.from(pin), () => this.edit(pin), event => this.pinMenu(pin, event)))
      : this.copied.filter(clip => has(clip.color, clip.title)).map(clip => this.swatchCard(clip.color, clip.title, Atlas.serial(this.atlas.nearest(parseHex(clip.color))), `Copied ${age(clip.at) === 'Now' ? 'just now' : age(clip.at)}`, () => { this.show('wall'); this.pick(this.atlas.nearest(parseHex(clip.color))) }))
    this.list.replaceChildren(...cards.length ? cards : [make('div.none', {}, sticker(isMine ? 'mappin' : 'dropper', 42), make('b', {}, isMine ? 'No colors of your own yet' : 'No copied colors yet'), make('p', {}, isMine ? 'Drop a pin on the wall, point at your screen, or mix one.' : 'Copy a code like #E87E24 and it shows up here.'))])
  }
  from(pin) { return { screen: pin.app ? `From ${pin.app}` : 'From your screen', wall: 'From the wall' }[pin.origin] ?? 'Mixed by you' }
  swatchCard(hex, title, serial, more, run, menu) {
    const el = make('button.swatch-card', { onclick: run, title: hex, style: { '--color': hex, '--on-color': inkOn(parseHex(hex)) } }, make('span.big', {}, hex), make('b', {}, title), make('small', {}, make('span', {}, serial), make('i', {}, more)))
    if (menu) el.oncontextmenu = event => { event.preventDefault(); menu(event) }
    return el
  }
  pinMenu(pin, event) {
    openMenu([['Copy Hex', () => this.copy(pin.hex), { sticker: 'dropper' }], ['Copy Serial', () => this.copy(pinSerial(pin)), { sticker: 'note' }], ['Edit…', () => this.edit(pin), { sticker: 'brush' }], null, ['Delete', () => this.remove(pin), { sticker: 'trash', warn: true }]], { x: event.clientX, y: event.clientY })
  }
  async remove(pin) {
    await ask('removeColor', pin.id)
    this.closeMixer()
    this.says(`${pinSerial(pin)} is gone.`, ['Undo', () => ask('restore')])
  }

  // Mixing ---------------------------------------------------------------------

  edit(pin) { this.mix(pin.hex, pin) }
  mix(hex, pin) {
    const start = parseHex(hex ?? (this.picked ? this.atlas.hex(this.picked) : null) ?? hexOf(fromLch({ l: 0.72, c: 0.15, h: this.state.settings.look.wallHue })))
    const { l, c, h } = lch(start)
    let value = { l, s: clamp(c / Math.max(mostChroma(l, h), 0.001), 0, 1), h }, color = start
    let named = Boolean(pin?.name)
    const serial = pin ? pinSerial(pin) : pinSerial({ number: this.state.colors.next })
    const name = make('input.field', { value: pin?.name ?? this.atlas.suggestedName(start), 'aria-label': 'Name', maxlength: 60, oninput: () => { named = true } }), code = make('input.field.code', { 'aria-label': 'Color code', spellcheck: 'false', maxlength: 40 })
    const note = make('textarea.field', { placeholder: 'Note: where it’s from, what it’s for', 'aria-label': 'Note', maxlength: 500 })
    note.value = pin?.note ?? ''
    const card = make('div.pin-card', {}, make('span.sheet'), make('span.paint'), make('div', {}, make('b', {}, serial), make('small', {}, pin ? `${this.from(pin)}, ${new Date(pin.at).toLocaleDateString('en', { dateStyle: 'medium' })}` : 'Mixed by you, today')), sticker('mappin', 40))
    const onWhite = make('span.aa.light'), onBlack = make('span.aa'), pals = make('div.pals'), near = make('button.near')
    const set = () => { color = fromLch({ l: value.l, c: value.s * mostChroma(value.l, value.h), h: value.h }); show() }
    const percent = v => Math.round(v * 100) + '%'
    const hue = slider({ low: 0, high: 360, value: h, name: 'Hue', show: v => Math.round(v) + '°', onInput: v => { value.h = v; set() } })
    const strength = slider({ low: 0, high: 1, value: value.s, step: 0.005, name: 'Strength', show: percent, onInput: v => { value.s = v; set() } })
    const light = slider({ low: 0, high: 1, value: l, step: 0.0025, name: 'Light', show: percent, onInput: v => { value.l = v; set() } })
    const stops = make => Array.from({ length: 13 }, (_, i) => hexOf(make(i / 12))).join(', ')
    const show = ({ keepsCode = false } = {}) => {
      const hex = hexOf(color), number = this.atlas.nearest(color)
      this.mixer.style.setProperty('--color', hex)
      this.mixer.style.setProperty('--on-color', inkOn(color))
      if (!keepsCode) code.value = hex
      if (!named) name.value = this.atlas.suggestedName(color)
      hue.style.setProperty('--track', `linear-gradient(90deg, ${stops(t => fromLch({ l: 0.72, c: 0.4, h: t * 360 }))})`)
      strength.style.setProperty('--track', `linear-gradient(90deg, ${stops(t => fromLch({ l: value.l, c: t * mostChroma(value.l, value.h), h: value.h }))})`)
      light.style.setProperty('--track', `linear-gradient(90deg, ${stops(t => fromLch({ l: t, c: value.s * mostChroma(t, value.h), h: value.h }))})`)
      for (const [el, back] of [[onWhite, white], [onBlack, black]]) el.replaceChildren('Aa', make('small', {}, contrast(color, back).toFixed(1)))
      pals.replaceChildren(...companions(color).map(each => make('button', { title: each, 'aria-label': `Use ${each}`, style: { '--color': each }, onclick: () => { take(each); show() } })))
      near.replaceChildren(make('i', { style: { background: this.atlas.hex(number) } }), `On the wall as ${Atlas.serial(number)}`)
      near.onclick = () => { this.closeMixer(); this.show('wall'); this.pick(number) }
    }
    const take = hex => {
      const next = parseHex(hex)
      if (!next) return false
      const { l, c, h } = lch(next)
      color = { ...next, a: 1 }
      value = { l, s: clamp(c / Math.max(mostChroma(l, h), 0.001), 0, 1), h: c < 0.004 ? value.h : h }
      hue.set(value.h); strength.set(value.s); light.set(value.l)
      return true
    }
    code.oninput = () => { const works = take(code.value); code.classList.toggle('wrong', !works); if (works) show({ keepsCode: true }) }
    const save = async () => {
      const fields = { hex: hexOf(color), name: name.value.trim() || this.atlas.suggestedName(color), note: note.value.trim() }
      if (pin) await ask('editColor', pin.id, fields)
      const saved = pin ? { serial } : await ask('addColor', { ...fields, origin: 'mixed' })
      this.closeMixer()
      this.show('mine')
      this.says(`Saved as ${saved.serial}.`, ['Copy Hex', () => this.copy(fields.hex)])
    }
    const row = (title, control) => make('label.line', {}, make('span', {}, title), control)
    this.mixer.replaceChildren(
      make('div.mix-left', {}, card, make('div.aas', {}, onWhite, onBlack, make('small', {}, 'As text on white and black')), make('small.head', {}, 'Goes well with'), pals),
      make('form.mix-right', { onsubmit: event => { event.preventDefault(); save() } }, make('div.names', {}, name, code), row('Hue', hue), row('Strength', strength), row('Light', light), note,
        make('div.ends', {}, near, make('span.grow'), pin && make('button.icon', { title: 'Delete this color', 'aria-label': 'Delete this color', onclick: () => this.remove(pin) }, sticker('trash', 22, { edge: false })), make('button.button', { onclick: () => this.closeMixer() }, 'Cancel'), make('button.button.main', { type: 'submit' }, 'Save Color'))))
    this.isMixing = true
    this.main.hidden = true
    this.mixer.hidden = false
    show()
    if (hex) { code.value = hex; if (!named && pin) name.value = this.atlas.suggestedName(start) }
    if (document.hasFocus()) { name.focus({ focusVisible: false }); name.select() }
    this.onBusy(true)
  }
  closeMixer() {
    if (!this.isMixing) return
    this.isMixing = false
    this.mixer.hidden = true
    this.main.hidden = false
    this.onBusy(false)
    this.describe()
    this.draw()
  }

  /** Goes one step back. False when there is nothing left to close. */
  back() {
    if (this.isMixing) this.closeMixer()
    else if (this.isDropping) this.dropping(false)
    else if (this.picked) this.pick(null)
    else if (this.zoom > 1) this.zoomTo(1)
    else return false
    return true
  }

  // Looking around ----------------------------------------------------------------

  get size() {
    const { offsetWidth: width, offsetHeight: height } = this.canvas, left = 50
    const w = (width - left) / this.atlas.columns * this.zoom, h = height / this.tall * this.zoom
    return { width, height, left, w, h, mostX: Math.max(w * this.atlas.columns - (width - left), 0), mostY: Math.max(h * this.tall - height, 0) }
  }
  settle() {
    const { width, mostX, mostY } = this.size
    if (!width) return
    this.x = clamp(this.x, 0, mostX); this.y = clamp(this.y, 0, mostY)
    this.out.disabled = this.zoom <= 1.001
    this.in.disabled = this.zoom >= closest - 0.001
  }
  /** Comes closer or steps back, and keeps the point under the pointer where it is. */
  zoomTo(zoom, at, isSmooth = true) {
    const goal = clamp(zoom, 1, closest), { width, height, left } = this.size, picked = this.picked && this.cell(this.picked)
    const point = at ?? (picked ? { x: picked.x + picked.w / 2, y: picked.y + picked.h / 2 } : { x: left + (width - left) / 2, y: height / 2 })
    const step = next => {
      const by = next / this.zoom
      this.x = (this.x + point.x - left) * by - (point.x - left)
      this.y = (this.y + point.y) * by - point.y
      this.zoom = next
      this.settle()
      this.draw()
    }
    cancelAnimationFrame(this.moving)
    if (!isSmooth || calm.matches || document.hidden) return step(goal)
    const from = this.zoom, start = performance.now()
    const move = now => {
      const t = clamp((now - start) / 260, 0, 1), eased = 1 - (1 - t) ** 3
      step(from * (goal / from) ** eased)
      if (t < 1) this.moving = requestAnimationFrame(move)
    }
    this.moving = requestAnimationFrame(move)
  }
  /** Moves the wall until a color can be seen. */
  bring(number) {
    const box = this.cell(number), { width, height, left } = this.size
    if (box.x < left) this.x -= left - box.x + 8
    if (box.x + box.w > width) this.x += box.x + box.w - width + 8
    if (box.y < 0) this.y -= 8 - box.y
    if (box.y + box.h > height) this.y += box.y + box.h - height + 8
    this.settle()
  }
  cell(number) {
    const { left, w, h } = this.size, column = (number - 1) % this.atlas.columns, row = Math.floor((number - 1) / this.atlas.columns)
    return { x: left + column * w - this.x, y: this.tops[row] * h - this.y, w, h }
  }
  at(x, y) {
    const { left, w, h } = this.size, column = Math.floor((x - left + this.x) / w), high = (y + this.y) / h
    if (x < left || column < 0 || column >= this.atlas.columns) return null
    const row = this.tops.findIndex(top => high >= top && high < top + 1 + air / 2)
    return row < 0 ? null : row * this.atlas.columns + column + 1
  }

  draw() {
    if (this.frame) return
    this.frame = requestAnimationFrame(() => { this.frame = 0; this.paint() })
  }
  paint() {
    const { canvas, atlas, found, picked } = this, { width, height, left, w, h } = this.size, scale = devicePixelRatio || 1
    if (!width || this.view !== 'wall' || this.isMixing) return
    if (canvas.width !== Math.round(width * scale) || canvas.height !== Math.round(height * scale)) { canvas.width = Math.round(width * scale); canvas.height = Math.round(height * scale) }
    const pen = canvas.getContext('2d'), gap = clamp(h * 0.13, 0.45, 2), round = w > 26 ? 4 : 0
    pen.setTransform(scale, 0, 0, scale, 0, 0)
    pen.clearRect(0, 0, width, height)
    pen.save()
    pen.beginPath(); pen.roundRect(left, 0, width - left, height, 7); pen.clip()
    const first = Math.max(Math.floor(this.x / w), 0), last = Math.min(Math.ceil((this.x + width - left) / w), atlas.columns)
    this.tops.forEach((top, row) => {
      const y = top * h - this.y
      if (y > height || y + h < 0) return
      for (let column = first; column < last; column++) {
        const number = row * atlas.columns + column + 1
        pen.globalAlpha = !found || found.has(number) ? 1 : 0.13
        pen.fillStyle = '#' + atlas.hexes[number - 1]
        if (round) { pen.beginPath(); pen.roundRect(left + column * w - this.x, y, w - gap, h - gap, round); pen.fill() }
        else pen.fillRect(left + column * w - this.x, y, w - gap, h - gap)
        if (w > 48 && h > 17 && pen.globalAlpha === 1) {
          const hex = '#' + atlas.hexes[number - 1], x = left + column * w - this.x + 6
          pen.fillStyle = inkOn(parseHex(hex))
          pen.font = '800 10.5px Rounded'
          pen.fillText(Atlas.serial(number), x, y + 14)
          if (h > 32) { pen.font = '500 10px Rounded'; pen.fillText(hex, x, y + 27) }
        }
      }
    })
    pen.globalAlpha = 1
    if (picked) {
      const box = this.cell(picked), wide = Math.max(box.w * 1.35, 26), tall = Math.max(box.h * 1.35, 18), x = clamp(box.x + box.w / 2 - wide / 2, left + 2, width - wide - 2), y = clamp(box.y + box.h / 2 - tall / 2, 2, height - tall - 2)
      for (const [grow, color] of [[5, '#141312'], [3, '#F6F3EC'], [0, atlas.hex(picked)]]) { pen.fillStyle = color; pen.beginPath(); pen.roundRect(x - grow, y - grow, wide + grow * 2, tall + grow * 2, 5 + grow); pen.fill() }
      if (w > 48 && h > 17) { pen.fillStyle = inkOn(parseHex(atlas.hex(picked))); pen.font = '800 12px Rounded'; pen.fillText(Atlas.serial(picked), x + 8, y + tall / 2 + 4) }
    }
    if (this.pin.complete) for (const { hex } of this.pins) {
      const box = this.cell(this.places.get(hex)), x = box.x + box.w / 2, y = box.y + box.h / 2
      if (x > left - 6 && x < width + 6 && y > -4 && y < height + 22) pen.drawImage(this.pin, x - 9, y - 17, 18, 18)
    }
    pen.restore()
    pen.font = '700 11.5px Rounded'
    pen.fillStyle = '#CFC8BF'
    pen.textAlign = 'right'
    let under = -Infinity
    for (const { name, start, rows } of atlas.rooms) {
      const top = this.tops[start] * h - this.y, y = Math.max(top + 9.5, Math.min(12, top + rows * h - 2), under + 12)
      if (top > height || top + rows * h < 0) continue
      pen.fillText(name, left - 7, Math.min(y, height - (name === 'Named' ? 1 : 12)))
      under = y
    }
    pen.textAlign = 'left'
  }

  listen() {
    const { canvas } = this, where = event => { const box = canvas.getBoundingClientRect(); return [event.clientX - box.left, event.clientY - box.top] }
    let grip = null
    canvas.addEventListener('pointerdown', event => {
      if (event.button) return
      canvas.setPointerCapture(event.pointerId)
      grip = { x: event.clientX, y: event.clientY, left: this.x, top: this.y, moved: false }
    })
    canvas.addEventListener('pointermove', event => {
      if (!grip) return
      if (!grip.moved && Math.hypot(event.clientX - grip.x, event.clientY - grip.y) < 5) return
      grip.moved = true
      // Close up, a drag moves the wall. From far away, it slides over the colors.
      if (this.zoom > 1.01) { this.x = grip.left - (event.clientX - grip.x); this.y = grip.top - (event.clientY - grip.y); this.settle(); this.draw() }
      else if (!this.isDropping) { const number = this.at(...where(event)); if (number) this.pick(number) }
    })
    canvas.addEventListener('pointerup', event => {
      const wasDrag = grip?.moved
      grip = null
      if (wasDrag) return
      const number = this.at(...where(event))
      if (!number) return
      this.isDropping ? this.pinIt(number) : this.pick(number, { reveals: false })
    })
    canvas.addEventListener('pointercancel', () => { grip = null })
    canvas.addEventListener('dblclick', event => {
      const [x, y] = where(event), number = this.at(x, y)
      if (number && !this.isDropping) this.copy(this.atlas.hex(number), { x: x / canvas.offsetWidth * 100, y: y / canvas.offsetHeight * 100 })
    })
    canvas.addEventListener('wheel', event => {
      event.preventDefault()
      const [x, y] = where(event)
      if (event.shiftKey || Math.abs(event.deltaX) > Math.abs(event.deltaY)) { this.x += event.deltaX || event.deltaY; this.settle(); return this.draw() }
      this.zoomTo(this.zoom * Math.exp(-event.deltaY * (event.ctrlKey ? 0.012 : 0.0028)), { x, y }, false)
    }, { passive: false })
  }

  /** Keys for the wall. True when one was used. */
  key(event, isTyping) {
    const { key, ctrlKey } = event
    if (this.isMixing) return false
    if (ctrlKey && ['+', '=', '-', '0'].includes(key)) { this.zoomTo(key === '-' ? this.zoom / 1.8 : key === '0' ? 1 : this.zoom * 1.8); return true }
    if (ctrlKey && key.toLowerCase() === 'z' && !isTyping) { ask('restore'); return true }
    if (this.view !== 'wall' || event.target.closest?.('button')) return false
    if (key === 'Enter') { if (this.picked) this.copy(this.atlas.hex(this.picked)); return Boolean(this.picked) }
    if (isTyping && !['ArrowUp', 'ArrowDown'].includes(key)) return false
    const by = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -this.atlas.columns, ArrowDown: this.atlas.columns }[key]
    if (by) { this.pick(this.picked ? clamp(this.picked + by, 1, this.atlas.count) : Math.floor(this.atlas.columns * 6.5)); return true }
    if (ctrlKey && key.toLowerCase() === 'c' && this.picked) { this.copy(this.atlas.hex(this.picked)); return true }
    if (key.toLowerCase() === 'p' && this.picked && !ctrlKey) { this.pinIt(this.picked); return true }
    return false
  }
}
