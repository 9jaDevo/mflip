import { createServer } from 'node:http'
import { createReadStream } from 'node:fs'
import { stat } from 'node:fs/promises'
import { randomBytes, randomInt, randomUUID, timingSafeEqual } from 'node:crypto'
import { isIP } from 'node:net'
import { performance } from 'node:perf_hooks'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { cleanName, competition, maxSeed, modes, newEvent, openStore, standings, utcDay, validSeed } from './store.mjs'

const prefix = '/vault-rush/arena/'
const dist = fileURLToPath(new URL('../dist/', import.meta.url))
const isLoopback = (address) => ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(address)
const allowedHost = (host) => {
  if (!host || !/^[\w.:[\]-]+$/.test(host)) return false
  const name = host.replace(/:\d+$/, '').replace(/^\[|\]$/g, '')
  return name === 'localhost' || isIP(name) > 0
}
const original = new Map(Object.entries({
  '': ['index.html', 'text/html; charset=utf-8'],
  'ui.js': ['ui.js', 'text/javascript; charset=utf-8'],
  'game.dart.js': ['game.dart.js', 'text/javascript; charset=utf-8'],
}))
const files = new Map(Object.entries({
  '': ['arena/index.html', 'text/html; charset=utf-8'],
  'display/': ['arena/display.html', 'text/html; charset=utf-8'],
  'organizer/': ['arena/organizer.html', 'text/html; charset=utf-8'],
  'arena.css': ['arena/arena.css', 'text/css; charset=utf-8'],
  'player.js': ['arena/player.js', 'text/javascript; charset=utf-8'],
  'screen.js': ['arena/screen.js', 'text/javascript; charset=utf-8'],
  'organizer.js': ['arena/organizer.js', 'text/javascript; charset=utf-8'],
  'common.js': ['arena/common.js', 'text/javascript; charset=utf-8'],
  'styles.css': ['styles.css', 'text/css; charset=utf-8'],
  'art/icon.png': ['art/icon.png', 'image/png'],
  'art/mflip.svg': ['art/mflip.svg', 'image/svg+xml'],
  'art/sentinel.avif': ['art/sentinel.avif', 'image/avif'],
  'art/sprites.js': ['art/sprites.js', 'text/javascript; charset=utf-8'],
  'art/temple.avif': ['art/temple.avif', 'image/avif'],
}))

class HttpError extends Error {
  constructor(status, message) {
    super(message)
    this.status = status
  }
}
const reject = (status, message) => { throw new HttpError(status, message) }

async function readJson(req) {
  if (req.headers['content-type'] !== 'application/json') reject(415, 'JSON required')
  let bytes = 0
  const chunks = []
  for await (const chunk of req) {
    bytes += chunk.length
    if (bytes > 4096) {
      req.resume()
      reject(413, 'Request too large')
    }
    chunks.push(chunk)
  }
  let body
  try { body = JSON.parse(Buffer.concat(chunks).toString()) } catch { reject(400, 'Invalid JSON') }
  if (!body || typeof body !== 'object' || Array.isArray(body)) reject(400, 'Invalid request')
  return body
}

function exact(body, ...keys) {
  if (Object.keys(body).length !== keys.length || keys.some((key) => !Object.hasOwn(body, key))) {
    reject(400, 'Unexpected request fields')
  }
}

function tokenMatches(header = '', expected) {
  const value = Buffer.from(header)
  return value.length === expected.length && timingSafeEqual(value, expected)
}

