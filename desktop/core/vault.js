// Everything you saved, and everything that can be done with it. No windows and no clipboard here, so it can be tested alone.
import { addPin, emptyColors, formats, hexOf, parseHex, pinSerial, tidyColors } from './color.js'
import { find, hasSecret, hideSecrets, isKept, keep, keepChoices, kindOrder, kinds } from './clips.js'
import { applyQuiz, inOrder, quizGalleries, tidyLook } from './look.js'
import { setCombo, tidyKeys } from './keys.js'

const passwordApps = ['1Password', 'Bitwarden', 'KeePass', 'KeePassXC', 'LastPass', 'Dashlane', 'Enpass', 'Proton Pass']

export function tidySettings(saved, system) {
  const flag = (key, standard) => typeof saved?.[key] === 'boolean' ? saved[key] : standard
  return {
    look: tidyLook(saved?.look), keys: tidyKeys(saved?.keys, system),
    galleries: (Array.isArray(saved?.galleries) ? saved.galleries : []).filter(gallery => gallery?.id && gallery.name).map(({ id, name, hex, sticker }) => ({ id, name: String(name).slice(0, 40), hex: parseHex(String(hex)) ? hexOf(parseHex(hex)) : '#E87E24', sticker: sticker ?? 'folder' })),
    opensOnHover: flag('opensOnHover', true), pastes: flag('pastes', true), hidesSecrets: flag('hidesSecrets', true), paused: flag('paused', false),
    limit: keepChoices.includes(saved?.limit) ? saved.limit : 1000, colorFormat: Object.hasOwn(formats, saved?.colorFormat ?? '') ? saved.colorFormat : 'hex',
    ignored: Array.isArray(saved?.ignored) ? saved.ignored.filter(name => typeof name === 'string' && name.trim()) : passwordApps,
    keyboard: saved?.keyboard && typeof saved.keyboard === 'object' ? saved.keyboard : {},
    quiz: saved?.quiz ?? null, welcomed: flag('welcomed', false)
  }
}

export class Vault {
  constructor(store, system) {
    Object.assign(this, { store, system, onClipboard: null, listeners: new Set(), undo: null })
    this.clips = (store.load('clips') ?? []).filter?.(clip => clip?.id && clip.kind in kinds && clip.hash) ?? []
    this.settings = tidySettings(store.load('settings'), system)
    this.colors = tidyColors(store.load('colors') ?? emptyColors())
    store.sweep(new Set(this.clips.filter(clip => clip.kind === 'image').map(clip => clip.id)))
  }

  changed(...parts) {
    for (const part of parts) if (part in this) this.store.save(part, this[part])
    for (const listener of this.listeners) listener(parts)
  }

  // Clips

  ignores(app) { return Boolean(app) && this.settings.ignored.some(name => name.toLowerCase() === app.toLowerCase()) }

  /** Saves a clip. `picture` holds the bytes of an image. Gives back the clip, or null when it isn't kept. */
  add(clip, { picture } = {}) {
    if (this.settings.paused || this.ignores(clip.app)) return null
    const next = keep(this.clips, clip, this.settings.limit)
    if (picture && next.isNew) this.store.savePicture(next.clip.id, picture)
    this.settle(next.clips, next.gone)
    this.onClipboard = next.clip.id
    this.changed('clips')
    return next.clip
  }

  settle(clips, gone) {
    this.clips = clips
    for (const clip of gone) if (clip.kind === 'image') this.store.dropPicture(clip.id)
  }

  get(id) { return this.clips.find(clip => clip.id === id) }
  /** The clips behind the numbers 1 to 9. */
  get recent() { return this.clips.filter(clip => !clip.pinned).slice(0, 9) }

