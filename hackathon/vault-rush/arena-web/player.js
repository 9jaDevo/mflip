import { makeArt } from './art/sprites.js'
import { byId, number, query, renderStandings } from './common.js'

const board = byId('board')
const entry = byId('entry')
const list = byId('mode')
const status = byId('round-status')
const art = makeArt()
const lid = art.lid.toDataURL()
const base = art.base.toDataURL()
const icons = art.relics.map((icon) => icon.toDataURL())
const names = ['Crown', 'Scarab', 'Hourglass', 'Emerald key', 'Phoenix feather', 'Rune orb']
const descriptions = { daily: 'Everyone plays the same daily board.',
  event: 'Same starting board for this tournament.', free: 'A new board with no leaderboard entry.' }
const ticketKey = 'vault-rush-arena-ticket'
let ticket
let result = false
let moving = false
let revision = 0
let timer
let scoreSignature
let lastStandings = 0
let loadingStandings = false
try { ticket = sessionStorage.getItem(ticketKey) } catch { /* use tab memory */ }

const tiles = Array.from({ length: 12 }, (_, slot) => {
  const button = document.createElement('button')
  button.type = 'button'
  button.className = 'vault'
  button.setAttribute('aria-disabled', 'true')
  const relic = new Image()
  const bottom = new Image()
  const cap = new Image()
  bottom.src = base
  cap.src = lid
  for (const [image, name] of [[bottom, 'base'], [relic, 'relic'], [cap, 'lid']]) {
    image.className = name
    image.alt = ''
    button.append(image)
  }
  button.addEventListener('click', async () => {
    if (!ticket || moving || button.getAttribute('aria-disabled') !== 'false') return
    moving = true
    revision++
    try { render(await query('pick', { token: ticket, body: { slot } })) }
    catch (error) { status.textContent = error.status ? error.message : 'Connection interrupted. Reconnecting…' }
    finally { moving = false }
  })
  board.append(button)
  return { button, relic }
})
board.addEventListener('keydown', (event) => {
  const offset = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -4, ArrowDown: 4 }[event.key]
  const current = tiles.findIndex(({ button }) => button === event.target)
  if (!offset || current < 0) return
  event.preventDefault()
  tiles[(current + offset + tiles.length) % tiles.length].button.focus()
})

function cacheTicket(value) {
  ticket = value
  try {
    if (value) sessionStorage.setItem(ticketKey, value)
    else sessionStorage.removeItem(ticketKey)
  } catch { /* current tab keeps the round in memory */ }
}

function reset() {
  clearInterval(timer)
  cacheTicket(null)
  revision++
  result = false
  byId('result').hidden = true
  board.hidden = true
  for (const { button, relic } of tiles) {
    button.className = 'vault'
    button.setAttribute('aria-disabled', 'true')
    button.removeAttribute('aria-label')
    delete button.dataset.swapOrder
    relic.removeAttribute('src')
  }
  entry.hidden = false
  byId('nickname').value = ''
  byId('time').textContent = '75'
  byId('score').textContent = '0'
  byId('pairs').textContent = '0 / 6'
  byId('combo').textContent = '0×'
  status.textContent = 'Ready for the next challenger.'
  byId('nickname').focus()
}

function render(state) {
  byId('time').textContent = state.seconds
  byId('score').textContent = number(state.score)
  byId('pairs').textContent = state.pairs + ' / 6'
  byId('combo').textContent = state.combo + '×'
  const message = state.message + (state.outcome ? '' : ' · ' + state.moves + ' moves left')
  if (status.textContent !== message) status.textContent = message
  if (state.outcome) {
    if (result) return
    result = true
    board.hidden = true
    entry.hidden = true
    byId('result').hidden = false
    byId('result-title').textContent = state.message
    byId('final-score').textContent = number(state.score)
    byId('position').textContent = state.ranking ?
      state.nickname + ' · Best position #' + state.ranking.position + ' · ' + state.board :
      state.nickname + ' · Free Play result'
    if (state.ranking && list.value === state.mode) {
      scoreSignature = renderStandings({ ...state.ranking, name: state.board }, scoreSignature)
    }
    const cutoff = Date.now() + state.resetSeconds * 1000
    const countdown = () => {
      const seconds = Math.ceil((cutoff - Date.now()) / 1000)
      if (seconds <= 0) reset()
      else byId('reset-status').textContent = 'Next challenger in ' + seconds + 's'
    }
    countdown()
    timer = setInterval(countdown, 250)
    byId('result-title').focus({ preventScroll: true })
    return
  }
  entry.hidden = true
  board.hidden = false
  state.slots.forEach((slot, index) => {
    const { button, relic } = tiles[index]
    const open = slot.relic !== null
    if (open && relic.getAttribute('src') !== icons[slot.relic]) relic.src = icons[slot.relic]
    if (!open) relic.removeAttribute('src')
    button.classList.toggle('open', open)
    button.classList.toggle('matched', slot.matched)
    button.classList.toggle('frost', slot.frost)
    button.classList.toggle('warning', slot.swapOrder > 0)
    if (slot.swapOrder) button.dataset.swapOrder = slot.swapOrder
    else delete button.dataset.swapOrder
    button.setAttribute('aria-disabled', String(state.locked || slot.matched || open))
    button.setAttribute('aria-label', 'Vault ' + (index + 1) +
      (open ? ', ' + names[slot.relic] : ', closed') + (slot.matched ? ', matched' : '') +
      (slot.frost ? ', frost' : '') + (slot.swapOrder ? ', swap position ' + slot.swapOrder : ''))
  })
}

list.addEventListener('change', () => {
  byId('mode-info').textContent = descriptions[list.value]
  lastStandings = 0
})
byId('next').addEventListener('click', reset)
entry.addEventListener('submit', async (event) => {
  event.preventDefault()
  if (moving || ticket) return
  moving = true
  byId('start').disabled = true
  try {
    const started = await query('start', { body: { mode: list.value, nickname: byId('nickname').value } })
    cacheTicket(started.ticket)
    render(started.state)
    tiles[0].button.focus({ preventScroll: true })
  } catch (error) {
    status.textContent = error.status ? error.message : 'Booth connection unavailable. Try again.'
  } finally {
    moving = false
    byId('start').disabled = false
  }
})

async function refreshScores() {
  if (loadingStandings) return
  loadingStandings = true
  const mode = list.value === 'free' ? 'daily' : list.value
  try {
    const table = await query('standings?mode=' + mode)
    if ((list.value === 'free' ? 'daily' : list.value) === mode) {
      scoreSignature = renderStandings(table, scoreSignature)
    }
  } catch { /* keep the last table until the booth reconnects */ }
  finally { loadingStandings = false }
}

async function poll() {
  const generation = revision
  try {
    if (ticket && !result && !moving) {
      const state = await query('round', { token: ticket })
      if (generation === revision) render(state)
    }
  } catch (error) {
    if (generation === revision) {
      if (error.status === 404) reset()
      status.textContent = error.status ? error.message : 'Connection interrupted. Reconnecting…'
    }
  } finally {
    if (Date.now() - lastStandings > 1100) {
      lastStandings = Date.now()
      void refreshScores()
    }
    setTimeout(poll, ticket && !result ? 110 : 450)
  }
}
void poll()
