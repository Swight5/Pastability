// Colors the way eyes sort them, the wall of 5,400, and the ones you collect yourself.
// Same rules as the Mac app's OKColor.swift and ColorAtlas.swift.

export const clamp = (value, low, high) => Math.min(Math.max(value, low), high)
const linear = v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4
const gamma = v => v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055
const byte = v => Math.round(clamp(v, 0, 1) * 255)

/** Reads "#E87E24", "#fff", "rgb(232, 126, 36)" or "hsl(28, 81%, 53%)". Anything else is null. */
export function parseColor(text) {
  const s = text.trim().toLowerCase()
  if (s.length > 48) return null
  if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/.test(s)) {
    const full = s.length === 4 ? [...s.slice(1)].map(c => c + c).join('') : s.slice(1)
    const [r, g, b, a = 255] = full.match(/../g).map(pair => parseInt(pair, 16))
    return { r: r / 255, g: g / 255, b: b / 255, a: a / 255 }
  }
  const [, name, inside] = /^(rgba?|hsla?)\(([^)]*)\)$/.exec(s) ?? []
  if (!name) return null
  const parts = inside.split(/[\s,/]+/).filter(Boolean).map(part => part.endsWith('%') ? parseFloat(part) / 100 : Number(part.replace(/deg$/, '')))
  if (![3, 4].includes(parts.length) || parts.some(Number.isNaN)) return null
  const [x, y, z, a = 1] = parts
  if (name.startsWith('rgb')) return [x, y, z].every(v => v >= 0 && v <= 255) ? { r: x / 255, g: y / 255, b: z / 255, a } : null
  if (y > 1 || z > 1) return null
  const chroma = (1 - Math.abs(2 * z - 1)) * y, sector = ((x % 360) + 360) % 360 / 60, second = chroma * (1 - Math.abs(sector % 2 - 1)), base = z - chroma / 2
  const [r, g, b] = [[chroma, second, 0], [second, chroma, 0], [0, chroma, second], [0, second, chroma], [second, 0, chroma], [chroma, 0, second]][Math.floor(sector) % 6]
  return { r: r + base, g: g + base, b: b + base, a }
}

