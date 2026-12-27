// Five quick questions. The shelf arranges itself around the answers.
import { $, ask, bang, burst, calm, dots, make, sticker, toggle, wear } from './kit.js'
import { Preview, slip } from './preview.js'
import { kindOrder, kinds } from '../core/clips.js'
import { applyQuiz, purposes, suggestedOrder } from '../core/look.js'
import { label } from '../core/keys.js'

const inks = { Cherry: '#E5383B', Coral: '#FF7A59', Orange: '#E87E24', Amber: '#F2B632', Lemon: '#FFE14D', Lime: '#A4D65E', Green: '#2EC47A', Mint: '#7FE0C3', Teal: '#0FA3A3', Sky: '#4CC2F0', Blue: '#2473D8', Indigo: '#5A5CE6', Violet: '#8A63D2', Grape: '#B07BFF', Pink: '#FF6FA5', Magenta: '#F0369B', Brown: '#A8703F', Slate: '#6F7F92' }
const steps = ['hello', 'purposes', 'order', 'colors', 'energy', 'opening', 'result', 'try'], questions = 5
let state, before, at = 0
const answers = { purposes: [], order: null, colors: [], energy: 'lively', opening: 'both' }

document.body.classList.toggle('win', window.pasta.system === 'win32')
const look = () => applyQuiz(state.settings, { ...answers, order: answers.order ?? kindOrder }).look
const drawDots = [dots($('#dotsCopy'), () => ({ color: state ? look().copy : '#2473D8', corner: [1, 0], spacing: 11, largest: 3.4, reach: 0.56, strength: 0.85 })), dots($('#dotsAccent'), () => ({ color: state ? look().accent : '#E87E24', corner: [0, 1], spacing: 11, largest: 3.4, reach: 0.5, strength: 0.85 }))]
/** This window wears the colors you pick, right away. */
function dress() { wear({ ...look(), outline: 2.5, corner: 14, textScale: 1 }); for (const draw of drawDots) draw() }