  change(id, changes) {
    if (!this.get(id)) return
    this.clips = this.clips.map(clip => clip.id === id ? { ...clip, ...changes } : clip)
    this.changed('clips')
  }
  pin(id) { this.change(id, { pinned: !this.get(id)?.pinned }) }
  move(id, gallery) { this.change(id, { gallery: this.settings.galleries.some(each => each.id === gallery) ? gallery : null }) }
  rename(id, title) { if (title.trim()) this.change(id, { title: title.trim().slice(0, 120), renamed: true }) }
  /** Something that isn't a clip, such as a color code, is on the clipboard now. */
  copiedOther() {
    if (!this.onClipboard) return
    this.onClipboard = null
    this.changed('clips')
  }
  used(id) {
    this.onClipboard = id
    this.change(id, { used: (this.get(id)?.used ?? 0) + 1 })
  }

  /** Deletes clips. For a while they can come back with `restore`. */
  forget(ids) {
    const set = new Set(ids), gone = this.clips.filter(clip => set.has(clip.id))
    if (!gone.length) return 0
    this.finishUndo()
    this.undo = { what: 'clips', all: this.clips, gone }
    this.clips = this.clips.filter(clip => !set.has(clip.id))
    if (set.has(this.onClipboard)) this.onClipboard = null
    this.changed('clips')
    return gone.length
  }
  clear() { return this.forget(this.clips.filter(clip => !isKept(clip)).map(clip => clip.id)) }

  restore() {
    if (!this.undo) return false
    const { what, all, gone } = this.undo
    this.undo = null
    if (what === 'clips') {
      // Whatever was copied since stays on top.
      const known = new Set(all.map(clip => clip.id)), hashes = new Set(this.clips.map(clip => clip.hash))
      this.clips = [...this.clips.filter(clip => !known.has(clip.id)), ...all.filter(clip => this.get(clip.id) || (gone.includes(clip) && !hashes.has(clip.hash))).map(clip => this.get(clip.id) ?? clip)]
      this.changed('clips')
    } else {
      this.colors = { ...this.colors, pins: [...this.colors.pins, ...gone].sort((a, b) => b.at - a.at) }
      this.changed('colors')
    }
    return true
  }
  /** Deletes the pictures of clips that can't come back anymore. */
  finishUndo() {
    for (const clip of this.undo?.what === 'clips' ? this.undo.gone : []) if (clip.kind === 'image' && !this.get(clip.id)) this.store.dropPicture(clip.id)
    this.undo = null
  }

  /** What a window needs to draw one gallery. In All, pins wait on the left of the newest clip. */
  page({ gallery = 'all', query = '', limit = 240 } = {}) {
    const found = find(this.clips, { gallery, query }), numbers = new Map(this.recent.map((clip, place) => [clip.id, place + 1]))
    const pins = gallery === 'all' && !query.trim() ? found.filter(clip => clip.pinned) : []
    const rest = pins.length ? found.filter(clip => !clip.pinned) : found
    const shown = [...pins.slice(0, 40).reverse(), ...rest.slice(0, limit)]
    return { clips: shown.map(clip => this.view(clip, numbers.get(clip.id))), start: rest.length ? Math.min(pins.length, 40) : 0, total: found.length }
  }

  view({ hash, html, text, files, ...clip }, number) {
    const isSecret = this.settings.hidesSecrets && Boolean(text) && hasSecret(text)
    return {
      ...clip, number, isSecret, files: files?.length, hasFormat: Boolean(html), isOnClipboard: clip.id === this.onClipboard, long: text?.length,
      title: isSecret ? hideSecrets(clip.title) : clip.title, text: text && (isSecret ? hideSecrets(text) : text).slice(0, 700)
    }
  }

  // Galleries

