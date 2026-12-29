// Pastability for Windows and Linux: its windows, the clipboard, shortcuts and the tray.
import { app, BrowserWindow, clipboard as realClipboard, ClipboardItem, desktopCapturer, dialog, globalShortcut, ipcMain, Menu, nativeImage, nativeTheme, protocol, screen, session, shell, Tray } from 'electron'
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, extname, join, normalize, sep } from 'node:path'
import { fileURLToPath } from 'node:url'
import { Store } from './core/store.js'
import { Vault } from './core/vault.js'
import { fromColor, fromFiles, fromText } from './core/clips.js'
import { formats, hexOf, parseHex } from './core/color.js'
import { payload, read } from './core/clipboard.js'
import { accelerator, anyDigit } from './core/keys.js'
import { appTitle, systemCalls } from './core/system.js'
import { describe } from './core/device.js'

const here = dirname(fileURLToPath(import.meta.url))
/** Checks run the whole app on a folder and a clipboard of their own, without showing windows. Never in a released app. */
const test = app.isPackaged ? null : globalThis.pastabilityTest ?? null
const system = test?.system ?? (process.platform === 'linux' ? 'linux' : 'win32')
const isWayland = process.platform === 'linux' && (process.env.XDG_SESSION_TYPE === 'wayland' || Boolean(process.env.WAYLAND_DISPLAY))
const clipboard = test?.clipboard ?? realClipboard
const calls = test?.calls ?? systemCalls()
const { version } = JSON.parse(readFileSync(join(here, 'package.json'), 'utf8'))
const shadow = 44 // Room around the shelf for its shadow and bursts.
const wait = time => new Promise(done => setTimeout(done, time))

let vault, tab, shelf, studio, quiz, tray, computer
let problems = {} // Shortcuts another app already has.
let isQuitting = false

protocol.registerSchemesAsPrivileged([{ scheme: 'pastability', privileges: { standard: true, secure: true, supportFetchAPI: true } }])
app.setName('Pastability')
if (test) app.setPath('userData', test.folder)
if (process.platform === 'win32') app.setAppUserModelId('app.pastability.desktop')
// Pastability never connects to anything, so Chromium's own errands are off too.
for (const name of ['disable-background-networking', 'disable-component-update', 'disable-domain-reliability', 'no-pings']) app.commandLine.appendSwitch(name)
app.enableSandbox()

/** What to do when Pastability is started again, for example `pastability --shelf` from your desktop's own shortcuts. */
function obey(words) {
  const paste = words.map(word => /^--paste=([1-9])$/.exec(word)?.[1]).find(Boolean)
  if (words.includes('--quit')) return app.quit()
  if (words.includes('--studio')) return openStudio()
  if (words.includes('--pick')) return pickColor()
  if (paste) return quickPaste(Number(paste))
  if (!words.includes('--hidden')) toggleShelf('keys')
}

if (isWayland && !test && process.env.DISPLAY && !process.argv.some(word => word.startsWith('--ozone-platform'))) {
  // Wayland doesn't let apps place their own windows. Through X11 the shelf can sit at the top of the screen.
  app.relaunch({ execPath: process.env.APPIMAGE || process.execPath, args: ['--ozone-platform=x11', ...process.argv.slice(1)] })
  app.exit(0)
} else if (!test && !app.requestSingleInstanceLock()) {
  app.exit(0)
} else {
  app.on('second-instance', (_, words) => obey(words))
  app.whenReady().then(start)
}

