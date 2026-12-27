// Which computer this is and which keyboards are plugged in, as the system describes them. Nothing leaves this computer.
import { execFile } from 'node:child_process'
import { readFile } from 'node:fs/promises'

const portable = new Set([8, 9, 10, 11, 14, 30, 31, 32])
const blank = /^(to be filled|system (product|manufacturer|version)|default string|not (applicable|specified)|none|unknown|o\.?e\.?m\.?|\s*$)/i
const tidy = text => blank.test(text ?? '') ? '' : text.replace(/\b(inc|corp|corporation|ltd|co|gmbh|computer|electronics)\b\.?,?/gi, '').replace(/[,.]+\s*$/, '').replace(/\s+/g, ' ').trim()

/** "Dell XPS 13 9310" from a maker and a model that may or may not repeat the maker. */
export function computerName(maker, model) {
  const brand = tidy(maker).replace(/^hewlett-packard$/i, 'HP').replace(/^([A-Z])([A-Z]{3,})$/, (_, first, rest) => first + rest.toLowerCase()), name = tidy(model)
  if (!name) return brand
  return !brand || name.toLowerCase().startsWith(brand.toLowerCase()) ? name : `${brand} ${name}`
}

/** Real keyboards in Linux's list of input devices. Power buttons and headsets have a few keys too, but not the letters. */
export function linuxKeyboards(list) {
  return list.split(/\n\n+/).flatMap(block => {
    const name = /^N: Name="(.*)"/m.exec(block)?.[1], handlers = /^H: Handlers=(.*)/m.exec(block)?.[1] ?? '', keys = /^B: KEY=(.*)/m.exec(block)?.[1]?.trim().split(' ') ?? []
    // The last word holds keys 0 to 63. A keyboard has all of Q to P there, 16 to 25.
    const letters = 0x3ff0000n
    return name && handlers.includes('kbd') && (BigInt('0x' + (keys.at(-1) || '0')) & letters) === letters ? [name] : []
  })
}
/** "AT Translated Set 2 keyboard" is what Linux calls nearly every laptop's own keyboard. */
const isBuiltIn = name => /^AT (Translated|Raw) Set/i.test(name)

function fromLinux({ maker, model, version, chassis, inputs }) {
  const isLaptop = portable.has(Number(chassis)), names = [...new Set(linuxKeyboards(inputs ?? ''))]
  // Lenovo keeps the name people know in the version.
  const computer = computerName(maker, /lenovo/i.test(maker ?? '') && !blank.test(version ?? '') ? version : model)
  const plugged = names.filter(name => !isBuiltIn(name)).map(name => name.replace(/\s+keyboard$/i, '')).filter((name, place, all) => !all.some((other, i) => i !== place && name.startsWith(other) && name !== other))
  return { computer, isLaptop, keyboards: plugged }
}

export function fromWindows(answer) {
  const { Manufacturer, Model, SystemFamily, PCSystemType, Keyboards = [] } = JSON.parse(answer)
  const isLaptop = PCSystemType === 2 || PCSystemType === 8
  const computer = computerName(Manufacturer, /lenovo/i.test(Manufacturer ?? '') && !blank.test(SystemFamily ?? '') ? SystemFamily : Model)
  const plain = /^(hid|usb|standard|ps\/2|enhanced|microsoft|keyboard|converted)[^]*keyboard|^usb input device$|^standard/i
  return { computer, isLaptop, keyboards: [...new Set([Keyboards].flat().filter(name => name && !plain.test(name)))] }
}

const windowsQuestion = `$c = Get-CimInstance Win32_ComputerSystem; $k = @(Get-CimInstance Win32_Keyboard | ForEach-Object { $_.Description });
[Console]::OutputEncoding = [Text.Encoding]::UTF8; ConvertTo-Json -Compress @{ Manufacturer = $c.Manufacturer; Model = $c.Model; SystemFamily = $c.SystemFamily; PCSystemType = [int]$c.PCSystemType; Keyboards = $k }`

/** { computer, isLaptop, keyboards }. Empty names when the system won't say. */
export async function describe(platform = process.platform) {
  const unknown = { computer: '', isLaptop: false, keyboards: [] }
  try {
    if (platform === 'linux') {
      const read = file => readFile(file, 'utf8').then(text => text.trim(), () => '')
      const dmi = '/sys/class/dmi/id/'
      const [maker, model, version, chassis, inputs] = await Promise.all([dmi + 'sys_vendor', dmi + 'product_name', dmi + 'product_version', dmi + 'chassis_type', '/proc/bus/input/devices'].map(read))
      return fromLinux({ maker, model, version, chassis, inputs })
    }
    if (platform === 'win32') {
      const answer = await new Promise((done, fail) => execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', windowsQuestion], { windowsHide: true, timeout: 8000 }, (error, text) => error ? fail(error) : done(text)))
      return fromWindows(answer)
    }
  } catch {}
  return unknown
}
export { fromLinux }
