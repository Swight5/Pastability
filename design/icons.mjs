// Draws the app's icons for Windows and Linux from the logo. Run: desktop/node_modules/.bin/electron design/icons.mjs
import { app, BrowserWindow } from 'electron'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const root = join(import.meta.dirname, '..'), out = name => join(root, 'desktop/icons', name)
const logo = readFileSync(join(root, 'site/logo.svg'), 'utf8')
/** In a tray, 16 dots wide, the tile would only make the P smaller. So it stands alone, with a light edge for dark taskbars. */
const letter = (() => {
  const paper = /<path d="(M 314 252[^"]+)"/.exec(logo)[1]
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="170 178 620 660">
    <g stroke-linejoin="round"><path d="${paper}" transform="translate(-54 -36)" fill="#F6F3EC" stroke="#F6F3EC" stroke-width="104"/><path d="${paper}" fill="#F6F3EC" stroke="#F6F3EC" stroke-width="104"/>
    <path d="${paper}" transform="translate(-54 -36)" fill="#2473D8" stroke="#141312" stroke-width="48"/><path d="${paper}" fill="#F6F3EC" stroke="#141312" stroke-width="48"/>
    <rect x="438" y="372" width="142" height="112" rx="24" fill="#2473D8" stroke="#141312" stroke-width="40"/>
    <path d="M 592 252 V 370 C 592 384 604 396 618 396 H 736 Z" fill="#E87E24" stroke="#141312" stroke-width="40"/></g></svg>`
})()

/** A Windows icon file holds several sizes. Small ones are plain dots, because old parts of Windows can't read PNG there. */
function ico(images) {
  const head = Buffer.alloc(6 + images.length * 16), parts = []
  head.writeUInt16LE(1, 2); head.writeUInt16LE(images.length, 4)
  let place = head.length
  images.forEach(({ size, png, pixels }, i) => {
    let body = png
    if (size < 256) {
      const mask = Math.ceil(size / 32) * 4 * size
      body = Buffer.alloc(40 + size * size * 4 + mask)
      body.writeUInt32LE(40, 0); body.writeInt32LE(size, 4); body.writeInt32LE(size * 2, 8); body.writeUInt16LE(1, 12); body.writeUInt16LE(32, 14); body.writeUInt32LE(size * size * 4 + mask, 20)
      // From the bottom row up, as blue, green, red and how solid it is.
      for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
        const from = ((size - 1 - y) * size + x) * 4, to = 40 + (y * size + x) * 4
        body[to] = pixels[from + 2]; body[to + 1] = pixels[from + 1]; body[to + 2] = pixels[from]; body[to + 3] = pixels[from + 3]
      }
    }
    const at = 6 + i * 16
    head[at] = head[at + 1] = size % 256
    head.writeUInt16LE(1, at + 4); head.writeUInt16LE(32, at + 6); head.writeUInt32LE(body.length, at + 8); head.writeUInt32LE(place, at + 12)
    place += body.length
    parts.push(body)
  })
  return Buffer.concat([head, ...parts])
}

app.dock?.hide()
app.whenReady().then(async () => {
  const window = new BrowserWindow({ show: false })
  await window.loadURL('data:text/html,<canvas></canvas>')
  await window.webContents.executeJavaScript(readFileSync(join(root, 'site/doodles.js'), 'utf8'))
  const draw = async (svg, size) => {
    const { url, pixels } = await window.webContents.executeJavaScript(`(async () => {
      const image = new Image(); image.src = 'data:image/svg+xml,' + encodeURIComponent(${JSON.stringify(svg)}); await image.decode()
      const canvas = document.createElement('canvas'); canvas.width = canvas.height = ${size}
      const pen = canvas.getContext('2d'), ratio = image.naturalWidth / image.naturalHeight || 1, w = ${size} * Math.min(ratio, 1), h = ${size} * Math.min(1 / ratio, 1)
      pen.imageSmoothingQuality = 'high'; pen.drawImage(image, (${size} - w) / 2, (${size} - h) / 2, w, h)
      return { url: canvas.toDataURL(), pixels: [...pen.getImageData(0, 0, ${size}, ${size}).data] }
    })()`)
    return { size, png: Buffer.from(url.split(',')[1], 'base64'), pixels }
  }
  const sized = (svg, size) => svg.replace('<svg ', `<svg width="${size}" height="${size}" `)
  const all = async (svg, sizes) => Promise.all(sizes.map(size => draw(sized(svg, size), size)))
  writeFileSync(out('icon.png'), (await draw(sized(logo, 512), 512)).png)
  writeFileSync(out('icon.ico'), ico([...await all(letter, [16, 20, 24]), ...await all(logo, [32, 40, 48, 64, 128, 256])]))
  writeFileSync(out('tray.ico'), ico(await all(letter, [16, 20, 24, 32, 40, 48])))
  writeFileSync(out('tray.png'), (await draw(sized(letter, 24), 24)).png)
  writeFileSync(out('tray@2x.png'), (await draw(sized(letter, 48), 48)).png)
  const folder = await window.webContents.executeJavaScript(`doodle('folder', { size: 72 }).replace('<svg', '<svg xmlns="http://www.w3.org/2000/svg"')`)
  writeFileSync(out('drag.png'), (await draw(folder, 72)).png)
  app.exit(0)
})