function start() {
  const store = new Store(join(app.getPath('userData'), 'vault'))
  vault = new Vault(store, system)
  store.onProblem = error => tell({ text: error.code === 'ENOSPC' ? 'Your disk is full, so nothing new is saved.' : 'Saving didn’t work. Trying again.', sticker: 'folder' })
  nativeTheme.themeSource = 'dark'
  Menu.setApplicationMenu(null)
  serveFiles()
  lockDown()
  for (const [name, run] of Object.entries(commands)) handlers.set(name, (_, ...words) => run(...words))
  for (const [name, run] of Object.entries(fromWindow)) handlers.set(name, run)
  ipcMain.handle('ask', (event, name, ...words) => {
    if (!event.senderFrame?.url.startsWith('pastability://app/') || !handlers.has(name)) throw new Error('Not allowed: ' + name)
    return handlers.get(name)(event.sender, ...words)
  })
  vault.listeners.add(parts => {
    if (parts.includes('settings')) { bindKeys(); placeTab(); drawTray() }
    broadcast('changed', { ...state(), parts })
  })
  shelf = makeShelf()
  tab = makeTab()
  drawTray()
  bindKeys()
  watch()
  for (const event of ['display-added', 'display-removed', 'display-metrics-changed']) screen.on(event, () => { placeTab(); if (shelf.isOpen) closeShelf() })
  describe(test?.platform).then(found => { computer = found; broadcast('changed', { ...state(), parts: ['computer'] }) })
  if (!vault.settings.welcomed) openQuiz()
  else if (!test) obey([...process.argv.slice(1), ...(process.argv.some(word => /^--(shelf|studio|pick|paste)/.test(word)) ? [] : ['--hidden'])])
}

app.on('window-all-closed', () => {}) // The tray and the tab keep it running.
app.on('before-quit', () => { isQuitting = true })
app.on('will-quit', () => {
  globalShortcut.unregisterAll()
  vault?.close()
  if (dragFolder) rmSync(dragFolder, { recursive: true, force: true })
})

// Pages ------------------------------------------------------------------

const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.woff2': 'font/woff2' }
const rules = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' pastability: data: blob:; font-src 'self'; connect-src 'self'"

function serveFiles() {
  const answer = (body, type) => new Response(body, { headers: { 'content-type': type + (type.startsWith('text') ? '; charset=utf-8' : ''), 'content-security-policy': rules, 'cache-control': 'no-store' } })
  const missing = () => new Response('Not found', { status: 404 })
  protocol.handle('pastability', request => {
    const url = new URL(request.url), name = decodeURIComponent(url.pathname)
    if (url.host === 'app') {
      const file = normalize(join(here, name))
      const isOpen = ['ui', 'core'].some(folder => file.startsWith(join(here, folder) + sep))
      return isOpen && types[extname(file)] && existsSync(file) ? answer(readFileSync(file), types[extname(file)]) : missing()
    }
    const id = /^\/([\w-]+)\.png$/.exec(name)?.[1]
    if (!id) return missing()
    if (url.host === 'picture') return answer(pictureFor(id, Number(url.searchParams.get('w'))), 'image/png')
    if (url.host === 'icon' && icons.has(id)) return answer(icons.get(id), 'image/png')
    return missing()
  })
}

const small = new Map()
/** A picture, or a smaller copy of it, because a wall of full screenshots would be slow. */
function pictureFor(id, width) {
  const file = vault.store.picture(id)
  if (!existsSync(file)) return Buffer.alloc(0)
  if (!width) return readFileSync(file)
  const key = id + width
  if (!small.has(key)) {
    const image = nativeImage.createFromPath(file)
    small.set(key, image.getSize().width > width ? image.resize({ width, quality: 'better' }).toPNG() : readFileSync(file))
    if (small.size > 120) small.delete(small.keys().next().value)
  }
  return small.get(key)
}

function lockDown() {
  session.defaultSession.setPermissionRequestHandler((_, __, done) => done(false))
  session.defaultSession.setPermissionCheckHandler(() => false)
  session.defaultSession.webRequest.onBeforeRequest(({ url }, done) => done({ cancel: !/^(pastability|data|blob|devtools):/.test(url) }))
  app.on('web-contents-created', (_, contents) => {
    contents.setWindowOpenHandler(() => ({ action: 'deny' }))
    contents.on('will-navigate', event => event.preventDefault())
  })
}

