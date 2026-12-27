// Runs the real app in Electron with a clipboard, a screen, shortcuts and a folder of its own.
// Nothing here reads or changes your clipboard, your clips or your settings, and no window is shown.
import { app, nativeImage } from 'electron'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

app.dock?.hide()
// Pictures of a window nobody sees leave out what the graphics card drew. SHOWN=1 puts real windows on your screen instead.
const isShown = process.env.SHOWN === '1'
if (!isShown) app.disableHardwareAcceleration()
app.setActivationPolicy?.('prohibited')

export class Item {
  constructor(types) { this.all = types; this.types = Object.keys(types) }
  async getType(type) {
    const value = this.all[type]
    if (value === undefined) throw new Error('Nothing of type ' + type)
    return value instanceof Blob ? value : new Blob([value], { type })
  }
}
/** Runs a check script. Electron only gets ready once the first file has loaded, so nothing may wait at its top. */
export function run(script, limit = 50000) {
  const stop = code => { globalThis.pastabilityTest?.clean(); app.exit(code) }
  setTimeout(() => { console.log('Took too long.', globalThis.pastabilityTest?.errors ?? ''); stop(1) }, limit)
  script().then(code => stop(code ?? 0), error => { console.log(error, globalThis.pastabilityTest?.errors ?? ''); stop(1) })
}
export const wait = time => new Promise(done => setTimeout(done, time))

export async function launch({ system = 'win32', saved = {}, canPaste = true, taken = [], keepsFolder } = {}) {
  const folder = keepsFolder ?? mkdtempSync(join(tmpdir(), 'pastability-test-'))
  mkdirSync(join(folder, 'vault'), { recursive: true })
  for (const [name, value] of Object.entries(saved)) writeFileSync(join(folder, 'vault', name + '.json'), JSON.stringify(value))
  const board = { count: 1, item: null }, bound = new Map()
  const test = globalThis.pastabilityTest = {
    system, folder, board, bound, isShown, ClipboardItem: Item, told: [], errors: [], pastes: [], front: { name: 'notes', path: null, process: 4242 }, platform: 'none',
    clipboard: { read: async () => board.item ? [board.item] : [], write: async ([item]) => { board.item = item; board.count++ } },
    calls: { count: () => board.count, front: () => 77, app: () => test.front, paste: canPaste ? async window => { test.pastes.push([window, board.item.all]); return true } : null, keyboard: () => null },
    bind: (keys, run) => { if (taken.includes(keys)) return false; bound.set(keys, run); return true },
    screens: displays => displays.map(display => ({ display_id: String(display.id), thumbnail: test.screen })),
    /** Someone copies something in another app. */
    copy: async types => { board.item = new Item(types); board.count++; await test.check() },
    clean: () => rmSync(folder, { recursive: true, force: true })
  }
  await import(process.env.APP ?? '../main.js') // APP checks a packaged copy instead
  await app.whenReady()
  while (!test.windows?.shelf || !test.windows.tab) await wait(20)
  await Promise.all([ready(test.windows.shelf), ready(test.windows.tab)])
  return test
}

const pages = new WeakSet()
/** Waits for a page, and collects everything that goes wrong in it. */
export async function ready(window) {
  const { webContents } = window
  if (!pages.has(webContents)) {
    pages.add(webContents)
    webContents.on('console-message', event => { if (['error', 'warning'].includes(event.level)) globalThis.pastabilityTest.errors.push(`${window.page}: ${event.message} (${event.sourceId}:${event.lineNumber})`) })
    webContents.on('render-process-gone', (_, details) => globalThis.pastabilityTest.errors.push(`${window.page} stopped: ${details.reason}`))
  }
  if (webContents.isLoading()) await new Promise(done => webContents.once('did-finish-load', done))
  await wait(120)
  return window
}
/** Runs code in a page. One expression gives back its value; anything longer needs its own `return`. */
export const js = (window, code) => window.webContents.executeJavaScript(`(async () => { ${/;|return |^(for|if|const|let) /.test(code) ? code : 'return ' + code} })()`)
export async function shoot(window, file) {
  window.webContents.invalidate()
  await wait(60)
  const image = await window.webContents.capturePage()
  writeFileSync(file, image.toPNG())
  return image
}
export async function press(window, keyCode, modifiers = []) {
  window.webContents.sendInputEvent({ type: 'keyDown', keyCode, modifiers })
  if (keyCode.length === 1 && !modifiers.includes('control')) window.webContents.sendInputEvent({ type: 'char', keyCode, modifiers })
  window.webContents.sendInputEvent({ type: 'keyUp', keyCode, modifiers })
  await wait(40)
}
export async function click(window, x, y, { button = 'left', count = 1 } = {}) {
  const at = { x: Math.round(x), y: Math.round(y) }
  window.webContents.sendInputEvent({ type: 'mouseMove', ...at })
  for (let i = 1; i <= count; i++) for (const type of ['mouseDown', 'mouseUp']) window.webContents.sendInputEvent({ type, ...at, button, clickCount: i })
  await wait(60)
}
/** The middle of an element. */
export const middle = (window, selector) => js(window, `const box = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return [box.left + box.width / 2, box.top + box.height / 2]`)
export async function clickOn(window, selector, options) { await click(window, ...await middle(window, selector), options) }

/** A made-up screen to drop pins on. */
export function paintedScreen(width, height, paint) {
  const pixels = Buffer.alloc(width * height * 4)
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) { const [r, g, b] = paint(x, y); pixels.set([b, g, r, 255], (y * width + x) * 4) }
  return nativeImage.createFromBitmap(pixels, { width, height })
}
