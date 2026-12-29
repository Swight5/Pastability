import { test } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { Store } from '../core/store.js'
import { Vault } from '../core/vault.js'
import { fromFiles, fromText } from '../core/clips.js'
import { computerName, fromLinux, fromWindows, linuxKeyboards } from '../core/device.js'
import { appTitle, systemCalls } from '../core/system.js'
import { payload, read } from '../core/clipboard.js'

const folders = [], vaults = []
function open(folder = mkdtempSync(join(tmpdir(), 'pastability-'))) {
  folders.push(folder)
  const store = new Store(folder), vault = new Vault(store, 'win32')
  vaults.push(vault)
  return { folder, store, vault, again: () => { vault.close(); return open(folder) } }
}
test.after(() => { for (const vault of vaults) vault.close(); for (const folder of new Set(folders)) rmSync(folder, { recursive: true, force: true }) })
const image = (hash, more) => ({ kind: 'image', title: '2 × 2', width: 2, height: 2, hash: 'image:' + hash, ...more })

test('clips, settings and colors are still there after a restart', () => {
  let { vault, folder, again } = open()
  vault.add(fromText('Kitchen door', { app: 'Notes' }))
  const id = vault.add(image('a'), { picture: Buffer.from('png') }).id
  vault.pin(id)
  vault.set({ limit: 500, hidesSecrets: false, colorFormat: 'agent' })
  vault.setLook({ shelfWidth: 820 })
  vault.setKeys('shelf', { key: 'K', ctrl: true, shift: true })
  vault.addColor({ hex: 'e87e24', name: 'Fold', origin: 'screen' })
  ;({ vault } = again())
  assert.deepEqual(vault.clips.map(clip => [clip.title, clip.pinned]), [['2 × 2', true], ['Kitchen door', false]])
  assert.deepEqual([vault.settings.limit, vault.settings.hidesSecrets, vault.settings.look.shelfWidth, vault.settings.keys.shelf.key, vault.settings.colorFormat], [500, false, 820, 'K', 'agent'])
  vault.set({ colorFormat: 'cmyk' })
  assert.equal(vault.settings.colorFormat, 'hex')
  assert.deepEqual([vault.colors.pins[0].hex, vault.colors.next], ['#E87E24', 2])
  assert.equal(readFileSync(join(folder, 'images', id + '.png'), 'utf8'), 'png')
  if (process.platform !== 'win32') assert.equal(statSync(join(folder, 'clips.json')).mode & 0o077, 0, 'only you can read the file')
})

test('a damaged file is set aside, not saved over', () => {
  const { folder, again } = open()
  writeFileSync(join(folder, 'clips.json'), '[{"id": ')
  const { vault } = again()
  assert.deepEqual(vault.clips, [])
  assert.ok(readdirSync(folder).some(name => /^clips\.damaged-\d+\.json$/.test(name)))
  writeFileSync(join(folder, 'settings.json'), '"nonsense"'); writeFileSync(join(folder, 'colors.json'), '7'); writeFileSync(join(folder, 'clips.json'), '{"a":1}')
  assert.doesNotThrow(() => open(folder))
})

test('a save that fails is reported and tried again', () => {
  const { vault, store, folder } = open(), problems = []
  store.onProblem = error => problems.push(error.code)
  vault.add(fromText('keep me'))
  rmSync(folder, { recursive: true })
  store.write('clips')
  assert.deepEqual([problems, store.waiting.has('clips')], [['ENOENT'], true])
  mkdirSync(folder)
  store.write('clips')
  assert.equal(store.problem, null)
  assert.match(readFileSync(join(folder, 'clips.json'), 'utf8'), /keep me/)
})

test('deleting can be undone, and pictures go only when it can’t', () => {
  const { vault, folder } = open(), has = id => existsSync(join(folder, 'images', id + '.png'))
  const one = vault.add(image('1'), { picture: Buffer.from('1') }).id, two = vault.add(fromText('two')).id
  vault.pin(two)
  assert.equal(vault.clear(), 1)
  assert.deepEqual([vault.clips.length, has(one)], [1, true])
  vault.add(fromText('three'))
  assert.equal(vault.restore(), true)
  assert.deepEqual(vault.clips.map(clip => clip.title), ['three', 'two', '2 × 2'])
  vault.forget([one]); vault.forget([two])
  assert.equal(has(one), false)
  assert.equal(vault.restore(), true)
  assert.deepEqual(vault.clips.map(clip => clip.title), ['three', 'two'])
  assert.equal(vault.restore(), false)
  const pin = vault.addColor({ hex: '#2473D8', name: 'Sheet' })
  vault.removeColor(pin.id); vault.restore()
  assert.equal(vault.colors.pins[0].name, 'Sheet')
})

