import { byId, query, renderStandings } from './common.js'
const mode = new URL(location.href).searchParams.get('mode') === 'event' ? 'event' : 'daily'
let signature
let knownRecord
let recordTimer
const champion = document.querySelector('.champion')
const alert = byId('network-status')

byId('fullscreen').addEventListener('click', async () => {
  try {
    if (document.fullscreenElement) await document.exitFullscreen()
    else await document.documentElement.requestFullscreen()
  } catch { alert.textContent = 'Use your browser’s full-screen command.' }
})
document.addEventListener('fullscreenchange', () => {
  byId('fullscreen').textContent = document.fullscreenElement ? 'Exit fullscreen' : 'Fullscreen'
})

async function update() {
  try {
    const state = await query('standings?mode=' + mode)
    signature = renderStandings(state, signature)
    const lead = state.top[0]
    byId('leader').textContent = lead ? lead.nickname + (lead.tied ? ' · tied' : '') : 'The throne is open'
    const message = state.challenger ? 'At the vault · ' + state.challenger :
      state.paused ? 'Play paused' : 'Waiting for the next challenger.'
    if (byId('challenger').textContent !== message) byId('challenger').textContent = message
    if (knownRecord !== undefined && state.record && state.record !== knownRecord?.id &&
        state.highest > (knownRecord?.score ?? -1)) {
      champion.setAttribute('data-record', '')
      byId('record').textContent = 'NEW RECORD'
      clearTimeout(recordTimer)
      recordTimer = setTimeout(() => {
        champion.removeAttribute('data-record')
        byId('record').textContent = 'LEADER'
      }, 3800)
    }
    knownRecord = { id: state.record, score: state.highest ?? -1 }
    if (alert.textContent) alert.textContent = ''
  } catch {
    if (!alert.textContent) alert.textContent = 'Reconnecting to the booth · Showing the last standings'
  } finally {
    setTimeout(update, 700)
  }
}
void update()