function makeWindow(page, options) {
  const window = new BrowserWindow({
    show: false, backgroundColor: '#0B0A0A', icon: join(here, 'icons', 'icon.png'), ...options,
    webPreferences: { preload: join(here, 'preload.cjs'), contextIsolation: true, sandbox: true, nodeIntegration: false, spellcheck: false, backgroundThrottling: false, offscreen: Boolean(test && !test.isShown), additionalArguments: ['--pastability-system=' + system] }
  })
  window.page = page
  window.loadURL(`pastability://app/ui/${page}.html`)
  return window
}
const floating = { frame: false, transparent: true, backgroundColor: '#00000000', hasShadow: false, resizable: false, maximizable: false, minimizable: false, fullscreenable: false, skipTaskbar: true, alwaysOnTop: true, ...(process.platform !== 'darwin' && { type: 'toolbar' }) }
function float(window) {
  window.setAlwaysOnTop(true, 'screen-saver')
  if (process.platform !== 'win32') window.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true, skipTransformProcessType: true })
}
/** Shows a window, except in checks. */
const reveal = (window, inFront = true) => { if (test && !test.isShown) return; if (inFront) { window.show(); window.focus() } else window.showInactive() }
/** On Linux, a window that can't be resized by hand can't be resized by the app either. */
function setBounds(window, bounds) {
  if (process.platform === 'linux') window.setResizable(true)
  window.setBounds(bounds)
  if (process.platform === 'linux') window.setResizable(false)
}

function broadcast(channel, message) {
  for (const window of BrowserWindow.getAllWindows()) if (!window.isDestroyed()) window.webContents.send(channel, message)
}
function state() {
  const { settings, colors } = vault
  return {
    system, settings, colors, strip: vault.strip(), galleries: vault.strip({ withHidden: true }), count: vault.clips.length, problems, isWayland, computer,
    canPaste: Boolean(calls.paste), knowsApps: system !== 'linux', version, canUndo: Boolean(vault.undo), startsAtLogin: startsAtLogin()
  }
}

// The tab at the top of the screen ------------------------------------------

const tabSizes = { slim: { width: 132, height: 9 }, full: { width: 168, height: 30 }, hidden: { width: 132, height: 9 } }
let news

function makeTab() {
  const window = makeWindow('tab', { ...floating, ...tabSizes.slim, focusable: false })
  float(window)
  window.once('ready-to-show', () => { tab = window; placeTab() })
  // Movies and games fill the whole screen. The tab stays out of the way.
  if (process.platform === 'win32' && !test) setInterval(() => {
    const isFull = calls.isFullScreen?.() ?? false
    if (isFull !== tab.isAway) { tab.isAway = isFull; placeTab() }
  }, 1500).unref()
  return window
}
function placeTab() {
  if (!tab || tab.isDestroyed()) return
  const { look } = vault.settings, area = screen.getPrimaryDisplay().workArea, size = news ? { width: 340, height: 46 } : tabSizes[look.tab]
  setBounds(tab, { ...size, x: along(area, size.width, look.side), y: area.y })
  if ((look.tab === 'hidden' && !news) || tab.isAway) tab.hide()
  else if (!tab.isVisible()) reveal(tab, false)
}
/** Where something of this width starts, at the top left, center or right of a screen. */
const along = (area, width, side) => Math.round(side === 'left' ? area.x + 24 : side === 'right' ? area.x + area.width - width - 24 : area.x + (area.width - width) / 2)

/** A few words under the tab, for a moment. */
function tell(message) {
  clearTimeout(news)
  news = setTimeout(() => { news = null; placeTab() }, message.time ?? 1900)
  test?.told.push(message.text)
  placeTab()
  tab?.webContents.send('news', message)
}

// The shelf --------------------------------------------------------------

