// Shortcuts that work from anywhere, and where the keys are on PC keyboards.
// A shortcut is { key, ctrl, alt, shift, meta }. `key` is what is printed on it: "V", "7", "F5" or "Space".

export const actions = {
  shelf: { title: 'Open or close the shelf', sticker: 'stack', hex: '#F5B667' },
  studio: { title: 'Open or close the studio', sticker: 'eye', hex: '#9CC8FF' },
  pickColor: { title: 'Copy a color from the screen', sticker: 'dropper', hex: '#FF9C93' },
  quickPaste: { title: 'Paste a recent clip, 1 to 9', sticker: 'bolt', hex: '#FFD95E' }
}
export const anyDigit = '1–9'
const digits = [...'123456789']
const altShift = key => ({ key, ctrl: false, alt: true, shift: true, meta: false })
export const standardKeys = () => ({ shelf: altShift('V'), studio: altShift('G'), pickColor: altShift('P'), quickPaste: altShift(anyDigit) })

/** Keys a shortcut can use, by the name of their place on the keyboard. Letters go by what is printed on them. */
const named = {
  Space: 'Space', Insert: 'Insert', Delete: 'Delete', Home: 'Home', End: 'End', PageUp: 'PageUp', PageDown: 'PageDown',
  ArrowUp: 'Up', ArrowDown: 'Down', ArrowLeft: 'Left', ArrowRight: 'Right', PrintScreen: 'PrintScreen'
}
export function keyName(code, printed) {
  if (named[code]) return named[code]
  if (/^F([1-9]|1\d|2[0-4])$/.test(code)) return code
  const digit = /^Digit(\d)$/.exec(code)?.[1]
  if (digit) return digit
  const pad = /^Numpad(\d)$/.exec(code)?.[1]
  if (pad) return 'num' + pad
  return /^[a-z]$/i.test(printed ?? '') ? printed.toUpperCase() : null
}

export const heldOf = event => ({ ctrl: event.ctrlKey, alt: event.altKey, shift: event.shiftKey, meta: event.metaKey })
const held = ['ctrl', 'alt', 'shift', 'meta']
export const modifierNames = system => ({ ctrl: 'Ctrl', alt: 'Alt', shift: 'Shift', meta: system === 'linux' ? 'Super' : 'Win' })
const sameHeld = (one, other) => held.every(key => Boolean(one[key]) === Boolean(other[key]))
export const sameCombo = (one, other) => Boolean(one && other) && one.key === other.key && sameHeld(one, other)

/** What to show on keycaps, for example ["Alt", "Shift", "V"]. */
export const parts = (combo, system) => combo ? [...held.filter(key => combo[key]).map(key => modifierNames(system)[key]), combo.key.replace(/^num/, 'Num ')] : []
export const label = (combo, system) => parts(combo, system).join('+')
/** The same shortcut in Electron's words. */
export const accelerator = combo => [...held.filter(key => combo[key]).map(key => ({ ctrl: 'Ctrl', alt: 'Alt', shift: 'Shift', meta: 'Super' })[key]), combo.key].join('+')

/** Shortcuts nearly every app needs for itself. */
const common = { C: 'Copy', V: 'Paste', X: 'Cut', Z: 'Undo', Y: 'Redo', A: 'Select All', S: 'Save', F: 'Find', P: 'Print', N: 'New', O: 'Open', W: 'Close', T: 'New Tab' }

/** Whether a shortcut can work: { ok, note }. The note says why not, or what to know. */
export function judge(combo, action, system) {
  const { key, ctrl, alt, shift, meta } = combo, keys = label(combo, system)
  const no = note => ({ ok: false, note })
  if (action === 'quickPaste' && !digits.includes(key) && key !== anyDigit) return no('Press a number from 1 to 9 together with the keys to hold.')
  if (!ctrl && !alt && !meta) {
    if (/^F\d+$/.test(key) && action !== 'quickPaste') return { ok: true, note: key === 'F1' || key === 'F5' ? `${key} stops working in other apps.` : null }
    return no(`Hold ${modifierNames(system).ctrl} or ${modifierNames(system).alt} too, or you can’t type ${key === 'Space' ? 'a space' : key} anymore.`)
  }
  if (system === 'win32' && meta) return no('Windows keeps shortcuts with the Windows key for itself.')
  if (alt && !ctrl && ['F4', 'Space'].includes(key)) return no(`${keys} belongs to every window.`)
  if (ctrl && alt && key === 'Delete') return no(`${keys} belongs to the system.`)
  if (system === 'linux' && ctrl && alt && /^F\d+$/.test(key)) return no(`${keys} switches screens on Linux.`)
  if (ctrl && !alt && !shift && !meta) {
    if (common[key]) return no(`${keys} is ${common[key]} in nearly every app.`)
    if (action === 'quickPaste') return no(`${keys} switches tabs in most browsers.`)
  }
  if (ctrl && alt && !shift && !meta && system === 'win32') return { ok: true, note: 'On some keyboards, Ctrl and Alt together type signs like @ and €. Try it in your usual apps.' }
  return { ok: true, note: null }
}

