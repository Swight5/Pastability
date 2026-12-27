// The system's clipboard, read into clips and written from them.
import { createHash } from 'node:crypto'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { fromFiles, fromText } from './clips.js'

/** Password managers mark what they copy with these. It is never saved. */
const doNotSave = /ExcludeClipboardContentFromMonitorProcessing|Clipboard Viewer Ignore|x-kde-passwordManagerHint/i
const historyHint = /CanIncludeInClipboardHistory/i
const mostText = 2_000_000, mostHTML = 200_000, mostPicture = 60_000_000

/** Width and height are in the first bytes of every PNG. */
const sizeOf = png => png.length > 24 && png.toString('latin1', 12, 16) === 'IHDR' ? { width: png.readUInt32BE(16), height: png.readUInt32BE(20) } : { width: 0, height: 0 }

/** Reads the clipboard: { clip, picture } or null when there is nothing to save. */
export async function read(clipboard) {
  const [item] = await clipboard.read()
  if (!item) return null
  const types = item.types, has = type => types.includes(type)
  const bytes = async type => Buffer.from(await (await item.getType(type)).arrayBuffer())
  const text = async type => (await item.getType(type)).text()
  if (types.some(type => doNotSave.test(type))) return null
  const hint = types.find(type => historyHint.test(type))
  // Four zero bytes mean no.
  if (hint && (await bytes(hint).catch(() => Buffer.of(1))).every(byte => byte === 0)) return null

  if (has('text/uri-list')) {
    const files = (await text('text/uri-list')).split(/\r?\n/).filter(line => line.startsWith('file:')).flatMap(line => { try { return [fileURLToPath(line)] } catch { return [] } })
    if (files.length) return { clip: fromFiles(files) }
  }
  const words = has('text/plain') ? (await text('text/plain')).replaceAll('\0', '') : ''
  if (words.trim()) {
    if (words.length > mostText) return null
    const clip = fromText(words)
    const html = has('text/html') && ['text', 'link'].includes(clip.kind) ? await text('text/html').catch(() => '') : ''
    return { clip: html && html.length < mostHTML ? { ...clip, html } : clip }
  }
  if (has('image/png')) {
    const picture = await bytes('image/png')
    if (!picture.length || picture.length > mostPicture) return null
    const { width, height } = sizeOf(picture)
    if (!width) return null
    return { picture, clip: { kind: 'image', title: `${width} × ${height}`, width, height, hash: 'image:' + createHash('sha1').update(picture).digest('hex') } }
  }
  return null
}

/** What to put on the clipboard for a clip, by type. */
export function payload(clip, { plain = false, picture } = {}) {
  if (clip.kind === 'image') return picture ? { 'image/png': new Blob([picture], { type: 'image/png' }) } : null
  if (clip.kind === 'file') {
    const paths = clip.files.join('\n')
    return plain ? { 'text/plain': paths } : { 'text/uri-list': clip.files.map(file => pathToFileURL(file).href).join('\r\n'), 'text/plain': paths }
  }
  return clip.html && !plain ? { 'text/plain': clip.text, 'text/html': clip.html } : { 'text/plain': clip.text }
}
