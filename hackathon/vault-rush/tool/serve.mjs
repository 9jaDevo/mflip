import { createServer } from 'node:http'
import { createReadStream } from 'node:fs'
import { stat } from 'node:fs/promises'
import { extname, join, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../dist', import.meta.url))
const contentTypes = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.avif': 'image/avif',
  '.png': 'image/png', '.svg': 'image/svg+xml',
}
const port = Number(process.env.PORT || 4178)
createServer(async (req, res) => {
  try {
    const location = new URL(req.url, 'http://localhost')
    const path = decodeURIComponent(location.pathname)
    const relative = path.replace(/^\/vault-rush(?=\/|$)/, '').replace(/^\/+/, '')
    const file = resolve(join(root, relative || 'index.html'))
    if (!file.startsWith(root + sep) || !(await stat(file)).isFile()) throw new Error()
    res.writeHead(200, {
      'Content-Type': contentTypes[extname(file)] || 'application/octet-stream',
      'X-Content-Type-Options': 'nosniff',
      'Cache-Control': 'no-store',
    })
    if (req.method === 'HEAD') res.end()
    else createReadStream(file).pipe(res)
  } catch {
    res.writeHead(404).end('Not found')
  }
}).listen(port, '127.0.0.1', () => console.log('Vault Rush at http://127.0.0.1:' + port + '/vault-rush/'))