function makeShelf() {
  const { look } = vault.settings
  const window = makeWindow('shelf', { ...floating, width: look.shelfWidth + 2 * shadow, height: 320 })
  float(window)
  Object.assign(window, { isOpen: false, tall: 320 })
  window.on('blur', () => { if (window.isOpen && !window.isBusy) closeShelf() })
  window.on('close', event => { if (!isQuitting) { event.preventDefault(); closeShelf() } })
  return window
}
function placeShelf() {
  const { look } = vault.settings
  const display = shelf.reason === 'keys' ? screen.getDisplayNearestPoint(screen.getCursorScreenPoint()) : screen.getPrimaryDisplay()
  const area = display.workArea, width = Math.min(look.shelfWidth + 2 * shadow, area.width)
  // The shelf hangs from the tab, so its middle is where the tab's middle is.
  const middle = along(area, tabSizes.slim.width, look.side) + tabSizes.slim.width / 2
  const x = Math.round(Math.min(Math.max(middle - width / 2, area.x - shadow + 12), area.x + area.width - width + shadow - 12))
  setBounds(shelf, { x, y: area.y, width, height: Math.min(shelf.tall, area.height) })
}

/** `reason` is "pointer", "keys" or "drop". `at` can name a gallery, a color or a form to start with. */
function openShelf(reason, at = {}) {
  clearTimeout(shelf.leaving)
  if (!shelf.isOpen) shelf.front = calls.front()
  Object.assign(shelf, { isOpen: true, reason, isBusy: false })
  placeShelf()
  shelf.webContents.send('open', { ...state(), reason, at, page: vault.page({ gallery: at.gallery ?? 'all' }) })
  reveal(shelf, reason === 'keys')
  if (!test) shelf.moveTop()
  followPointer()
}
function closeShelf({ now = false } = {}) {
  if (!shelf.isOpen) return
  clearTimeout(shelf.leaving)
  Object.assign(shelf, { isOpen: false, leaving: null })
  if (now) return hideShelf()
  shelf.webContents.send('close')
  shelf.hiding = setTimeout(hideShelf, 600) // In case the page never answers.
}
function hideShelf() {
  clearTimeout(shelf.hiding)
  if (!shelf.isOpen) shelf.hide()
}
const toggleShelf = (reason, at) => shelf.isOpen && (!shelf.isBusy || reason === 'keys') ? closeShelf() : openShelf(reason, at)

/** Closes a shelf the pointer opened, once the pointer has been away for a moment. */
function leave() {
  if (shelf.leaving || !shelf.isOpen || shelf.isBusy || shelf.reason === 'keys') return
  shelf.leaving = setTimeout(() => { shelf.leaving = null; if (!shelf.isBusy) closeShelf() }, vault.settings.look.closeDelay * 1000)
}
function stay() { clearTimeout(shelf.leaving); shelf.leaving = null }
function followPointer() {
  clearInterval(shelf.following)
  if (test || isWayland || shelf.reason === 'keys') return
  shelf.following = setInterval(() => {
    if (!shelf.isOpen) return clearInterval(shelf.following)
    const point = screen.getCursorScreenPoint(), { x, y, width, height } = shelf.getBounds()
    if (point.x >= x + shadow - 8 && point.x <= x + width - shadow + 8 && point.y >= y - 2 && point.y <= y + height - shadow + 12) stay()
    else leave()
  }, 120)
}

// Copying and pasting ------------------------------------------------------

let seen = null, last = null, isReading = false, isWriting = false
/** What Pastability itself put on the clipboard. That isn't saved again. */
let ours = { hash: null, at: 0 }

