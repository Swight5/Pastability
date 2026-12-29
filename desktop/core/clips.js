// What a clip is, and what happens to the pile when one arrives. Same rules as the Mac app's ClipClassifier.
import { hexOf, parseColor } from './color.js'

export const kinds = {
  text: { title: 'Text', sticker: 'note', hex: '#F2C230' },
  link: { title: 'Links', sticker: 'chain', hex: '#3E8BFF' },
  code: { title: 'Code', sticker: 'code', hex: '#2EC47A' },
  image: { title: 'Images', sticker: 'photo', hex: '#35A7E8' },
  file: { title: 'Files', sticker: 'folder', hex: '#E87E24' },
  color: { title: 'Colors', sticker: 'palette', hex: '#A06BFF' }
}
export const kindOrder = Object.keys(kinds)

const secrets = [
  /(?:sk|pk|rk)_(?:live|test|proj|ant)_[A-Za-z0-9_-]{12,}/, // Stripe-style API keys
  /sk-[A-Za-z0-9_-]{20,}/, // OpenAI and Anthropic keys
  /gh[pousr]_[A-Za-z0-9]{20,}/, // GitHub tokens
  /AKIA[0-9A-Z]{16}/, // AWS access keys
  /eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/, // JWTs
  /Bearer\s+[A-Za-z0-9_\-.=]{18,}/
]
export const hasSecret = text => text.length >= 16 && secrets.some(pattern => pattern.test(text))
/** The same text with keys and tokens dotted out. */
export const hideSecrets = text => secrets.reduce((all, pattern) => all.replace(new RegExp(pattern, 'g'), found => found.slice(0, 5) + '•'.repeat(12)), text)

/** A short fingerprint, to notice the same thing copied twice. */
export function fingerprint(text) {
  let a = 0xdeadbeef, b = 0x41c6ce57
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i)
    a = Math.imul(a ^ code, 2654435761)
    b = Math.imul(b ^ code, 1597334677)
  }
  a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909)
  b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909)
  return (4294967296 * (2097151 & b) + (a >>> 0)).toString(36) + '-' + text.length.toString(36)
}

