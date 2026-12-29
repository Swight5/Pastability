// The big window: all your clips, the wall at full size, and every setting.
import { $, ask, bang, calm, choice, doodle, logoFile, make, openMenu, slider, sticker, toggle, wear } from './kit.js'
import { card } from './card.js'
import { Wall } from './wall.js'
import { Keyboard } from './keyboard.js'
import { Preview, galleryButton, slip } from './preview.js'
import { limits, logos, presets, wear as wearPreset } from '../core/look.js'
import { keepChoices } from '../core/clips.js'
import { label } from '../core/keys.js'

const places = [['clips', 'Clips', 'stack'], ['colors', 'Colors', 'palette'], ['look', 'Look', 'brush'], ['keys', 'Shortcuts', 'keyboard'], ['general', 'General', 'gear'], ['privacy', 'Privacy', 'lock']]
let state, place = 'clips', gallery = 'all', clips = [], asked = 0

document.body.classList.toggle('win', window.pasta.system === 'win32')

let quiet
function says(text, action) {
  clearTimeout(quiet)
  $('#says').classList.toggle('on', Boolean(text))
  if (!text) return
  $('#says').replaceChildren(text, ...action ? [make('button.button', { onclick: action[1] }, action[0])] : [])
  quiet = setTimeout(() => $('#says').classList.remove('on'), action ? 6000 : 2600)
}

// Clips ------------------------------------------------------------------------

async function loadClips() {
  const turn = ++asked, page = await ask('page', { gallery, query: $('#find').value, limit: 400 })
  if (turn !== asked) return
  // Newest first here, with pins in front. The shelf keeps them on the left of the newest instead.
  clips = [...page.clips.filter(clip => clip.pinned), ...page.clips.filter(clip => !clip.pinned)].sort((a, b) => Number(Boolean(b.pinned)) - Number(Boolean(a.pinned)))
  const { look } = state.settings, held = $('#grid').scrollTop
  $('#count').textContent = page.total === 1 ? '1 clip' : `${page.total.toLocaleString('en')} clips`
  $('#galleries').replaceChildren(...state.strip.map(each => { const button = galleryButton(each, each.key === gallery, look); button.onclick = () => { gallery = each.key; loadClips() }; return button }))
  $('#grid').style.setProperty('--w', look.cardWidth + 'px')
  $('#grid').replaceChildren(...clips.length ? clips.map(clip => {
    const el = card(clip, look)
    el.classList.add('on')
    el.tabIndex = 0
    el.onclick = event => { if (!event.target.closest('.tools')) copyClip(clip, el) }
    el.oncontextmenu = event => { event.preventDefault(); menu(clip, el, { x: event.clientX, y: event.clientY }) }
    el.onkeydown = event => { if (event.target !== el) return; const run = { Enter: () => copyClip(clip, el), Delete: () => forget(clip), p: () => ask('pin', clip.id) }[event.key]; if (run) { event.preventDefault(); run() } }
    const tool = (name, title, run) => make('button', { title, 'aria-label': title, html: doodle(name, 21, { edge: false }), onclick: event => run(event.currentTarget) })
    el.append(make('div.tools', {}, tool('note', 'Copy', () => copyClip(clip, el)), tool('pin', clip.pinned ? 'Unpin' : 'Pin', () => ask('pin', clip.id)), tool('folder', 'Put in a gallery', at => galleries(clip, at)), tool('trash', 'Delete', () => forget(clip))))
    return el
  }) : [make('div.none', {}, sticker($('#find').value.trim() ? 'magnifier' : 'stack', 44), make('b', {}, $('#find').value.trim() ? 'Nothing found' : 'Nothing here yet'), make('p', {}, $('#find').value.trim() ? 'Try another word, or look in All.' : 'What you copy lands here by itself.'))])
  $('#grid').scrollTop = held
}
async function copyClip(clip, el) {
  const { problem } = await ask('use', clip.id, { stay: true })
  if (problem) return says(problem)
  if (state.settings.look.bursts) bang(el)
  else says('Copied.')
}
async function forget(clip) { await ask('forget', clip.id); says('Deleted.', ['Undo', () => { ask('restore'); says('') }]) }
function galleries(clip, at) {
  const mine = state.settings.galleries
  if (!mine.length) return says('Make a gallery on the shelf first, with the plus at the end of the row.')
  openMenu(mine.map(({ id, name, sticker: mark }) => [name, () => ask('move', clip.id, clip.gallery === id ? null : id), { sticker: mark, isOn: clip.gallery === id }]), at)
}
function menu(clip, el, at) {
  openMenu([['Copy', () => copyClip(clip, el), { sticker: 'note' }], (clip.kind === 'link' || clip.kind === 'file') && [clip.kind === 'link' ? 'Open Link' : 'Show in Folder', () => ask('open', clip.id), { sticker: clip.kind === 'link' ? 'globe' : 'folder' }], [clip.pinned ? 'Unpin' : 'Pin', () => ask('pin', clip.id), { sticker: 'pin' }], ['Put in a Gallery…', () => galleries(clip, at), { sticker: 'box' }], null, ['Delete', () => forget(clip), { sticker: 'trash', warn: true }]].filter(item => item !== false), at)
}
$('#find').oninput = loadClips

