// How one clip looks on its slip of paper.
import { age, kinds } from '../core/clips.js'
import { hslOf, inkOn, parseHex, rgbOf } from '../core/color.js'
import { make, sticker } from './kit.js'

const siteColors = ['#2473D8', '#C9372C', '#17805A', '#7A4FC4', '#B4530D', '#0E7490']
const siteColor = host => siteColors[[...host].reduce((sum, letter) => sum + letter.charCodeAt(0), 0) % siteColors.length]

const words = /\b(?:async|await|break|case|class|const|continue|def|elif|else|enum|export|extends|false|final|fn|for|from|func|function|guard|if|import|in|interface|let|match|mut|new|nil|none|null|package|private|pub|public|return|self|static|struct|switch|this|throw|true|try|type|undefined|use|var|void|while|with|yield|SELECT|FROM|WHERE|INSERT|INTO|UPDATE|DELETE|CREATE|TABLE|JOIN|ORDER|BY|LIMIT)\b/
const token = new RegExp(`(?<r>\\/\\*[^]*?(?:\\*\\/|$)|(?:^|(?<=\\s))(?:\\/\\/|#(?![0-9a-fA-F]{3,8}\\b)|--\\s)[^\\n]*)|(?<s>"(?:[^"\\\\\\n]|\\\\.)*"|'(?:[^'\\\\\\n]|\\\\.)*'|\`[^\`]*\`)|(?<n>\\b\\d[\\d_.]*\\b|#[0-9a-fA-F]{3,8}\\b)|(?<w>${words.source})`, 'gm')
/** Code with its words, strings, numbers and remarks in different inks. */
export function paintCode(text) {
  const parts = []
  let at = 0
  for (const match of text.matchAll(token)) {
    if (match.index > at) parts.push(text.slice(at, match.index))
    const [kind] = Object.entries(match.groups).find(([, value]) => value !== undefined)
    parts.push(make('span.' + kind, {}, match[0]))
    at = match.index + match[0].length
  }
  return [...parts, text.slice(at)]
}

const body = {
  text: clip => make('div.what', { dir: 'auto' }, clip.text),
  link: clip => make('div.what', {}, make('span.site', { style: { '--site': siteColor(clip.host ?? '') } }, (clip.host ?? '?')[0].toUpperCase()), make('span.host', {}, clip.host ?? clip.title), make('span.little', {}, clip.path ?? '')),
  code: clip => make('div.what', {}, make('span.tag', {}, clip.language), make('pre', {}, ...paintCode(clip.text.split('\n').slice(0, 14).join('\n').replace(/\t/g, '  ')))),
  image: clip => make('div.what.pic', {}, make('img', { src: clip.picture ?? `pastability://picture/${clip.id}.png?w=480`, alt: '', draggable: 'false' })),
  file: clip => make('div.what.doc', {}, sticker(clip.files > 1 ? 'folder' : 'note', 40), make('b', {}, clip.title), clip.files > 1 && make('span.little', {}, clip.names?.slice(0, 3).join(', '))),
  color: clip => {
    const color = parseHex(clip.color)
    return make('div.what.tint', { style: { '--color': clip.color, '--on-color': inkOn(color) } }, make('b', {}, clip.color), make('span', {}, rgbOf(color)), make('span', {}, hslOf(color)))
  }
}

/** `look` decides whether the footer shows, and what is on it. */
export function card(clip, look) {
  const { sticker: name, hex, title } = kinds[clip.kind]
  const el = make('div.card', { role: 'option', id: 'clip-' + clip.id, 'aria-label': `${title}: ${clip.title}${clip.pinned ? ', pinned' : ''}`, style: { '--tint': clip.color ?? hex, '--w': look.cardWidth + 'px', '--h': look.cardHeight + 'px' } })
  const by = clip.isOnClipboard ? make('span.mark') : clip.icon && clip.hasIcon !== false ? withFallback(clip.icon, name, look) : look.icons === 'none' ? null : sticker(name, 18, { edge: false })
  el.append(make('div.face', {}, body[clip.kind](clip),
    make('div.foot', {}, by, make('span', {}, clip.isOnClipboard ? 'On clipboard' : age(clip.at)), look.showsNumbers && clip.number && !clip.isOnClipboard && make('span.key', {}, clip.number)),
    clip.pinned && make('span.fold')))
  if (!look.showsDetails && !clip.isOnClipboard) el.classList.add('bare')
  return el
}
function withFallback(id, name, look) {
  const image = make('img', { src: `pastability://icon/${id}.png`, alt: '', draggable: 'false' })
  image.onerror = () => image.replaceWith(look.icons === 'none' ? '' : sticker(name, 18, { edge: false }))
  return image
}

/** Made-up clips for previews. */
export const samples = [
  { id: 's1', kind: 'code', title: 'plane', language: 'JavaScript', text: 'const plane = fold(paper)\nplane.color = "orange"\nplane.fly()', at: Date.now() - 864e5 },
  { id: 's2', kind: 'text', title: 'Studio address', text: 'Studio address\n14 Harbour Lane, Unit 3\nRing twice, the bell sticks.', pinned: true, at: Date.now() - 864e5 },
  { id: 's3', kind: 'text', title: 'Newest', text: 'The newest thing you copied is always in the middle, right where you need it.', at: Date.now() - 6e4, number: 1 },
  { id: 's4', kind: 'link', title: 'pastability-app.vercel.app', host: 'pastability-app.vercel.app', path: '/', at: Date.now() - 4e5, number: 2 },
  { id: 's5', kind: 'color', title: '#E87E24', color: '#E87E24', at: Date.now() - 9e5, number: 3 },
  { id: 's6', kind: 'text', title: 'List', text: 'Spring onions\nEggs, two trays\nThe thick noodles\nMore paper bags', at: Date.now() - 4e6, number: 4 }
]