/** Gives an action a new shortcut, or none. If another action has it, the two trade places. */
export function setCombo(map, action, combo, system) {
  if (!combo) return { map: { ...map, [action]: null }, outcome: 'saved' }
  const next = action === 'quickPaste' ? { ...combo, key: digits.includes(combo.key) ? anyDigit : combo.key } : combo
  const { ok, note } = judge(next, action, system)
  if (!ok) return { map, outcome: 'refused', note }
  const usesDigit = each => each && (each.key === anyDigit || digits.includes(each.key))
  const clash = Object.keys(map).find(other => other !== action && map[other] && (sameCombo(map[other], next) || ((other === 'quickPaste' || action === 'quickPaste') && usesDigit(map[other]) && usesDigit(next) && sameHeld(map[other], next))))
  if (!clash) return { map: { ...map, [action]: next }, outcome: 'saved', note }
  if (clash === 'quickPaste' || action === 'quickPaste') return { map, outcome: 'refused', note: `${label(next, system)} is taken by “${actions[clash].title}”.` }
  return { map: { ...map, [action]: next, [clash]: map[action] }, outcome: 'swapped', note: `Traded places with “${actions[clash].title}”.` }
}

export function tidyKeys(saved, system) {
  const map = standardKeys()
  for (const action of Object.keys(actions)) {
    const combo = saved?.[action]
    if (combo === null) map[action] = null
    else if (combo && typeof combo.key === 'string') {
      const tidy = Object.fromEntries([['key', combo.key], ...held.map(key => [key, Boolean(combo[key])])])
      if (judge(tidy, action, system).ok) map[action] = tidy
    }
  }
  return map
}

// The drawing ------------------------------------------------------------

export const shapes = { ansi: 'US shape', iso: 'European shape', jis: 'Japanese shape' }
const us = { BracketLeft: '[', Semicolon: ';', Quote: "'", Backslash: '\\', KeyQ: 'q', KeyZ: 'z' }
const typists = { BracketLeft: '/', KeyQ: "'" } // Dvorak, on US keyboards

/** The likely shape, from what the keys type. */
export function guessShape(printed) {
  if (!printed?.size || printed.get('BracketLeft') === '@') return printed?.size ? 'jis' : 'ansi'
  const is = map => Object.entries(map).every(([code, key]) => (printed.get(code) ?? key) === key)
  return is(us) || is(typists) || (printed.get('KeyQ') === 'q' && printed.get('KeyW') === 'w' && printed.get('KeyE') === 'f') ? 'ansi' : 'iso'
}

