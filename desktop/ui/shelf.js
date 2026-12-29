// The shelf: your clips with the newest in the middle, your galleries, and the wall of colors.
import { $, ask, bang, calm, choice, closeMenu, doodle, dots, icons, isMenuOpen, make, openMenu, spring, sticker, wear } from './kit.js'
import { Stage, grab } from './stage.js'
import { card } from './card.js'
import { Wall } from './wall.js'
import { galleryButton } from './preview.js'
import { label } from '../core/keys.js'

const root = $('#shelf'), stageEl = $('#stage'), search = $('#search'), form = $('#form'), wallEl = $('#wall')
let state, page = { clips: [], start: 0, total: 0 }, gallery = 'all', isOpen = false, moves = null, asked = 0
const look = () => state.settings.look
const stage = new Stage(stageEl, { onArrive: at => { const el = stage.cards[at]; el ? stageEl.setAttribute('aria-activedescendant', el.id) : stageEl.removeAttribute('aria-activedescendant') } })
const wall = new Wall(wallEl, { onSize: () => fit(), onBusy: isOn => { if (isOn !== undefined) formOpen = isOn; busy() } })
const drawDots = dots($('#dots'), () => ({ color: state ? look().accent : '#E87E24', strength: state ? look().dots : 0, largest: 2.9, spacing: 9, reach: 0.62 }))

$('#new').innerHTML = icons.plus; $('#studio').innerHTML = icons.studio; $('#more').innerHTML = icons.more

// Drawing ------------------------------------------------------------------

function learn(message) {
  state = message
  wear(look())
  stageEl.style.height = look().cardHeight + 40 + 'px'
  stage.wear(look())
  drawDots()
  drawStrip()
  wall.learn(state)
  $('#new').title = 'New'
  search.placeholder = gallery === 'color' ? 'Teal, PB-0427 or #E87E24' : 'Search'
}

function drawStrip() {
  const held = $('#strip').scrollLeft
  $('#strip').replaceChildren(...state.strip.map(each => {
    const { key, mine } = each, isOn = key === gallery
    const button = galleryButton(each, isOn, look())
    button.onclick = () => openGallery(key)
    if (mine) button.oncontextmenu = event => { event.preventDefault(); openMenu([['Edit Gallery', () => editGallery(state.settings.galleries.find(gallery => gallery.id === key))], ['Delete Gallery', () => { ask('removeGallery', key); if (isOn) openGallery('all') }, { warn: true }]], { x: event.clientX, y: event.clientY }) }
    // Drag a card onto a gallery of yours, or onto Pinned, to put it there.
    const takes = mine || key === 'pinned'
    button.ondragover = event => { if (takes && dragged) { event.preventDefault(); event.stopPropagation(); button.classList.add('over') } }
    button.ondragleave = () => button.classList.remove('over')
    button.ondrop = event => { if (!takes || !dragged) return; event.preventDefault(); event.stopPropagation(); button.classList.remove('over'); mine ? ask('move', dragged.id, key) : !dragged.pinned && ask('pin', dragged.id); bang(root, mine ? 'FILED!' : 'STUCK!') }
    return button
  }), make('button.add', { title: 'New gallery', 'aria-label': 'New gallery', html: icons.plus.replace('<svg', '<svg width="14" height="14" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"'), onclick: () => editGallery() }))
  $('#strip').scrollLeft = held
}

