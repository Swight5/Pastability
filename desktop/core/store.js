// Files on this computer: one JSON file for each part, and a folder of pictures. Only you can read them.
import { chmodSync, copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, renameSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

export class Store {
  constructor(folder) {
    this.folder = folder
    this.images = join(folder, 'images')
    this.waiting = new Map()
    mkdirSync(this.images, { recursive: true, mode: 0o700 })
    try { chmodSync(folder, 0o700) } catch {}
  }

  load(name) {
    const file = join(this.folder, name + '.json')
    if (!existsSync(file)) return null
    try { return JSON.parse(readFileSync(file, 'utf8')) } catch {
      // Keeps a damaged file aside instead of saving over it.
      try { copyFileSync(file, join(this.folder, `${name}.damaged-${Date.now()}.json`)) } catch {}
      return null
    }
  }

  /** Saves in a moment, so ten quick changes are written once. */
  save(name, value, delay = 250) {
    clearTimeout(this.waiting.get(name)?.timer)
    this.waiting.set(name, { value, timer: setTimeout(() => this.write(name), delay) })
  }

  write(name) {
    const entry = this.waiting.get(name), file = join(this.folder, name + '.json')
    if (!entry) return
    clearTimeout(entry.timer)
    this.waiting.delete(name)
    try {
      // A full disk or a crash halfway leaves the old file as it was.
      writeFileSync(file + '.new', JSON.stringify(entry.value), { mode: 0o600 })
      renameSync(file + '.new', file)
      this.problem = null
    } catch (error) {
      this.problem = error
      this.onProblem?.(error)
      if (!this.isClosed) this.save(name, entry.value, 5000)
    }
  }

  /** Writes everything that is waiting, for the last time. */
  close() {
    this.isClosed = true
    for (const name of [...this.waiting.keys()]) this.write(name)
  }

  picture(id) { return join(this.images, id + '.png') }
  savePicture(id, bytes) { writeFileSync(this.picture(id), bytes, { mode: 0o600 }) }
  dropPicture(id) { rmSync(this.picture(id), { force: true }) }
  /** Deletes pictures no clip uses anymore. */
  sweep(ids) {
    for (const name of readdirSync(this.images)) if (!ids.has(name.replace(/\.png$/, ''))) rmSync(join(this.images, name), { force: true })
  }
}
