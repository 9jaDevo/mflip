import { execFileSync } from 'node:child_process'
import { cpSync, mkdirSync, unlinkSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../', import.meta.url))
mkdirSync(new URL('../dist/', import.meta.url), { recursive: true })
cpSync(new URL('../web/', import.meta.url), new URL('../dist/', import.meta.url), { recursive: true })
const args = ['compile', 'js', '-O2', '--no-source-maps', 'src/main.dart', '-o', 'dist/game.dart.js']
const windows = process.platform === 'win32'
execFileSync(windows ? process.env.ComSpec || 'cmd.exe' : 'dart',
  windows ? ['/d', '/s', '/c', 'dart', ...args] : args, { cwd: root, stdio: 'inherit' })
try {
  unlinkSync(new URL('../dist/game.dart.js.deps', import.meta.url))
} catch (error) {
  if (error.code !== 'ENOENT') throw error
}
