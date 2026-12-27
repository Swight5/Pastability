// The one door between a page and the app. Pages can ask for the commands in main.js and nothing else.
const { contextBridge, ipcRenderer, webUtils } = require('electron')
const system = process.argv.find(word => word.startsWith('--pastability-system='))?.split('=')[1]
contextBridge.exposeInMainWorld('pasta', {
  system,
  ask: (name, ...words) => ipcRenderer.invoke('ask', name, ...words),
  on: (channel, run) => { ipcRenderer.on(channel, (_, message) => run(message)) },
  pathOf: file => webUtils.getPathForFile(file)
})