  /** Every gallery on the strip, in your order: [{ key, title, sticker, hex, count, mine }]. */
  strip({ withHidden = false } = {}) {
    const { look, galleries } = this.settings, count = test => this.clips.reduce((sum, clip) => sum + (test(clip) ? 1 : 0), 0)
    const all = [
      { key: 'all', title: 'All', sticker: 'stack', hex: '#F6F3EC', count: this.clips.length },
      { key: 'pinned', title: 'Pinned', sticker: 'pin', hex: '#C9372C', count: count(clip => clip.pinned) },
      ...kindOrder.map(key => ({ key, title: kinds[key].title, sticker: kinds[key].sticker, hex: kinds[key].hex, count: count(clip => clip.kind === key) + (key === 'color' ? this.colors.pins.length : 0) })),
      ...galleries.map(({ id, name, hex, sticker }) => ({ key: id, title: name, sticker, hex, mine: true, count: count(clip => clip.gallery === id) }))
    ]
    const byKey = new Map(all.map(each => [each.key, { ...each, sticker: look.stickers[each.key] ?? each.sticker, isHidden: look.hidden.includes(each.key) && each.key !== 'all' }]))
    return inOrder(look, [...byKey.keys()]).map(key => byKey.get(key)).filter(each => withHidden || !each.isHidden)
  }
  addGallery({ name, hex = '#E87E24', sticker = 'folder' }) {
    const gallery = { id: crypto.randomUUID(), name: name.trim().slice(0, 40) || 'New gallery', hex, sticker }
    this.set({ galleries: [...this.settings.galleries, gallery] })
    return gallery
  }
  editGallery(id, changes) { this.set({ galleries: this.settings.galleries.map(each => each.id === id ? { ...each, ...changes, id } : each) }) }
  removeGallery(id) {
    this.clips = this.clips.map(clip => clip.gallery === id ? { ...clip, gallery: null } : clip)
    this.set({ galleries: this.settings.galleries.filter(each => each.id !== id) })
    this.changed('clips')
  }

  // Settings

  set(changes) {
    this.settings = tidySettings({ ...this.settings, ...changes }, this.system)
    if ('limit' in changes) {
      let room = this.settings.limit
      const kept = this.clips.filter(clip => isKept(clip) || room-- > 0)
      if (kept.length < this.clips.length) this.settle(kept, this.clips.filter(clip => !kept.includes(clip)))
      this.changed('clips')
    }
    this.changed('settings')
  }
  setLook(changes) { this.set({ look: { ...this.settings.look, ...changes } }) }
  setKeys(action, combo) {
    const { map, ...result } = setCombo(this.settings.keys, action, combo, this.system)
    if (result.outcome !== 'refused') this.set({ keys: map })
    return result
  }
  finishQuiz(answers) {
    const inUse = new Set(this.clips.map(clip => clip.gallery).filter(Boolean))
    this.set({ ...applyQuiz(this.settings, answers), galleries: quizGalleries(this.settings.galleries, answers.purposes ?? [], inUse), welcomed: true })
  }

  // Your colors

  addColor(fields) {
    const color = parseHex(fields.hex)
    if (!color) return null
    const { pin, colors } = addPin(this.colors, { ...fields, hex: hexOf(color), name: String(fields.name ?? '').slice(0, 60), note: String(fields.note ?? '').slice(0, 500) })
    this.colors = colors
    this.changed('colors')
    return { ...pin, serial: pinSerial(pin) }
  }
  editColor(id, { hex, name, note }) {
    this.colors = { ...this.colors, pins: this.colors.pins.map(pin => pin.id === id ? { ...pin, ...(parseHex(hex ?? '') && { hex: hexOf(parseHex(hex)) }), ...(name !== undefined && { name: name.slice(0, 60) }), ...(note !== undefined && { note: note.slice(0, 500) }) } : pin) }
    this.changed('colors')
  }
  removeColor(id) {
    const gone = this.colors.pins.filter(pin => pin.id === id)
    if (!gone.length) return
    this.finishUndo()
    this.undo = { what: 'colors', gone }
    this.colors = { ...this.colors, pins: this.colors.pins.filter(pin => pin.id !== id) }
    this.changed('colors')
  }

  close() {
    this.finishUndo()
    this.store.close()
  }
}
