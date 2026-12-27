// A row of cards with a large one in the middle, on a spring. Same sizes as on the Mac.
import { calm } from './kit.js'
const clamp = (value, low, high) => Math.min(Math.max(value, low), high)

export class Stage {
  constructor(el, { onArrive = () => {} } = {}) {
    Object.assign(this, { el, onArrive, cards: [], pos: 0, index: 0, speed: 0, spread: 1, frame: 0 })
    this.wear({ sideScale: 0.56, gap: 10, lean: 2, speed: 1, bounce: 0.5, cardWidth: 190 })
  }

  wear({ sideScale, gap, lean, speed, bounce, cardWidth }, scale = 1) {
    this.side = sideScale; this.gap = gap * scale; this.lean = lean; this.width = cardWidth * scale; this.reach = 2
    this.pull = 270 * speed * speed
    this.drag = 2 * Math.sqrt(this.pull) * (1.02 - 0.5 * bounce)
    this.pitch = this.width * this.side + this.gap
    this.draw()
  }

  show(cards, index, { deals = true } = {}) {
    this.cards = cards
    this.el.replaceChildren(...cards)
    this.index = this.pos = clamp(index, 0, Math.max(cards.length - 1, 0))
    this.speed = 0
    // Cards start gathered behind the middle one and slide out to the sides.
    this.spread = deals && !calm.matches ? 0 : 1
    this.mark()
    this.draw()
    if (this.spread < 1) this.run()
  }

  go(index) {
    index = clamp(index, 0, this.cards.length - 1)
    if (index < 0) return
    if (index !== this.index) { this.index = index; this.mark() }
    if (calm.matches) { this.pos = index; this.draw() } else this.run()
  }

  /** Follows a finger, and picks whichever card is nearest. */
  hold(pos) {
    cancelAnimationFrame(this.frame); this.frame = 0
    this.speed = 0; this.spread = 1
    this.pos = clamp(pos, -0.35, this.cards.length - 0.65)
    const near = clamp(Math.round(this.pos), 0, this.cards.length - 1)
    if (near !== this.index) { this.index = near; this.mark() }
    this.draw()
  }

  mark() {
    this.cards.forEach((card, i) => { card.classList.toggle('on', i === this.index); card.setAttribute('aria-selected', String(i === this.index)) })
    this.onArrive(this.index)
  }

  run() {
    if (this.frame) return
    let last = 0
    const step = now => {
      const dt = last ? Math.min((now - last) / 1000, 0.05) : 1 / 120
      last = now
      for (let i = 0; i < 4; i++) {
        this.speed += (this.pull * (this.index - this.pos) - this.drag * this.speed) * dt / 4
        this.pos += this.speed * dt / 4
      }
      this.spread += (1 - this.spread) * (1 - Math.exp(-9 * dt))
      const isDone = Math.abs(this.index - this.pos) < 0.002 && Math.abs(this.speed) < 0.02 && this.spread > 0.998
      if (isDone) Object.assign(this, { pos: this.index, speed: 0, spread: 1 })
      this.frame = isDone ? 0 : requestAnimationFrame(step)
      this.draw()
    }
    this.frame = requestAnimationFrame(step)
  }

  draw() {
    const { side, reach, width, pitch, lean } = this
    this.cards.forEach((card, i) => {
      const d = i - this.pos, away = Math.abs(d)
      // Cards far off the edge don't need to be drawn at all.
      if (away > 9) { card.style.visibility = 'hidden'; return }
      const near = clamp(d, -reach, reach), scale = side + (1 - side) * (1 + Math.cos(Math.PI * Math.min(away, reach) / reach)) / 2
      const shift = width * (1 - side) / 2 * (near + reach / Math.PI * Math.sin(Math.PI * near / reach))
      const drop = lean * Math.min(away, reach + 1) ** 2 * 0.7
      card.style.visibility = ''
      card.style.transform = `translate(${((d * pitch + shift) * this.spread).toFixed(2)}px, ${(drop * this.spread).toFixed(2)}px) scale(${scale.toFixed(4)}) rotate(${(lean * near * this.spread).toFixed(3)}deg)`
      card.style.opacity = (1 - 0.72 * clamp((away - 0.7) / 2.3, 0, 1)).toFixed(3)
      card.style.zIndex = 100 - Math.round(away * 10)
    })
  }
}

/** Dragging with a finger or the mouse, and the wheel. A press that doesn't move is a click. */
export function grab(el, stage, { onPress, canDragOut = () => false }) {
  let grip = null, rest
  el.addEventListener('pointerdown', event => {
    if (event.button || canDragOut(event)) return
    grip = { x: event.clientX, pos: stage.pos, last: event.clientX, time: event.timeStamp, speed: 0, moved: false }
  })
  el.addEventListener('pointermove', event => {
    if (!grip || (!grip.moved && Math.abs(event.clientX - grip.x) < 6)) return
    if (!grip.moved) { grip.moved = true; el.setPointerCapture(event.pointerId) }
    grip.speed = (event.clientX - grip.last) / Math.max(event.timeStamp - grip.time, 1)
    grip.last = event.clientX; grip.time = event.timeStamp
    stage.hold(grip.pos - (event.clientX - grip.x) / stage.pitch)
  })
  const release = event => {
    if (!grip) return
    const { moved, speed } = grip
    grip = null
    if (moved) return stage.go(Math.round(stage.pos - speed * 130 / stage.pitch))
    const at = stage.cards.indexOf(event.target.closest?.('.card'))
    if (event.type === 'pointerup' && at >= 0) onPress(at, event)
  }
  el.addEventListener('pointerup', release)
  el.addEventListener('pointercancel', release)
  el.addEventListener('wheel', event => {
    event.preventDefault()
    const by = Math.abs(event.deltaX) > Math.abs(event.deltaY) ? event.deltaX : event.deltaY
    // A mouse wheel comes in steps, one card each. A trackpad glides.
    if (Math.abs(by) >= 80 && !event.deltaX) return stage.go(stage.index + Math.sign(by))
    stage.hold(stage.pos + by / stage.pitch * 0.9)
    clearTimeout(rest)
    rest = setTimeout(() => stage.go(stage.index), 90)
  }, { passive: false })
}
