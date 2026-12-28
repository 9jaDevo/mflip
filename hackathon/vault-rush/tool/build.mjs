import { execFileSync } from 'node:child_process'
import { cpSync, mkdirSync, rmSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../', import.meta.url))
mkdirSync(new URL('../dist/', import.meta.url), { recursive: true })
cpSync(new URL('../web/', import.meta.url), new URL('../dist/', import.meta.url), { recursive: true })
mkdirSync(new URL('../dist/arena/', import.meta.url), { recursive: true })
cpSync(new URL('../arena-web/', import.meta.url), new URL('../dist/arena/', import.meta.url), { recursive: true })
const windows = process.platform === 'win32'
for (const [source, destination] of [
  ['src/main.dart', 'dist/game.dart.js'],
  ['src/arena_server.dart', 'dist/arena.engine.cjs'],
]) {
  const args = ['compile', 'js', '-O2', '--no-source-maps', source, '-o', destination]
  execFileSync(windows ? process.env.ComSpec || 'cmd.exe' : 'dart',
    windows ? ['/d', '/s', '/c', 'dart', ...args] : args, { cwd: root, stdio: 'inherit' })
  rmSync(new URL('../' + destination + '.deps', import.meta.url), { force: true })
}