test('nothing is saved while paused, or from apps on the list', () => {
  const { vault } = open()
  assert.equal(vault.add(fromText('secret', { app: 'KeePassXC' })), null)
  vault.set({ paused: true })
  assert.equal(vault.add(fromText('hello')), null)
  assert.equal(vault.clips.length, 0)
})

test('a window gets short, safe views of clips', () => {
  const { vault } = open()
  vault.add(fromText('old')); vault.add(fromText('x'.repeat(5000))); vault.add(fromText('token ghp_abcdefghijklmnopqrstuvwxyz'))
  vault.pin(vault.clips.at(-1).id)
  const { clips, start, total } = vault.page()
  assert.deepEqual([clips.map(clip => clip.number), start, total], [[undefined, 1, 2], 1, 3])
  assert.equal(clips[1].isSecret, true)
  assert.ok(!JSON.stringify(clips).includes('ghp_abcdef') && !('hash' in clips[1]))
  assert.deepEqual([clips[2].text.length, clips[2].long], [700, 5000])
  vault.set({ hidesSecrets: false })
  assert.ok(vault.page().clips[1].text.includes('ghp_abcdef'))
})

test('galleries can be added, ordered, hidden and removed', () => {
  const { vault } = open(), clip = vault.add(fromText('ramen')).id
  const mine = vault.addGallery({ name: '  Recipes ', sticker: 'leaf' })
  vault.move(clip, mine.id)
  vault.setLook({ order: ['all', mine.id], hidden: ['code', 'all'], stickers: { text: 'cat' } })
  const strip = vault.strip()
  assert.deepEqual([strip[1].title, strip[1].count, strip.some(each => each.key === 'code'), strip[0].key, strip.find(each => each.key === 'text').sticker], ['Recipes', 1, false, 'all', 'cat'])
  assert.equal(vault.strip({ withHidden: true }).find(each => each.key === 'code').isHidden, true)
  vault.removeGallery(mine.id)
  assert.equal(vault.clips[0].gallery, null)
  vault.move(clip, 'not-a-gallery')
  assert.equal(vault.clips[0].gallery, null)
})

test('a smaller limit lets old clips go, but never pins', () => {
  const { vault } = open()
  for (let i = 0; i < 130; i++) vault.add(fromText('clip ' + i))
  vault.pin(vault.clips.at(-1).id)
  vault.set({ limit: 100 })
  assert.deepEqual([vault.clips.length, vault.clips.at(-1).title], [101, 'clip 0'])
})

test('computers and keyboards are named the way people know them', () => {
  assert.equal(computerName('Dell Inc.', 'XPS 13 9310'), 'Dell XPS 13 9310')
  assert.equal(computerName('LENOVO', 'ThinkPad X1 Carbon Gen 9'), 'Lenovo ThinkPad X1 Carbon Gen 9')
  assert.equal(computerName('HP', 'HP Spectre x360'), 'HP Spectre x360')
  assert.equal(computerName('ASUSTeK COMPUTER INC.', 'System Product Name'), 'ASUSTeK')
  assert.equal(computerName('To Be Filled By O.E.M.', 'To Be Filled By O.E.M.'), '')
  const inputs = `I: Bus=0011 Vendor=0001 Product=0001 Version=ab83
N: Name="AT Translated Set 2 keyboard"
H: Handlers=sysrq kbd leds event3
B: KEY=402000000 3803078f800d001 feffffdfffefffff fffffffffffffffe

N: Name="Power Button"
H: Handlers=kbd event0
B: KEY=10000000000000 0

N: Name="Keychron K2 Keyboard"
H: Handlers=sysrq kbd leds event9
B: KEY=1000000000007 ff9f207ac14057ff febeffdfffefffff fffffffffffffffe

N: Name="Keychron K2 Keyboard Consumer Control"
H: Handlers=kbd event10
B: KEY=1000000000007 ff9f207ac14057ff febeffdfffefffff fffffffffffffffe`
  assert.equal(linuxKeyboards(inputs).length, 3)
  assert.deepEqual(fromLinux({ maker: 'LENOVO', model: '20XW004', version: 'ThinkPad X1 Carbon Gen 9', chassis: '10', inputs }), { computer: 'Lenovo ThinkPad X1 Carbon Gen 9', isLaptop: true, keyboards: ['Keychron K2'] })
  assert.deepEqual(fromLinux({ maker: '', model: '', chassis: '3', inputs: '' }), { computer: '', isLaptop: false, keyboards: [] })
  assert.deepEqual(fromWindows('{"Manufacturer":"Microsoft Corporation","Model":"Surface Laptop 5","PCSystemType":2,"SystemFamily":"Surface","Keyboards":["HID Keyboard Device","Standard PS/2 Keyboard","Logitech G Pro"]}'), { computer: 'Microsoft Surface Laptop 5', isLaptop: true, keyboards: ['Logitech G Pro'] })
  assert.deepEqual([appTitle('Code'), appTitle('chrome'), appTitle('figma'), appTitle(null)], ['VS Code', 'Chrome', 'Figma', null])
})