// Colors ------------------------------------------------------------------------

const wall = new Wall($('#colors'))
wall.says = says
const findColor = make('input.field', { type: 'text', placeholder: 'Teal, PB-0427 or #E87E24', 'aria-label': 'Search colors', spellcheck: 'false', style: { width: '232px', 'min-height': '32px' }, oninput: () => wall.find(findColor.value) })
wall.tabs.after(findColor)

// Look --------------------------------------------------------------------------

const preview = new Preview(), controls = make('div.pages')
$('#look').append(preview.el, controls)
/** Things to update when the look changes somewhere else, such as by an ink set. */
let refresh = []

function buildLook() {
  const setLook = changes => ask('setLook', changes), points = v => `${Math.round(v)} px`, percent = v => `${Math.round(v * 100)}%`
  refresh = []
  const range = (title, key, show = points) => {
    const [low, high, standard] = limits[key], step = high > 20 ? 1 : high > 2 ? 0.1 : 0.01
    const control = slider({ low, high, step, value: state.settings.look[key], name: title, show, onInput: value => setLook({ [key]: value }) })
    control.ondblclick = () => setLook({ [key]: standard })
    control.title = 'Double-click to put this back'
    refresh.push(look => { if (!control.matches(':active')) control.set(look[key]) })
    return make('div', {}, make('span', {}, make('b', {}, title)), control)
  }
  const flip = (title, key) => { const control = toggle(state.settings.look[key], isOn => setLook({ [key]: isOn }), title); refresh.push(look => control.set(look[key])); return make('div', {}, make('span', {}, make('b', {}, title)), control) }
  const pick = (title, key, options) => { const control = choice(options, state.settings.look[key], value => setLook({ [key]: value }), title); refresh.push(look => control.set(look[key])); return make('div', {}, make('span', {}, make('b', {}, title)), control) }
  const ink = (title, detail, key) => {
    const input = make('input', { type: 'color', value: state.settings.look[key].toLowerCase(), 'aria-label': title, oninput: () => setLook({ [key]: input.value }) })
    refresh.push(look => { if (document.activeElement !== input) input.value = look[key].toLowerCase() })
    const mine = make('button.button.small', { onclick: event => state.colors.pins.length ? openMenu(state.colors.pins.slice(0, 40).map(pin => [pin.name || pin.hex, () => setLook({ [key]: pin.hex }), { key: pin.hex }]), event.currentTarget) : says('Drop a pin on a color first. Then it shows up here.') }, 'My Colors')
    return make('div', {}, make('span', {}, make('b', {}, title), make('small', {}, detail)), make('div.well', {}, mine, input))
  }
  const sets = presets.map(preset => {
    const button = make('button', { html: slip(preset), onclick: () => setLook(wearPreset(state.settings.look, preset)) }, make('span', {}, preset.name))
    refresh.push(look => button.setAttribute('aria-pressed', String(['accent', 'copy', 'dash', 'paper'].every(key => wearPreset(look, preset)[key] === look[key]))))
    return button
  })
  const outfits = logos.map(({ key, title }) => {
    const button = make('button', { onclick: () => setLook({ logo: key }) }, make('img', { src: logoFile(key), alt: '', width: 52, height: 52 }), make('span', {}, title))
    refresh.push(look => button.setAttribute('aria-pressed', String(look.logo === key)))
    return button
  })
  // Something is under the sheet, and it is not ready yet.
  const face = make('img', { src: 'secret-awake.svg', alt: '', width: 52, height: 52 }), words = make('span', {}, '???'), answers = ['Not yet.', 'Still not yet.', 'Ow.', 'Next time.', 'It has a name.', '???']
  let pokes = 0, nap
  const secret = make('button', { 'aria-label': 'Something that is not ready yet', onclick: () => { words.textContent = answers[pokes++ % answers.length]; face.src = 'secret-asleep.svg'; clearTimeout(nap); nap = setTimeout(() => { face.src = 'secret-awake.svg' }, 700) } }, face, words)
  const order = make('div.order')
  refresh.push(() => drawOrder(order))
  controls.replaceChildren(
    make('h3', {}, 'Ink sets'), make('div.sets', {}, sets),
    make('h3', {}, 'Logo'), make('div.sets.logos', {}, outfits, secret),
    make('div.half', {},
      make('div', {}, make('h3', {}, 'Inks'), make('div.rows', {}, ink('Highlights', 'Buttons and the folded corner', 'accent'), ink('Sheet behind', 'Slides out behind the card in the middle', 'copy'), ink('Clipboard mark', 'The dash on what you copied last', 'dash'), ink('Paper', 'The card in the middle', 'paper'))),
      make('div', {}, make('h3', {}, 'Comic style'), make('div.rows', {}, range('Dots', 'dots', v => v < 0.02 ? 'None' : percent(v)), range('Ink lines', 'outline', v => `${v.toFixed(1)} px`), range('Lean', 'lean', v => v < 0.05 ? 'Straight' : `${v.toFixed(1)}°`), range('Round corners', 'corner'), flip('Sound effects when you copy, like SNAG!', 'bursts'))),
      make('div', {}, make('h3', {}, 'Size'), make('div.rows', {}, range('Shelf width', 'shelfWidth'), range('Card width', 'cardWidth'), range('Card height', 'cardHeight'), range('Cards at the sides', 'sideScale', percent), range('Space between', 'gap'), range('Text', 'textScale', percent))),
      make('div', {}, make('h3', {}, 'Movement'), make('div.rows', {}, range('Speed', 'speed', percent), range('Bounce', 'bounce', v => v < 0.02 ? 'None' : percent(v)), range('Rest on the tab to open', 'openDelay', v => `${v.toFixed(2)} s`), range('Stay open after you leave', 'closeDelay', v => `${v.toFixed(2)} s`))),
      make('div', {}, make('h3', {}, 'The tab at the top'), make('div.rows', {}, pick('How it looks', 'tab', [['slim', 'Slim'], ['full', 'Logo'], ['hidden', 'Hidden']]), pick('Where it sits', 'side', [['left', 'Left'], ['center', 'Middle'], ['right', 'Right']])), make('p.note', {}, 'Hidden still opens with your shortcut and from the tray.')),
      make('div', {}, make('h3', {}, 'On the cards'), make('div.rows', {}, flip('App icon and time', 'showsDetails'), flip('Keys for pasting', 'showsNumbers'), pick('Icons', 'icons', [['stickers', 'Stickers'], ['plain', 'Dots'], ['none', 'None']]), flip('Names of galleries', 'showsNames')))),
    make('h3', {}, 'Galleries'), order, make('p.note', {}, 'Drag to change the order. Click a sticker to swap it. Hidden galleries keep their clips.'),
    make('div.actions', {}, make('button.button', { onclick: () => ask('openQuiz') }, 'Take the Quiz Again'), make('button.button', { onclick: () => { const was = state.settings.look; ask('resetLook'); says('Back to how it came.', ['Undo', () => ask('setLook', was)]) } }, 'Back to How It Came')))
}

