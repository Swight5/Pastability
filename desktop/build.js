// Packs Pastability for Windows and Linux, from any computer. Everything lands in `packages/`.
//   npm run build                  all of them
//   npm run build -- win32-x64     only one: win32-x64, win32-arm64, linux-x64 or linux-arm64
import { build, Arch, Platform } from 'electron-builder'
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const here = import.meta.dirname, work = join(here, 'build'), out = join(here, 'packages')
const { version, author, license } = JSON.parse(readFileSync(join(here, 'package.json'), 'utf8'))
const lock = JSON.parse(readFileSync(join(here, 'package-lock.json'), 'utf8')).packages
const targets = ['win32-x64', 'win32-arm64', 'linux-x64', 'linux-arm64']

/** The part of koffi made for one system. npm only installs the one for this computer, so it is fetched here and checked against the lock file. */
async function koffiFor(target) {
  const name = `@koromix/koffi-${target}`, { resolved, integrity } = lock[`node_modules/${name}`], folder = join(work, 'koffi', target)
  if (existsSync(join(folder, 'package'))) return join(folder, 'package')
  const answer = await fetch(resolved)
  if (!answer.ok) throw new Error(`${resolved}: ${answer.status}`)
  const bytes = Buffer.from(await answer.arrayBuffer())
  if ('sha512-' + createHash('sha512').update(bytes).digest('base64') !== integrity) throw new Error(`${name} isn’t what the lock file expects`)
  mkdirSync(folder, { recursive: true })
  writeFileSync(join(folder, 'koffi.tgz'), bytes)
  execFileSync('tar', ['-xzf', 'koffi.tgz'], { cwd: folder })
  return join(folder, 'package')
}

/** A folder with exactly what ships, and nothing else. */
async function stage(target) {
  const app = join(work, 'app', target), modules = join(app, 'node_modules')
  rmSync(app, { recursive: true, force: true })
  for (const each of ['main.js', 'preload.cjs', 'core', 'ui', 'icons']) cpSync(join(here, each), join(app, each), { recursive: true })
  for (const each of ['index.cjs', 'index.js', 'package.json', 'LICENSE.txt', 'src/koffi/index.cjs', 'src/koffi/index.js', 'src/koffi/src/static.cjs', 'src/koffi/src/static.js']) {
    const from = join(here, 'node_modules/koffi', each)
    if (existsSync(from)) cpSync(from, join(modules, 'koffi', each))
  }
  cpSync(await koffiFor(target), join(modules, `@koromix/koffi-${target}`), { recursive: true })
  cpSync(join(here, '..', 'LICENSE'), join(app, 'LICENSE'))
  writeFileSync(join(app, 'package.json'), JSON.stringify({
    name: 'pastability', productName: 'Pastability', desktopName: 'pastability.desktop', version, type: 'module', main: 'main.js', author, license,
    description: 'Copy now, paste whenever. A clipboard history that hangs from the top of your screen.', homepage: 'https://pastability-app.vercel.app',
    dependencies: { koffi: lock['node_modules/koffi'].version }
  }, null, 2))
  return app
}

async function pack(target) {
  const [platform, arch] = target.split('-'), app = await stage(target), to = join(work, 'out', target)
  rmSync(to, { recursive: true, force: true })
  await build({
    projectDir: app,
    targets: (platform === 'win32' ? Platform.WINDOWS : Platform.LINUX).createTarget(platform === 'win32' ? ['nsis', 'zip'] : ['AppImage', 'deb'], Arch[arch]),
    publish: 'never',
    config: {
      appId: 'app.pastability.desktop', productName: 'Pastability', copyright: 'MIT License',
      // Whatever folder is named here is left out of the app, so it must not be `icons`.
      directories: { output: to, buildResources: 'none' }, electronVersion: lock['node_modules/electron'].version,
      npmRebuild: false, asarUnpack: ['node_modules/@koromix/**'], electronLanguages: ['en-US'], compression: 'normal',
      // Closes doors a clipboard app never needs: running as plain Node, and debugging from outside.
      electronFuses: { runAsNode: false, enableNodeOptionsEnvironmentVariable: false, enableNodeCliInspectArguments: false, onlyLoadAppFromAsar: true },
      win: { icon: 'icons/icon.ico', artifactName: 'Pastability-${version}-windows-${arch}.${ext}' },
      nsis: { oneClick: true, perMachine: false, artifactName: 'Pastability-${version}-windows-${arch}-setup.${ext}', installerIcon: 'icons/icon.ico', uninstallerIcon: 'icons/icon.ico', deleteAppDataOnUninstall: false, createDesktopShortcut: false },
      linux: {
        icon: 'icons/icon.png', category: 'Utility', syncDesktopName: true, executableName: 'pastability', artifactName: 'Pastability-${version}-linux-${arch}.${ext}', synopsis: 'Clipboard history at the top of your screen', maintainer: 'Swight5 <Swight5@users.noreply.github.com>',
        desktop: { entry: { Keywords: 'clipboard;paste;copy;history;colors;', StartupWMClass: 'pastability', Actions: 'Shelf;Pick;' }, desktopActions: { Shelf: { Name: 'Open Shelf', Exec: 'pastability --shelf' }, Pick: { Name: 'Drop a Color Pin', Exec: 'pastability --pick' } } }
      }
    }
  })
  return to
}

const wanted = process.argv.slice(2).filter(each => targets.includes(each))
mkdirSync(out, { recursive: true })
for (const target of wanted.length ? wanted : targets) {
  const from = await pack(target)
  for (const file of readdirSync(from)) if (/\.(exe|zip|AppImage|deb)$/.test(file)) renameSync(join(from, file), join(out, file))
}
