// The small tab at the top of the screen. Rest on it, or drag something over it, and the shelf opens.
import { $, ask, doodle, wear } from './kit.js'
import { kinds } from '../core/clips.js'

let settings = null, waiting, telling
const body = document.body

function draw(state) {
  settings = state.settings
  wear(settings.look)
  body.classList.toggle('full', settings.look.tab === 'full')
  $('#count').textContent = state.count || ''
}
window.pasta.on('changed', draw)
window.pasta.on('saved', ({ kind, color }) => {
  body.style.setProperty('--new', color ?? kinds[kind].hex)
  body.classList.remove('saved'); void body.offsetWidth; body.classList.add('saved')
  setTimeout(() => body.classList.remove('saved'), 750)
})
window.pasta.on('news', ({ text, sticker, time = 1900 }) => {
  $('#news').innerHTML = doodle(sticker ?? 'note', 22)
  $('#news').append(text)
  clearTimeout(telling)
  requestAnimationFrame(() => body.classList.add('tells'))
  telling = setTimeout(() => body.classList.remove('tells'), time - 350)
})

addEventListener('mouseenter', rest)
document.documentElement.addEventListener('mouseenter', rest)
document.documentElement.addEventListener('mouseleave', () => clearTimeout(waiting))
function rest() {
  clearTimeout(waiting)
  if (settings?.opensOnHover) waiting = setTimeout(() => ask('openShelf', 'pointer'), settings.look.openDelay * 1000 + 40)
}
addEventListener('click', () => ask('openShelf', 'pointer'))
addEventListener('dragenter', event => { event.preventDefault(); ask('openShelf', 'drop') })
addEventListener('dragover', event => event.preventDefault())
addEventListener('drop', event => event.preventDefault())
ask('state').then(draw)
