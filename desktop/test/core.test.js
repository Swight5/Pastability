// The rules both apps share. test/mac.json holds what the Mac app's own code answers.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { existsSync, readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import * as color from '../core/color.js'
import * as clips from '../core/clips.js'
import * as look from '../core/look.js'

const mac = JSON.parse(readFileSync(new URL('mac.json', import.meta.url)))
const page = { window: {} }
runInNewContext(readFileSync(new URL('../ui/colors-data.js', import.meta.url), 'utf8'), page)
const atlas = new color.Atlas(page.window.colorAtlasData)
const sum = list => createHash('sha1').update(list.join('\n')).digest('hex')
const every = Array.from({ length: atlas.count }, (_, i) => i + 1)

test('the wall has the same 5,400 colors, serials and names as on the Mac', () => {
  assert.equal(atlas.count, 5400)
  assert.equal(sum(every.map(n => atlas.hex(n))), mac.hexes)
  for (const [n, name] of mac.names.some) assert.equal(atlas.name(n), name)
  assert.equal(sum(every.map(n => atlas.name(n))), mac.names.sum)
  assert.equal(color.Atlas.serial(7), 'PB-0007')
  assert.equal(atlas.hex(5401), null)
})

test('color math matches the Mac', () => {
  const paper = color.parseHex('#F6F3EC')
  for (const each of mac.colors) {
    const c = color.parseHex(each.hex)
    assert.equal(color.oklchOf(c), each.oklch)
    assert.equal(atlas.nearest(c), each.near, each.hex)
    assert.equal(atlas.suggestedName(c), each.name)
    assert.ok(Math.abs(color.contrast(c, paper) - each.onPaper) < 1e-6)
    assert.equal(color.hexOf(color.withLightness(c, 0.52, 0.9)), each.clamped)
    assert.equal(color.hexOf(color.readable(c, paper)), each.readable)
  }
})

test('searching the wall finds the same colors as on the Mac', () => {
  for (const { q, found } of mac.searches) assert.deepEqual([...atlas.matches(q)].sort((a, b) => a - b), found, q)
  assert.equal(atlas.matches('  '), null)
})

test('colors read and write every common form', () => {
  assert.equal(color.hexOf(color.parseColor('rgb(36 115 216 / 50%)')), '#2473D8')
  assert.equal(color.parseColor('rgb(36, 115, 216, 0.5)').a, 0.5)
  assert.equal(color.hslOf(color.parseHex('#E87E24')), 'hsl(28, 81%, 53%)')
  assert.equal(color.rgbOf(color.parseHex('#E87E24')), 'rgb(232, 126, 36)')
  for (const wrong of ['#12345', 'rgb(300, 1, 1)', 'rgb(1,2)', 'orange', '#ggg', 'hsl(2)']) assert.equal(color.parseColor(wrong), null, wrong)
})