const pages = {
  hello: () => [
    make('div.hero', {}, make('img', { src: 'logo.svg', alt: '' })), make('h1', {}, state.settings.quiz ? 'A shelf that knows you' : 'Copy now, paste whenever'),
    make('p', {}, state.settings.quiz ? 'Five quick questions set its order, colors and galleries.\nYour clips stay exactly where they are.' : 'Five quick questions, and the shelf arranges itself around you.\nEverything stays on this computer.')],

  purposes: () => {
    const tiles = make('div.tiles.body'), draw = () => tiles.replaceChildren(...Object.entries(purposes).map(([key, { title, sticker: name }]) => {
      const rank = answers.purposes.indexOf(key) + 1
      return make('button.tile', { 'aria-pressed': String(rank > 0), onclick: event => { answers.purposes = rank ? answers.purposes.filter(each => each !== key) : [...answers.purposes, key]; answers.order = null; const [x, y] = [event.clientX, event.clientY]; draw(); if (x || y) return; [...tiles.children].find(tile => tile.textContent.startsWith(title))?.focus() } }, sticker(name, 38), title, rank > 0 && make('span.badge', {}, rank))
    }))
    draw()
    return [make('h1', {}, 'What will you use it for?'), make('p', {}, 'Pick as many as you like, the main one first.'), tiles]
  },

  order: () => {
    answers.order ??= suggestedOrder(answers.purposes)
    const hand = make('div.hand.body', { role: 'list' }), step = 127, cards = new Map()
    for (const kind of answers.order) {
      const { title, sticker: name, hex } = kinds[kind], el = make('button', { role: 'listitem', style: { '--tint': hex }, title: 'Drag it, or use the arrow keys' }, sticker(name, 50), make('b', {}, make('small'), title))
      cards.set(kind, el)
      hand.append(el)
      const move = to => { const next = answers.order.filter(each => each !== kind); next.splice(Math.min(Math.max(to, 0), next.length), 0, kind); if (next.join() !== answers.order.join()) { answers.order = next; place(kind) } }
      el.onkeydown = event => { const by = { ArrowLeft: -1, ArrowRight: 1 }[event.key]; if (by) { event.preventDefault(); move(answers.order.indexOf(kind) + by); place() } }
      el.onpointerdown = event => {
        el.setPointerCapture(event.pointerId)
        el.classList.add('held')
        const from = event.clientX - answers.order.indexOf(kind) * step
        el.onpointermove = ({ clientX, clientY }) => { const x = clientX - from; el.style.transform = `translate(${x}px, ${(clientY - event.clientY) * 0.3 - 8}px) rotate(3deg) scale(1.05)`; move(Math.round(x / step)) }
        el.onpointerup = el.onpointercancel = () => { el.classList.remove('held'); el.onpointermove = null; place() }
      }
    }
    const place = held => answers.order.forEach((kind, i) => {
      const el = cards.get(kind)
      el.classList.toggle('first', i === 0)
      el.querySelector('small').textContent = i + 1
      el.setAttribute('aria-label', `${kinds[kind].title}, number ${i + 1}`)
      if (kind !== held) el.style.transform = `translate(${i * step}px, ${Math.abs(i - 2.5) ** 2 * 1.4}px) rotate(${(i - 2.5) * 1.3}deg)`
    })
    place()
    return [make('h1', {}, 'What do you copy most?'), make('p', {}, 'Drag the cards into order. The first one sits right next to All.'), hand]
  },

  colors: () => {
    const wells = make('div.inks'), sample = make('div.sample'), draw = () => {
      const { accent, copy, dash } = look()
      wells.replaceChildren(...Object.entries(inks).map(([name, hex]) => {
        const rank = answers.colors.indexOf(hex) + 1
        return make('button.ink', { title: name, 'aria-label': name + (rank ? `, choice ${rank}` : ''), 'aria-pressed': String(rank > 0), style: { '--color': hex }, onclick: () => { answers.colors = rank ? answers.colors.filter(each => each !== hex) : [...answers.colors.slice(0, 2), hex]; draw(); [...wells.children][Object.keys(inks).indexOf(name)].focus({ focusVisible: false }) } }, rank || '')
      }))
      sample.innerHTML = slip(look(), 148)
      sample.append(...[['Buttons and the fold', accent], ['The sheet behind', copy], ['The clipboard mark', dash]].map(([title, hex], i) => make('span', { style: { '--color': hex } }, make('small', {}, i + 1), make('i'), title)))
      $('#hint').textContent = answers.colors.length ? 'Click a color again to take it out.' : 'No favorites? The usual orange and blue stay.'
      dress()
    }
    draw()
    return [make('h1', {}, 'Your colors, favorite first'), make('p', {}, 'Pick up to three. This window changes with you.'), make('div.palette.body', {}, wells, sample)]
  },

  energy: () => {
    const scene = energy => {
      const el = make('div.scene', {}, make('canvas.dots')), { dots: strength, lean } = { calm: { dots: 0, lean: 0 }, lively: { dots: 0.6, lean: 4 }, loud: { dots: 1, lean: 9 } }[energy]
      dots(el.firstChild, () => ({ color: look().accent, strength, spacing: 7, largest: 2.4, reach: 0.7 }))
      for (const side of [-1, 1, 0]) {
        const card = make('span.cardlet' + (side ? '' : '.mid'))
        const rest = `translate(${side * 72}px, ${side ? 7 : 0}px) rotate(${side * lean}deg) scale(${side ? 0.78 : 1})`
        card.style.transform = rest
        card.style.animation = 'none'
        if (!calm.matches) card.animate([{ transform: rest }, { transform: rest, offset: 0.35 }, { transform: `translate(${side * 72}px, ${side ? 7 : energy === 'calm' ? -3 : energy === 'lively' ? -10 : -17}px) rotate(${side ? side * lean : -lean * 0.7}deg) scale(${side ? 0.78 : 1.04})`, offset: 0.5 }, { transform: rest, offset: 0.7 }, { transform: rest }], { duration: 2600, iterations: Infinity, easing: 'ease-in-out' })
        el.append(card)
      }
      if (energy !== 'calm') el.append(make('div.burst', { html: burst(energy === 'loud' ? 'YOINK!' : 'GOT IT!'), style: energy === 'loud' ? {} : { scale: 0.72 } }))
      return el
    }
    return [make('h1', {}, 'How lively should it be?'), make('p', {}, 'Dots, tilt, bounce and sound effects, all at once.'), three('energy', [['calm', 'Calm', 'Straight cards, quiet dots', scene('calm')], ['lively', 'Lively', 'A little tilt, a little pop', scene('lively')], ['loud', 'Loud', 'Full comic book', scene('loud')]])]
  },

  opening: () => {
    const scene = name => make('div.scene', {}, sticker(name, 82)), keys = label(state.settings.keys.shelf, state.system) || 'your shortcut'
    return [make('h1', {}, 'How do you like to open it?'), make('p', {}, 'The keys always work. This decides about the pointer.'), three('opening', [['pointer', 'Point at it', 'Rest on the tab at the top', scene('cursor')], ['keys', 'Press keys', `${keys}, and the pointer does nothing`, scene('keyboard')], ['both', 'Both', 'Whichever is closer', scene('wand')]])]
  },

  result: () => {
    const preview = new Preview(), first = kinds[answers.order[0]], mine = state.settings.galleries.slice(0, 2).map(gallery => gallery.name)
    preview.el.classList.add('body')
    // The preview needs its size before it can fit the shelf.
    requestAnimationFrame(() => { preview.show(state.settings.look, state.strip); setTimeout(() => preview.play(), 500) })
    const note = (name, text) => make('span', {}, sticker(name, 24), text)
    return [make('h1', {}, 'Here’s your shelf'), make('p', {}, 'Click it to see it move. Everything can still change in Settings.'), preview.el,
      make('div.found', {}, note(first.sticker, `${first.title} ${['Text', 'Code'].includes(first.title) ? 'comes' : 'come'} first`), answers.purposes.length && mine.length && note('folder', `Galleries for ${mine.join(' and ')}`), answers.opening === 'keys' ? note('keyboard', `Opens with ${label(state.settings.keys.shelf, state.system)}`) : note('cursor', 'Opens when you rest on the tab'))]
  },

  try: () => {
    const row = (name, title, detail, control) => make('div', {}, sticker(name, 34), make('span', {}, make('b', {}, title), make('small', {}, detail)), control)
    const copied = row('note', 'Copy something', 'Go to any app and press Ctrl+C. This one ticks itself off.', make('span'))
    const opened = row('stack', 'Open your clips', `Point at the small tab at the top of your screen${state.settings.keys.shelf ? `, or press ${label(state.settings.keys.shelf, state.system)}` : ''}.`, make('button.button.small', { onclick: () => { ask('openShelf', 'keys'); opened.classList.add('yes') } }, 'Open'))
    const count = state.count
    watching = next => { if (next.count > count || next.parts?.includes('clips')) { if (!copied.classList.contains('yes')) bang(copied, 'GOT IT!', { x: 88 }); copied.classList.add('yes') } }
    return [make('h1', {}, 'Try it out'), make('p', {}, 'Three small things, and you know how it works.'), make('div.todo.body', {}, copied, opened, row('rocket', 'Open at login', 'So it is there when you need it.', toggle(state.startsAtLogin, isOn => ask('startAtLogin', isOn), 'Open at login')))]
  }
}
let watching = () => {}