const fixed = {
  Escape: 'Esc', Tab: 'Tab', CapsLock: 'Caps', Backspace: '⌫', Enter: 'Enter', ShiftLeft: 'Shift', ShiftRight: 'Shift', ControlLeft: 'Ctrl', ControlRight: 'Ctrl',
  AltLeft: 'Alt', AltRight: 'Alt', ContextMenu: '☰', Space: '', Fn: 'Fn', PrintScreen: 'PrtSc', ScrollLock: 'ScrLk', Pause: 'Pause', Insert: 'Ins', Delete: 'Del', Home: 'Home', End: 'End', PageUp: 'PgUp', PageDown: 'PgDn',
  ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→', NumLock: 'Num', NumpadDivide: '/', NumpadMultiply: '*', NumpadSubtract: '−', NumpadAdd: '+', NumpadEnter: 'Enter', NumpadDecimal: '.',
  IntlYen: '¥', IntlRo: 'ろ', Convert: '変換', NonConvert: '無変換', KanaMode: 'かな'
}
const usPrinted = { Backquote: '`', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', IntlBackslash: '\\' }
/** What is printed on a key, in the language the keyboard is set to. */
export function capText(code, printed, system) {
  if (code === 'MetaLeft' || code === 'MetaRight') return system === 'linux' ? 'Super' : '⊞'
  if (code in fixed) return fixed[code]
  if (/^F\d+$/.test(code)) return code
  const pad = /^Numpad(\d)$/.exec(code)?.[1]
  if (pad) return pad
  const key = printed?.get(code) ?? usPrinted[code] ?? /^(?:Key|Digit)(.)$/.exec(code)?.[1] ?? ''
  return /^Digit/.test(code) ? code.slice(5) : key.length === 1 && key !== 'ß' ? key.toUpperCase() : key
}
/** The place of a shortcut's key on this keyboard. */
export function codeOf(key, printed) {
  if (/^F\d+$/.test(key)) return key
  if (/^\d$/.test(key)) return 'Digit' + key
  if (key.startsWith('num')) return 'Numpad' + key.slice(3)
  const place = Object.keys(named).find(code => named[code] === key)
  if (place) return place
  for (const [code, text] of printed ?? []) if (text.toUpperCase() === key) return code
  return 'Key' + key
}

export const modifierCodes = { ControlLeft: 'ctrl', ControlRight: 'ctrl', AltLeft: 'alt', AltRight: 'alt', ShiftLeft: 'shift', ShiftRight: 'shift', MetaLeft: 'meta', MetaRight: 'meta' }

/** Every key with its place and size, where 1 is an ordinary letter: { width, height, caps: [{ code, x, y, w, h }] }. */
export function plan({ shape = 'ansi', pad = false, laptop = false }) {
  const caps = []
  const row = (y, x, ...keys) => { for (const [code, w = 1, h = 1] of keys) { if (code) caps.push({ code, x, y, w, h }); x += w } }
  const keys = (list, prefix = 'Key') => [...list].map(key => [prefix + key])
  const f = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => ['F' + (from + i)])
  const top = laptop ? 1 : 1.3

  if (laptop) row(0, 0, ['Escape'], ...f(1, 12), ['Insert'], ['Delete'])
  else row(0, 0, ['Escape'], [null], ...f(1, 4), [null, 0.5], ...f(5, 8), [null, 0.5], ...f(9, 12))

  row(top, 0, ['Backquote'], ...keys('1234567890', 'Digit'), ['Minus'], ['Equal'], ...(shape === 'jis' ? [['IntlYen'], ['Backspace']] : [['Backspace', 2]]))
  row(top + 1, 0, ['Tab', 1.5], ...keys('QWERTYUIOP'), ['BracketLeft'], ['BracketRight'], ...(shape === 'ansi' ? [['Backslash', 1.5]] : []))
  row(top + 2, 0, ['CapsLock', 1.75], ...keys('ASDFGHJKL'), ['Semicolon'], ['Quote'], ...(shape === 'ansi' ? [['Enter', 2.25]] : [['Backslash']]))
  if (shape !== 'ansi') caps.push({ code: 'Enter', x: 13.5, y: top + 1, w: 1.5, h: 2, step: 0.25 })
  row(top + 3, 0, ...(shape === 'iso' ? [['ShiftLeft', 1.25], ['IntlBackslash']] : [['ShiftLeft', 2.25]]), ...keys('ZXCVBNM'), ['Comma'], ['Period'], ['Slash'], ...(shape === 'jis' ? [['IntlRo']] : []), ['ShiftRight', shape === 'jis' ? 1.75 : 2.75])

  if (laptop) {
    const space = shape === 'jis' ? [['NonConvert'], ['Space', 3.25], ['Convert']] : [['Space', 5.25]]
    row(top + 4, 0, ['ControlLeft', 1.25], ['Fn'], ['MetaLeft'], ['AltLeft', 1.25], ...space, ['AltRight', 1.25], ['ControlRight'], ['ArrowLeft'], [null], ['ArrowRight'])
    caps.push({ code: 'ArrowUp', x: 13, y: top + 4, w: 1, h: 0.5 }, { code: 'ArrowDown', x: 13, y: top + 4.5, w: 1, h: 0.5 })
  } else {
    const space = shape === 'jis' ? [['NonConvert', 1.25], ['Space', 3], ['Convert', 1.25], ['KanaMode', 1.25]] : [['Space', 6.25]]
    row(top + 4, 0, ['ControlLeft', 1.25], ['MetaLeft', 1.25], ['AltLeft', 1.25], ...space, ['AltRight', 1.25], ...(shape === 'jis' ? [['MetaRight', 1]] : [['MetaRight', 1.25]]), ...(shape === 'jis' ? [['ContextMenu']] : [['ContextMenu', 1.25]]), ['ControlRight', 1.25])
    row(0, 15.3, ['PrintScreen'], ['ScrollLock'], ['Pause'])
    row(top, 15.3, ['Insert'], ['Home'], ['PageUp'])
    row(top + 1, 15.3, ['Delete'], ['End'], ['PageDown'])
    row(top + 3, 16.3, ['ArrowUp'])
    row(top + 4, 15.3, ['ArrowLeft'], ['ArrowDown'], ['ArrowRight'])
  }
  const start = laptop ? 15.3 : 18.6
  if (pad) {
    row(top, start, ['NumLock'], ['NumpadDivide'], ['NumpadMultiply'], ['NumpadSubtract'])
    row(top + 1, start, ...keys('789', 'Numpad'), ['NumpadAdd', 1, 2])
    row(top + 2, start, ...keys('456', 'Numpad'))
    row(top + 3, start, ...keys('123', 'Numpad'), ['NumpadEnter', 1, 2])
    row(top + 4, start, ['Numpad0', 2], ['NumpadDecimal'])
  }
  return { width: pad ? start + 4 : laptop ? 15 : 18.3, height: top + 5, caps }
}
