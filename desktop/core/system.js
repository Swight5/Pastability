// The few things Electron can't do by itself: notice a copy without reading it, know the app in front, and press Ctrl+V there.
// If any of it is missing, clips are still copied and you press Ctrl+V yourself.
import { createRequire } from 'node:module'
const require = createRequire(import.meta.url)
const wait = time => new Promise(done => setTimeout(done, time))

/** What a system without these calls can do. */
const plain = { count: null, front: () => null, app: () => null, paste: null, keyboard: () => null }

/** Lets go of the shortcut's own keys first, or the app would see Ctrl+Alt+Shift+V. */
async function whenReleased(isHeld) {
  for (let i = 0; i < 25 && isHeld(); i++) await wait(16)
}

function windows() {
  const koffi = require('koffi'), user = koffi.load('user32.dll'), kernel = koffi.load('kernel32.dll')
  const count = user.func('uint32_t __stdcall GetClipboardSequenceNumber()')
  const getFront = user.func('void * __stdcall GetForegroundWindow()')
  const setFront = user.func('int __stdcall SetForegroundWindow(void *window)')
  const processOf = user.func('uint32_t __stdcall GetWindowThreadProcessId(void *window, _Out_ uint32_t *process)')
  const press = user.func('void __stdcall keybd_event(uint8_t key, uint8_t scan, uint32_t flags, uintptr_t extra)')
  const keyState = user.func('int16_t __stdcall GetAsyncKeyState(int key)')
  const keyboardType = user.func('int __stdcall GetKeyboardType(int question)')
  const open = kernel.func('void * __stdcall OpenProcess(uint32_t access, int inherit, uint32_t process)')
  const pathOf = kernel.func('int __stdcall QueryFullProcessImageNameW(void *process, uint32_t flags, _Out_ uint8_t *path, _Inout_ uint32_t *length)')
  const close = kernel.func('int __stdcall CloseHandle(void *handle)')
  let state = null
  try { state = koffi.load('shell32.dll').func('int32_t __stdcall SHQueryUserNotificationState(_Out_ int *state)') } catch {}
  const ctrl = 0x11, v = 0x56, up = 2, held = [0xA4, 0xA5, 0xA0, 0xA1, 0x5B, 0x5C] // both Alt, both Shift, both Windows keys
  const isDown = key => (keyState(key) & 0x8000) !== 0

  return {
    count: () => count(),
    front: () => getFront(),
    /** The program behind a window: { name: "chrome", path }. */
    app(window) {
      if (!window) return null
      const id = [0]
      processOf(window, id)
      const handle = id[0] && open(0x1000, 0, id[0])
      if (!handle) return null
      const bytes = Buffer.alloc(2048), length = [1024], ok = pathOf(handle, 0, bytes, length)
      close(handle)
      if (!ok) return null
      const path = bytes.toString('utf16le', 0, length[0] * 2)
      return { name: path.split('\\').pop().replace(/\.exe$/i, ''), path, process: id[0] }
    },
    async paste(window) {
      if (window && getFront() !== window) {
        setFront(window)
        for (let i = 0; i < 12 && getFront() !== window; i++) await wait(16)
        if (getFront() !== window) return false
      }
      await whenReleased(() => held.some(isDown) || isDown(ctrl))
      press(ctrl, 0x1D, 0, 0)
      for (const key of held) if (isDown(key)) press(key, 0, up, 0)
      press(v, 0x2F, 0, 0)
      press(v, 0x2F, up, 0)
      press(ctrl, 0x1D, up, 0)
      return true
    },
    /** Whether a movie, a game or a presentation fills the screen. */
    isFullScreen() {
      const answer = [0]
      return Boolean(state) && state(answer) === 0 && [2, 3, 4].includes(answer[0])
    },
    /** 7 is a Japanese keyboard. */
    keyboard: () => keyboardType(0) === 7 ? 'jis' : null
  }
}

function linux() {
  const koffi = require('koffi'), x = koffi.load('libX11.so.6')
  const openDisplay = x.func('void *XOpenDisplay(const char *name)'), display = openDisplay(null)
  if (!display) return plain
  const system = { ...plain }

  try {
    const fixes = koffi.load('libXfixes.so.3')
    const hasFixes = fixes.func('int XFixesQueryExtension(void *display, _Out_ int *event, _Out_ int *error)')
    const follow = fixes.func('void XFixesSelectSelectionInput(void *display, unsigned long window, unsigned long selection, unsigned long mask)')
    const root = x.func('unsigned long XDefaultRootWindow(void *display)'), atom = x.func('unsigned long XInternAtom(void *display, const char *name, int only)')
    const pending = x.func('int XPending(void *display)'), next = x.func('int XNextEvent(void *display, _Out_ uint8_t *event)')
    const event = [0], error = [0]
    if (hasFixes(display, event, error)) {
      follow(display, root(display), atom(display, 'CLIPBOARD', 0), 1)
      const bytes = Buffer.alloc(192)
      let count = 0
      system.count = () => { while (pending(display) > 0) { next(display, bytes); count++ } return count }
    }
  } catch {}

  // On Wayland, apps can't press keys for each other.
  if (process.env.XDG_SESSION_TYPE !== 'wayland' && !process.env.WAYLAND_DISPLAY) try {
    const test = koffi.load('libXtst.so.6')
    const fake = test.func('int XTestFakeKeyEvent(void *display, unsigned int key, int down, unsigned long delay)')
    const codeOf = x.func('uint8_t XKeysymToKeycode(void *display, unsigned long symbol)'), flush = x.func('int XFlush(void *display)')
    const pressed = x.func('int XQueryKeymap(void *display, _Out_ uint8_t *keys)')
    const ctrl = codeOf(display, 0xFFE3), v = codeOf(display, 0x76)
    const held = [0xFFE9, 0xFFEA, 0xFFE7, 0xFFE1, 0xFFE2, 0xFFEB, 0xFFEC].map(symbol => codeOf(display, symbol)).filter(Boolean)
    const down = () => { const keys = Buffer.alloc(32); pressed(display, keys); return [...held, ctrl].filter(key => keys[key >> 3] & 1 << (key & 7)) }
    if (ctrl && v) system.paste = async () => {
      await whenReleased(() => down().length > 0)
      for (const key of down()) fake(display, key, 0, 0)
      for (const [key, isDown] of [[ctrl, 1], [v, 1], [v, 0], [ctrl, 0]]) fake(display, key, isDown, 0)
      flush(display)
      return true
    }
  } catch {}
  return system
}

export function systemCalls(platform = process.platform) {
  try { return platform === 'win32' ? windows() : platform === 'linux' ? linux() : plain } catch (error) {
    console.error('Pastability runs without system calls:', error.message)
    return plain
  }
}

const known = { chrome: 'Chrome', msedge: 'Edge', firefox: 'Firefox', brave: 'Brave', code: 'VS Code', explorer: 'File Explorer', winword: 'Word', excel: 'Excel', powerpnt: 'PowerPoint', outlook: 'Outlook', olk: 'Outlook', onenote: 'OneNote', notepad: 'Notepad', 'notepad++': 'Notepad++', windowsterminal: 'Terminal', devenv: 'Visual Studio', slack: 'Slack', 'ms-teams': 'Teams', teams: 'Teams', acrobat: 'Acrobat', applicationframehost: null }
/** "VS Code" for "Code". */
export function appTitle(name) {
  const short = name?.toLowerCase()
  return !name ? null : short in known ? known[short] : name[0].toUpperCase() + name.slice(1)
}