test('without system calls everything else still works', () => {
  const calls = systemCalls('win32') // there is no user32.dll here
  if (process.platform !== 'win32') assert.deepEqual([calls.count, calls.paste, calls.front()], [null, null, null])
})

test('the clipboard is read as the most useful thing on it', async () => {
  const board = types => ({ read: async () => [{ types: Object.keys(types), getType: async type => new Blob([types[type]]) }] })
  const get = async types => (await read(board(types)))?.clip
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEUlEQVR4nGN40SwBRwykcwDsAxAJuGF+KAAAAABJRU5ErkJggg==', 'base64')
  const raw = name => `electron application/osclipboard;format="${name}"`
  assert.equal((await get({ 'text/plain': 'Hi', 'text/html': '<b>Hi</b>', 'image/png': png })).html, '<b>Hi</b>')
  assert.equal((await get({ 'text/html': '<img>', 'image/png': png })).title, '4 × 3')
  const files = process.platform === 'win32' ? 'file:///C:/a%20b.txt' : 'file:///tmp/a%20b.txt'
  assert.deepEqual((await get({ 'text/uri-list': files + '\r\nhttps://x.y\r\n', 'text/plain': 'a b' })).names, ['a b.txt'])
  assert.equal((await get({ 'text/uri-list': 'https://example.com', 'text/plain': 'https://example.com' })).kind, 'link')
  for (const name of ['ExcludeClipboardContentFromMonitorProcessing', 'Clipboard Viewer Ignore', 'x-kde-passwordManagerHint']) assert.equal(await get({ 'text/plain': 'hunter2', [raw(name)]: '' }), undefined, name)
  assert.equal(await get({ 'text/plain': 'hunter2', [raw('CanIncludeInClipboardHistory')]: new Uint8Array(4) }), undefined)
  assert.equal((await get({ 'text/plain': 'fine', [raw('CanIncludeInClipboardHistory')]: new Uint8Array([1, 0, 0, 0]) })).text, 'fine')
  assert.equal(await get({ 'text/plain': '  \n' }), undefined)
  assert.equal(await get({ 'image/png': 'not a picture' }), undefined)
  assert.equal(await read({ read: async () => [] }), null)
})

test('a clip goes back to the clipboard with or without its formatting', async () => {
  const clip = fromText('Hi', { html: '<b>Hi</b>' })
  assert.deepEqual(Object.keys(payload(clip)), ['text/plain', 'text/html'])
  assert.deepEqual(payload(clip, { plain: true }), { 'text/plain': 'Hi' })
  const file = fromFiles(['/tmp/a b.txt'])
  assert.match(payload(file)['text/uri-list'], /^file:\/\/.*a%20b\.txt$/)
  assert.deepEqual(payload(file, { plain: true }), { 'text/plain': '/tmp/a b.txt' })
  assert.equal(payload(image('z')), null)
  assert.equal((await payload(image('z'), { picture: Buffer.from('abc') })['image/png'].arrayBuffer()).byteLength, 3)
})