let moving = null
function drawOrder(root) {
  if (moving) return
  const keys = state.galleries.map(each => each.key), place = (key, before) => { const next = keys.filter(each => each !== key); next.splice(before === null ? next.length : next.indexOf(before), 0, key); ask('setLook', { order: next }) }
  root.replaceChildren(...state.galleries.map(({ key, title, sticker: name, isHidden, count }, at) => {
    const row = make('div' + (isHidden ? '.off' : ''), { draggable: 'true' }, make('span.grip', { 'aria-hidden': 'true' }, '⋮⋮'), make('button.pick', { title: 'Change the sticker', 'aria-label': `Change the sticker of ${title}`, onclick: event => pickSticker(event.currentTarget, name => ask('setLook', { stickers: { ...state.settings.look.stickers, [key]: name } })) }, sticker(name, 26)), title, make('small', {}, count === 1 ? '1 clip' : `${count} clips`),
      make('button.icon', { title: 'Move up', 'aria-label': `Move ${title} up`, disabled: !at, html: '<svg viewBox="0 0 20 20"><path d="m5 12 5-5 5 5"/></svg>', onclick: () => place(key, keys[at - 1]) }), make('button.icon', { title: 'Move down', 'aria-label': `Move ${title} down`, disabled: at === keys.length - 1, html: '<svg viewBox="0 0 20 20"><path d="m5 8 5 5 5-5"/></svg>', onclick: () => place(key, keys[at + 2] ?? null) }),
      toggle(!isHidden, isOn => ask('setLook', { hidden: isOn ? state.settings.look.hidden.filter(each => each !== key) : [...state.settings.look.hidden, key] }), `Show ${title}`))
    if (key === 'all') { const always = row.lastChild; always.disabled = true; always.title = 'This one always shows'; always.style.opacity = 0.5 }
    row.ondragstart = event => { moving = key; event.dataTransfer.effectAllowed = 'move'; event.dataTransfer.setData('text/plain', title) }
    row.ondragover = event => { if (moving && moving !== key) { event.preventDefault(); row.classList.add('over') } }
    row.ondragleave = () => row.classList.remove('over')
    row.ondrop = event => { event.preventDefault(); const from = moving; moving = null; place(from, key) }
    row.ondragend = () => { moving = null; drawOrder(root) }
    return row
  }))
}
function pickSticker(at, run) {
  document.querySelector('.sticker-menu')?.remove()
  const box = at.getBoundingClientRect(), close = () => { menu.remove(); removeEventListener('pointerdown', outside, true); removeEventListener('keydown', keys, true) }
  const menu = make('div.sticker-menu', { role: 'menu' }, Object.keys(window.doodleArt).map(name => make('button', { title: name, 'aria-label': name, html: doodle(name, 27), onclick: () => { close(); run(name) } })))
  const outside = event => { if (!menu.contains(event.target)) close() }, keys = event => { if (event.key === 'Escape') { event.stopPropagation(); close(); at.focus() } }
  document.body.append(menu)
  menu.style.left = Math.min(box.left, innerWidth - menu.offsetWidth - 12) + 'px'
  menu.style.top = Math.max(Math.min(box.bottom + 8, innerHeight - menu.offsetHeight - 12), 12) + 'px'
  addEventListener('pointerdown', outside, true)
  addEventListener('keydown', keys, true)
  menu.querySelector('button').focus({ focusVisible: false })
}