function watch() {
  // What was there before Pastability started stays where it is.
  seen = calls.count?.() ?? null
  if (!calls.count) read(clipboard).then(found => { last = found?.clip.hash ?? null }, () => {})
  setInterval(check, calls.count ? 250 : 800).unref()
}
/** Saves what is new on the clipboard. */
async function check() {
  if (isReading || isWriting) return
  const count = calls.count?.() ?? null
  if (count !== null && count === seen) return
  isReading = true
  try {
    seen = count
    if (vault.settings.paused && count !== null) return
    const source = calls.app(calls.front())
    if (source?.process === process.pid) return
    const found = await read(clipboard), hash = found?.clip.hash ?? null
    if (count === null) {
      // Without a counter, the same thing is found again and again.
      if (hash === last) return
      last = hash
    }
    if (!found || vault.settings.paused || (hash === ours.hash && Date.now() - ours.at < 2000)) return
    save(found, source)
  } catch (error) {
    // Another app is still writing. The next look will find it.
    if (count !== null) seen = null
    test?.errors.push(error)
  } finally { isReading = false }
}
function save({ clip, picture }, source) {
  const name = appTitle(source?.name)
  const saved = vault.add({ ...clip, ...(name && { app: name, icon: iconOf(source) }) }, { picture })
  if (saved && !shelf.isOpen) tab?.webContents.send('saved', { kind: saved.kind, color: saved.color })
  return saved
}

const icons = new Map()
/** Loads the picture of a program, and gives back its name in `pastability://icon/`. */
function iconOf({ name, path }) {
  const id = name.replace(/[^\w-]/g, '_').toLowerCase(), file = join(app.getPath('userData'), 'icons', id + '.png')
  if (icons.has(id)) return id
  if (existsSync(file)) { icons.set(id, readFileSync(file)); return id }
  if (path) app.getFileIcon(path, { size: 'normal' }).then(image => {
    if (image.isEmpty()) return
    mkdirSync(dirname(file), { recursive: true })
    icons.set(id, image.toPNG())
    writeFileSync(file, icons.get(id))
    broadcast('changed', { ...state(), parts: ['clips'] })
  }, () => {})
  return id
}

async function write(types, hash) {
  isWriting = true
  try {
    await clipboard.write([test ? new test.ClipboardItem(types) : new ClipboardItem(types)])
    await wait(20)
    seen = calls.count?.() ?? null
    last = hash
    ours = { hash, at: Date.now() }
  } finally { isWriting = false }
}
/** Puts a clip on the clipboard. */
async function copy(clip, plain) {
  const file = clip.kind === 'image' ? vault.store.picture(clip.id) : null
  const missing = clip.kind === 'file' && clip.files.every(each => !existsSync(each))
  if (missing) return { problem: clip.files.length === 1 ? 'That file isn’t there anymore.' : 'Those files aren’t there anymore.' }
  const types = payload(clip, { plain, picture: file && existsSync(file) ? readFileSync(file) : null })
  if (!types) return { problem: 'That picture isn’t there anymore.' }
  await write(types, clip.hash)
  vault.used(clip.id)
  return {}
}
/** Copies a clip and pastes it into the app you came from. */
async function use(id, { plain = false, stay: stays = false } = {}) {
  const clip = vault.get(id)
  if (!clip) return { problem: 'That clip is gone.' }
  const { problem } = await copy(clip, plain)
  if (problem) return { problem }
  if (stays || !vault.settings.pastes || !calls.paste) {
    if (!stays) setTimeout(() => closeShelf(), 750)
    return { did: 'copied', hint: !stays && !calls.paste }
  }
  setTimeout(async () => {
    closeShelf({ now: true })
    await wait(50)
    if (!await calls.paste(shelf.front)) tell({ text: 'Copied. Press Ctrl+V to paste it.', sticker: 'keyboard' })
  }, 130)
  return { did: 'pasted' }
}
async function quickPaste(number) {
  const clip = vault.recent[number - 1]
  if (!clip) return tell({ text: `There is no clip number ${number} yet.`, sticker: 'box' })
  const { problem } = await copy(clip, false)
  if (problem) return tell({ text: problem, sticker: 'folder' })
  if (!vault.settings.pastes || !calls.paste || !await calls.paste(null)) tell({ text: 'Copied. Press Ctrl+V to paste it.', sticker: 'keyboard' })
}