function showClips({ keepsPlace = false, deals = true } = {}) {
  const now = stage.cards[stage.index]?.id, cards = page.clips.map(clip => {
    const el = card(clip, look())
    // Files and pictures leave the shelf as real files, words as words.
    el.draggable = true
    el.ondragstart = event => startDrag(event, clip)
    el.ondragend = endDrag
    el.oncontextmenu = event => { event.preventDefault(); stage.go(page.clips.indexOf(clip)); clipMenu(clip, { x: event.clientX, y: event.clientY }) }
    return el
  })
  const place = keepsPlace ? cards.findIndex(el => el.id === now) : -1
  stage.show(cards, place >= 0 ? place : page.start, { deals })
  if (cards.length) stageEl.append(tools())
  const { title } = state.strip.find(each => each.key === gallery) ?? {}
  $('#nothing').hidden = cards.length > 0 || gallery === 'color' || !form.hidden
  $('#nothing').replaceChildren(...search.value.trim() ? [sticker('magnifier', 38), 'Nothing found', make('small', {}, 'Try another word, or look in All.')]
    : gallery === 'all' ? [sticker('stack', 40), 'Copy something', make('small', {}, 'It lands here by itself, and stays on this computer.')]
      : gallery === 'pinned' ? [sticker('pin', 38), 'No pins yet', make('small', {}, 'Pin a clip and it stays, whatever you copy next.')] : [sticker(state.strip.find(each => each.key === gallery)?.sticker ?? 'box', 40), `Nothing in ${title ?? 'here'} yet`, make('small', {}, 'Drag a card onto its name to put it here.')])
}

/** The buttons under the card in the middle. */
function tools() {
  const button = (name, title, run) => make('button', { title, 'aria-label': title, html: doodle(name, 21, { edge: false }), onpointerdown: event => event.stopPropagation(), onpointerup: event => event.stopPropagation(), onclick: event => { event.stopPropagation(); run(active(), event.currentTarget) } })
  return make('div.tools', {}, button('chat', 'Read it all (Space)', readAll), button('pin', 'Pin (P)', clip => ask('pin', clip.id)), button('wand', 'Paste without formatting (Shift+Enter)', () => use(stage.index, { plain: true })), button('trash', 'Delete (Del)', forget), button('folder', 'Put in a gallery', (clip, at) => galleryMenu(clip, at)))
}

/** The window is as tall as what is in it. */
function fit() {
  const height = root.offsetHeight
  if (height !== fit.last) { fit.last = height; ask('size', height) }
}
new ResizeObserver(fit).observe(root)

async function load(options) {
  const turn = ++asked, next = await ask('page', { gallery, query: gallery === 'color' ? '' : search.value })
  if (turn !== asked) return
  page = next
  showClips(options)
}

function openGallery(key, options) {
  gallery = key
  search.value = ''
  closeForm()
  const isWall = key === 'color'
  wallEl.hidden = !isWall
  root.classList.toggle('plain', isWall)
  stageEl.hidden = isWall
  search.placeholder = isWall ? 'Teal, PB-0427 or #E87E24' : 'Search'
  drawStrip()
  const button = $(`#strip [data-key="${CSS.escape(key)}"]`), strip = $('#strip')
  if (button) strip.scrollTo({ left: button.offsetLeft - (strip.clientWidth - button.offsetWidth) / 2, behavior: calm.matches ? 'auto' : 'smooth' })
  if (isWall) wall.open(options)
  return load()
}

// Opening and closing ----------------------------------------------------------

const closed = () => { const { width } = root.getBoundingClientRect(), half = look().tab === 'full' ? 84 : 66; return `inset(0 ${width / 2 - half}px calc(100% - ${look().tab === 'full' ? 30 : 8}px) round 0 0 9px 9px)` }
const wide = 'inset(0 -44px -60px round 0 0 26px 26px)'

window.pasta.on('open', async message => {
  isOpen = true
  closeMenu()
  says('')
  gallery = message.at.gallery ?? 'all'
  learn(message)
  page = message.page
  await openGallery(gallery, message.at)
  if (message.reason === 'drop') $('#drop').hidden = false
  $('#drop span').innerHTML = doodle('box', 46)
  moves?.cancel()
  root.style.clipPath = wide
  if (!calm.matches) moves = root.animate({ clipPath: [closed(), wide] }, { duration: 460 / look().speed, easing: spring(look().bounce * 0.7) })
  if (message.at.form === 'gallery') editGallery()
  if (message.reason === 'keys') stageEl.focus({ focusVisible: false })
  fit()
})
window.pasta.on('close', async () => {
  isOpen = false
  closeMenu()
  moves?.cancel()
  const from = root.style.clipPath
  root.style.clipPath = 'inset(0 0 100% 0)'
  if (!calm.matches) { moves = root.animate({ clipPath: [from, closed()] }, { duration: 190 / look().speed, easing: 'cubic-bezier(.5, 0, .9, .5)' }); await moves.finished.catch(() => {}) }
  if (isOpen) return
  closeForm()
  $('#drop').hidden = true
  ask('shelfClosed')
})
window.pasta.on('changed', message => {
  const { parts, ...next } = message
  if (!state) return
  const wasLook = JSON.stringify(look())
  learn(next)
  if (!isOpen) return
  if (!state.strip.some(each => each.key === gallery)) return openGallery('all')
  if (parts.includes('clips') || (parts.includes('settings') && wasLook !== JSON.stringify(look()))) load({ keepsPlace: true, deals: false })
})

