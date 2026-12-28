import { createHash, randomUUID } from 'node:crypto'
import { closeSync, existsSync, fsyncSync, mkdirSync, openSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { dirname } from 'node:path'

export const maxSeed = 2147483646
export const validSeed = (seed) => Number.isSafeInteger(seed) && seed >= 0 && seed < maxSeed
export const utcDay = () => new Date().toISOString().slice(0, 10)
export const modes = ['daily', 'free', 'event']
const rules = 'sentinel-75-v1'

export function cleanName(value, limit = 20) {
  if (typeof value !== 'string' || value.length > 160) return null
  const clean = value.normalize('NFKC').trim().replace(/ +/g, ' ')
  return [...clean].length <= limit &&
    /^[\p{L}\p{N}][\p{L}\p{N}\p{M} _'’-]*$/u.test(clean) ? clean : null
}

export function defaultSeed(value) {
  return createHash('sha256').update(value).digest().readUInt32BE() % maxSeed
}

export function competition(data, mode, day = utcDay()) {
  if (mode === 'event') {
    const { id, name, seed } = data.event
    return { id: [rules, mode, id, seed].join(':'), name, seed }
  }
  const seed = data.daily?.day === day ? data.daily.seed : defaultSeed(day)
  return { id: [rules, mode, day, seed].join(':'), name: 'Daily Challenge', seed }
}

const compare = (a, b) => b.score - a.score || Number(b.outcome === 'clear') - Number(a.outcome === 'clear') ||
  b.pairs - a.pairs || b.combo - a.combo

export function standings(data, board, forName) {
  const rounds = data.rounds.filter((row) => row.board === board)
  const best = new Map()
  for (const result of [...rounds].sort(compare)) {
    const key = result.nickname.toLowerCase()
    if (!best.has(key)) best.set(key, result)
  }
  let position = 0
  let last
  const results = [...best.values()].map((row, i) => {
    if (!last || compare(last, row) !== 0) position = i + 1
    last = row
    return { nickname: row.nickname, score: row.score, pairs: row.pairs, combo: row.combo, rank: position }
  })
  const rankCounts = new Map()
  for (const item of results) rankCounts.set(item.rank, (rankCounts.get(item.rank) ?? 0) + 1)
  return {
    top: results.slice(0, 10).map((item) => ({ ...item, tied: rankCounts.get(item.rank) > 1 })),
    completed: rounds.length,
    highest: results[0]?.score ?? null,
    record: results.length ? [board, rounds.find((r) => r.score === results[0].score).id].join('/') : '',
    position: forName ? results.find((row) => row.nickname.toLowerCase() === forName.toLowerCase())?.rank ?? null : null,
  }
}

export function newEvent(name, seed) {
  return { id: randomUUID(), name, seed }
}

export function openStore(file) {
  mkdirSync(dirname(file), { recursive: true })
  let data = existsSync(file) ? JSON.parse(readFileSync(file, 'utf8')) : {
    version: 1, paused: false, resetSeconds: 12, daily: null,
    event: newEvent('Vault Rush Tournament', defaultSeed(randomUUID())), rounds: [],
  }
  if (data.version !== 1 || !Array.isArray(data.rounds) || !validSeed(data.event?.seed) ||
      !Number.isInteger(data.resetSeconds) || data.resetSeconds < 5 || data.resetSeconds > 120) {
    throw new Error('Arena data file could not be validated')
  }
  function save(next) {
    const temp = file + '.pending'
    const fd = openSync(temp, 'w', 0o600)
    try {
      writeFileSync(fd, JSON.stringify(next))
      fsyncSync(fd)
    } finally {
      closeSync(fd)
    }
    renameSync(temp, file)
    data = next
  }
  if (!existsSync(file)) save(data)
  return { get data() { return data }, save }
}