// Shortcuts, general and privacy ----------------------------------------------------

const keyboard = new Keyboard($('#keys'))
const row = (title, detail, control) => make('div', {}, make('span', {}, make('b', {}, title), detail && make('small', {}, detail)), control)

// Both are built once and then kept up to date, so a switch keeps its focus and a half-typed name stays.

function buildGeneral() {
  const { canPaste, version } = state, flip = (key, title) => toggle(state.settings[key], isOn => ask('set', { [key]: isOn }), title)
  const hover = flip('opensOnHover', 'Open on hover'), pastes = flip('pastes', 'Paste into the app'), paused = flip('paused', 'Pause saving'), login = toggle(state.startsAtLogin, isOn => ask('startAtLogin', isOn), 'Open at login')
  const keep = make('select.field', { 'aria-label': 'Keep', onchange: () => ask('set', { limit: Number(keep.value) }) }, keepChoices.map(each => make('option', { value: each }, `The last ${each.toLocaleString('en')} clips`)))
  const opening = row('Open it when the pointer rests on the tab', ' ', hover)
  $('#general').replaceChildren(
    make('h3', {}, 'Opening'), make('div.rows', {}, opening, row('Open at login', null, login)),
    make('h3', {}, 'Pasting'), make('div.rows', {}, canPaste ? row('Paste straight into the app you were using', 'When this is off, clips are copied and you press Ctrl+V', pastes) : row('Clips are copied, and you press Ctrl+V', 'Your desktop doesn’t let apps paste for you', make('span'))),
    make('h3', {}, 'Keeping'), make('div.rows', {}, row('Keep', 'Pinned clips and the ones in your galleries always stay', keep), row('Pause saving', 'Nothing you copy is saved until you turn this off', paused)),
    make('div.actions', {}, make('button.button', { onclick: () => show('keys') }, 'Change Shortcuts…'), make('button.button', { onclick: () => ask('openQuiz') }, 'Take the Quiz Again')),
    make('p.note', {}, `Pastability ${version}. The quiz asks what you use it for and sets up galleries, order and colors to match.`))
  return ({ settings, startsAtLogin }) => {
    hover.set(settings.opensOnHover); pastes.set(settings.pastes); paused.set(settings.paused); login.set(startsAtLogin)
    keep.value = settings.limit
    opening.querySelector('small').textContent = settings.keys.shelf ? `${label(settings.keys.shelf, state.system)} always works too` : 'The tray opens it too'
  }
}

