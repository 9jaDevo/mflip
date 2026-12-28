import { byId, query, request } from './common.js'
let token
let busy = false
const status = byId('organizer-status')

function render(state) {
  byId('seconds').value = state.resetSeconds
  byId('pause').checked = state.paused
  byId('daily-seed').value = state.dailySeed
  byId('event-name').value = state.event.name
  byId('event-seed').value = state.event.seed
}

async function act(action) {
  if (busy) return
  busy = true
  try { await action() }
  catch (error) { status.textContent = error.status ? error.message : 'Booth connection unavailable.' }
  finally { busy = false }
}

function change(body, message) {
  return act(async () => {
    render(await query('organizer', { token, body }))
    status.textContent = message
  })
}

byId('unlock').addEventListener('submit', (event) => {
  event.preventDefault()
  void act(async () => {
    const code = byId('pass').value.trim()
    byId('pass').value = ''
    render(await query('organizer', { token: code }))
    token = code
    byId('unlock').hidden = true
    byId('controls').hidden = false
    status.textContent = 'Controls unlocked on this laptop.'
  })
})
byId('settings').addEventListener('submit', (event) => {
  event.preventDefault()
  void change({ action: 'settings', paused: byId('pause').checked, resetSeconds: byId('seconds').valueAsNumber }, 'Booth settings saved.')
})
byId('daily').addEventListener('submit', (event) => {
  event.preventDefault()
  void change({ action: 'daily', seed: byId('daily-seed').valueAsNumber }, 'Daily board saved.')
})
byId('event').addEventListener('submit', (event) => {
  event.preventDefault()
  void change({ action: 'event', name: byId('event-name').value, seed: byId('event-seed').valueAsNumber }, 'Tournament created.')
})
const moderatorMode = () => byId('moderation-mode').value
byId('remove-button').addEventListener('click', () => {
  void change({ action: 'remove', mode: moderatorMode(), nickname: byId('remove').value }, 'Nickname removed from this board.')
})
byId('moderation').addEventListener('submit', (event) => {
  event.preventDefault()
  const confirm = byId('confirm').value
  byId('confirm').value = ''
  void change({ action: 'reset', mode: moderatorMode(), confirm }, 'This board’s standings were reset.')
})
byId('csv').addEventListener('click', () => {
  void act(async () => {
    const response = await request('export', { token })
    const download = document.createElement('a')
    download.href = URL.createObjectURL(await response.blob())
    download.download = 'vault-rush-results.csv'
    download.click()
    setTimeout(() => URL.revokeObjectURL(download.href), 1000)
    status.textContent = 'Results export prepared.'
  })
})
