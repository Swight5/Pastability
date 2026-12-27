// A small working shelf with made-up clips. It shows what a look does while you change it.
import { bang, dots, make, sticker, wear } from './kit.js'
import { Stage } from './stage.js'
import { card, samples } from './card.js'

/** One gallery on the strip, drawn the way your look asks for. */
export function galleryButton({ key, title, sticker: name, hex, count, mine }, isOn, { icons: style, showsNames }) {
  return make('button' + (mine ? '.mine' : ''), { 'aria-pressed': String(isOn), title: showsNames || isOn ? undefined : title, 'aria-label': title, data: { key }, style: { '--mine': hex } },
    style === 'stickers' && sticker(name, 20, { edge: !isOn }), style === 'plain' && make('i.dot', { style: { background: hex } }), (showsNames || isOn || style === 'none') && make('span', {}, title), isOn && make('small', {}, count))
}

/** The logo's paper, drawn with any set of inks. */
export const slip = ({ accent, copy, dash, paper, corner = 14, outline = 2.5 }, size = 58) => {
  const r = corner * 0.62, line = outline * 0.9, page = `M${7 + r} 8H42L56 22V${58 - r}Q56 58 ${56 - r} 58H${7 + r}Q7 58 7 ${58 - r}V${8 + r}Q7 8 ${7 + r} 8Z`
  return `<svg class="slip" width="${size}" height="${size}" viewBox="0 0 62 62" stroke="#141312" stroke-width="${line}" stroke-linejoin="round" aria-hidden="true"><path d="${page}" fill="${copy}" transform="translate(-4 -4)"/><path d="${page}" fill="${paper}"/><path d="M42 8V${22 - 3}Q42 22 45 22H56Z" fill="${accent}"/><rect x="14" y="45" width="15" height="7" rx="2.6" fill="${dash}" stroke-width="${line * 0.8}"/></svg>`
}

export class Preview {
  constructor() {
    this.canvas = make('canvas.dots')
    this.strip = make('nav.strip', { 'aria-hidden': 'true' })
    this.row = make('div.stage')
    this.mini = make('div.mini', { inert: true }, this.canvas, this.strip, this.row)
    this.el = make('button.preview', { title: 'Click to see it move', 'aria-label': 'Preview of the shelf' }, this.mini)
    this.stage = new Stage(this.row)
    this.drawDots = dots(this.canvas, () => this.look ? { color: this.look.accent, strength: this.look.dots, largest: 2.9, reach: 0.62 } : { strength: 0 })
    this.el.onclick = () => this.play()
    new ResizeObserver(() => this.fit()).observe(this.el)
  }

  show(look, strip) {
    const isNew = JSON.stringify([look, strip?.map(({ key, title, sticker }) => [key, title, sticker])]) !== this.drawn
    if (!isNew) return
    this.drawn = JSON.stringify([look, strip?.map(({ key, title, sticker }) => [key, title, sticker])])
    this.look = look
    wear(look, this.mini)
    const sorted = strip.filter(each => !each.isHidden)
    this.strip.replaceChildren(...sorted.map(each => galleryButton({ ...each, count: each.count || 32 }, each.key === 'all', look)))
    this.row.style.height = look.cardHeight + 34 + 'px'
    this.stage.wear(look)
    const at = this.stage.cards.length ? this.stage.index : 2
    this.stage.show(samples.map(clip => card(clip, look)), at, { deals: false })
    this.fit()
    this.drawDots()
  }
  /** Shrinks the shelf until all of it can be seen. */
  fit() {
    if (!this.look || !this.el.offsetWidth) return
    this.mini.style.width = this.look.shelfWidth + 'px'
    this.mini.style.zoom = Math.min((this.el.offsetWidth - 40) / this.look.shelfWidth, (this.el.offsetHeight - 16) / (this.look.cardHeight + 34 + 62), 1)
  }
  play() {
    const to = this.stage.index === 2 ? 3 : 2
    this.stage.go(to)
    if (this.look.bursts) setTimeout(() => bang(this.stage.cards[to]), 260 / this.look.speed)
  }
}