let dragFolder
/** A file to drag out of the shelf. Pictures get a name people can read. */
function drag(sender, id) {
  const clip = vault.get(id)
  if (!clip) return
  let files = (clip.files ?? []).filter(existsSync), icon = nativeImage.createFromPath(join(here, 'icons', 'drag.png'))
  if (clip.kind === 'image') {
    dragFolder ??= mkdtempSync(join(tmpdir(), 'pastability-'))
    const date = new Date(clip.at), two = number => String(number).padStart(2, '0')
    const file = join(dragFolder, `Pastability ${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())} ${two(date.getHours())}.${two(date.getMinutes())}.${two(date.getSeconds())}.png`)
    copyFileSync(vault.store.picture(id), file)
    files = [file]
    icon = nativeImage.createFromPath(file).resize({ width: 120 })
  }
  if (files.length) sender.startDrag({ file: files[0], files, icon })
}

// Shortcuts ----------------------------------------------------------------

function bindKeys() {
  globalShortcut.unregisterAll()
  if (globalShortcut.isSuspended()) return
  const found = {}
  const bind = (action, combo, run) => {
    let works = false
    try { works = test ? test.bind(accelerator(combo), run) : globalShortcut.register(accelerator(combo), run) } catch {}
    if (!works) found[action] = true
  }
  const { shelf: open, studio: big, pickColor: pin, quickPaste: quick } = vault.settings.keys
  if (open) bind('shelf', open, () => toggleShelf('keys'))
  if (big) bind('studio', big, () => studio?.isFocused() ? studio.close() : openStudio())
  if (pin) bind('pickColor', pin, pickColor)
  if (quick) for (let number = 1; number <= 9; number++) bind('quickPaste', { ...quick, key: String(number) }, () => quickPaste(number))
  // On Wayland, only the desktop itself can hear keys while another app is in front.
  problems = found
}

// Colors -------------------------------------------------------------------

/** Copies a color, the way you chose unless a format is given, and keeps it in the history. */
async function copyColor(hex, format, app = 'Color wall') {
  const color = parseHex(String(hex))
  if (!color) return null
  const words = (formats[format] ?? formats[vault.settings.colorFormat]).write(color), clip = fromColor(hexOf(color), words, { app })
  await write({ 'text/plain': words }, clip.hash)
  if (!vault.add(clip)) vault.copiedOther()
  return words
}

let picking = null
/** Covers every screen with a picture of itself and lets you point at a color. */
async function pickColor() {
  if (picking) return
  picking = { windows: [], front: calls.app(calls.front()) }
  if (studio?.isFocused()) picking.studio = true
  closeShelf({ now: true })
  await wait(120)
  const displays = screen.getAllDisplays()
  try {
    const size = displays.reduce((most, { size: { width, height }, scaleFactor }) => ({ width: Math.max(most.width, Math.round(width * scaleFactor)), height: Math.max(most.height, Math.round(height * scaleFactor)) }), { width: 0, height: 0 })
    const sources = test ? test.screens(displays) : await desktopCapturer.getSources({ types: ['screen'], thumbnailSize: size })
    for (const [place, display] of displays.entries()) {
      const source = sources.find(each => each.display_id === String(display.id)) ?? sources[place]
      if (!source || source.thumbnail.isEmpty()) continue
      const window = makeWindow('pick', { ...floating, ...display.bounds, enableLargerThanScreen: true, cursor: 'none' })
      window.picture = source.thumbnail.toPNG()
      float(window)
      window.once('ready-to-show', () => { setBounds(window, display.bounds); reveal(window) })
      window.on('closed', () => { picking = null })
      picking.windows.push(window)
    }
    if (!picking.windows.length) throw new Error('No picture of the screen')
  } catch {
    picking = null
    tell({ text: 'Your system didn’t let Pastability look at the screen.', sticker: 'eye', time: 3200 })
  }
}
async function picked(color) {
  if (!picking) return
  const { windows, studio: wasStudio, front } = picking
  for (const window of windows) window.destroy()
  picking = null
  if (!color) return
  await copyColor(color.hex, undefined, (front?.process === process.pid ? null : appTitle(front?.name)) ?? 'Your screen')
  if (wasStudio) { openStudio('colors'); studio.webContents.send('picked', color.hex) } else openShelf('keys', { gallery: 'color', color: color.hex })
}

