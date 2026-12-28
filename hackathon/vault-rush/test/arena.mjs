import assert from 'node:assert/strict'
import { once } from 'node:events'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { performance } from 'node:perf_hooks'
import { createArena } from '../arena/server.mjs'

const dir = await mkdtemp(join(tmpdir(), 'vault-rush-endurance-'))
const file = join(dir, 'results.json')
let now = 0
let instance
let base
const faults = []
const latencies = []
const reset = []
const clock = () => now
const day = () => '2026-12-28'

async function open() {
  instance = await createArena({ file, clock, day, report: (fault) => faults.push(fault) })
  instance.server.listen(0, '127.0.0.1')
  await once(instance.server, 'listening')
  base = 'http://127.0.0.1:' + instance.server.address().port + '/vault-rush/arena/'
}

async function call(path, { body, token, status = 200, origin } = {}) {
  const began = performance.now()
  const headers = {}
  if (body) {
    headers['Content-Type'] = 'application/json'
    headers.Origin = origin ?? new URL(base).origin
  }
  if (token) headers.Authorization = 'Bearer ' + token
  const response = await fetch(base + 'api/' + path, { method: body ? 'POST' : 'GET',
    headers, body: body ? JSON.stringify(body) : undefined })
  const data = path === 'export' && response.ok ? await response.text() : await response.json()
  latencies.push(performance.now() - began)
  assert.equal(response.status, status, JSON.stringify(data))
  return data
}

const settings = (body, status) => call('organizer', { body, status, token: instance.key })
const kick = (mode, nickname) => call('start', { body: { mode, nickname }, status: 201 })
const read = (ticket) => call('round', { token: ticket })
const pick = (ticket, slot) => call('pick', { token: ticket, body: { slot } })
const table = (mode) => call('standings?mode=' + mode)

async function operate(session, target) {
  const { ticket } = session
  const layout = session.state.slots.map(({ relic }) => relic)
  now += 4000
  let state = await read(ticket)
  assert.ok(state.slots.every(({ relic }) => relic === null), 'closed relics stay server side')
  if (target === 'timeExpired') {
    now += 74000
    const resumed = await read(ticket)
    assert.equal(resumed.seconds, 1)
    now += 1000
    return read(ticket)
  }
  let rotated = false
  for (let turn = 0; turn < 20; turn++) {
    for (const [index, slot] of state.slots.entries()) if (slot.frost) state = await pick(ticket, index)
    const remaining = state.slots.map((slot, i) => slot.matched ? -1 : i).filter((i) => i !== -1)
    const first = remaining[0]
    const second = remaining.find((i) => i !== first &&
      (target === 'clear' ? layout[first] === layout[i] : layout[first] !== layout[i]))
    assert.notEqual(second, undefined)
    await pick(ticket, first)
    now += 185
    await pick(ticket, second)
    now += 185
    state = await read(ticket)
    if (state.outcome) return state
    now += 555
    state = await read(ticket)
    if (state.outcome) return state
    if (state.slots.some(({ swapOrder }) => swapOrder)) {
      const sorted = state.slots.map((slot, i) => [slot.swapOrder, i])
        .filter(([order]) => order).sort(([a], [b]) => a - b).map(([, i]) => i)
      const moving = sorted.map((i) => layout[i])
      sorted.forEach((_, i) => { layout[sorted[(i + 1) % sorted.length]] = moving[i] })
      rotated = true
      now += 2150
      state = await read(ticket)
    }
    assert.equal(state.locked, false)
  }
  assert.ok(rotated)
  throw new Error('Target outcome was not reached')
}