document.documentElement.addEventListener('mouseenter', () => ask('entered'))
document.documentElement.addEventListener('mouseleave', () => { if (isOpen) ask('left') })
/** Typing, a form, a menu or a drag keeps the shelf open when the pointer wanders off. */
let formOpen = false
const busy = () => ask('busy', formOpen || Boolean(search.value) || isMenuOpen() || Boolean(dragged))

// Clips ----------------------------------------------------------------------

const active = () => page.clips[stage.index]
async function use(at, options = {}) {
  const clip = page.clips[at]
  if (!clip) return
  stage.go(at)
  const el = stage.cards[at], { did, problem, hint } = await ask('use', clip.id, options)
  if (problem) return says(problem)
  if (look().bursts) bang(el)
  if (did === 'copied' && hint) says('Copied. Now press Ctrl+V where you need it.')
}
async function forget(clip = active()) {
  if (!clip) return
  const el = stage.cards[page.clips.indexOf(clip)]
  if (!calm.matches && el) await el.animate({ translate: ['0 0', '0 46px'], opacity: [1, 0], scale: [1, 0.7] }, { duration: 170, easing: 'ease-in' }).finished.catch(() => {})
  await ask('forget', clip.id)
  says('Deleted.', ['Undo', () => { ask('restore'); says('') }])
}
function galleryMenu(clip, at) {
  if (!clip) return
  openMenu([...state.settings.galleries.map(({ id, name, sticker: mark }) => [name, () => ask('move', clip.id, clip.gallery === id ? null : id), { sticker: mark, isOn: clip.gallery === id }]), state.settings.galleries.length ? null : undefined, ['New Gallery…', () => editGallery(null, clip), { sticker: 'plus', isOn: false }]].filter(item => item !== undefined), at, { onClose: busy })
  busy()
}
function clipMenu(clip, at) {
  const canOpen = clip.kind === 'link' || clip.kind === 'file'
  openMenu([
    [state.canPaste && state.settings.pastes ? 'Paste' : 'Copy', () => use(page.clips.indexOf(clip)), { key: 'Enter' }],
    (clip.hasFormat || clip.kind === 'file') && [clip.kind === 'file' ? 'Paste as Path' : 'Paste Without Formatting', () => use(page.clips.indexOf(clip), { plain: true }), { key: 'Shift+Enter' }],
    ['Copy, and Stay Here', () => use(page.clips.indexOf(clip), { stay: true }), { key: 'Ctrl+C' }],
    null,
    ['Read It All', () => readAll(clip), { key: 'Space' }],
    canOpen && [clip.kind === 'link' ? 'Open Link' : 'Show in Folder', () => ask('open', clip.id)],
    [clip.pinned ? 'Unpin' : 'Pin', () => ask('pin', clip.id), { key: 'P' }],
    ['Put in a Gallery…', () => galleryMenu(clip, at)],
    null,
    ['Delete', () => forget(clip), { key: 'Del', warn: true }]
  ].filter(item => item !== false), at, { onClose: busy })
  busy()
}

// Forms ----------------------------------------------------------------------

