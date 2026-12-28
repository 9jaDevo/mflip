import { makeArt } from './art/sprites.js'

const byId = (id) => document.getElementById(id)
const names = ['Crown', 'Scarab', 'Hourglass', 'Emerald key', 'Phoenix feather', 'Rune orb']
const board = byId('board')
const status = byId('round-status')
const start = byId('start')
const art = makeArt()
const lid = art.lid.toDataURL()
const base = art.base.toDataURL()
const relics = art.relics.map((relic) => relic.toDataURL())
const maxSeed = 2147483646
const url = new URL(location.href)
const sharedSeed = url.searchParams.get('board')
const randomSeed = () => crypto.getRandomValues(new Uint32Array(1))[0] % maxSeed
let seed = /^\d{1,10}$/.test(sharedSeed ?? '') && Number(sharedSeed) < maxSeed
  ? Number(sharedSeed) : randomSeed()
let previousPhase
const bestScores = new Map()

const tiles = Array.from({ length: 12 }, (_, index) => {
  const tile = document.createElement('button')
  tile.type = 'button'
  tile.className = 'vault'
  const baseImage = new Image()
  const relicImage = new Image()
  const lidImage = new Image()
  for (const image of [baseImage, relicImage, lidImage]) image.alt = ''
  baseImage.src = base
  lidImage.src = lid
  baseImage.className = 'base'
  relicImage.className = 'relic'
  lidImage.className = 'lid'
  tile.append(baseImage, relicImage, lidImage)
  tile.addEventListener('click', () => {
    if (tile.getAttribute('aria-disabled') === 'false') window.vaultRushPick(index)
  })
  board.append(tile)
  return { tile, relicImage }
})

board.addEventListener('keydown', (event) => {
  const offsets = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -4, ArrowDown: 4 }
  if (!(event.key in offsets)) return
  const index = tiles.findIndex(({ tile }) => tile === event.target)
  if (index < 0) return
  event.preventDefault()
  const next = (index + offsets[event.key] + tiles.length) % tiles.length
  tiles[next].tile.focus()
})

function begin(newSeed = seed) {
  seed = newSeed
  previousPhase = null
  byId('cover').hidden = true
  byId('results').hidden = true
  byId('share-link').hidden = true
  byId('share-status').textContent = ''
  board.hidden = false
  window.vaultRushStart(seed)
  tiles[0].tile.focus({ preventScroll: true })
}

start.addEventListener('click', () => begin())
byId('rematch').addEventListener('click', () => begin())
byId('fresh').addEventListener('click', () => begin(randomSeed()))
byId('share').addEventListener('click', async () => {
  const link = new URL(location.pathname, location.origin)
  link.searchParams.set('board', seed)
  try {
    await navigator.clipboard.writeText(link.href)
    byId('share-status').textContent = 'Board link copied.'
  } catch {
    const field = byId('share-link')
    field.value = link.href
    field.hidden = false
    field.focus()
    field.select()
    byId('share-status').textContent = 'Copy the selected board link.'
  }
})

function showResult(state) {
  const best = Math.max(bestScores.get(seed) ?? 0, state.score)
  bestScores.set(seed, best)
  if (bestScores.size > 25) bestScores.delete(bestScores.keys().next().value)
  byId('result-title').textContent = state.message
  byId('final-score').textContent = state.score.toLocaleString('en')
  byId('result-detail').textContent = state.pairs + ' / ' + state.total +
    ' pairs · ' + state.combo + '× best combo'
  byId('best').textContent = 'Session best on this board · ' + best.toLocaleString('en')
  board.hidden = true
  byId('results').hidden = false
  byId('result-title').focus({ preventScroll: true })
}

window.vaultRushRender = (json) => {
  const state = JSON.parse(json)
  if (state.ready) {
    start.disabled = false
    start.textContent = 'Start Vault Rush'
    return
  }
  byId('time').textContent = state.seconds
  byId('score').textContent = state.score
  byId('pairs').textContent = state.pairs + ' / ' + state.total
  byId('moves').textContent = state.moves
  if (status.textContent !== state.message) status.textContent = state.message
  if (state.effect) {
    board.dataset.effect = ''
    requestAnimationFrame(() => { board.dataset.effect = state.effect })
  }
  state.slots.forEach(({ relic, matched, frost, swapOrder }, index) => {
    const { tile, relicImage } = tiles[index]
    const open = relic !== null
    if (open && relicImage.getAttribute('src') !== relics[relic]) relicImage.src = relics[relic]
    tile.classList.toggle('open', open)
    tile.classList.toggle('matched', matched)
    tile.classList.toggle('frost', frost)
    tile.classList.toggle('warning', swapOrder > 0)
    if (swapOrder) tile.dataset.swapOrder = swapOrder
    else delete tile.dataset.swapOrder
    tile.setAttribute('aria-disabled', String(state.locked || matched || open))
    const label = 'Vault ' + (index + 1) + (open ? ', ' + names[relic] : ', closed') +
      (matched ? ', matched' : '') + (frost ? ', frost' : '') + (swapOrder ? ', swap position ' + swapOrder : '')
    if (tile.getAttribute('aria-label') !== label) tile.setAttribute('aria-label', label)
  })
  if (state.phase !== previousPhase && ['levelComplete', 'levelFailed'].includes(state.phase)) {
    showResult(state)
  }
  previousPhase = state.phase
}

const engine = document.createElement('script')
engine.src = new URL('./game.dart.js', import.meta.url).href
engine.addEventListener('error', () => {
  byId('load-error').hidden = false
  start.textContent = 'Vault unavailable'
})
document.head.append(engine)