/** The same, and also takes "E87E24" without its sign. */
export const parseHex = text => parseColor(/[#(]/.test(text) ? text : '#' + text.trim())

export const hexOf = c => '#' + [c.r, c.g, c.b].map(v => byte(v).toString(16).padStart(2, '0')).join('').toUpperCase()
export const rgbOf = c => `rgb(${byte(c.r)}, ${byte(c.g)}, ${byte(c.b)})`
/** Worked out in whole numbers, so halves round the same way here, on a Mac and in a browser. */
export function hslOf(c) {
  const [r, g, b] = [c.r, c.g, c.b].map(byte), high = Math.max(r, g, b), low = Math.min(r, g, b), sum = high + low, span = high - low
  const turn = !span ? 0 : high === r ? 60 * (g - b) / span : high === g ? 60 * (b - r) / span + 120 : 60 * (r - g) / span + 240
  return `hsl(${Math.round(turn + 360) % 360}, ${span ? Math.round(100 * span / (255 - Math.abs(sum - 255))) : 0}%, ${Math.round(sum * 100 / 510)}%)`
}
export function oklchOf(c) {
  const { l, c: chroma, h } = lch(c)
  return `oklch(${(l * 100).toFixed(1)}% ${chroma.toFixed(3)} ${h.toFixed(1)})`
}

/** For a chat with an AI agent. One line, so it also fits in the middle of a sentence. */
function brief(c) {
  const [black, white] = ['#000000', '#FFFFFF'].map(parseColor), ink = contrast(c, black) >= contrast(c, white) ? black : white
  return `${hexOf(c)} (exactly this color: ${rgbOf(c)}, ${hslOf(c)}, ${oklchOf(c)}; text on it in ${hexOf(ink)}, contrast ${contrast(c, ink).toFixed(1)}:1)`
}
/** The ways to write a color when you copy it. */
export const formats = {
  hex: { title: 'Hex', write: hexOf }, rgb: { title: 'RGB', write: rgbOf }, hsl: { title: 'HSL', write: hslOf }, oklch: { title: 'OKLCH', write: oklchOf }, agent: { title: 'For AI', write: brief }
}

/** Lightness and the two color axes of OKLab. */
export function lab(c) {
  const r = linear(c.r), g = linear(c.g), b = linear(c.b)
  const long = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  const medium = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  const short = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  return {
    l: 0.2104542553 * long + 0.793617785 * medium - 0.0040720468 * short,
    a: 1.9779984951 * long - 2.428592205 * medium + 0.4505937099 * short,
    b: 0.0259040371 * long + 0.7827717662 * medium - 0.808675766 * short
  }
}

/** How light (0 to 1), how colorful, and which hue in degrees. */
export function lch(color) {
  const { l, a, b } = lab(color), c = Math.hypot(a, b)
  return { l, c, h: c < 0.0005 ? 0 : (Math.atan2(b, a) * 180 / Math.PI + 360) % 360 }
}

function channels(l, c, h) {
  const a = c * Math.cos(h * Math.PI / 180), b = c * Math.sin(h * Math.PI / 180)
  const long = (l + 0.3963377774 * a + 0.2158037573 * b) ** 3
  const medium = (l - 0.1055613458 * a - 0.0638541728 * b) ** 3
  const short = (l - 0.0894841775 * a - 1.291485548 * b) ** 3
  return [
    4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short,
    -1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short,
    -0.0041960863 * long - 0.7034186147 * medium + 1.707614701 * short
  ].map(gamma)
}

/** The strongest chroma a screen has for this lightness and hue. */
export function mostChroma(l, h) {
  let low = 0, high = 0.4
  for (let i = 0; i < 24; i++) {
    const middle = (low + high) / 2
    if (channels(l, middle, h).every(v => v >= -0.0004 && v <= 1.0004)) low = middle
    else high = middle
  }
  return low
}

/** A color from its lightness, chroma and hue, with as much of its chroma as a screen can show. */
export function fromLch({ l, c, h }) {
  const [r, g, b] = channels(l, Math.min(c, mostChroma(l, h)), h).map(v => clamp(v, 0, 1))
  return { r, g, b, a: 1 }
}

export const luminance = c => 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
/** How readable one color is on another, from 1 to 21. Small text needs 4.5. */
export function contrast(one, other) {
  const [low, high] = [luminance(one), luminance(other)].sort((x, y) => x - y)
  return (high + 0.05) / (low + 0.05)
}
/** How different two colors look. Below 2, hardly anyone can tell them apart. */
export function difference(one, other) {
  const x = lab(one), y = lab(other)
  return 100 * Math.hypot(x.l - y.l, x.a - y.a, x.b - y.b)
}
/** The same hue, made lighter or darker until it reads on the background. */
export function readable(color, background, ratio = 4.5) {
  if (contrast(color, background) >= ratio) return color
  const value = lch(color), step = luminance(background) > 0.18 ? -0.01 : 0.01
  while (value.l > 0.02 && value.l < 0.99) {
    value.l += step
    const next = fromLch(value)
    if (contrast(next, background) >= ratio) return next
  }
  return step < 0 ? { r: 0, g: 0, b: 0, a: 1 } : { r: 1, g: 1, b: 1, a: 1 }
}
/** The same color, kept between two lightness values. */
export function withLightness(color, low, high) {
  const value = lch(color)
  return value.l >= low && value.l <= high ? color : fromLch({ ...value, l: clamp(value.l, low, high) })
}
/** Black or white, whichever reads better on top. */
export const inkOn = color => contrast(color, { r: 0.078, g: 0.075, b: 0.071 }) >= 4.5 ? '#141312' : '#FFFFFF'

/** 5,400 colors on one wall: 72 hues across and 75 rows down. A color's serial is its place, so it never changes. */
export class Atlas {
  constructor(data) {
    this.data = data
    this.columns = data.columns
    let start = 0
    this.rooms = data.rooms.map(({ name, rows }) => ({ name, rows, start: (start += rows) - rows }))
    this.hexes = data.hex.match(/.{6}/g)
    this.count = this.hexes.length
    this.rows = this.count / this.columns
  }

  static serial = number => 'PB-' + String(number).padStart(4, '0')

  /** By serial number, 1 to 5,400. */
  hex(number) { return number >= 1 && number <= this.count ? '#' + this.hexes[number - 1] : null }

  roomOf(row) { return this.rooms.find(room => row >= room.start && row < room.start + room.rows) }

  name(number) {
    const column = (number - 1) % this.columns, row = Math.floor((number - 1) / this.columns), room = this.roomOf(row)
    const place = row - room.start, { shades, hues, named } = this.data
    if (room.name === 'Named') return named[place * this.columns + column]
    if (room.name === 'Grays') return shades[Math.floor(column * shades.length / this.columns)] + ['', ' Warm', ' Cool'][place] + ' Gray'
    const degrees = column * 360 / this.columns, width = 360 / hues.length
    return `${shades[Math.floor(place * shades.length / room.rows)]} ${room.name} ${hues[Math.floor((degrees + width / 2) % 360 / width) % hues.length]}`
  }

  /** The serial number of the color that looks most like this one. */
  nearest(color) {
    this.labs ??= this.hexes.map(hex => lab(parseColor('#' + hex)))
    const goal = lab(color)
    let best = 0, distance = Infinity
    this.labs.forEach((each, index) => {
      const next = (each.l - goal.l) ** 2 + (each.a - goal.a) ** 2 + (each.b - goal.b) ** 2
      if (next < distance) [best, distance] = [index, next]
    })
    return best + 1
  }

  /** Serial numbers for a search, or null when it is empty. Finds serials, words, and the closest match to a color code. */
  matches(query) {
    const text = query.trim().toLowerCase()
    if (!text) return null
    const [, digits] = /^(?:pb-?)?(\d{1,5})$/.exec(text) ?? []
    if (digits && (text.startsWith('pb') || digits.length < 6)) return new Set(this.hex(Number(digits)) ? [Number(digits)] : [])
    const color = text.length >= 3 && (/^#|\(/.test(text) || /^[0-9a-f]{6}$/.test(text)) ? parseHex(text) : null
    if (color) return new Set([this.nearest(color)])
    this.words ??= this.hexes.map((_, index) => `${this.name(index + 1)} ${this.roomOf(Math.floor(index / this.columns)).name}`.toLowerCase())
    const words = text.replaceAll('grey', 'gray').split(/\s+/)
    return new Set(this.words.flatMap((name, index) => words.every(word => name.includes(word)) ? [index + 1] : []))
  }

  /** A name to start from: the closest color on the wall, without its loudness. */
  suggestedName(color) {
    const name = this.name(this.nearest(color)), parts = name.split(' ')
    return parts.length === 3 ? `${parts[0]} ${parts[2]}` : name
  }
}

/** Your own colors, newest first, and the next number to give out. Numbers are never used twice. */
export const emptyColors = () => ({ next: 1, pins: [] })
export const pinSerial = pin => 'MY-' + String(pin.number).padStart(4, '0')
export function tidyColors(saved) {
  const pins = (Array.isArray(saved?.pins) ? saved.pins : []).filter(pin => pin && Number.isInteger(pin.number) && parseHex(String(pin.hex)))
    .map(pin => ({ note: '', origin: 'mixed', name: '', ...pin, hex: hexOf(parseHex(pin.hex)) }))
  return { pins, next: Math.max(Number(saved?.next) || 1, ...pins.map(pin => pin.number + 1), 1) }
}
export function addPin(colors, { hex, name, note = '', origin = 'mixed', app }, now = Date.now()) {
  const pin = { id: crypto.randomUUID(), number: colors.next, hex, name, note, origin, app, at: now }
  return { pin, colors: { next: colors.next + 1, pins: [pin, ...colors.pins] } }
}

/** Five colors that sit well next to this one. */
export function companions(color) {
  const { l, c, h } = lch(color)
  return [[180, 0], [30, 0], [-30, 0], [120, 0], [0, l > 0.6 ? -0.35 : 0.35]].map(([turn, step]) => hexOf(fromLch({ l: clamp(l + step, 0.12, 0.96), c, h: (h + turn + 360) % 360 })))
}