export async function createArena({ file, clock = () => performance.now(), day = utcDay, report = console.error } = {}) {
  await import('../dist/arena.engine.cjs')
  const engine = globalThis.vaultRushArenaEngine
  if (typeof engine !== 'function') throw new Error('Build the Arena engine first')
  const store = openStore(file)
  const key = randomBytes(18).toString('base64url')
  const admin = Buffer.from('Bearer ' + key)
  const recent = new Map()
  let active
  let storeError = false

  function update(action = 'read', slot = 0) {
    if (!active) return
    const state = JSON.parse(engine(Math.floor(clock() - active.started), slot, action))
    if (!state.outcome) {
      active.state = state
      return
    }
    if (active.mode !== 'free') {
      try {
        const row = { id: randomUUID(), board: active.board.id, nickname: active.nickname,
          score: state.score, pairs: state.pairs, combo: state.combo, outcome: state.outcome }
        store.save({ ...store.data, rounds: [...store.data.rounds, row] })
        storeError = false
      } catch {
        if (!storeError) report('Arena could not save a result. Check the local data directory.')
        storeError = true
        reject(503, 'Saving interrupted. The result will be retried.')
      }
    }
    const { slots, ...result } = state
    recent.set(active.ticket, { ...result, mode: active.mode, nickname: active.nickname,
      board: active.board.name, resetSeconds: active.resetSeconds,
      ranking: active.mode === 'free' ? null : standings(store.data, active.board.id, active.nickname) })
    if (recent.size > 32) recent.delete(recent.keys().next().value)
    active = undefined
    engine(0, 0, 'dispose')
  }

  function boardState(mode) {
    if (!['daily', 'event'].includes(mode)) reject(400, 'Choose Daily or Tournament')
    const board = competition(store.data, mode, day())
    return { name: board.name, paused: store.data.paused,
      challenger: active?.board.id === board.id ? active.nickname : null, ...standings(store.data, board.id) }
  }

  function runState(ticket) {
    if (active && tokenMatches(ticket, active.authorization)) {
      return { ...active.state, nickname: active.nickname, mode: active.mode, board: active.board.name }
    }
    const result = recent.get(ticket?.startsWith('Bearer ') ? ticket.slice(7) : '')
    if (result) return result
    reject(404, 'This round is no longer available')
  }

  function mustBeOrganizer(req) {
    if (!isLoopback(req.socket.remoteAddress) ||
        !tokenMatches(req.headers.authorization, admin)) reject(403, 'Organizer access required on this laptop')
  }

  function organize(body) {
    const data = store.data
    let next
    switch (body.action) {
      case 'settings':
        exact(body, 'action', 'paused', 'resetSeconds')
        if (typeof body.paused !== 'boolean' || !Number.isInteger(body.resetSeconds) ||
            body.resetSeconds < 5 || body.resetSeconds > 120) reject(400, 'Reset must be 5–120 seconds')
        next = { ...data, paused: body.paused, resetSeconds: body.resetSeconds }
        break
      case 'daily': {
        exact(body, 'action', 'seed')
        if (active) reject(409, 'Let the current round finish first')
        if (!validSeed(body.seed)) reject(400, 'Invalid board seed')
        next = { ...data, daily: { day: day(), seed: body.seed } }
        break
      }
      case 'event': {
        exact(body, 'action', 'name', 'seed')
        if (active) reject(409, 'Let the current round finish first')
        const name = cleanName(body.name, 44)
        if (!name || !validSeed(body.seed)) reject(400, 'Invalid event name or board seed')
        next = { ...data, event: newEvent(name, body.seed) }
        break
      }
      case 'remove':
      case 'reset': {
        const reset = body.action === 'reset'
        exact(body, 'action', 'mode', reset ? 'confirm' : 'nickname')
        if (active) reject(409, 'Let the current round finish first')
        if (!['daily', 'event'].includes(body.mode)) reject(400, 'Competition required')
        const id = competition(data, body.mode, day()).id
        const nickname = cleanName(body.nickname)?.toLowerCase()
        if (reset ? body.confirm !== 'RESET' : !nickname) reject(400, 'Confirmation or nickname required')
        next = { ...data, rounds: data.rounds.filter((row) =>
          row.board !== id || (!reset && row.nickname.toLowerCase() !== nickname)) }
        break
      }
      default:
        reject(400, 'Unknown organizer action')
    }
    store.save(next)
    return organizerState()
  }
  function organizerState() {
    const { paused, resetSeconds, event } = store.data
    return { paused, resetSeconds, event, dailySeed: competition(store.data, 'daily', day()).seed }
  }

  function exportResults() {
    const fields = ['board', 'nickname', 'score', 'pairs', 'combo', 'outcome']
    return [fields.join(','), ...store.data.rounds.map((row) => fields.map((field) =>
      '"' + String(row[field]).replaceAll('"', '""') + '"').join(','))].join('\r\n') + '\r\n'
  }

  const server = createServer(async (req, res) => {
    res.setHeader('Cache-Control', 'no-store')
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('Referrer-Policy', 'no-referrer')
    res.setHeader('Content-Security-Policy', "default-src 'self'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'self'")
    const send = (status, value) => {
      res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' })
      res.end(req.method === 'HEAD' ? undefined : JSON.stringify(value))
    }
    try {
      if (!allowedHost(req.headers.host)) reject(400, 'Use localhost or the laptop IP address')
      const url = new URL(req.url, 'http://arena.invalid')
      if (url.pathname === prefix.slice(0, -1)) { res.writeHead(308, { Location: prefix }).end(); return }
      const arena = url.pathname.startsWith(prefix)
      if (!arena && !url.pathname.startsWith('/vault-rush/')) reject(404, 'Route unavailable')
      const route = url.pathname.slice(arena ? prefix.length : '/vault-rush/'.length)
      const localMode = url.searchParams.get('mode') ?? 'daily'
      if (arena && req.method === 'POST') {
        if (req.headers.origin !== 'http://' + req.headers.host) reject(403, 'Same-origin request required')
        if (route === 'api/organizer') mustBeOrganizer(req)
        if (!['api/start', 'api/pick', 'api/organizer'].includes(route)) reject(404, 'Route unavailable')
        const body = await readJson(req)
        update()
        if (route === 'api/organizer') { send(200, organize(body)); return }
        if (route === 'api/start') {
          exact(body, 'mode', 'nickname')
          const nickname = cleanName(body.nickname)
          if (!nickname || !modes.includes(body.mode)) reject(400, 'Choose a mode and a valid nickname')
          if (active) reject(409, 'A challenger is already playing')
          if (store.data.paused) reject(409, 'The organizer has paused new rounds')
          if (body.mode !== 'free' && store.data.rounds.length >= 10000) reject(507, 'Standings full. Export and reset with the organizer.')
          const board = body.mode === 'free' ? { id: '', seed: randomInt(maxSeed), name: 'Free Play' }
            : competition(store.data, body.mode, day())
          const ticket = randomBytes(24).toString('base64url')
          active = { ticket, authorization: Buffer.from('Bearer ' + ticket), board, nickname, mode: body.mode,
            started: clock(), resetSeconds: store.data.resetSeconds, state: JSON.parse(engine(0, board.seed, 'start')) }
          send(201, { ticket, state: runState('Bearer ' + ticket) })
          return
        }
        exact(body, 'slot')
        if (!Number.isInteger(body.slot) || body.slot < 0 || body.slot > 11) reject(400, 'Invalid vault')
        runState(req.headers.authorization)
        if (!active || !tokenMatches(req.headers.authorization, active.authorization)) reject(409, 'Round already recorded')
        update('pick', body.slot)
        send(200, runState(req.headers.authorization))
        return
      }
      if (!['GET', 'HEAD'].includes(req.method)) reject(405, 'Unsupported method')
      if (arena && route === 'api/standings') { update(); send(200, boardState(localMode)); return }
      if (arena && route === 'api/round') { update(); send(200, runState(req.headers.authorization)); return }
      if (arena && (route === 'api/organizer' || route === 'api/export')) {
        mustBeOrganizer(req)
        if (route === 'api/organizer') send(200, organizerState())
        else {
          res.writeHead(200, { 'Content-Type': 'text/csv; charset=utf-8', 'Content-Disposition': 'attachment; filename="vault-rush-results.csv"' })
          res.end(req.method === 'HEAD' ? undefined : exportResults())
        }
        return
      }
      if (route === 'organizer/' && !isLoopback(req.socket.remoteAddress)) reject(403, 'Organizer access is local to the laptop')
      const shared = route === 'styles.css' || route.startsWith('art/')
      const asset = arena || shared ? files.get(route) : original.get(route)
      if (!asset) reject(404, 'Route unavailable')
      const file = resolve(dist, asset[0])
      if (!(await stat(file)).isFile()) reject(404, 'Asset unavailable')
      res.writeHead(200, { 'Content-Type': asset[1] })
      if (req.method === 'HEAD') res.end()
      else createReadStream(file).on('error', () => res.destroy()).pipe(res)
    } catch (error) {
      send(error.status ?? 500, { error: error.status ? error.message : 'Arena could not complete the request' })
    }
  })
  const interval = setInterval(() => {
    try { update() } catch (error) { if (error.status !== 503) report('Arena round update failed') }
  }, 200)
  interval.unref()
  server.on('close', () => { clearInterval(interval); engine(0, 0, 'dispose') })
  return { server, key, diagnostics: () => ({ active: Number(Boolean(active)), recent: recent.size, rounds: store.data.rounds.length }) }
}