function openForm(...children) {
  formOpen = true
  root.classList.add('plain')
  form.replaceChildren(make('div.sheet', {}, ...children))
  form.hidden = false
  $('#nothing').hidden = true
  stageEl.hidden = wallEl.hidden = true
  form.querySelector('[data-first]')?.focus({ focusVisible: false })
  busy()
}
function closeForm() {
  if (form.hidden) return
  formOpen = false
  form.hidden = true
  form.replaceChildren()
  root.classList.toggle('plain', gallery === 'color')
  stageEl.hidden = gallery === 'color'
  wallEl.hidden = gallery !== 'color'
  busy()
}
const done = () => { closeForm(); showClips({ keepsPlace: true, deals: false }); if (document.hasFocus()) stageEl.focus({ focusVisible: false }) }

async function readAll(clip = active()) {
  if (!clip) return
  const text = clip.text === undefined ? null : await ask('whole', clip.id), title = make('input.field', { value: clip.title, 'aria-label': 'Name', onchange: () => ask('rename', clip.id, title.value) })
  openForm(make('div.row', {}, make('button.icon', { title: 'Back (Esc)', html: icons.back, onclick: done, data: { first: '' } }), clip.isSecret ? make('h2', {}, 'Hidden key') : title),
    clip.kind === 'image' ? make('img', { src: `pastability://picture/${clip.id}.png?w=900`, alt: '', style: { 'max-height': '200px', 'max-width': '100%', 'border-radius': '12px', 'justify-self': 'start' } })
      : make('div.whole' + (clip.kind === 'code' ? '.mono' : ''), { tabindex: '0' }, clip.kind === 'file' ? clip.names.join('\n') : text ?? ''),
    make('div.row', {}, make('span', { style: { color: 'var(--soft)', 'font-size': '13px' } }, [clip.app && `From ${clip.app}`, text && `${text.length.toLocaleString('en')} characters`, clip.used && `used ${clip.used === 1 ? 'once' : clip.used + ' times'}`].filter(Boolean).join(', ')), make('span.grow'), make('button.button.main', { onclick: () => { const at = page.clips.indexOf(clip); done(); use(at) } }, state.canPaste && state.settings.pastes ? 'Paste' : 'Copy')))
}

function newNote() {
  const text = make('textarea.field', { placeholder: 'Write or paste anything', 'aria-label': 'New clip', data: { first: '' } })
  const save = async () => { if (!text.value.trim()) return; const id = await ask('addText', text.value); closeForm(); await openGallery('all'); if (!id) says('Saving is paused.') }
  text.onkeydown = event => { if (event.key === 'Enter' && event.ctrlKey) save() }
  openForm(make('h2', {}, 'New clip'), text, make('div.row', {}, make('span.grow'), make('button.button', { onclick: done }, 'Cancel'), make('button.button.main', { onclick: save, title: 'Ctrl+Enter' }, 'Save Clip')))
}

/** Makes a gallery, or changes one. `clip` goes into a new one right away. */
function editGallery(old, clip) {
  let { name = '', hex = look().accent, sticker: mark = 'star' } = old ?? {}
  const input = make('input.field', { value: name, placeholder: 'Name', maxlength: 40, 'aria-label': 'Name', style: { 'max-width': '260px' }, data: { first: '' } })
  const pick = (buttons, is) => buttons.forEach(button => button.setAttribute('aria-checked', String(is(button))))
  const marks = make('div.stickers', { role: 'radiogroup', 'aria-label': 'Sticker' }), colors = make('div.swatches', { role: 'radiogroup', 'aria-label': 'Color' })
  marks.append(...Object.keys(window.doodleArt).map(each => make('button', { role: 'radio', 'aria-label': each, data: { each }, html: doodle(each, 25), onclick: () => { mark = each; pick([...marks.children], button => button.dataset.each === mark) } })))
  colors.append(...[look().accent, look().copy, look().dash, '#FFC93C', '#2EC47A', '#8A63D2', '#FF6FA5', '#A8703F'].map(each => make('button', { role: 'radio', 'aria-label': each, data: { each }, style: { '--color': each }, onclick: () => { hex = each; pick([...colors.children], button => button.dataset.each === hex) } })))
  pick([...marks.children], button => button.dataset.each === mark); pick([...colors.children], button => button.dataset.each === hex)
  const save = async () => {
    if (!input.value.trim()) return input.focus()
    if (old) await ask('editGallery', old.id, { name: input.value.trim(), hex, sticker: mark })
    else { const made = await ask('addGallery', { name: input.value, hex, sticker: mark }); if (clip) await ask('move', clip.id, made.id); closeForm(); return openGallery(made.id) }
    done()
  }
  input.onkeydown = event => { if (event.key === 'Enter') save() }
  openForm(make('h2', {}, old ? 'Edit gallery' : 'New gallery'), make('div.row', {}, input, colors), marks, make('div.row', {}, make('span.grow'), make('button.button', { onclick: done }, 'Cancel'), make('button.button.main', { onclick: save }, old ? 'Save Gallery' : 'Add Gallery')))
}

