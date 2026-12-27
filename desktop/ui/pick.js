// A picture of your screen with a map pin on it. The pin's window shows the dots under its tip up close.
import { $, ask, wear } from './kit.js'
import { Atlas, clamp, hexOf } from '../core/color.js'

const across = 11 // Dots across the pin's window.
const atlas = new Atlas(window.colorAtlasData), screen = $('#screen'), glass = $('#glass').getContext('2d'), tip = $('#tip')
let picture, pixels, at = null, color = null, isDone = false

const load = ask('picture').then(async bytes => {
  picture = await createImageBitmap(new Blob([bytes], { type: 'image/png' }))
  Object.assign(screen, { width: picture.width, height: picture.height })
  const pen = screen.getContext('2d', { willReadFrequently: true })
  pen.drawImage(picture, 0, 0)
  pixels = pen
  look()
})
ask('state').then(({ settings }) => wear(settings.look))

/** Reads the dot under the tip and draws its neighbors, large. */
function look() {
  if (!at || !pixels || isDone) return
  document.body.classList.add('on')
  const x = clamp(Math.floor(at.x / innerWidth * picture.width), 0, picture.width - 1), y = clamp(Math.floor(at.y / innerHeight * picture.height), 0, picture.height - 1)
  const [r, g, b] = pixels.getImageData(x, y, 1, 1).data
  color = { r: r / 255, g: g / 255, b: b / 255, a: 1 }
  const hex = hexOf(color), number = atlas.nearest(color), half = (across - 1) / 2, dot = 128 / across
  glass.imageSmoothingEnabled = false
  glass.fillStyle = '#141312'
  glass.fillRect(0, 0, 128, 128)
  glass.drawImage(picture, x - half, y - half, across, across, 0, 0, 128, 128)
  glass.strokeStyle = '#141312'; glass.lineWidth = 5; glass.strokeRect(half * dot, half * dot, dot, dot)
  glass.strokeStyle = '#F6F3EC'; glass.lineWidth = 2; glass.strokeRect(half * dot, half * dot, dot, dot)
  tip.querySelector('i').style.background = hex
  tip.querySelector('b').textContent = `${hex} ${atlas.suggestedName(color)}`
  tip.querySelector('small').textContent = `Closest on the wall: ${Atlas.serial(number)}`
  // Near the top, the pin hangs upside down, so its window never leaves the screen.
  const isLow = at.y < 226, box = tip.getBoundingClientRect(), pin = $('#pin')
  pin.style.transform = `translate(${at.x}px, ${at.y}px)${isLow ? ' rotate(180deg)' : ''}`
  $('#glass').style.transform = isLow ? 'rotate(180deg)' : ''
  tip.style.transform = `translate(${clamp(at.x - box.width / 2, 12, innerWidth - box.width - 12)}px, ${isLow ? Math.max(at.y - box.height - 16, 12) : Math.min(at.y + 18, innerHeight - box.height - 12)}px)`
  if (isLow && at.y < box.height + 28) tip.style.transform = `translate(${at.x + 110 + box.width > innerWidth ? at.x - 110 - box.width : at.x + 110}px, 14px)`
}
function drop() {
  if (!color || isDone) return
  isDone = true
  document.body.classList.add('dropped')
  setTimeout(() => ask('picked', { hex: hexOf(color), name: atlas.suggestedName(color) }), 230)
}

addEventListener('pointermove', event => { at = { x: event.clientX, y: event.clientY }; look() })
document.documentElement.addEventListener('mouseleave', () => { if (!isDone) document.body.classList.remove('on') })
addEventListener('pointerdown', event => { if (event.button) return ask('picked', null); at = { x: event.clientX, y: event.clientY }; load.then(() => { look(); drop() }) })
addEventListener('contextmenu', event => event.preventDefault())
addEventListener('keydown', event => {
  const { key, shiftKey } = event, step = shiftKey ? 10 : 1
  if (key === 'Escape') return ask('picked', null)
  if (key === 'Enter' || key === ' ') return drop()
  const move = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] }[key]
  if (!move) return
  event.preventDefault()
  at ??= { x: innerWidth / 2, y: innerHeight / 2 }
  // One dot of the picture, which is less than one point on a sharp screen.
  const dot = innerWidth / picture.width
  at = { x: clamp(at.x + move[0] * dot, 0, innerWidth - 1), y: clamp(at.y + move[1] * dot, 0, innerHeight - 1) }
  look()
})
