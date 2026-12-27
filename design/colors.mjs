// The color wall: 72 hues across, 75 rows down, 5,400 colors, each with a serial that never changes.
// build.mjs bakes the result into the apps, so nothing is worked out twice and no platform can disagree.

const linear = v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4
const gamma = v => v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055

export const toRGB = (l, c, h) => {
  const a = c * Math.cos(h * Math.PI / 180), b = c * Math.sin(h * Math.PI / 180)
  const L = (l + 0.3963377774 * a + 0.2158037573 * b) ** 3
  const M = (l - 0.1055613458 * a - 0.0638541728 * b) ** 3
  const S = (l - 0.0894841775 * a - 1.291485548 * b) ** 3
  return [
    4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S,
    -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S,
    -0.0041960863 * L - 0.7034186147 * M + 1.707614701 * S,
  ].map(gamma)
}
const fits = rgb => rgb.every(v => v >= -0.0004 && v <= 1.0004)
export const mostChroma = (l, h) => {
  let low = 0, high = 0.4
  for (let i = 0; i < 24; i++) { const mid = (low + high) / 2; if (fits(toRGB(l, mid, h))) low = mid; else high = mid }
  return low
}
const hex = rgb => rgb.map(v => Math.round(Math.min(Math.max(v, 0), 1) * 255).toString(16).padStart(2, '0')).join('').toUpperCase()

export const columns = 72
export const rooms = [
  { name: 'Loud', rows: 14, chroma: 1, from: 0.95, to: 0.3 },
  { name: 'Vivid', rows: 14, chroma: 0.76, from: 0.955, to: 0.31 },
  { name: 'Soft', rows: 14, chroma: 0.54, from: 0.96, to: 0.32 },
  { name: 'Dusty', rows: 14, chroma: 0.33, from: 0.965, to: 0.34 },
  { name: 'Faint', rows: 14, chroma: 0.16, from: 0.97, to: 0.37 },
  { name: 'Grays', rows: 3 },
  { name: 'Named', rows: 2 },
]
/** One word for every 15 degrees of hue, starting at 0. */
export const hues = ['Rose', 'Raspberry', 'Red', 'Vermilion', 'Orange', 'Amber', 'Gold', 'Yellow', 'Lime', 'Leaf', 'Green', 'Emerald',
  'Teal', 'Cyan', 'Lagoon', 'Sky', 'Azure', 'Cobalt', 'Blue', 'Indigo', 'Violet', 'Purple', 'Magenta', 'Pink']
/** One word for every two rows, from the lightest down. */
export const shades = ['Whisper', 'Pale', 'Light', 'Mid', 'Deep', 'Dark', 'Midnight']