let quiet
function says(text, action) {
  clearTimeout(quiet)
  $('#says').classList.toggle('on', Boolean(text))
  if (!text) return
  $('#says').replaceChildren(text, ...action ? [make('button.button', { onclick: action[1] }, action[0])] : [])
  quiet = setTimeout(() => $('#says').classList.remove('on'), action ? 6000 : 2600)
}
wall.says = says

// Dragging in and out --------------------------------------------------------------

let dragged = null, inside = 0
function startDrag(event, clip) {
  if (clip.kind === 'image' || clip.kind === 'file') { event.preventDefault(); dragged = clip; ask('dragging', true); ask('drag', clip.id); setTimeout(endDrag, 1200); return }
  dragged = clip
  ask('dragging', true)
  event.dataTransfer.effectAllowed = 'copy'
  event.dataTransfer.setData('text/plain', clip.isSecret ? '' : clip.text ?? clip.color)
  if (clip.kind === 'link') event.dataTransfer.setData('text/uri-list', clip.text)
  if (clip.long > 700) event.dataTransfer.setData('text/plain', fullText.get(clip.id) ?? clip.text)
}
function endDrag() { dragged = null; ask('dragging', false); busy() }
// A drag can't wait for an answer, so long clips are fetched as soon as they are touched.
const fullText = new Map()
stageEl.addEventListener('pointerdown', event => {
  const clip = page.clips[stage.cards.indexOf(event.target.closest('.card'))]
  if (clip?.long > 700 && !fullText.has(clip.id)) ask('whole', clip.id).then(text => fullText.set(clip.id, text))
})

addEventListener('dragenter', event => { event.preventDefault(); if (dragged) return; inside++; $('#drop').hidden = false; ask('busy', true) })
addEventListener('dragleave', () => { if (!dragged && --inside <= 0) { inside = 0; $('#drop').hidden = true; busy() } })
addEventListener('dragover', event => { event.preventDefault(); event.dataTransfer.dropEffect = 'copy' })
addEventListener('drop', async event => {
  event.preventDefault()
  inside = 0
  $('#drop').hidden = true
  if (dragged) return
  const files = [...event.dataTransfer.files].map(file => window.pasta.pathOf(file)).filter(Boolean), text = event.dataTransfer.getData('text/uri-list') || event.dataTransfer.getData('text/plain')
  const id = files.length ? await ask('addFiles', files) : text ? await ask('addText', text) : null
  busy()
  if (!id) return says(state.settings.paused ? 'Saving is paused.' : 'That can’t be saved.')
  await openGallery('all')
  if (look().bursts) bang(stage.cards[stage.index] ?? root)
})

// Pointer and keys ------------------------------------------------------------------

// The middle card can be dragged out. Dragging any other card moves the row.
grab(stageEl, stage, { canDragOut: event => Boolean(event.target.closest('.card.on, .tools')), onPress: at => use(at) })
stageEl.addEventListener('click', event => { const el = event.target.closest('.card.on'); if (el && !event.target.closest('.tools')) use(stage.index) })
$('#strip').addEventListener('wheel', event => { event.preventDefault(); $('#strip').scrollLeft += event.deltaY || event.deltaX }, { passive: false })

