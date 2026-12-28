export const byId = (id) => document.getElementById(id)
export const number = (value) => value.toLocaleString('en')

export async function request(path, { token, body } = {}) {
  const headers = token ? { Authorization: 'Bearer ' + token } : {}
  if (body) headers['Content-Type'] = 'application/json'
  const response = await fetch(new URL('api/' + path, import.meta.url), {
    method: body ? 'POST' : 'GET', body: body ? JSON.stringify(body) : undefined,
    headers, signal: AbortSignal.timeout(3500),
  })
  if (!response.ok) {
    const { error } = await response.json()
    throw Object.assign(new Error(error), { status: response.status })
  }
  return response
}

export const query = async (path, options) => (await request(path, options)).json()

export function renderStandings(state, previous = '') {
  const list = byId('standings')
  const signature = JSON.stringify(state.top)
  if (signature !== previous) {
    const rows = state.top.map((item, index) => {
      const row = document.createElement('li')
      row.style.setProperty('--row', index)
      const rank = document.createElement('span')
      rank.textContent = item.tied ? '=' + item.rank : item.rank
      if (item.tied) rank.setAttribute('aria-label', 'Tied for place ' + item.rank)
      const nickname = document.createElement('b')
      nickname.textContent = item.nickname
      const score = document.createElement('strong')
      score.textContent = number(item.score)
      row.append(rank, nickname, score)
      return row
    })
    list.replaceChildren(...rows)
    list.setAttribute('data-changed', '')
  }
  byId('board-title').textContent = state.name
  byId('empty').hidden = state.top.length > 0
  byId('completed').textContent = state.completed + (state.completed === 1 ? ' round' : ' rounds')
  byId('highest').textContent = 'Top score ' + (state.highest === null ? '—' : number(state.highest))
  return signature
}