// Bigger windows -------------------------------------------------------------

const bar = system === 'win32' && process.platform === 'win32' ? { titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: '#F6F3EC', height: 44 } } : {}
function openStudio(section) {
  if (!studio || studio.isDestroyed()) {
    studio = makeWindow('studio', { width: 1120, height: 760, minWidth: 860, minHeight: 600, title: 'Pastability', ...bar })
    studio.section = section
    studio.once('ready-to-show', () => reveal(studio))
    studio.on('closed', () => { globalShortcut.setSuspended(false); bindKeys(); studio = null })
  } else {
    if (section) studio.webContents.send('section', section)
    if (studio.isMinimized()) studio.restore()
    reveal(studio)
  }
}
function openQuiz() {
  if (quiz && !quiz.isDestroyed()) return reveal(quiz)
  quiz = makeWindow('quiz', { width: 860, height: 660, resizable: false, maximizable: false, title: 'Welcome to Pastability', ...bar })
  quiz.once('ready-to-show', () => reveal(quiz))
  quiz.on('closed', () => { quiz = null; if (!isQuitting && !vault.settings.welcomed) vault.set({ welcomed: true }) })
}

function drawTray() {
  if (test) return
  tray ??= (() => {
    const icon = nativeImage.createFromPath(join(here, 'icons', process.platform === 'win32' ? 'tray.ico' : 'tray.png'))
    const made = new Tray(icon)
    made.setToolTip('Pastability')
    made.on('click', () => toggleShelf('keys'))
    return made
  })()
  const { settings } = vault
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: 'Open Shelf', click: () => openShelf('keys') },
    { label: 'Studio', click: () => openStudio() },
    { label: 'Copy a Color from the Screen', click: pickColor },
    { type: 'separator' },
    { label: 'Pause Saving', type: 'checkbox', checked: settings.paused, click: () => vault.set({ paused: !vault.settings.paused }) },
    { label: 'Settings', click: () => openStudio('general') },
    { type: 'separator' },
    { label: 'Quit Pastability', click: () => app.quit() }
  ]))
}

// Opening at login ------------------------------------------------------------

const startFile = () => join(process.env.XDG_CONFIG_HOME || join(app.getPath('home'), '.config'), 'autostart', 'pastability.desktop')
const program = () => process.env.PORTABLE_EXECUTABLE_FILE || process.env.APPIMAGE || process.execPath
function startsAtLogin() {
  if (test) return test.startsAtLogin ?? false
  return process.platform === 'linux' ? existsSync(startFile()) : app.getLoginItemSettings({ path: program(), args: ['--hidden'] }).openAtLogin
}
function startAtLogin(isOn) {
  if (test) test.startsAtLogin = isOn
  else if (process.platform !== 'linux') app.setLoginItemSettings({ openAtLogin: isOn, path: program(), args: ['--hidden'] })
  else if (!isOn) rmSync(startFile(), { force: true })
  else {
    mkdirSync(dirname(startFile()), { recursive: true })
    writeFileSync(startFile(), `[Desktop Entry]\nType=Application\nName=Pastability\nExec="${program()}" --hidden\nIcon=pastability\nX-GNOME-Autostart-enabled=true\n`)
  }
  broadcast('changed', { ...state(), parts: ['settings'] })
}

// What pages can ask for ---------------------------------------------------------

