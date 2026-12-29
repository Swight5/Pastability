// How the shelf looks and moves, and what the quiz makes of its answers. Same rules as the Mac app's Look.swift and Profile.swift.
import { clamp, difference, hexOf, lch, parseHex, withLightness } from './color.js'
import { kindOrder } from './clips.js'

/** Every number is kept inside a range where nothing overlaps or disappears: [lowest, highest, standard]. */
export const limits = {
  shelfWidth: [560, 1000, 700], cardWidth: [150, 240, 190], cardHeight: [130, 210, 164], sideScale: [0.4, 0.95, 0.56], gap: [2, 28, 10],
  corner: [0, 24, 14], outline: [1, 4, 2.5], lean: [0, 6, 2], textScale: [0.9, 1.15, 1], dots: [0, 1, 0.6], speed: [0.6, 1.6, 1], bounce: [0, 1, 0.5],
  openDelay: [0, 0.6, 0.12], closeDelay: [0.1, 1.5, 0.35], wallHue: [0, 360, 180]
}
/** Dark enough to show on paper and light enough to show on black: [lowest, highest, standard]. */
const inks = { accent: [0.52, 0.9, '#E87E24'], copy: [0.4, 0.86, '#2473D8'], dash: [0.4, 0.8, '#C9372C'], paper: [0.9, 1, '#F6F3EC'] }
/** The logo's outfits. The first one is the logo itself. */
export const logos = [['original', 'Original'], ['night', 'Night Shift'], ['blueprint', 'Blueprint'], ['sunday', 'Sunday Comic'], ['noodle', 'Al Dente'], ['pixel', '8-Bit']].map(([key, title]) => ({ key, title }))
const choices = { logo: logos.map(({ key }) => key), icons: ['stickers', 'plain', 'none'], tab: ['slim', 'full', 'hidden'], side: ['center', 'left', 'right'] }
const switches = { showsNames: true, showsNumbers: true, showsDetails: true, bursts: true }

export const standardLook = () => tidyLook({})

/** The same look with every value inside its limits and every color readable. */
export function tidyLook(saved) {
  const look = {}
  for (const [key, [low, high, standard]] of Object.entries(limits)) look[key] = Number.isFinite(saved?.[key]) ? clamp(saved[key], low, high) : standard
  for (const [key, [low, high, standard]] of Object.entries(inks)) {
    const color = typeof saved?.[key] === 'string' ? parseHex(saved[key]) : null
    look[key] = color && color.a > 0.99 ? hexOf(withLightness(color, low, high)) : standard
  }
  for (const [key, list] of Object.entries(choices)) look[key] = list.includes(saved?.[key]) ? saved[key] : list[0]
  for (const [key, standard] of Object.entries(switches)) look[key] = typeof saved?.[key] === 'boolean' ? saved[key] : standard
  const strings = list => Array.isArray(list) ? list.filter(each => typeof each === 'string') : []
  look.order = strings(saved?.order)
  look.hidden = strings(saved?.hidden)
  look.stickers = Object.fromEntries(Object.entries(saved?.stickers ?? {}).filter(([, name]) => typeof name === 'string'))
  return look
}

export const presets = [
  { name: 'Original', accent: '#E87E24', copy: '#2473D8', dash: '#C9372C', paper: '#F6F3EC' },
  { name: 'Bubblegum', accent: '#FF6FA5', copy: '#7A5CFF', dash: '#FFB400', paper: '#FFF4F8', dots: 0.8, lean: 3, corner: 20 },
  { name: 'Sunday Paper', accent: '#E5483A', copy: '#F2B632', dash: '#2A6FBB', paper: '#FFF8E3', dots: 1, outline: 3, lean: 2.5, corner: 6 },
  { name: 'Mint Condition', accent: '#1FBF8F', copy: '#FF7A59', dash: '#6B4EE6', paper: '#F2FBF6', lean: 1.5, corner: 18 },
  { name: 'Blueprint', accent: '#5BA7FF', copy: '#1F4FA8', dash: '#FFD23F', paper: '#F1F6FF', dots: 0.4, outline: 2, lean: 0, corner: 8 },
  { name: 'Grape Soda', accent: '#A06BFF', copy: '#27C2C9', dash: '#FF5C8A', paper: '#F8F4FF', dots: 0.8, lean: 3, corner: 16 },
  { name: 'Quiet', accent: '#C9A06A', copy: '#6F7F92', dash: '#B0614F', paper: '#F5F2EC', dots: 0, outline: 1.5, lean: 0 }
].map(preset => ({ dots: 0.6, outline: 2.5, lean: 2, corner: 14, ...preset }))

