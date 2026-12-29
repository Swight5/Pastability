// The logo and its outfits. Every one keeps the same folded slip; only the inks and the story change.
// `node design/build.mjs` writes them out for the Mac app, for Windows and Linux, and as files in logo-kit.
const slip = 'M314 252H592L736 396V512C736 558 698 596 652 596H474V756C474 778 456 796 434 796H314C292 796 274 778 274 756V292C274 270 292 252 314 252Z'
const fold = 'M592 252V370C592 384 604 396 618 396H736Z'
const ink = '#141312', paper = '#F6F3EC', orange = '#E87E24', cobalt = '#2473D8', crimson = '#C9372C', yolk = '#FFC83D'

const tile = (fill, rim, edge = ink) => `<rect x="100" y="100" width="824" height="824" rx="186" fill="${fill}" stroke="${edge}" stroke-width="28"/>${rim ? `<rect x="122" y="122" width="780" height="780" rx="164" fill="none" stroke="${rim}" stroke-width="6" opacity="0.55"/>` : ''}`
const line = (width = 28, color = ink) => `stroke="${color}" stroke-width="${width}" stroke-linejoin="round" stroke-linecap="round"`
const dot = (x, y, r, fill, more = '') => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${more}/>`
/** The slip on its copy, the way the first logo has it. */
const sheets = ({ copy = cobalt, face = paper, shade = ink, corner = orange } = {}) => `
  <path transform="translate(42 40)" d="${slip}" fill="${shade}"/>
  <path transform="translate(-54 -36)" d="${slip}" fill="${copy}" ${line()}/>
  <path d="${slip}" fill="${face}" ${line()}/>
  <path d="${fold}" fill="${corner}" ${line()}/>`
const pane = (fill = cobalt) => `<rect x="440" y="376" width="138" height="106" rx="24" fill="${fill}" ${line(26)}/>`
const dash = (fill = crimson) => `<rect x="334" y="688" width="80" height="36" rx="10" fill="${fill}" ${line(18)}/>`

/** Points inside the tile, on a slanted grid. */
function* grid(step, inset = 62) {
  const low = 114 + inset, high = 910 - inset, r = 172 - inset / 2
  for (let row = 0, y = 128; y < 912; y += step * 0.5, row++) for (let x = 128 + (row % 2) * step / 2; x < 912; x += step) {
    const dx = Math.max(low + r - x, x - high + r, 0), dy = Math.max(low + r - y, y - high + r, 0)
    if (Math.hypot(dx, dy) < r) yield [x, y]
  }
}

const noodle = 'M344 752V322C344 288 362 270 396 270H548C644 270 708 330 708 420S644 570 548 570H452'
const strand = `<path d="${noodle}" fill="none" ${line(168)}/><path d="${noodle}" fill="none" ${line(128, '#FFD45E')}/><path d="${noodle}" fill="none" ${line(62)}/><path d="${noodle}" fill="none" ${line(32, '#FFE08A')}/>`

/** The same slip in squares, 22 across. */
function mosaic() {
  const n = 22, side = 856 / n, cells = Array.from({ length: n }, () => Array(n).fill(null))
  const put = (x, y, fill) => { if (cells[y]?.[x] !== undefined) cells[y][x] = fill }
  const isIn = (x, y) => y >= 4 && y <= 18 && x >= 4 && (x <= 10 || y <= 13 && x <= Math.min(9 + y, y === 13 ? 16 : 17))
  const isTile = (x, y) => { const dx = Math.max(4 - x, x - 17, 0), dy = Math.max(4 - y, y - 17, 0); return x >= 0 && y >= 0 && x < n && y < n && dx + dy < 6 && Math.max(dx, dy) < 5 }
  const layer = (test, fill, edge = ink) => { for (let y = -2; y < n; y++) for (let x = -2; x < n; x++) if (test(x, y)) put(x, y, [[1, 0], [-1, 0], [0, 1], [0, -1]].every(([i, j]) => test(x + i, y + j)) ? fill : edge) }
  layer(isTile, '#9C8B8E')
  layer((x, y) => isIn(x - 1, y - 1), ink)
  layer((x, y) => isIn(x + 2, y + 2), cobalt)
  layer(isIn, paper)
  for (let i = 4; i <= 8; i++) put(12, i, ink)
  for (let i = 12; i <= 17; i++) put(i, 8, ink)
  for (const [x, y] of [[13, 5], [13, 6], [14, 6], [13, 7], [14, 7], [15, 7]]) put(x, y, orange)
  for (let y = 8; y <= 11; y++) for (let x = 7; x <= 11; x++) put(x, y, y === 8 || y === 11 || x === 7 || x === 11 ? ink : cobalt)
  for (const x of [6, 7, 8]) put(x, 16, crimson)
  // One path per ink, on top of the whole shape in black, so no light gets in between the squares.
  const path = test => cells.map((row, y) => {
    let d = ''
    for (let x = 0; x < n; x++) if (test(row[x])) { let end = x; while (end + 1 < n && test(row[end + 1])) end++; d += `M${(84 + x * side).toFixed(1)} ${(84 + y * side).toFixed(1)}H${(84 + (end + 1) * side).toFixed(1)}V${(84 + (y + 1) * side).toFixed(1)}H${(84 + x * side).toFixed(1)}Z`; x = end }
    return d
  }).join('')
  return `<path d="${path(Boolean)}" fill="${ink}"/>` + ['#9C8B8E', cobalt, paper, orange, crimson].map(fill => `<path d="${path(cell => cell === fill)}" fill="${fill}"/>`).join('')
}

const eyes = (x, y, gap, r, look = [0.25, 0.1], lid = '') => [-1, 1].map(side => `<ellipse cx="${x + side * gap}" cy="${y}" rx="${r * 0.82}" ry="${r}" fill="${paper}" ${line(r * 0.24)}/>${dot(x + side * gap + r * look[0], y + r * look[1], r * 0.42, ink)}${dot(x + side * gap + r * (look[0] - 0.14), y + r * (look[1] - 0.18), r * 0.13, paper)}`).join('') + lid

/** The ones you can wear today. */
export const logos = {
  original: { title: 'Original', art: tile('#9C8B8E', '#B6A5A8') + sheets() + pane() + dash() },
  night: { title: 'Night Shift', art: tile('#1B1A24', '#4A4760') + [[770, 236, 13], [846, 330, 8], [812, 700, 10], [700, 806, 14], [560, 858, 8], [196, 846, 9]].map(([x, y, r]) => dot(x, y, r, '#8F8BB0')).join('') + sheets({ copy: '#4B55C9', shade: '#08080C', corner: '#8F8BF0' }) + pane(yolk) + dash('#FF6B5C') },
  blueprint: { title: 'Blueprint', art: tile('#1F55A5', '#6FA0E6') + [1, 2, 3, 4, 5, 6].map(i => `<path d="M${100 + i * 117.7} 122V902M122 ${100 + i * 117.7}H902" fill="none" stroke="#5F93DF" stroke-width="5" opacity="0.6"/>`).join('')
    + `<path transform="translate(-54 -36)" d="${slip}" fill="none" stroke="#BFD8FF" stroke-width="16" stroke-dasharray="40 26" stroke-linejoin="round"/><path d="${slip}" fill="#1F55A5" ${line(26, '#FFFFFF')}/><path d="${fold}" fill="${orange}" ${line(26, '#FFFFFF')}/><rect x="440" y="376" width="138" height="106" rx="24" fill="none" ${line(20, '#FFFFFF')}/><path d="M334 706H414" fill="none" ${line(26, '#FFFFFF')}/><path d="M560 706H736M560 676V736M736 676V736" fill="none" ${line(14, '#BFD8FF')}/>` },
  sunday: { title: 'Sunday Comic', art: tile(yolk, '#FFE08A') + [...grid(58)].map(([x, y]) => [x, y, Math.max(0, 25 * ((x + y) / 1800 - 0.12))]).filter(([, , r]) => r > 3).map(([x, y, r]) => dot(x.toFixed(0), y.toFixed(0), r.toFixed(1), '#E5483A')).join('') + sheets({ copy: '#2A6FBB', face: '#FFFBEF', corner: '#E5483A' }) + pane('#2A6FBB') + dash('#2A6FBB') },
  noodle: { title: 'Al Dente', art: tile('#D6402E', '#F08A6E') + `<path transform="translate(30 30)" d="${noodle}" fill="none" ${line(168)}/>` + strand + dot(530, 420, 74, '#8A4B2C', line(24)) + `<path d="M496 398C502 380 516 370 534 369" fill="none" ${line(18, '#C98556')}/>` + dot(556, 440, 10, '#5E2F1A') + dot(518, 452, 8, '#5E2F1A')
    + `<path d="M600 706C676 658 764 690 776 780C698 816 620 788 600 706Z" fill="#3E9B4F" ${line(24)}/><path d="M630 728L724 764" fill="none" ${line(12)}/>` },
  pixel: { title: '8-Bit', art: mosaic() }
}
/** In the picker, but not for sale yet. */
export const secret = {
  open: tile('#0C0B0B', '#2B2826') + `<path d="M114 286C114 190 190 114 286 114H738C834 114 910 190 910 286V430C800 480 690 396 560 446C420 498 260 410 114 470Z" fill="${cobalt}" ${line()}/><path d="M330 130C318 240 322 330 344 420M640 130C652 220 648 310 630 408M822 170C816 250 818 330 826 414" fill="none" ${line(14)}/>` + eyes(500, 604, 118, 96, [0.3, -0.28]) + `<path d="M114 800C250 742 380 846 520 800S790 744 910 800C900 868 834 910 738 910H286C190 910 124 868 114 800Z" fill="${cobalt}" ${line()}/>`,
  shut: tile('#0C0B0B', '#2B2826') + `<path d="M114 286C114 190 190 114 286 114H738C834 114 910 190 910 286V480C800 530 690 446 560 496C420 548 260 460 114 520Z" fill="${cobalt}" ${line()}/><path d="M330 130C318 240 322 330 344 470M640 130C652 220 648 310 630 458M822 170C816 250 818 330 826 464" fill="none" ${line(14)}/><path d="M300 640C340 676 424 676 464 640M536 640C576 676 660 676 700 640" fill="none" ${line(26, paper)}/><path d="M114 760C250 702 380 806 520 760S790 704 910 760C900 868 834 910 738 910H286C190 910 124 868 114 760Z" fill="${cobalt}" ${line()}/>`
}
/** Sketches for the next one. The captions are riddles on purpose. */
export const next = {
  home: { title: 'Somebody’s in.', art: tile('#7C6BD6', '#A79BEA') + sheets({ copy: '#141312', corner: yolk }) + `<rect x="404" y="356" width="206" height="150" rx="30" fill="${ink}" ${line(24)}/>` + eyes(507, 431, 48, 46, [0.3, 0.05]) + dash('#7C6BD6') },
  blink: { title: 'It blinks back.', art: tile('#10231A', '#3C6A52') + sheets({ copy: '#1E8A5A', shade: '#06100B', corner: '#7CF0B4' }) + `<rect x="404" y="350" width="228" height="164" rx="26" fill="${ink}" ${line(24)}/><path d="M446 396L494 432L446 468" fill="none" ${line(26, '#7CF0B4')}/><rect x="526" y="448" width="66" height="26" fill="#7CF0B4"/>` + dash('#1E8A5A') },
  hush: { title: 'Say nothing.', art: tile(yolk, '#FFE08A') + sheets({ copy: '#8A5A00', corner: '#E5483A' }) + `<circle cx="506" cy="410" r="50" fill="${ink}"/><path d="M506 410L468 540H544Z" fill="${ink}" ${line(16)}/>` + dash('#8A5A00') },
  five: { title: 'Five minutes left.', art: tile('#E5483A', '#FF9A84') + sheets({ copy: '#5C1410', corner: ink }) + `<path d="M664 314C690 236 742 216 786 262" fill="none" ${line(20)}/>` + `<path d="M806 298L770 344L826 330L832 390L862 336L912 356L880 304L918 262L860 266L842 212L816 260L762 246Z" transform="translate(-28 -38) translate(806 298) scale(0.82) translate(-806 -298)" fill="${yolk}" ${line(18)}/>` + `<circle cx="508" cy="430" r="70" fill="${paper}" ${line(26)}/><path d="M508 386V430L540 450" fill="none" ${line(20)}/>` + dash(yolk) },
  two: { title: 'There are two of them.', art: tile('#27B3B0', '#8AE0DC') + ['translate(1010 196) scale(-0.72 0.72)', 'translate(14 40) scale(0.72)'].map((at, i) => `<g transform="${at}"><path transform="translate(42 40)" d="${slip}" fill="${ink}"/><path d="${slip}" fill="${i ? paper : orange}" ${line(36)}/><path d="${fold}" fill="${i ? orange : paper}" ${line(36)}/><rect x="440" y="376" width="138" height="106" rx="24" fill="${i ? cobalt : ink}" ${line(34)}/></g>`).join('') }
}
export const svg = (art, title = 'Pastability') => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="84 84 856 856" role="img" aria-label="${title}">${art.replace(/\s*\n\s*/g, '')}</svg>\n`