function buildPrivacy() {
  const hides = toggle(state.settings.hidesSecrets, isOn => ask('set', { hidesSecrets: isOn }), 'Hide secrets'), apps = make('div.rows')
  const add = () => { const text = name.value.trim(), { ignored } = state.settings; name.value = ''; if (text && !ignored.some(each => each.toLowerCase() === text.toLowerCase())) ask('set', { ignored: [...ignored, text] }) }
  const name = make('input.field', { placeholder: 'App name', 'aria-label': 'App name', style: { width: '210px' }, onkeydown: event => { if (event.key === 'Enter') add() } })
  const adder = make('div', {}, name, make('div.well', {}, make('button.button.small', { onclick: add }, 'Add'), make('button.button.small', { onclick: () => ask('chooseApp') }, 'Choose App…')))
  let shown
  $('#privacy').replaceChildren(
    make('h3', {}, 'Secrets'), make('div.rows', {}, row('Hide API keys and tokens', 'They show as dots on the shelf. Pasting still gives the real thing', hides)),
    make('p.note', {}, 'Pastability never connects to the internet. Your clips stay on this computer.'),
    make('h3', {}, 'Never save from these apps'), apps,
    make('p.note', {}, state.knowsApps ? 'Password managers that mark what they copy as private are skipped by themselves, even when they aren’t on this list.' : 'Password managers that mark what they copy as private are skipped by themselves. For anything else, choose Pause Saving in the tray first.'),
    make('div.actions', {}, make('button.button.warn', { onclick: async () => { const gone = await ask('clear'); says(gone ? `Cleared ${gone.toLocaleString('en')} ${gone === 1 ? 'clip' : 'clips'}.` : 'Nothing to clear.', gone ? ['Undo', () => { ask('restore'); says('') }] : undefined) } }, 'Clear Unpinned Clips')))
  return ({ settings: { hidesSecrets, ignored } }) => {
    hides.set(hidesSecrets)
    if (shown === ignored.join('\n')) return
    shown = ignored.join('\n')
    if (!state.knowsApps) return apps.replaceChildren(row('Linux doesn’t say which app a copy came from', 'So Pastability can’t skip a whole app here', make('span')))
    const hadFocus = document.activeElement === name
    apps.replaceChildren(...ignored.map(each => row(each, null, make('button.button.small', { 'aria-label': `Remove ${each}`, onclick: () => ask('set', { ignored: state.settings.ignored.filter(other => other !== each) }) }, 'Remove'))), adder)
    if (hadFocus) name.focus()
  }
}
let updateGeneral, updatePrivacy