/** Copies only the inks and the print style, so a preset never touches sizes or gallery order. */
export const wear = (look, { name, ...preset }) => tidyLook({ ...look, ...preset })

/** Puts gallery keys in the saved order. Ones the order doesn't know yet follow in the order they came. */
export function inOrder(look, keys) {
  const known = look.order.filter(key => keys.includes(key))
  return [...known, ...keys.filter(key => !known.includes(key))]
}

/** `kinds` is what people doing this copy most, best first. `gallery` is one to start with. */
export const purposes = {
  writing: { title: 'Writing', sticker: 'pencil', kinds: ['text', 'link', 'file'], gallery: ['Drafts', '#C9372C', 'pencil'] },
  coding: { title: 'Coding', sticker: 'robot', kinds: ['code', 'text', 'link'], gallery: ['Dev', '#E87E24', 'robot'] },
  design: { title: 'Design', sticker: 'palette', kinds: ['color', 'image', 'link'], gallery: ['Inspiration', '#8A63D2', 'palette'] },
  study: { title: 'Studying', sticker: 'book', kinds: ['text', 'image', 'link'], gallery: ['Class Notes', '#2473D8', 'book'] },
  work: { title: 'Office work', sticker: 'briefcase', kinds: ['text', 'file', 'link'], gallery: ['Work', '#A8703F', 'briefcase'] },
  money: { title: 'Shopping & bills', sticker: 'cash', kinds: ['link', 'image', 'text'], gallery: ['Receipts', '#2EC47A', 'cash'] },
  research: { title: 'Research', sticker: 'magnifier', kinds: ['link', 'text', 'file'], gallery: ['Research', '#3FA7D6', 'magnifier'] },
  posting: { title: 'Posting online', sticker: 'chat', kinds: ['image', 'link', 'text'], gallery: ['Posts', '#FF6FA5', 'chat'] },
  fun: { title: 'Just for fun', sticker: 'gamepad', kinds: ['image', 'link', 'text'], gallery: ['Fun', '#8A63D2', 'gamepad'] }
}

/** A first guess at the order, from what you use Pastability for. Earlier picks count more. */
export function suggestedOrder(picked) {
  const score = Object.fromEntries(['text', 'link', 'code', 'image', 'file', 'color'].map((kind, place) => [kind, -place * 0.01]))
  picked.forEach((purpose, place) => purposes[purpose].kinds.forEach((kind, rank) => { score[kind] += (3 - rank) / (1 + place * 0.35) }))
  return Object.keys(score).sort((x, y) => score[y] - score[x])
}

const close = (one, other) => difference(parseHex(one), parseHex(other)) < 12

/** The settings with the quiz's answers applied. Everything it doesn't ask about stays as it was. */
export function applyQuiz(settings, answers) {
  const { colors = [], energy = 'lively', opening = 'both' } = answers, order = (answers.order ?? kindOrder).filter(kind => kindOrder.includes(kind))
  const [first, second, third] = colors, accent = first ?? inks.accent[2]
  const print = { calm: { dots: 0.2, lean: 0, bounce: 0.1, bursts: false }, lively: { dots: 0.6, lean: 2, bounce: 0.5, bursts: true }, loud: { dots: 1, lean: 4, bounce: 0.9, bursts: true } }[energy]
  const look = tidyLook({
    ...settings.look, ...print, accent,
    copy: second ?? ['#2473D8', '#E87E24'].find(hex => !close(hex, accent)),
    dash: third ?? ['#C9372C', '#FFC93C'].find(hex => !close(hex, accent)),
    order: ['all', ...order.slice(0, 2), 'pinned', ...order.slice(2)],
    ...(first && { wallHue: lch(parseHex(first)).h })
  })
  return { ...settings, look, opensOnHover: opening !== 'keys', quiz: answers }
}

const starterNames = new Set(Object.values(purposes).map(purpose => purpose.gallery[0]))
/** Galleries for what you do, in place of starter ones you never used. Yours are never touched. */
export function quizGalleries(current, picked, inUse) {
  if (!picked.length) return current
  const kept = current.filter(gallery => inUse.has(gallery.id) || !starterNames.has(gallery.name))
  const names = new Set(kept.map(gallery => gallery.name.toLowerCase()))
  const fresh = picked.slice(0, 4).map(purpose => purposes[purpose].gallery).filter(([name]) => !names.has(name.toLowerCase()))
  return [...kept, ...fresh.map(([name, hex, sticker]) => ({ id: crypto.randomUUID(), name, hex, sticker }))]
}