search.addEventListener('input', () => { busy(); gallery === 'color' ? wall.find(search.value) : load() })
$('#studio').onclick = () => ask('openStudio', gallery === 'color' ? 'colors' : 'clips')
$('#new').onclick = event => {
  openMenu([['New Clip…', newNote, { sticker: 'note', key: 'Ctrl+N' }], ['New Gallery…', () => editGallery(), { sticker: 'folder' }], ['Mix a Color…', async () => { await openGallery('color'); wall.mix() }, { sticker: 'brush' }], ['Color from the Screen', () => ask('pickColor'), { sticker: 'dropper', key: label(state.settings.keys.pickColor, state.system) }]], event.currentTarget, { onClose: busy })
  busy()
}
$('#more').onclick = event => {
  const { paused } = state.settings
  openMenu([[paused ? 'Save Copies Again' : 'Pause Saving', () => { ask('set', { paused: !paused }); says(paused ? 'Saving what you copy again.' : 'Paused. Nothing you copy is saved.') }, { sticker: paused ? 'eye' : 'lock' }], ['Change the Look…', () => ask('openStudio', 'look'), { sticker: 'brush' }], ['Shortcuts…', () => ask('openStudio', 'keys'), { sticker: 'keyboard' }], ['Settings…', () => ask('openStudio', 'general'), { sticker: 'gear' }], null, ['Quit Pastability', () => ask('quit'), { sticker: 'ghost' }]], event.currentTarget, { onClose: busy })
  busy()
}

addEventListener('keydown', event => {
  if (isMenuOpen()) return
  const { key, ctrlKey, shiftKey, altKey } = event, isTyping = event.target.matches('input, textarea'), inForm = !form.hidden
  const act = run => { event.preventDefault(); run() }
  if (key === 'Escape') return act(() => inForm ? done() : gallery === 'color' && wall.back() ? null : search.value ? (search.value = '', busy(), load(), wall.find('')) : ask('closeShelf'))
  if (inForm) return
  if (ctrlKey && key.toLowerCase() === 'f') return act(() => search.focus())
  if (ctrlKey && key.toLowerCase() === 'n') return act(newNote)
  if (ctrlKey && key === ',') return act(() => ask('openStudio', 'general'))
  if (ctrlKey && key === 'Tab') return act(() => { const all = state.strip.map(each => each.key), at = all.indexOf(gallery); openGallery(all[(at + (shiftKey ? -1 : 1) + all.length) % all.length]) })
  if (gallery === 'color' && (wall.isMixing || wall.key(event, isTyping))) return wall.isMixing || event.preventDefault()
  if (key === 'Enter' && gallery !== 'color' && !event.target.closest('button')) return act(() => use(stage.index, { plain: shiftKey }))
  if (isTyping && !['ArrowLeft', 'ArrowRight'].includes(key)) return
  if (isTyping && search.value) return
  if (ctrlKey && key.toLowerCase() === 'c') return act(() => use(stage.index, { stay: true }))
  if (ctrlKey && key.toLowerCase() === 'z') return act(() => ask('restore'))
  const to = gallery === 'color' ? undefined : { ArrowLeft: stage.index - 1, ArrowRight: stage.index + 1, Home: 0, End: page.clips.length - 1, PageUp: stage.index - 5, PageDown: stage.index + 5 }[key]
  if (to !== undefined) return act(() => stage.go(to))
  const isWall = gallery === 'color'
  if (key === 'Delete' && !isWall) return act(() => forget())
  if (key === ' ' && !isWall && !event.target.closest('button')) return act(() => readAll())
  if (ctrlKey || altKey || isTyping || (key === ' ' && isWall)) return
  if (key.toLowerCase() === 'p' && !isWall) return act(() => active() && ask('pin', active().id))
  if (/^[1-9]$/.test(key) && !isWall) return act(() => { const at = page.clips.findIndex(clip => clip.number === Number(key)); if (at >= 0) use(at) })
  // Just start typing to search.
  if (key.length === 1) { search.focus(); search.value += key; event.preventDefault(); search.dispatchEvent(new Event('input')) }
})

ask('state').then(message => { if (!state) learn(message) })