function three(key, options) {
  const row = make('div.three.body', { role: 'radiogroup' })
  row.append(...options.map(([value, title, detail, scene]) => make('button.big', { role: 'radio', 'aria-checked': String(answers[key] === value), data: { value }, onclick: () => { answers[key] = value; for (const each of row.children) each.setAttribute('aria-checked', String(each.dataset.value === value)); dress() } }, scene, make('b', {}, title), make('small', {}, detail))))
  return row
}

async function go(to) {
  const way = to < at ? -70 : 70
  if (steps[to] === 'result' && to > at) { before = state.settings; await ask('finishQuiz', { ...answers }); state = await ask('state') }
  // Going back from the result takes its changes along.
  if (steps[at] === 'result' && to < at) { await ask('set', before); state = await ask('state') }
  at = to
  watching = () => {}
  const step = steps[at]
  $('#hint').textContent = { purposes: 'Your answers stay on this computer.', order: 'You can change this any time in Settings.' }[step] ?? ''
  $('#page').style.setProperty('--way', way + 'px')
  $('#page').classList.remove('go')
  $('#page').replaceChildren(...pages[step]())
  void $('#page').offsetWidth
  $('#page').classList.add('go')
  $('#back').style.visibility = step === 'hello' || step === 'try' ? 'hidden' : ''
  $('#skip').style.visibility = at >= 1 && at <= questions ? '' : 'hidden'
  $('#progress').style.visibility = at >= 1 && at <= questions ? '' : 'hidden'
  $('#progress').replaceChildren(...Array.from({ length: questions }, (_, i) => make('i' + (i + 1 < at ? '.done' : i + 1 === at ? '.now' : ''))))
  $('#progress').setAttribute('aria-valuetext', `Question ${at} of ${questions}`)
  $('#next').textContent = { hello: 'Make It Mine', result: 'Looks Good', try: 'Start Using Pastability' }[step] ?? 'Next'
  const other = { hello: [state.settings.quiz ? 'Not Now' : 'Skip the Quiz', () => state.settings.quiz ? ask('closeWindow') : go(steps.indexOf('try'))], result: ['Put Everything Back', async () => { await ask('set', before); ask('closeWindow') }] }[step]
  $('#other').hidden = !other
  if (other) { $('#other').textContent = other[0]; $('#other').onclick = other[1] }
  dress()
}

$('#back').onclick = () => go(at - 1)
$('#skip').onclick = () => { const key = steps[at]; if (key === 'purposes') answers.purposes = []; if (key === 'order') answers.order = suggestedOrder(answers.purposes); if (key === 'colors') answers.colors = []; go(at + 1) }
$('#next').onclick = () => at === steps.length - 1 ? ask('closeWindow') : go(at + 1)
addEventListener('keydown', event => { if (event.key === 'Enter' && !event.target.closest('button')) $('#next').click(); if (event.key === 'Escape' && at > 0 && steps[at] !== 'try') $('#back').click() })
window.pasta.on('changed', next => { state = next; watching(next) })
ask('state').then(first => { state = first; if (first.settings.quiz) Object.assign(answers, first.settings.quiz); go(0) })