test('a color can be copied five ways, and one of them is for an AI agent', () => {
  const orange = color.parseHex('#E87E24'), ways = Object.values(color.formats)
  assert.deepEqual(ways.map(way => way.title), ['Hex', 'RGB', 'HSL', 'OKLCH', 'For AI'])
  assert.deepEqual(ways.slice(0, 4).map(way => way.write(orange)), ['#E87E24', 'rgb(232, 126, 36)', 'hsl(28, 81%, 53%)', 'oklch(69.9% 0.161 54.7)'])
  assert.equal(color.formats.agent.write(orange), '#E87E24 (exactly this color: rgb(232, 126, 36), hsl(28, 81%, 53%), oklch(69.9% 0.161 54.7); text on it in #000000, contrast 7.4:1)')
  assert.match(color.formats.agent.write(color.parseHex('#2473D8')), /text on it in #FFFFFF, contrast 4\.6:1\)$/)
})

test('all 5,400 colors are written exactly like on the Mac', () => {
  let sum = 0xcbf29ce484222325n
  for (let number = 1; number <= atlas.count; number++) for (const { write } of Object.values(color.formats)) for (const byte of Buffer.from(write(color.parseHex(atlas.hex(number))) + '\n')) sum = BigInt.asUintN(64, (sum ^ BigInt(byte)) * 0x100000001b3n)
  assert.equal(sum.toString(16), '560b1dd7102a8f38')
})

test('a color copied from the wall is kept as a color, however it is written', () => {
  const words = color.formats.agent.write(color.parseHex('#E87E24')), clip = clips.fromColor('#E87E24', words, { app: 'Color wall' })
  assert.deepEqual([clip.kind, clip.color, clip.title, clip.app, clip.text], ['color', '#E87E24', '#E87E24', 'Color wall', words])
  assert.notEqual(clip.hash, clips.fromColor('#E87E24', '#E87E24').hash)
})

test('your own colors get numbers that are never used twice', () => {
  let mine = color.emptyColors()
  const one = color.addPin(mine, { hex: '#E87E24', name: 'Fold' }); mine = one.colors
  const two = color.addPin(mine, { hex: '#2473D8', name: 'Sheet', origin: 'screen' }); mine = two.colors
  assert.deepEqual([color.pinSerial(one.pin), color.pinSerial(two.pin)], ['MY-0001', 'MY-0002'])
  mine = { ...mine, pins: mine.pins.filter(pin => pin.id !== two.pin.id) }
  assert.equal(color.pinSerial(color.addPin(mine, { hex: '#fff', name: 'x' }).pin), 'MY-0003')
  assert.deepEqual(color.tidyColors({ pins: [{ number: 9, hex: 'e87e24', id: 'a' }, { number: 'x' }, null] }).next, 10)
  assert.deepEqual(color.tidyColors('nonsense'), { pins: [], next: 1 })
  assert.equal(color.companions(color.parseHex('#E87E24')).length, 5)
})

test('copied text becomes the same kind of clip as on the Mac', () => {
  for (const { text, kind, language } of mac.texts) {
    const clip = clips.fromText(text)
    assert.equal(clip.kind, kind, text)
    if (kind === 'code') assert.equal(clip.language, language, text)
  }
  for (const { text, secret } of mac.secrets) assert.equal(clips.hasSecret(text), secret, text)
  assert.equal(clips.hideSecrets('key ghp_abcdefghijklmnopqrstuvwxyz ok'), 'key ghp_a•••••••••••• ok')
  assert.equal(clips.fromFiles(['C:\\Users\\mina\\Menu draft.pdf']).title, 'Menu draft.pdf')
  assert.equal(clips.fromFiles(['/a/b.png', '/a/c.png']).title, '2 files')
  assert.doesNotThrow(() => clips.fromText('https://example.com/50%-off'))
})

test('the pile keeps its order, limit, pins and galleries', () => {
  let pile = []
  const add = (text, limit = 3) => { const next = clips.keep(pile, clips.fromText(text), limit); pile = next.clips; return next }
  add('one'); add('two'); add('three')
  pile = pile.map(clip => clip.text === 'one' ? { ...clip, pinned: true } : clip.text === 'two' ? { ...clip, gallery: 'g' } : clip)
  const id = pile.find(clip => clip.text === 'one').id
  const four = add('four'), again = add('one')
  assert.equal(four.isNew, true)
  assert.equal(again.isNew, false)
  assert.deepEqual([pile[0].id, pile[0].pinned], [id, true])
  add('five'); add('six'); const last = add('seven')
  assert.deepEqual(pile.map(clip => clip.text), ['seven', 'six', 'five', 'one', 'two'])
  assert.deepEqual(last.gone.map(clip => clip.text), ['four'])
  assert.deepEqual(clips.find(pile, { gallery: 'pinned' }).map(clip => clip.text), ['one'])
  assert.deepEqual(clips.find(pile, { gallery: 'g' }).map(clip => clip.text), ['two'])
  assert.deepEqual(clips.find(pile, { query: 'TEXT s' }).map(clip => clip.text), ['seven', 'six'])
})

test('ages read naturally', () => {
  const now = new Date(2026, 11, 26, 15).getTime(), hour = 3600000
  assert.deepEqual([0, hour / 10, 3 * hour, 24 * hour, 72 * hour].map(ago => clips.age(now - ago, now)), ['now', '6m', '3h', 'Yesterday', 'Wednesday'])
})

test('your logo is kept, and one this version doesn’t know becomes the original', () => {
  assert.equal(look.tidyLook({ logo: 'noodle' }).logo, 'noodle')
  assert.equal(look.wear(look.tidyLook({ logo: 'pixel' }), look.presets[1]).logo, 'pixel')
  assert.equal(look.tidyLook({ logo: 'moustache' }).logo, 'original')
  for (const { key } of look.logos) if (key !== 'original') assert.ok(existsSync(new URL(`../ui/logo-${key}.svg`, import.meta.url)), key)
})

test('a look is always usable, whatever was saved', () => {
  const wild = look.tidyLook({ shelfWidth: 9999, gap: 'x', accent: '#000', paper: '#111111', icons: 'emoji', bursts: 'yes', order: [1, 'all'], stickers: { all: 3, mine: 'cat' } })
  assert.deepEqual([wild.shelfWidth, wild.gap, wild.icons, wild.bursts, wild.order, wild.stickers], [1000, 10, 'stickers', true, ['all'], { mine: 'cat' }])
  assert.ok(color.lch(color.parseHex(wild.paper)).l > 0.89)
  assert.ok(color.lch(color.parseHex(wild.accent)).l > 0.51)
  assert.deepEqual(look.tidyLook(null), look.standardLook())
  for (const preset of look.presets) {
    const worn = look.wear({ ...look.standardLook(), shelfWidth: 800, order: ['image'] }, preset)
    assert.deepEqual([worn.shelfWidth, worn.order, worn.accent], [800, ['image'], preset.accent], preset.name)
  }
  assert.deepEqual(look.inOrder({ order: ['b', 'gone', 'a'] }, ['a', 'b', 'c']), ['b', 'a', 'c'])
})

test('the quiz suggests the same order as on the Mac', () => {
  for (const { picked, order } of mac.orders) assert.deepEqual(look.suggestedOrder(picked), order, picked.join())
})

test('the quiz changes only what it asks about', () => {
  const settings = { look: { ...look.standardLook(), shelfWidth: 820 }, limit: 500 }
  const loud = look.applyQuiz(settings, { purposes: ['design'], order: ['color', 'image', 'link', 'code', 'text', 'file'], colors: ['#FF6FA5', '#2EC47A'], energy: 'loud', opening: 'keys' })
  assert.deepEqual([loud.limit, loud.look.shelfWidth, loud.look.accent, loud.look.copy, loud.look.dots, loud.opensOnHover], [500, 820, '#FF6FA5', '#2EC47A', 1, false])
  assert.deepEqual(loud.look.order.slice(0, 4), ['all', 'color', 'image', 'pinned'])
  const blue = look.applyQuiz(settings, { colors: ['#2473D8'], energy: 'calm' })
  assert.notEqual(blue.look.copy, blue.look.accent)
  assert.equal(blue.look.bursts, false)
  const mine = [{ id: 'x', name: 'Recipes' }, { id: 'y', name: 'Work' }, { id: 'z', name: 'Fun' }]
  assert.deepEqual(look.quizGalleries(mine, ['coding', 'fun'], new Set(['z'])).map(g => g.name), ['Recipes', 'Fun', 'Dev'])
  assert.equal(look.quizGalleries(mine, [], new Set()), mine)
})

const k = await import('../core/keys.js')
const combo = (key, ...held) => ({ key, ctrl: held.includes('ctrl'), alt: held.includes('alt'), shift: held.includes('shift'), meta: held.includes('meta') })

test('shortcuts are saved, traded or refused with a reason', () => {
  const map = k.standardKeys()
  const saved = k.setCombo(map, 'shelf', combo('K', 'ctrl', 'shift'), 'win32')
  assert.deepEqual([saved.outcome, k.label(saved.map.shelf, 'win32'), k.accelerator(saved.map.shelf)], ['saved', 'Ctrl+Shift+K', 'Ctrl+Shift+K'])
  const traded = k.setCombo(map, 'shelf', combo('G', 'alt', 'shift'), 'win32')
  assert.deepEqual([traded.outcome, traded.map.shelf.key, traded.map.studio.key], ['swapped', 'G', 'V'])
  for (const [action, keys, system] of [
    ['shelf', combo('V', 'ctrl'), 'win32'], ['shelf', combo('A'), 'win32'], ['shelf', combo('A', 'shift'), 'linux'], ['shelf', combo('V', 'meta'), 'win32'], ['shelf', combo('F4', 'alt'), 'win32'],
    ['shelf', combo('F2', 'ctrl', 'alt'), 'linux'], ['shelf', combo('3', 'alt', 'shift'), 'win32'], ['quickPaste', combo('K', 'alt'), 'win32'], ['quickPaste', combo('3', 'ctrl'), 'linux']
  ]) {
    const { outcome, note, map: after } = k.setCombo(map, action, keys, system)
    assert.equal(outcome, 'refused', k.label(keys, system))
    assert.ok(note.length > 10 && after === map)
  }
  assert.equal(k.setCombo(map, 'shelf', combo('V', 'meta'), 'linux').outcome, 'saved')
  assert.equal(k.setCombo(map, 'quickPaste', combo('7', 'ctrl', 'shift'), 'linux').map.quickPaste.key, k.anyDigit)
  assert.match(k.setCombo(map, 'shelf', combo('V', 'ctrl', 'alt'), 'win32').note, /@/)
  assert.equal(k.setCombo(map, 'studio', null, 'linux').map.studio, null)
  assert.equal(k.setCombo(map, 'shelf', combo('F9'), 'linux').outcome, 'saved')
})

test('saved shortcuts that can’t work fall back to the standard ones', () => {
  const map = k.tidyKeys({ shelf: { key: 'V', ctrl: true }, studio: null, pickColor: { key: 'J', alt: 1, shift: 1 }, extra: 4 }, 'win32')
  assert.deepEqual([map.shelf, map.studio, map.pickColor.key], [k.standardKeys().shelf, null, 'J'])
  assert.deepEqual(k.tidyKeys(undefined, 'linux'), k.standardKeys())
})

test('keys go by what is printed on them', () => {
  const german = new Map([['KeyZ', 'y'], ['KeyY', 'z'], ['KeyQ', 'q'], ['BracketLeft', 'ü'], ['Semicolon', 'ö']])
  assert.equal(k.keyName('KeyZ', 'y'), 'Y')
  assert.equal(k.keyName('BracketLeft', 'ü'), null)
  assert.equal(k.keyName('Numpad4', '4'), 'num4')
  assert.equal(k.codeOf('Y', german), 'KeyZ')
  assert.equal(k.codeOf('V', null), 'KeyV')
  assert.equal(k.capText('Semicolon', german, 'win32'), 'Ö')
  assert.deepEqual([k.capText('MetaLeft', null, 'win32'), k.capText('MetaLeft', null, 'linux')], ['⊞', 'Super'])
  assert.equal(k.guessShape(german), 'iso')
  assert.equal(k.guessShape(new Map([['BracketLeft', '@']])), 'jis')
  assert.equal(k.guessShape(new Map([['BracketLeft', '['], ['Semicolon', ';'], ['Quote', "'"], ['Backslash', '\\'], ['KeyQ', 'q'], ['KeyZ', 'z']])), 'ansi')
  assert.equal(k.guessShape(new Map([['Backslash', '#'], ['BracketLeft', '[']])), 'iso')
  assert.equal(k.guessShape(null), 'ansi')
})

test('no two keys on the drawing overlap, on any keyboard', () => {
  for (const shape of Object.keys(k.shapes)) for (const pad of [true, false]) for (const laptop of [true, false]) {
    const { caps, width, height } = k.plan({ shape, pad, laptop }), what = JSON.stringify({ shape, pad, laptop })
    assert.equal(new Set(caps.map(cap => cap.code)).size, caps.length, what + ' has a key twice')
    for (const [i, a] of caps.entries()) {
      assert.ok(a.x >= 0 && a.y >= 0 && a.x + a.w <= width + 0.001 && a.y + a.h <= height + 0.001, `${what} ${a.code} sticks out`)
      for (const b of caps.slice(i + 1)) {
        // The lower part of a tall Enter starts further right.
        const step = Math.max(a.step ?? 0, b.step ?? 0), across = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x), down = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y)
        assert.ok(across <= step + 0.001 || down <= 0.001, `${what} ${a.code} is on ${b.code}`)
      }
    }
    for (const code of ['KeyV', 'Digit1', 'Enter', 'Space', 'ShiftLeft', 'AltLeft', 'ArrowUp']) assert.ok(caps.some(cap => cap.code === code), `${what} misses ${code}`)
  }
})