const css = `AliceBlue F0F8FF,AntiqueWhite FAEBD7,Aqua 00FFFF,Aquamarine 7FFFD4,Azure F0FFFF,Beige F5F5DC,Bisque FFE4C4,Black 000000,BlanchedAlmond FFEBCD,Blue 0000FF,BlueViolet 8A2BE2,Brown A52A2A,BurlyWood DEB887,CadetBlue 5F9EA0,Chartreuse 7FFF00,Chocolate D2691E,Coral FF7F50,CornflowerBlue 6495ED,Cornsilk FFF8DC,Crimson DC143C,DarkBlue 00008B,DarkCyan 008B8B,DarkGoldenrod B8860B,DarkGray A9A9A9,DarkGreen 006400,DarkKhaki BDB76B,DarkMagenta 8B008B,DarkOliveGreen 556B2F,DarkOrange FF8C00,DarkOrchid 9932CC,DarkRed 8B0000,DarkSalmon E9967A,DarkSeaGreen 8FBC8F,DarkSlateBlue 483D8B,DarkSlateGray 2F4F4F,DarkTurquoise 00CED1,DarkViolet 9400D3,DeepPink FF1493,DeepSkyBlue 00BFFF,DimGray 696969,DodgerBlue 1E90FF,FireBrick B22222,FloralWhite FFFAF0,ForestGreen 228B22,Fuchsia FF00FF,Gainsboro DCDCDC,GhostWhite F8F8FF,Gold FFD700,Goldenrod DAA520,Gray 808080,Green 008000,GreenYellow ADFF2F,Honeydew F0FFF0,HotPink FF69B4,IndianRed CD5C5C,Indigo 4B0082,Ivory FFFFF0,Khaki F0E68C,Lavender E6E6FA,LavenderBlush FFF0F5,LawnGreen 7CFC00,LemonChiffon FFFACD,LightBlue ADD8E6,LightCoral F08080,LightCyan E0FFFF,LightGoldenrodYellow FAFAD2,LightGray D3D3D3,LightGreen 90EE90,LightPink FFB6C1,LightSalmon FFA07A,LightSeaGreen 20B2AA,LightSkyBlue 87CEFA,LightSlateGray 778899,LightSteelBlue B0C4DE,LightYellow FFFFE0,Lime 00FF00,LimeGreen 32CD32,Linen FAF0E6,Maroon 800000,MediumAquamarine 66CDAA,MediumBlue 0000CD,MediumOrchid BA55D3,MediumPurple 9370DB,MediumSeaGreen 3CB371,MediumSlateBlue 7B68EE,MediumSpringGreen 00FA9A,MediumTurquoise 48D1CC,MediumVioletRed C71585,MidnightBlue 191970,MintCream F5FFFA,MistyRose FFE4E1,Moccasin FFE4B5,NavajoWhite FFDEAD,Navy 000080,OldLace FDF5E6,Olive 808000,OliveDrab 6B8E23,Orange FFA500,OrangeRed FF4500,Orchid DA70D6,PaleGoldenrod EEE8AA,PaleGreen 98FB98,PaleTurquoise AFEEEE,PaleVioletRed DB7093,PapayaWhip FFEFD5,PeachPuff FFDAB9,Peru CD853F,Pink FFC0CB,Plum DDA0DD,PowderBlue B0E0E6,Purple 800080,RebeccaPurple 663399,Red FF0000,RosyBrown BC8F8F,RoyalBlue 4169E1,SaddleBrown 8B4513,Salmon FA8072,SandyBrown F4A460,SeaGreen 2E8B57,Seashell FFF5EE,Sienna A0522D,Silver C0C0C0,SkyBlue 87CEEB,SlateBlue 6A5ACD,SlateGray 708090,Snow FFFAFA,SpringGreen 00FF7F,SteelBlue 4682B4,Tan D2B48C,Teal 008080,Thistle D8BFD8,Tomato FF6347,Turquoise 40E0D0,Violet EE82EE,Wheat F5DEB3,White FFFFFF,WhiteSmoke F5F5F5,Yellow FFFF00,YellowGreen 9ACD32`
/** The five inks of the logo close the wall. */
const own = 'Pastability Ink 141312,Pastability Paper F6F3EC,Pastability Orange E87E24,Pastability Cobalt 2473D8,Pastability Crimson C9372C'
export const named = [...css.split(','), ...own.split(',')].map(entry => {
  const at = entry.lastIndexOf(' ')
  return { name: entry.slice(0, at).replace(/([a-z])([A-Z])/g, '$1 $2'), hex: entry.slice(at + 1) }
})

const taken = new Set(named.map(color => color.hex))
/** Two neighbors can round to the same color. Then the later one moves by the smallest step that is still free. */
const unique = code => {
  if (!taken.has(code)) return taken.add(code), code
  const rgb = [0, 2, 4].map(at => parseInt(code.slice(at, at + 2), 16))
  for (let reach = 1; ; reach++) {
    for (const channel of [2, 0, 1]) for (const step of [reach, -reach]) {
      const next = [...rgb]
      next[channel] += step
      if (next[channel] < 0 || next[channel] > 255) continue
      const moved = next.map(v => v.toString(16).padStart(2, '0')).join('').toUpperCase()
      if (!taken.has(moved)) return taken.add(moved), moved
    }
  }
}

export const wall = []
for (const room of rooms) for (let row = 0; row < room.rows; row++) for (let column = 0; column < columns; column++) {
  if (room.name === 'Named') { wall.push(named[row * columns + column].hex); continue }
  if (room.name === 'Grays') {
    // Plain, warm and cool, from almost white to almost black.
    wall.push(unique(hex(toRGB(0.985 - column / (columns - 1) * 0.86, [0, 0.012, 0.012][row], [0, 70, 255][row]))))
    continue
  }
  const l = room.from + (room.to - room.from) * row / (room.rows - 1), h = column * 360 / columns
  wall.push(unique(hex(toRGB(l, mostChroma(l, h) * room.chroma, h))))
}