// The window -------------------------------------------------------------------------

function show(next) {
  if (!places.some(([key]) => key === next)) next = 'clips'
  const isNew = next !== place || $('#' + next).hidden
  place = next
  for (const [key] of places) $('#' + key).hidden = key !== next
  $('#places').replaceChildren(...places.map(([key, title, name]) => make('button', { 'aria-current': key === place && 'page', onclick: () => show(key) }, sticker(name, 25), title)))
  if (isNew) fill()
  if (isNew && !calm.matches) $('#' + next).animate({ opacity: [0, 1], translate: ['0 10px', '0 0'] }, { duration: 220, easing: 'cubic-bezier(.22, .9, .3, 1)' })
}
function fill() {
  if (place === 'clips') loadClips()
  if (place === 'colors') { wall.learn(state); if (!wall.isMixing) wall.show(wall.view) }
  if (place === 'look') { if (!controls.children.length) buildLook(); preview.show(state.settings.look, state.galleries); for (const update of refresh) update(state.settings.look) }
  if (place === 'keys') keyboard.learn(state)
  if (place === 'general') (updateGeneral ??= buildGeneral())(state)
  if (place === 'privacy') (updatePrivacy ??= buildPrivacy())(state)
}
function learn(next) {
  state = next
  wear(state.settings.look)
  // Ink outlines and corners here stay as they came, so the settings never get hard to read.
  for (const [key, value] of [['outline', '2.5px'], ['corner', '14px']]) if (place !== 'clips') document.documentElement.style.setProperty('--' + key, value)
  $('#about').replaceChildren(make('button', { onclick: () => ask('visit', 'site') }, 'Website'), ', ', make('button', { onclick: () => ask('visit', 'code') }, 'Code on GitHub'), make('br'), `Version ${state.version}`)
}

window.pasta.on('changed', ({ parts, ...next }) => { learn(next); if (!(place === 'clips' && parts.every(part => part === 'computer'))) fill() })
window.pasta.on('section', show)
window.pasta.on('picked', hex => { show('colors'); wall.reveal(hex) })
addEventListener('keydown', event => {
  const { key, ctrlKey } = event, isTyping = event.target.matches('input, textarea, select')
  if (keyboard.recording) return
  if (ctrlKey && key.toLowerCase() === 'w') return ask('closeWindow')
  if (ctrlKey && key.toLowerCase() === 'f') { event.preventDefault(); return place === 'colors' ? findColor.focus() : (show('clips'), $('#find').focus()) }
  if (ctrlKey && /^[1-6]$/.test(key)) { event.preventDefault(); return show(places[key - 1][0]) }
  if (place === 'colors') { if (key === 'Escape' && wall.back()) return; if (wall.key(event, isTyping)) event.preventDefault(); return }
  if (ctrlKey && key.toLowerCase() === 'z' && !isTyping) ask('restore')
})

Promise.all([ask('state'), ask('section')]).then(([first, section]) => { learn(first); show(section ?? 'clips') })
