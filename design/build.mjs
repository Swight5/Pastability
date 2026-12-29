// Turns the shared drawings into Swift for the Mac app and a script for everything on the web.
import { writeFileSync, mkdirSync } from 'node:fs'
import { doodles, inks } from './doodles.mjs'
import { columns, hues, named, rooms, shades, wall } from './colors.mjs'
import { logos, next, secret, svg } from './logos.mjs'

const root = new URL('..', import.meta.url)
const names = Object.keys(doodles)
const tidy = parts => parts.map(([d, fill = null, width = 3, stroke = 'k']) => [d, fill, width, stroke])

const swift = `// Made by design/build.mjs from design/doodles.mjs. Change the drawings there.

enum DoodleArt {
    static let inks: [Character: UInt32] = [
        ${Object.entries(inks).map(([key, hex]) => `"${key}": 0x${hex.slice(1)}`).join(', ')}
    ]

    /// Path, fill, stroke width and stroke color of every part, on a 48 × 48 grid.
    static let parts: [Doodle: [(d: String, fill: Character?, width: Double, stroke: Character)]] = [
${names.map(name => `        .${name}: [\n${tidy(doodles[name]).map(([d, f, w, s]) => `            ("${d}", ${f ? `"${f}"` : 'nil'}, ${w}, "${s}")`).join(',\n')}\n        ]`).join(',\n')}
    ]
}

/// Every sticker, by name. The raw value is what gets saved for a gallery of yours.
nonisolated enum Doodle: String, CaseIterable, Codable, Sendable {
    case ${names.join(', ')}
}
`
writeFileSync(new URL('Sources/PastabilityApp/DoodleArt.swift', root), swift)

const web = `// Made by design/build.mjs from design/doodles.mjs. Change the drawings there.
(() => {
  const inks = ${JSON.stringify(inks)}
  const art = ${JSON.stringify(Object.fromEntries(names.map(name => [name, tidy(doodles[name])])))}
  /** A sticker as SVG. \`edge\` adds the paper cut line that keeps the ink readable on black. */
  const doodle = (name, { size = 24, edge = true, color = {} } = {}) => {
    const parts = art[name] || art.note, tint = key => color[key] || inks[key]
    const draw = (extra, paint) => parts.map(([d, fill, width, stroke]) =>
      \`<path d="\${d}" fill="\${fill ? (paint || tint(fill)) : 'none'}" stroke="\${paint || tint(stroke)}" stroke-width="\${width + extra}"/>\`).join('')
    return \`<svg class="doodle" width="\${size}" height="\${size}" viewBox="-3 -3 54 54" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">\${edge ? draw(5, inks.p) : ''}\${draw(0)}</svg>\`
  }
  Object.assign(window, { doodle, doodleArt: art, doodleInks: inks })
})()
`
for (const folder of ['site/', 'desktop/ui/']) {
  mkdirSync(new URL(folder, root), { recursive: true })
  writeFileSync(new URL(folder + 'doodles.js', root), web)
}

// The color wall. One string of hex digits, because a list of 5,400 literals takes the compiler minutes.
const packed = wall.join('')
const lines = packed.match(/.{1,144}/g).map(line => `    ${line}\\`).join('\n')
const words = list => list.map(word => `"${word}"`).join(', ')
writeFileSync(new URL('Sources/PastabilityCore/ColorAtlasData.swift', root), `// Made by design/build.mjs from design/colors.mjs. The order is the serial, so never sort or remove a color.

enum ColorAtlasData {
    static let columns = ${columns}
    static let rooms: [(name: String, rows: Int)] = [${rooms.map(room => `("${room.name}", ${room.rows})`).join(', ')}]
    static let hues = [${words(hues)}]
    static let shades = [${words(shades)}]
    static let named = [${words(named.map(color => color.name))}]
    static let hex = """
${lines}

    """
}
`)
for (const file of ['desktop/ui/colors-data.js', 'site/colors.js']) writeFileSync(new URL(file, root), `// Made by design/build.mjs from design/colors.mjs. The order is the serial, so never sort or remove a color.
window.colorAtlasData = ${JSON.stringify({ columns, rooms: rooms.map(({ name, rows }) => ({ name, rows })), hues, shades, named: named.map(color => color.name), hex: packed })}
`)
// The logo's outfits. The original stays the file it always was.
const outfits = Object.entries(logos).filter(([key]) => key !== 'original')
const wide = art => svg(art).replace('84 84 856 856', '0 0 1024 1024').trim() // with the margin every Mac icon has
writeFileSync(new URL('Sources/PastabilityApp/LogoArt.swift', root), `// Made by design/build.mjs from design/logos.mjs. Change the drawings there.

nonisolated enum LogoArt {
    static let outfits: [String: String] = [
${outfits.map(([key, { art }]) => `        "${key}": ##"${wide(art)}"##`).join(',\n')}
    ]
    /// Something under a sheet, awake and asleep.
    static let awake = ##"${wide(secret.open)}"##
    static let asleep = ##"${wide(secret.shut)}"##
}
`)
mkdirSync(new URL('logo-kit/outfits/', root), { recursive: true })
for (const [key, { title, art }] of outfits) {
  writeFileSync(new URL(`logo-kit/outfits/pastability-${key}.svg`, root), svg(art, `Pastability, ${title}`))
  writeFileSync(new URL(`desktop/ui/logo-${key}.svg`, root), svg(art))
  writeFileSync(new URL(`site/logo-${key}.svg`, root), svg(art))
}
for (const folder of ['desktop/ui/', 'site/']) for (const [key, art] of Object.entries({ awake: secret.open, asleep: secret.shut })) writeFileSync(new URL(`${folder}secret-${key}.svg`, root), svg(art, 'Not ready yet'))
mkdirSync(new URL('logo-kit/next/', root), { recursive: true })
for (const [key, { title, art }] of Object.entries(next)) writeFileSync(new URL(`logo-kit/next/${key}.svg`, root), svg(art, title))
console.log(`${names.length} stickers, ${wall.length} colors, ${new Set(wall).size} different`)
