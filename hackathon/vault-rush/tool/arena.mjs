import { fileURLToPath } from 'node:url'
import { networkInterfaces } from 'node:os'
import { resolve } from 'node:path'
import { createArena } from '../arena/server.mjs'

const port = Number(process.env.PORT || 4180)
const lan = process.argv.includes('--lan')
const host = lan ? '0.0.0.0' : '127.0.0.1'
const file = process.env.ARENA_DATA ? resolve(process.env.ARENA_DATA)
  : fileURLToPath(new URL('../arena-data/results.json', import.meta.url))
const { server, key } = await createArena({ file })
server.listen(port, host, () => {
  const path = ':' + server.address().port + '/vault-rush/arena/'
  console.log('Players     http://127.0.0.1' + path)
  console.log('Spectators  http://127.0.0.1' + path + 'display/')
  console.log('Organizer   http://127.0.0.1' + path + 'organizer/')
  console.log('Local organizer code  ' + key)
  if (lan) for (const addresses of Object.values(networkInterfaces())) {
    for (const item of addresses ?? []) if (!item.internal && item.family === 'IPv4') {
      console.log('LAN display  http://' + item.address + path + 'display/')
    }
  }
})