let engineLayout
try {
  await open()
  await settings({ action: 'daily', seed: 1409 })
  await settings({ action: 'settings', paused: true, resetSeconds: 5 })
  await call('start', { body: { mode: 'daily', nickname: 'Blocked' }, status: 409 })
  await settings({ action: 'settings', paused: false, resetSeconds: 5 })
  await call('organizer', { status: 403 })
  await call('organizer', { body: { action: 'reset', mode: 'daily', confirm: 'RESET' }, status: 403 })
  await call('start', { body: { mode: 'daily', nickname: '<illicit>' }, status: 400 })
  await call('start', { body: { mode: 'daily', nickname: 'Bot', score: 99999 }, status: 400 })
  await call('start', { body: { mode: 'daily', nickname: 'Bot' }, origin: 'http://other.invalid', status: 403 })

  global.gc?.()
  const heapBefore = process.memoryUsage().heapUsed
  for (let round = 0; round < 54; round++) {
    const target = ['clear', 'timeExpired', 'movesExhausted'][round % 3]
    const began = performance.now()
    const session = await kick('daily', 'Challenger ' + (round + 1))
    reset.push(performance.now() - began)
    engineLayout ??= session.state.slots.map(({ relic }) => relic)
    assert.deepEqual(session.state.slots.map(({ relic }) => relic), engineLayout)
    if (round === 0) {
      await call('start', { body: { mode: 'daily', nickname: 'Concurrent' }, status: 409 })
      await call('pick', { body: { slot: 0 }, token: 'bad', status: 404 })
      await call('pick', { body: { slot: 0, score: 90000 }, token: session.ticket, status: 400 })
      assert.equal((await table('daily')).challenger, 'Challenger 1')
    }
    const result = await operate(session, target)
    assert.equal(result.outcome, target)
    assert.equal(result.ranking.completed, round + 1)
    assert.equal((await read(session.ticket)).ranking.completed, round + 1)
    if (round === 0) await call('pick', { body: { slot: 1 }, token: session.ticket, status: 409 })
    assert.equal((await table('daily')).completed, round + 1)
  }
  const daily = await table('daily')
  assert.equal(daily.top.length, 10)
  assert.equal(daily.top[0].rank, 1)
  assert.equal(daily.top[0].tied, true)
  const during = instance.diagnostics()
  assert.deepEqual(during, { active: 0, recent: 32, rounds: 54 })
  global.gc?.()
  const heapAfter = process.memoryUsage().heapUsed

  await settings({ action: 'event', name: 'Booth Finals', seed: 1409 })
  const event = await kick('event', 'Finalist')
  now += 79000
  assert.equal((await read(event.ticket)).ranking.completed, 1)
  const free = await kick('free', 'Practice')
  now += 79000
  assert.equal((await read(free.ticket)).ranking, null)
  assert.deepEqual(await table('daily'), daily)
  assert.equal((await table('event')).completed, 1)
  const csv = await call('export', { token: instance.key })
  assert.equal(csv.trim().split('\n').length, 56)
  const oldKey = instance.key

  await new Promise((done) => instance.server.close(done))
  await open()
  await call('organizer', { token: oldKey, status: 403 })
  assert.deepEqual(await table('daily'), daily)
  assert.equal((await table('event')).completed, 1)
  await settings({ action: 'remove', mode: 'event', nickname: 'Finalist' })
  assert.equal((await table('event')).completed, 0)
  await settings({ action: 'reset', mode: 'daily', confirm: 'no' }, 400)
  await settings({ action: 'daily', seed: 1 })
  assert.equal((await table('daily')).completed, 0)
  await settings({ action: 'daily', seed: 1409 })
  assert.deepEqual(await table('daily'), daily)
  await settings({ action: 'reset', mode: 'daily', confirm: 'RESET' })
  assert.equal((await table('daily')).completed, 0)
  assert.equal(JSON.parse(await readFile(file, 'utf8')).rounds.length, 0)
  assert.deepEqual(faults, [])
  const p95 = (sample) => [...sample].sort((a, b) => a - b)[Math.ceil(sample.length * .95) - 1].toFixed(1)
  console.log('54 consecutive ranked rounds: 18 clears, 18 timeouts, 18 move-exhausted. Event + Free Play checked separately.')
  console.log('Verified same-board starts, tie ranking, duplicate rejection, authority, moderation, CSV, restart and protected reset.')
  console.log('Accelerated localhost HTTP p95: ' + p95(latencies) + ' ms over ' + latencies.length + ' requests.')
  console.log('Next round allocation p95: ' + p95(reset) + ' ms. Active engines: ' + during.active +
    '; recent result cache: ' + during.recent + '/32; heap before/after: ' +
    (heapBefore / 1048576).toFixed(1) + '/' + (heapAfter / 1048576).toFixed(1) +
    (global.gc ? ' MiB after GC.' : ' MiB before GC.'))
} finally {
  if (instance?.server.listening) await new Promise((done) => instance.server.close(done))
  await rm(dir, { recursive: true, force: true })
}
