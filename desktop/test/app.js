// Drives the real app in Electron and checks what it does. Run with: npm test
// Give a group to run only that one: electron test/app.js shelf
import { app, nativeImage } from 'electron'
import { deepEqual, equal, ok } from 'node:assert/strict'
import { existsSync, mkdtempSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { tmpdir } from 'node:os'
import { fileURLToPath } from 'node:url'
import { click, clickOn, js, launch, paintedScreen, press, ready, run, wait } from './harness.js'

let passed = 0, failed = 0
async function check(name, test) {
  try { await test(); passed++; console.log('PASS', name) } catch (error) { failed++; console.log('FAIL', name, '\n    ', error.message.split('\n').slice(0, 6).join(' ')) }
}
const until = async (test, time = 2500) => { for (const end = Date.now() + time; Date.now() < end; await wait(20)) if (await test()) return true; return false }
const welcomed = { settings: { welcomed: true, galleries: [{ id: 'g1', name: 'Dev', hex: '#E87E24', sticker: 'robot' }] } }
const some = async t => { for (const text of ['one', 'two', 'three', 'https://example.com/journal', '#E87E24']) await t.copy({ 'text/plain': text }) }

const groups = {
  async copying() {
    const t = await launch({ saved: welcomed })
    await check('saves what you copy, newest first', async () => { await some(t); deepEqual(t.vault.clips.map(clip => clip.kind), ['color', 'link', 'text', 'text', 'text']) })
    await check('copying the same thing again moves it to the front', async () => { await t.copy({ 'text/plain': 'one' }); equal(t.vault.clips.length, 5); equal(t.vault.clips[0].text, 'one') })
    await check('knows the app it came from', () => equal(t.vault.clips[0].app, 'Notes'))
    await check('never saves what a password manager marks as private', async () => {
      await t.copy({ 'text/plain': 'hunter2-hunter2', 'electron application/osclipboard;format="ExcludeClipboardContentFromMonitorProcessing"': '1' })
      await t.copy({ 'text/plain': 'hunter3-hunter3', 'electron application/osclipboard;format="x-kde-passwordManagerHint"': 'secret' })
      ok(!t.vault.clips.some(clip => clip.text?.startsWith('hunter')))
    })
    await check('never saves from an app on the list', async () => { t.front = { name: 'keepassxc', process: 5 }; await t.copy({ 'text/plain': 'from the safe' }); t.front = { name: 'notes', process: 4242 }; ok(!t.vault.clips.some(clip => clip.text === 'from the safe')) })
    await check('saves nothing while paused', async () => { t.vault.set({ paused: true }); await t.copy({ 'text/plain': 'quiet' }); t.vault.set({ paused: false }); ok(!t.vault.clips.some(clip => clip.text === 'quiet')) })
    await check('saves pictures as files and files as paths', async () => {
      await t.copy({ 'image/png': new Blob([paintedScreen(30, 20, x => [x * 8, 90, 120]).toPNG()]) })
      const picture = t.vault.clips[0]
      equal(picture.title, '30 × 20'); ok(existsSync(join(t.folder, 'vault', 'images', picture.id + '.png')))
      await t.copy({ 'text/uri-list': 'file://' + join(import.meta.dirname, 'app.js') }); equal(t.vault.clips[0].title, 'app.js')
    })
    await check('only you can read the files', async () => {
      await wait(400)
      equal(statSync(join(t.folder, 'vault', 'clips.json')).mode & 0o77, 0); equal(statSync(join(t.folder, 'vault')).mode & 0o77, 0)
    })
    await check('quick paste puts the third newest in your app', async () => {
      t.bound.get('Alt+Shift+3')(); ok(await until(() => t.pastes.length === 1))
      equal(t.pastes[0][1]['text/plain'], t.vault.recent.find(clip => clip.id === t.vault.onClipboard).text)
      t.bound.get('Alt+Shift+9')(); await wait(80); equal(t.told.at(-1), 'There is no clip number 9 yet.')
    })
    await check('a copy made right after pasting isn’t lost', async () => {
      await t.quickPaste(1); await t.copy({ 'text/plain': 'right after' }); equal(t.vault.clips[0].text, 'right after')
    })
    await check('pasting doesn’t save the clip again', async () => { const count = t.vault.clips.length; await wait(700); equal(t.vault.clips.length, count) })
  },

  async shelf() {
    const t = await launch({ saved: welcomed }); await some(t)
    const { shelf } = t.windows, text = () => js(shelf, "document.querySelector('#stage .card.on .what').textContent"), query = value => js(shelf, `const field = document.querySelector('#search'); field.value = ${JSON.stringify(value)}; field.dispatchEvent(new Event('input')); await new Promise(done => setTimeout(done, 200)); return document.querySelectorAll('#stage .card').length`)
    await check('resting on the tab opens it, and leaving closes it again', async () => {
      await js(t.windows.tab, "dispatchEvent(new MouseEvent('mouseenter'))"); ok(await until(() => shelf.isOpen)); await wait(300); equal(await js(shelf, "document.querySelectorAll('#stage .card').length"), 5)
      await js(shelf, "document.documentElement.dispatchEvent(new MouseEvent('mouseleave'))"); ok(await until(() => !shelf.isOpen)); await wait(300)
    })
    t.bound.get('Alt+Shift+V')(); await wait(600)
    await check('opens with the newest clip in the middle', async () => { equal(shelf.isOpen, true); ok((await text()).startsWith('#E87E24')) })
    await check('arrow keys move along the row', async () => { await press(shelf, 'Right'); await press(shelf, 'Right'); equal(await text(), 'three'); await press(shelf, 'Home'); ok((await text()).startsWith('#E87E24')) })
    await check('the card in the middle is full size, the others smaller', async () => {
      await wait(500)
      const [middle, next] = await js(shelf, "return [...document.querySelectorAll('#stage .card')].slice(0, 2).map(card => card.getBoundingClientRect().width)")
      ok(Math.abs(middle - 190) < 2, 'middle ' + middle); ok(next < 165 && next > 100, 'next ' + next)
    })
    await check('search finds and says when nothing matches', async () => { equal(await query('thr'), 1); equal(await query('zzz'), 0); ok((await js(shelf, "document.querySelector('#nothing').textContent")).includes('Nothing found')); equal(await query(''), 5) })
    await check('P pins, and the pin waits on the left', async () => { await press(shelf, 'End'); await press(shelf, 'p'); await wait(250); equal(t.vault.clips.find(clip => clip.pinned).text, 'one'); equal(await js(shelf, "document.querySelector('#stage .card .what').textContent"), 'one') })
    await check('Delete removes, and Undo brings it back', async () => {
      await press(shelf, 'Home'); await press(shelf, 'Right'); await press(shelf, 'Delete'); await wait(450); equal(t.vault.clips.length, 4)
      await clickOn(shelf, '#says button'); await wait(250); equal(t.vault.clips.length, 5)
    })
    await check('Space reads it all, and the name can change', async () => {
      await js(shelf, "document.querySelector('#stage').focus()"); await press(shelf, 'Space'); await wait(250)
      ok(await js(shelf, "!document.querySelector('#form').hidden")); await js(shelf, "const name = document.querySelector('#form input'); name.value = 'My name'; name.onchange()")
      await wait(150); ok(t.vault.clips.some(clip => clip.title === 'My name')); await press(shelf, 'Escape'); equal(shelf.isOpen, true)
    })
    await check('a new gallery opens and takes a clip', async () => {
      await js(shelf, "document.querySelector('#strip .add').click()"); await wait(150); await js(shelf, "document.querySelector('#form input').value = 'Trips'; [...document.querySelectorAll('#form .button')].at(-1).click()"); await wait(400)
      const trips = t.vault.settings.galleries.find(gallery => gallery.name === 'Trips'); ok(trips); t.vault.move(t.vault.clips[0].id, trips.id); await wait(250)
      equal(await js(shelf, "document.querySelectorAll('#stage .card').length"), 1); await js(shelf, "document.querySelector('[data-key=all]').click()"); await wait(250)
    })
    await check('a click pastes into the app you came from and closes the shelf', async () => {
      await js(shelf, "document.querySelector('#stage').focus()"); await press(shelf, 'Home'); await wait(300); t.pastes.length = 0
      const [x, y] = await js(shelf, "const box = document.querySelector('#stage .card.on').getBoundingClientRect(); return [box.left + 60, box.top + 60]")
      await click(shelf, x, y); ok(await until(() => t.pastes.length === 1), 'nothing pasted'); equal(t.pastes[0][0], 77); ok(await until(() => !shelf.isOpen))
    })
    await check('Shift+Enter pastes without formatting', async () => {
      await t.copy({ 'text/plain': 'Bold words', 'text/html': '<b>Bold words</b>' }); t.openShelf('keys'); await wait(400); t.pastes.length = 0
      await press(shelf, 'Enter', ['shift']); ok(await until(() => t.pastes.length === 1)); deepEqual(Object.keys(t.pastes[0][1]), ['text/plain'])
      t.openShelf('keys'); await wait(400); await press(shelf, 'Enter'); ok(await until(() => t.pastes.length === 2)); equal(t.pastes[1][1]['text/html'], '<b>Bold words</b>')
    })
    await check('Escape closes it', async () => { t.openShelf('keys'); await wait(400); await press(shelf, 'Escape'); ok(await until(() => !shelf.isOpen)) })
    await check('typing starts a search', async () => { t.openShelf('keys'); await wait(400); await press(shelf, 't'); await press(shelf, 'w'); await wait(250); equal(await js(shelf, "document.querySelector('#search').value"), 'tw'); await press(shelf, 'Escape'); await press(shelf, 'Escape') })
    await check('a hidden key stays hidden on the card, and pastes whole', async () => {
      const key = 'OPENAI_API_KEY=sk-proj-abcdefghijklmnopqrstuvwx1234567890'; await t.copy({ 'text/plain': key }); t.openShelf('keys'); await wait(400)
      ok(!(await text()).includes('uvwx1234')); t.pastes.length = 0; await press(shelf, 'Enter'); await until(() => t.pastes.length); equal(t.pastes[0][1]['text/plain'], key)
    })
    await check('text dropped on it is saved', async () => {
      t.openShelf('drop'); await wait(400); await js(shelf, "const data = new DataTransfer(); data.setData('text/plain', 'dropped here'); dispatchEvent(new DragEvent('drop', { dataTransfer: data, bubbles: true, cancelable: true }))"); await wait(300); equal(t.vault.clips[0].text, 'dropped here')
    })
    await check('nothing went wrong in the page', () => deepEqual(t.errors, []))
  },

  async colors() {
    const t = await launch({ saved: welcomed }), { shelf } = t.windows
    t.openShelf('keys', { gallery: 'color' }); await wait(500)
    const find = value => js(shelf, `const field = document.querySelector('#search'); field.value = ${JSON.stringify(value)}; field.dispatchEvent(new Event('input')); await new Promise(done => setTimeout(done, 350)); return document.querySelector('.details').textContent`)
    await check('a serial number finds its color', async () => { const text = await find('PB-0427'); ok(text.includes('PB-0427') && /#[0-9A-F]{6}/.test(text), text) })
    await check('a word finds many, a code finds the closest', async () => { ok((await find('teal')).includes('211 colors match')); ok(/PB-\d{4}/.test(await find('#E87E24'))); ok((await find('qqq')).includes('Nothing matches')) })
    await check('a code shows that exact color, not its neighbor', async () => { const text = await find('#12AB9F'); ok(text.includes('#12AB9F') && text.includes('closest on the wall'), text); const serial = await find('427'); ok(serial.includes('PB-0427') && !serial.includes('closest'), serial) })
    const copied = () => t.board.item.all['text/plain'], place = (x, y) => js(shelf, `const box = document.querySelector('.colors').getBoundingClientRect(); return [box.left + ${x}, box.top + ${y}]`)
    await check('one click copies the code and keeps it as a color', async () => {
      await find(''); await click(shelf, ...await place(330, 90)); await wait(200)
      const serial = await js(shelf, "document.querySelector('.serial').textContent"); ok(/^PB-\d{4}$/.test(serial), serial); ok(/^#[0-9A-F]{6}$/.test(copied()), copied())
      deepEqual([t.vault.clips[0].kind, t.vault.clips[0].color], ['color', copied()])
    })
    await check('a click copies it the way you chose', async () => {
      t.vault.set({ colorFormat: 'rgb' }); await wait(200); await click(shelf, ...await place(200, 60)); await wait(200); ok(/^rgb\(\d+, \d+, \d+\)$/.test(copied()), copied()); equal(t.vault.clips[0].kind, 'color')
      t.vault.set({ colorFormat: 'hex' }); await wait(200)
    })
    await check('Copy for AI explains the exact color', async () => { await clickOn(shelf, '.details .main'); await wait(200); ok(/^#[0-9A-F]{6} \(exactly this color: .*contrast \d+\.\d:1\)$/.test(copied()), copied()); equal(t.vault.clips[0].title, copied().slice(0, 7)) })
    await check('Ctrl+Shift+C does the same', async () => { await js(shelf, "document.querySelector('.colors').focus()"); await press(shelf, 'c', ['control']); await wait(200); ok(/^#[0-9A-F]{6}$/.test(copied()), copied()); await press(shelf, 'C', ['control', 'shift']); await wait(200); ok(copied().includes('exactly this color'), copied()) })
    await check('the serial number itself can be copied', async () => { await clickOn(shelf, '.serial'); await wait(150); ok(/^PB-\d{4}$/.test(copied())) })
    await check('mixing copies the color', async () => {
      await js(shelf, "[...document.querySelectorAll('.wall-bar .button')].find(each => each.textContent.includes('Mix')).click()"); await wait(200)
      await js(shelf, "const code = document.querySelector('.code'); code.value = '#12ab9f'; code.oninput(); document.querySelector('.mix-right').requestSubmit()"); await wait(300)
      equal(copied(), '#12AB9F'); equal(await js(shelf, "document.querySelector('.mixer').hidden"), true)
    })
    await check('nothing was pinned along the way', () => equal(t.vault.colors.pins.length, 0))
    await check('colors saved with an older version are still there and can be changed', async () => {
      equal(await js(shelf, "document.querySelector('.wall-bar').textContent.includes('Saved')"), false)
      t.vault.addColor({ hex: '#0A8F86', name: 'Harbour', origin: 'screen' }); await wait(250)
      await js(shelf, "[...document.querySelectorAll('.wall-bar button')].find(each => each.textContent.startsWith('Saved')).click()"); await wait(200)
      await js(shelf, "document.querySelector('.swatch-card').click()"); await wait(200); equal(copied(), '#0A8F86')
      await js(shelf, "document.querySelector('.swatch-card').dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: 200, clientY: 200 })); [...document.querySelectorAll('.menu button')].find(each => each.textContent.includes('Change')).click()"); await wait(200)
      await js(shelf, "document.querySelector('.names input').value = 'Lagoon'; document.querySelector('.names input').oninput(); document.querySelector('.mix-right').requestSubmit()"); await wait(300)
      deepEqual([t.vault.colors.pins[0].hex, t.vault.colors.pins[0].name], ['#0A8F86', 'Lagoon'])
    })
    await check('a deleted one can come back, and its number is never used again', async () => {
      const [pin] = t.vault.colors.pins; t.vault.removeColor(pin.id); const next = t.vault.addColor({ hex: '#000000' }); equal(next.serial, 'MY-0002'); t.vault.removeColor(next.id); t.vault.restore(); ok(t.vault.colors.pins.some(each => each.id === next.id))
      t.vault.removeColor(next.id); await wait(250); ok(!(await js(shelf, "document.querySelector('.wall-bar').textContent")).includes('Saved'))
    })
    await check('coming closer shows the numbers, and 0 shows everything again', async () => {
      await js(shelf, "document.querySelector('.choice button').click()"); const zoom = () => js(shelf, "document.querySelector('.icon[title=\"Further away\"]').disabled")
      equal(await zoom(), true); await js(shelf, "document.querySelector('.icon[title=Closer]').click()"); await wait(400); equal(await zoom(), false)
      await js(shelf, "document.querySelector('.colors').focus()"); await press(shelf, '0', ['control']); await wait(400); equal(await zoom(), true)
    })
    await check('a color from the screen is copied exactly', async () => {
      t.screen = paintedScreen(1512, 982, (x, y) => [x < 756 ? 46 : 200, y < 491 ? 196 : 30, 122])
      t.pickColor(); ok(await until(() => t.windows.pick)); const { pick } = t.windows; await ready(pick); await wait(300)
      const { width, height } = pick.getContentBounds(); await click(pick, width * 0.25, height * 0.75); ok(await until(() => !t.windows.pick, 3000))
      await wait(400); equal(copied(), '#2E1E7A'); equal(t.vault.colors.pins.length, 0); deepEqual([t.vault.clips[0].kind, t.vault.clips[0].color], ['color', '#2E1E7A'])
      ok((await js(shelf, "document.querySelector('.details').textContent")).includes('#2E1E7A'))
    })
    await check('nothing went wrong in the page', () => deepEqual(t.errors, []))
  },

  async studio() {
    const t = await launch({ saved: welcomed, taken: ['Ctrl+Alt+K'] }); await some(t)
    t.openStudio('clips'); await until(() => t.windows.studio); const { studio, shelf } = t.windows; await ready(studio); await wait(300)
    const go = async place => { studio.webContents.send('section', place); await wait(300) }
    await check('shows every clip, and a click copies it', async () => { equal(await js(studio, "document.querySelectorAll('#grid .card').length"), 5); await clickOn(studio, '#grid .card:nth-child(3)'); await wait(150); equal(t.board.item.all['text/plain'], 'three') })
    await go('look')
    await check('a slider changes the shelf right away', async () => {
      await js(studio, "const wide = document.querySelector('.slider[aria-label=\"Card width\"]'); wide.value = 230; wide.oninput()"); await wait(250); equal(t.vault.settings.look.cardWidth, 230)
      t.openShelf('keys'); await wait(500); ok(Math.abs(await js(shelf, "document.querySelector('#stage .card.on').getBoundingClientRect().width") - 230) < 2); t.closeShelf({ now: true })
    })
    await check('an ink set changes colors and leaves sizes alone', async () => { await js(studio, "document.querySelectorAll('.sets button')[1].click()"); await wait(250); equal(t.vault.settings.look.accent, '#FF6FA5'); equal(t.vault.settings.look.cardWidth, 230); equal(await js(studio, "getComputedStyle(document.documentElement).getPropertyValue('--accent')"), '#FF6FA5') })
    await check('an ink too dark to read is made lighter', async () => { await js(studio, "const well = document.querySelector('input[aria-label=Highlights]'); well.value = '#100500'; well.oninput()"); await wait(200); ok(t.vault.settings.look.accent !== '#100500') })
    await check('galleries can move, hide and change their sticker', async () => {
      await js(studio, "document.querySelectorAll('.order > div')[3].querySelector('.icon').click()"); await wait(200); equal(t.vault.strip()[2].key, 'link')
      await js(studio, "document.querySelectorAll('.order > div')[1].querySelector('.toggle').click()"); await wait(200); ok(!t.vault.strip().some(each => each.key === 'pinned'))
      await js(studio, "document.querySelectorAll('.order > div')[0].querySelector('.pick').click(); document.querySelector('.sticker-menu [title=ghost]').click()"); await wait(200); equal(t.vault.strip()[0].sticker, 'ghost')
    })
    await check('the size limits hold whatever a page asks for', async () => { await js(studio, "await pasta.ask('setLook', { cardWidth: 9000, accent: 'red', order: 7 })"); equal(t.vault.settings.look.cardWidth, 240); ok(/^#/.test(t.vault.settings.look.accent)) })
    await check('Back to How It Came resets the look', async () => { await js(studio, "[...document.querySelectorAll('.actions .button')].find(each => each.textContent.startsWith('Back')).click()"); await wait(250); equal(t.vault.settings.look.cardWidth, 190); equal(t.vault.strip()[0].sticker, 'stack') })
    await go('keys')
    const record = async (row, key, modifiers) => { await js(studio, `document.querySelectorAll('.key-row')[${row}].click()`); await wait(120); await press(studio, key, modifiers); await wait(300); return js(studio, "document.querySelector('.bubble b').textContent") }
    await check('draws a full keyboard with the shortcuts marked', async () => { ok(await js(studio, "document.querySelectorAll('.cap').length") > 90); equal(await js(studio, "document.querySelectorAll('.cap.mark').length"), 12) })
    await check('pressing keys sets a shortcut that works at once', async () => { const text = await record(0, 'J', ['control', 'alt']); equal(t.vault.settings.keys.shelf.key, 'J', text); ok(t.bound.has('Ctrl+Alt+J')) })
    await check('explains why some keys can’t be used', async () => { ok((await record(0, 'C', ['control'])).includes('Copy in nearly every app')); await press(studio, 'Escape'); equal(t.vault.settings.keys.shelf.key, 'J') })
    await check('says when another app already has the keys', async () => { ok((await record(1, 'K', ['control', 'alt'])).includes('Another app already uses these keys')) })
    await check('resets all shortcuts', async () => { await js(studio, "[...document.querySelectorAll('.key-notes .link')].at(-1).click()"); await wait(200); equal(t.vault.settings.keys.shelf.key, 'V') })
    await go('general')
    await check('a switch keeps the focus when it is used', async () => { await js(studio, "const pause = document.querySelector('.toggle[aria-label=\"Pause saving\"]'); pause.focus(); pause.click()"); await wait(200); equal(t.vault.settings.paused, true); equal(await js(studio, "document.activeElement.getAttribute('aria-label')"), 'Pause saving'); t.vault.set({ paused: false }); await wait(100); equal(await js(studio, "document.activeElement.getAttribute('aria-checked')"), 'false') })
    await check('open at login and pasting can be switched', async () => { await js(studio, "document.querySelector('.toggle[aria-label=\"Open at login\"]').click(); document.querySelector('.toggle[aria-label=\"Paste into the app\"]').click()"); await wait(200); equal(t.startsAtLogin, true); equal(t.vault.settings.pastes, false) })
    await go('privacy')
    await check('a half-typed app name stays while something else changes', async () => {
      await js(studio, "document.querySelector('[aria-label=\"App name\"]').value = 'Secret Ap'"); await t.copy({ 'text/plain': 'one' }); await wait(200); equal(await js(studio, "document.querySelector('[aria-label=\"App name\"]').value"), 'Secret Ap')
      await js(studio, "const name = document.querySelector('[aria-label=\"App name\"]'); name.value = 'Secret App'; name.focus(); name.nextElementSibling.firstChild.click()"); await wait(200); ok(t.vault.settings.ignored.includes('Secret App')); equal(await js(studio, "document.querySelector('[aria-label=\"App name\"]').value"), '')
    })
    await check('clearing keeps pins and can be undone', async () => { t.vault.pin(t.vault.clips[0].id); await js(studio, "document.querySelector('.button.warn').click()"); await wait(200); equal(t.vault.clips.length, 1); await clickOn(studio, '#says button'); await wait(200); equal(t.vault.clips.length, 5) })
    await check('nothing went wrong in the page', () => deepEqual(t.errors, []))
  },

  async quiz() {
    const t = await launch(); ok(await until(() => t.windows.quiz)); const { quiz } = t.windows; await ready(quiz); await wait(300)
    const next = async () => { await js(quiz, "document.querySelector('#next').click()"); await wait(250) }, title = () => js(quiz, "document.querySelector('h1').textContent")
    await check('opens by itself the first time', async () => equal(await title(), 'Copy now, paste whenever'))
    await next(); await js(quiz, "[...document.querySelectorAll('.tile')][2].click()"); await js(quiz, "[...document.querySelectorAll('.tile')][1].click()"); await next()
    await check('guesses the order from what you do, and dragging changes it', async () => {
      const order = () => js(quiz, "return [...document.querySelectorAll('.hand button')].map(card => [card.querySelector('small').textContent, card.textContent.replace(/^\\d/, '')]).sort().map(([, name]) => name)")
      equal((await order())[0], 'Colors'); await js(quiz, "const card = [...document.querySelectorAll('.hand button')].find(each => each.textContent.includes('Links')); for (let i = 0; i < 5; i++) card.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft' }))"); equal((await order())[0], 'Links')
    })
    await next(); await js(quiz, "for (const name of ['Pink', 'Green', 'Cherry']) document.querySelector(`[title=${name}]`).click()"); await next(); await js(quiz, "document.querySelector('[data-value=loud]').click()"); await next(); await js(quiz, "document.querySelector('[data-value=keys]').click()"); await next(); await wait(300)
    await check('the answers arrange the shelf', () => {
      const { look, opensOnHover, galleries, welcomed } = t.vault.settings
      deepEqual([look.accent, look.copy, look.dash], ['#FF6FA5', '#2EC47A', '#E5383B']); equal(look.lean, 4); equal(opensOnHover, false); equal(welcomed, true)
      deepEqual(galleries.map(gallery => gallery.name), ['Inspiration', 'Dev']); deepEqual(t.vault.strip().slice(0, 2).map(each => each.key), ['all', 'link'])
    })
    await check('Back takes the changes along', async () => { await js(quiz, "document.querySelector('#back').click()"); await wait(300); equal(t.vault.settings.look.accent, '#E87E24'); equal(t.vault.settings.galleries.length, 0); await next(); await wait(200); equal(t.vault.settings.look.accent, '#FF6FA5') })
    await next()
    await check('the last page notices that you copied something', async () => { equal(await title(), 'Try it out'); await t.copy({ 'text/plain': 'hello' }); await wait(200); ok(await js(quiz, "document.querySelector('.todo > div').classList.contains('yes')")) })
    await next(); await check('and closes', async () => ok(await until(() => !t.windows.quiz)))
    await check('nothing went wrong in the page', () => deepEqual(t.errors, []))
  },

  async safety() {
    const t = await launch({ system: 'linux', canPaste: false, saved: { ...welcomed, clips: 'not a list' } }), { shelf } = t.windows, loads = url => js(shelf, `return fetch(${JSON.stringify(url)}).then(answer => answer.status, () => 'blocked')`)
    await check('starts with a damaged file, and copies still work', async () => { await t.copy({ 'text/plain': 'still here' }); equal(t.vault.clips.length, 1) })
    await check('pages can read the interface and nothing else', async () => {
      equal(await loads('pastability://app/ui/base.css'), 200); equal(await loads('pastability://app/main.js'), 404); equal(await loads('pastability://app/ui/..%2Fmain.js'), 404); equal(await loads('pastability://app/core/%2e%2e/package.json'), 404); equal(await loads('pastability://picture/..%2F..%2Fclips.png'), 'blocked')
    })
    await check('nothing can reach the internet', async () => { equal(await loads('https://example.com/'), 'blocked'); equal(await js(shelf, "return new Promise(done => { const image = new Image(); image.onload = () => done('loaded'); image.onerror = () => done('blocked'); image.src = 'https://example.com/a.png' })"), 'blocked') })
    await check('pages can’t open windows, move away or ask for made-up commands', async () => {
      equal(await js(shelf, "return String(window.open('https://example.com'))"), 'null'); await js(shelf, "location.href = 'https://example.com'"); await wait(200); ok(shelf.webContents.getURL().startsWith('pastability://app/ui/shelf.html'))
      ok((await js(shelf, "return pasta.ask('eval', '1').then(() => 'done', error => error.message)")).includes('Not allowed'))
      equal(await js(shelf, "typeof require + typeof process"), 'undefinedundefined')
    })
    await check('a script in a clip is only text', async () => { await t.copy({ 'text/plain': '<img src=x onerror="window.bad = 1"><script>window.bad = 1</script> hello' }); t.openShelf('keys'); await wait(500); equal(await js(shelf, 'String(window.bad)'), 'undefined'); ok((await js(shelf, "document.querySelector('#stage .card.on .what').textContent")).includes('<img src=x')) })
    await check('without the right to paste, it says what to do', async () => { t.pastes.length = 0; await press(shelf, 'Enter'); await wait(200); ok((await js(shelf, "document.querySelector('#says').textContent")).includes('press Ctrl+V')); ok(await until(() => !shelf.isOpen)); equal(t.pastes.length, 0) })
    await check('a missing file says so', async () => {
      const folder = mkdtempSync(join(tmpdir(), 'pastability-gone-')); await t.copy({ 'text/uri-list': 'file://' + join(folder, 'gone.txt') }); t.openShelf('keys'); await wait(400); await press(shelf, 'Enter'); await wait(200); ok((await js(shelf, "document.querySelector('#says').textContent")).includes('isn’t there anymore'))
    })
    await check('the pictures it needs are there', () => { const home = process.env.APP ? dirname(fileURLToPath(process.env.APP)) : join(import.meta.dirname, '..'); for (const name of ['icon', 'drag', 'tray']) ok(!nativeImage.createFromPath(join(home, 'icons', name + '.png')).isEmpty(), name); for (const name of ['icon', 'tray']) ok(existsSync(join(home, 'icons', name + '.ico')), name) })
    await check('says plainly what Linux can’t tell it', async () => { t.openStudio('privacy'); await ready(t.windows.studio); await wait(300); const text = await js(t.windows.studio, "document.querySelector('#privacy').textContent"); ok(text.includes('Linux doesn’t say which app') && !text.includes('Choose App')) })
    await check('everything is saved when it quits', () => { t.vault.close(); const saved = JSON.parse(readFileSync(join(t.folder, 'vault', 'clips.json'))); equal(saved.length, t.vault.clips.length) })
  }
}

const [only] = process.argv.slice(2).filter(word => word in groups)
if (only) run(async () => { await groups[only](); console.log(`${only}: ${passed} passed, ${failed} failed`); return failed ? 1 : 0 })
else {
  // Each group gets an app of its own, all at the same time.
  const { spawn } = await import('node:child_process')
  Promise.all(Object.keys(groups).map(group => new Promise(done => {
    let text = ''
    const each = spawn(process.execPath, [import.meta.filename, group], { stdio: ['ignore', 'pipe', 'ignore'] })
    each.stdout.on('data', part => { text += part })
    each.on('close', code => { console.log(text.trim()); done(code) })
  }))).then(codes => app.exit(codes.some(Boolean) ? 1 : 0))
}