const handlers = new Map()
const windowOf = sender => BrowserWindow.fromWebContents(sender)
const commands = {
  state,
  page: request => vault.page(request),
  use, copyText: async text => { const words = String(text).slice(0, 2000); await write({ 'text/plain': words }, fromText(words).hash); vault.copiedOther() },
  reveal: id => vault.get(id)?.text?.slice(0, 700),
  whole: id => vault.get(id)?.text,
  pin: id => vault.pin(id), move: (id, gallery) => vault.move(id, gallery), rename: (id, title) => vault.rename(id, title),
  forget: id => vault.forget([id]), clear: () => vault.clear(), restore: () => vault.restore(),
  addText: text => { if (text.trim()) return vault.add(fromText(text))?.id },
  addFiles: files => { const real = files.filter(file => file && existsSync(file)); if (real.length) return vault.add(fromFiles(real))?.id },
  dragging: isOn => { shelf.isBusy = isOn },
  open: id => {
    const clip = vault.get(id)
    if (clip?.kind === 'link' && /^https?:/i.test(clip.text)) shell.openExternal(clip.text)
    if (clip?.kind === 'file') shell.showItemInFolder(clip.files[0])
  },
  addGallery: gallery => vault.addGallery(gallery), editGallery: (id, changes) => vault.editGallery(id, changes), removeGallery: id => vault.removeGallery(id),
  set: changes => vault.set(changes), setLook: changes => vault.setLook(changes),
  setKeys: (action, combo) => {
    // Whether keys are free only shows by trying them, and that needs shortcuts to be awake for a moment.
    const wasResting = globalShortcut.isSuspended()
    globalShortcut.setSuspended(false)
    const result = vault.setKeys(action, combo)
    globalShortcut.setSuspended(wasResting)
    return { ...result, isTaken: Boolean(problems[action]) }
  },
  /** While you press a new shortcut, the old ones rest, so they reach the window. */
  hearKeys: isOn => { globalShortcut.setSuspended(isOn); if (!isOn) bindKeys() },
  copyColor: (hex, format) => copyColor(hex, format), editColor: (id, changes) => vault.editColor(id, changes), removeColor: id => vault.removeColor(id),
  pickColor, picked,
  finishQuiz: answers => vault.finishQuiz(answers),
  resetLook: () => vault.set({ look: {} }),
  /** The only two pages Pastability ever opens, in your own browser. */
  visit: page => { const url = { site: 'https://pastability-app.vercel.app', code: 'https://github.com/Swight5/Pastability' }[page]; if (url && !test) shell.openExternal(url) },
  startAtLogin,
  // Windows
  openShelf: (reason, at) => { if (!shelf.isOpen) openShelf(reason, at) },
  closeShelf: () => closeShelf(), shelfClosed: hideShelf,
  size: height => { shelf.tall = Math.round(height) + shadow; if (shelf.isOpen) placeShelf() },
  busy: isBusy => { shelf.isBusy = isBusy; if (isBusy) stay() },
  left: leave, entered: stay,
  openStudio: section => { closeShelf(); openStudio(section) },
  openQuiz: () => { closeShelf(); openQuiz() },
  quit: () => app.quit()
}
/** These also need to know which window asks. */
const fromWindow = {
  drag,
  picture: sender => { const picture = windowOf(sender)?.picture; return picture && new Uint8Array(picture) },
  chooseApp: async sender => {
    const { filePaths } = await dialog.showOpenDialog(windowOf(sender), { title: 'Never save from this app', properties: ['openFile'], filters: system === 'win32' ? [{ name: 'Apps', extensions: ['exe'] }] : [] })
    const name = appTitle(filePaths[0]?.split(/[\\/]/).pop().replace(/\.exe$/i, ''))
    if (name && !vault.settings.ignored.includes(name)) vault.set({ ignored: [...vault.settings.ignored, name] })
  },
  section: sender => windowOf(sender)?.section,
  closeWindow: sender => windowOf(sender)?.close()
}

if (test) Object.defineProperties(test, Object.getOwnPropertyDescriptors({
  get vault() { return vault }, get windows() { return { tab, shelf, studio, quiz, pick: picking?.windows[0] } }, get problems() { return problems },
  check, openShelf, closeShelf, toggleShelf, openStudio, openQuiz, pickColor, quickPaste
}))