export function isLink(text) {
  if (!text || /\s/.test(text) || !/^https?:\/\//i.test(text)) return false
  try { return new URL(text).hostname.includes('.') } catch { return false }
}

const firstLine = (text, length) => (text.trim().split(/\r?\n/).find(line => line.trim()) ?? '').trim().slice(0, length)

/** Turns copied text into a clip: a color, a link, code or plain text. */
export function fromText(text, more = {}) {
  const trimmed = text.trim(), color = parseColor(trimmed)
  const clip = { ...more, hash: 'text:' + fingerprint(text), text }
  if (color) return { ...clip, kind: 'color', title: hexOf(color), color: hexOf(color), text: trimmed }
  if (isLink(trimmed)) {
    const url = new URL(trimmed), host = url.hostname.replace(/^www\./, ''), path = url.pathname === '/' ? '' : decodeURI(url.pathname.replace(/%(?![0-9a-f]{2})/gi, '%25'))
    return { ...clip, kind: 'link', title: host, host, path: path + (path ? '' : url.search), text: trimmed }
  }
  const language = codeLanguage(text)
  if (language) return { ...clip, kind: 'code', title: firstLine(text, 64) || language, language }
  return { ...clip, kind: 'text', title: firstLine(text, 68) || 'Text' }
}

/** A color copied from the wall, the mixer or the screen, however it is written. */
export const fromColor = (hex, text, more = {}) => ({ ...more, kind: 'color', title: hex, color: hex, text, hash: 'text:' + fingerprint(text) })

export function fromFiles(files, more = {}) {
  const names = files.map(file => file.split(/[\\/]/).filter(Boolean).pop() ?? file)
  return { ...more, kind: 'file', files, title: names.length === 1 ? names[0] : `${names.length} files`, names, hash: 'file:' + fingerprint(files.join('\n')) }
}

export function codeLanguage(text) {
  const s = text.trim(), has = part => s.includes(part)
  if (s.length < 12) return null
  if (/^(\{[^]*\}|\[[^]*\])$/.test(s)) { try { JSON.parse(s); return 'JSON' } catch {} }
  if (s.startsWith('<') && s.endsWith('>') && (has('</') || has('/>'))) return /<svg/i.test(s) ? 'SVG' : 'HTML'
  const scores = {}, add = (language, points) => { scores[language] = (scores[language] ?? 0) + points }
  if (has('import SwiftUI') || has('import Foundation') || (has('func ') && has('->'))) add('Swift', 4)
  if (has('@MainActor') || has('@Observable') || (has('struct ') && has(': '))) add('Swift', 3)
  if (has('guard let ') || has('if let ')) add('Swift', 3)
  if (/(^|\n)\s*(async )?def \w+\s*\(/.test(s)) add('Python', 4)
  if (/(^|\n)\s*from \S+ import /.test(s)) add('Python', 3)
  if (has('elif ') || has('__init__')) add('Python', 3)
  if (/(^|\n)\s*(export )?const \w+/.test(s) || has('export function') || has('=> {')) add('TypeScript', 3)
  if (has('interface ') && has('{')) add('TypeScript', 3)
  if (has('console.log(') || has('async function ')) add('JavaScript', 3)
  if (has('fn ') && (has('let mut ') || has('-> Result<'))) add('Rust', 4)
  if (has('package main') || (has('func (') && has('fmt.'))) add('Go', 4)
  if (/\bSELECT\s[^]*\sFROM\s/i.test(s) && /[*,;=]/.test(s)) add('SQL', 4)
  if (/CREATE TABLE |INSERT INTO /i.test(s)) add('SQL', 4)
  if (/^(#!\/bin\/|curl )/.test(s) || (has(' && ') && /sudo |grep |echo /.test(s))) add('Shell', 4)
  if (/\{[^]*:[^]*;[^]*\}/.test(s) && /display:|color:|padding:/.test(s)) add('CSS', 4)
  const [best] = Object.entries(scores).sort((x, y) => y[1] - x[1])
  if (best?.[1] >= 3) return best[0]
  const signs = ['{', '}', '()', '=>', '==', '!=', 'return ', 'import '].filter(has).length
  return s.split(/\r?\n/).length >= 2 && signs >= 3 ? 'Code' : null
}

/** Clips that outlive the limit. */
export const isKept = clip => clip.pinned || Boolean(clip.gallery)

/** How many clips people can choose to keep. */
export const keepChoices = [100, 500, 1000, 5000]

/** Puts a new clip on top. A copy of something already here moves up instead, and keeps its pin and gallery. */
export function keep(clips, clip, limit = 1000, now = Date.now()) {
  const old = clips.find(each => each.hash === clip.hash)
  const next = { id: crypto.randomUUID(), pinned: false, gallery: null, used: 0, ...old, ...clip, at: now }
  if (old) Object.assign(next, { id: old.id, pinned: old.pinned, gallery: old.gallery, title: old.renamed ? old.title : clip.title })
  const all = [next, ...clips.filter(each => each !== old)]
  let room = limit
  const kept = all.filter(each => isKept(each) || room-- > 0)
  return { clip: next, isNew: !old, clips: kept, gone: all.filter(each => !kept.includes(each)) }
}

/** Clips in one gallery that match every word of a search. Pins come first in Pinned only, the rest is newest first. */
export function find(clips, { gallery = 'all', query = '' } = {}) {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean)
  return clips.filter(clip => {
    if (gallery === 'pinned' ? !clip.pinned : gallery !== 'all' && clip.kind !== gallery && clip.gallery !== gallery) return false
    if (!words.length) return true
    const text = `${clip.title} ${clip.text ?? ''} ${(clip.names ?? []).join(' ')} ${clip.app ?? ''} ${clip.language ?? ''} ${kinds[clip.kind].title}`.toLowerCase()
    return words.every(word => text.includes(word))
  })
}

/** "now", "6m", "3h", "Yesterday", "Monday" or "12 Dec". */
export function age(at, now = Date.now()) {
  const minutes = Math.floor((now - at) / 60000)
  if (minutes < 1) return 'now'
  if (minutes < 60) return minutes + 'm'
  const day = time => { const d = new Date(time); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() }
  const days = Math.round((day(now) - day(at)) / 86400000)
  if (days === 0) return Math.floor(minutes / 60) + 'h'
  if (days === 1) return 'Yesterday'
  if (days < 7) return new Intl.DateTimeFormat('en', { weekday: 'long' }).format(at)
  return new Intl.DateTimeFormat('en', { day: 'numeric', month: 'short', year: days > 300 ? 'numeric' : undefined }).format(at)
}
