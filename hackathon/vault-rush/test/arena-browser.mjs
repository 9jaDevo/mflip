import assert from 'node:assert/strict'
import { once } from 'node:events'
import { networkInterfaces } from 'node:os'
import { performance } from 'node:perf_hooks'
import { mkdtemp, mkdir, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { chromium, devices } from 'playwright'
import { createArena } from '../arena/server.mjs'

const dir = await mkdtemp(join(tmpdir(), 'vault-rush-browser-'))
const evidence = fileURLToPath(new URL('../evidence/arena/', import.meta.url))
const capture = process.argv.includes('--capture')
const issues = []
const external = []
let offset = 0
let app
let browser
try {
  app = await createArena({ file: join(dir, 'scores.json'), clock: () => performance.now() + offset,
    report: (message) => issues.push(message) })
  app.server.listen(0, '0.0.0.0')
  await once(app.server, 'listening')
  const port = app.server.address().port
  const path = ':' + port + '/vault-rush/arena/'
  const url = 'http://127.0.0.1' + path
  const lan = Object.values(networkInterfaces()).flat().find((addr) => addr.family === 'IPv4' && !addr.internal)
  const spectatorUrl = lan ? 'http://' + lan.address + path : url
  if (lan) {
    const admin = await fetch(spectatorUrl + 'api/organizer', { headers: { Authorization: 'Bearer ' + app.key } })
    assert.equal(admin.status, 403)
    assert.equal((await fetch(spectatorUrl + 'organizer/')).status, 403)
  }
  assert.equal((await fetch(url + 'arena.engine.cjs')).status, 404)
  if (capture) await mkdir(evidence, { recursive: true })
  browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || undefined })
  async function context(options = {}, record = false) {
    const ctx = await browser.newContext({ ...options,
      ...(capture && record ? { recordVideo: { dir: evidence, size: options.viewport } } : {}) })
    await ctx.route('**/*', (route) => {
      if (route.request().url().startsWith('data:') || [url, spectatorUrl].some((base) =>
        new URL(route.request().url()).origin === new URL(base).origin)) return route.continue()
      external.push(route.request().url())
      return route.abort()
    })
    ctx.on('page', (page) => page.on('pageerror', (e) => issues.push(e.message)))
    return ctx
  }
  const still = (page, name) => capture ? page.screenshot({ path: join(evidence, name), fullPage: true }) : Promise.resolve()
  const hold = (page, ms) => capture ? page.waitForTimeout(ms) : Promise.resolve()
  const admin = await context({ viewport: { width: 1400, height: 950 } })
  const control = await admin.newPage()
  await control.goto(url + 'organizer/')
  await control.getByLabel('Code shown in the Arena terminal').fill(app.key)
  await control.getByRole('button', { name: 'Unlock' }).click()
  await control.getByLabel('Next Challenger reset').fill('5')
  await control.getByRole('button', { name: 'Save booth settings' }).click()
  await control.getByText('Booth settings saved.').waitFor()
  await control.getByLabel('Current UTC day’s board seed').fill('1409')
  await control.getByRole('button', { name: 'Set daily board' }).click()
  await control.getByText('Daily board saved.').waitFor()
  await still(control, 'organizer.png')
  await admin.close()

  const station = await context({ viewport: { width: 1440, height: 900 } }, true)
  const page = await station.newPage()
  const monitor = await context({ viewport: { width: 1280, height: 720 } }, true)
  const display = await monitor.newPage()
  await display.goto(spectatorUrl + 'display/')
  const fullscreen = display.getByRole('button', { name: 'Fullscreen' })
  await fullscreen.click()
  await display.waitForFunction(() => !!document.fullscreenElement)
  await page.goto(url)
  await still(page, 'desktop-entry.png')
  await page.getByLabel('Nickname').fill('Aster')
  await page.getByRole('button', { name: 'Start round' }).click()
  await display.getByText('At the vault · Aster').waitFor()
  const tile = (i) => page.locator('.vault').nth(i)
  const ready = () => page.locator('.vault[aria-disabled="false"]').first().waitFor()
  await page.getByLabel('Vault board').waitFor()
  await page.getByText(/Memorize the opening/).waitFor()
  const layout = await page.locator('.vault').evaluateAll((buttons) => buttons.map((button) =>
    button.getAttribute('aria-label').split(', ')[1]))
  assert.equal(new Set(layout).size, 6)
  await ready()
  await station.setOffline(true)
  await page.getByText('Connection interrupted. Reconnecting…').waitFor()
  await still(page, 'network-recovery.png')
  await hold(page, 1300)
  await station.setOffline(false)
  await page.getByText(/Find a pair/).waitFor()
  await tile(5).click()
  await page.getByText(/Ice broken/).waitFor()
  const wrong = layout.findIndex((relic) => relic !== layout[0])
  await tile(0).click()
  await tile(wrong).click()
  await page.getByText(/Different relics/).waitFor()
  await ready()
  for (const [index, relic] of [...new Set(layout)].entries()) {
    const [a, b] = layout.flatMap((name, i) => name === relic ? [i] : [])
    await tile(a).click()
    await hold(page, 300)
    await tile(b).click()
    if (index === 2) {
      const marked = page.locator('.vault.warning')
      await marked.first().waitFor()
      const targets = await marked.evaluateAll((buttons) => buttons
        .sort((a, b) => Number(a.dataset.swapOrder) - Number(b.dataset.swapOrder))
        .map((button) => Number(button.getAttribute('aria-label').match(/Vault (\d+)/)[1]) - 1))
      const moving = targets.map((target) => layout[target])
      targets.forEach((_, i) => { layout[targets[(i + 1) % targets.length]] = moving[i] })
      await still(page, 'desktop-play.png')
      await page.getByText(/Sentinel moved/).waitFor()
    }
    if (index < 5) {
      await page.waitForFunction((count) => document.querySelectorAll('.vault.matched').length === count, (index + 1) * 2)
      await ready()
    }
  }
  await page.getByRole('heading', { name: 'Sentinel defeated' }).waitFor()
  await page.getByText(/Best position #1/).waitFor()
  await display.getByText('NEW RECORD').waitFor()
  await display.locator('#completed').getByText('1 round').waitFor()
  await still(display, 'fullscreen-leaderboard.png')
  await still(page, 'desktop-result.png')
  await page.getByRole('button', { name: 'Next Challenger' }).click()
  assert.equal(await page.getByLabel('Nickname').inputValue(), '')
  assert.equal(await page.locator('#score').textContent(), '0')
  assert.equal(await page.locator('.vault.open').count(), 0)

  const phone = await context({ ...devices['iPhone 13'], reducedMotion: 'reduce' })
  const mobile = await phone.newPage()
  await mobile.goto(url)
  await mobile.getByLabel('Nickname').fill('Cobalt')
  await mobile.getByRole('button', { name: 'Start round' }).tap()
  await mobile.getByText(/Memorize the opening/).waitFor()
  assert.equal(await mobile.evaluate(() => document.documentElement.scrollWidth === innerWidth), true)
  await still(mobile, 'mobile-play.png')
  offset += 80000
  await mobile.getByRole('heading', { name: 'Time ran out' }).waitFor()
  await display.locator('#completed').getByText('2 rounds').waitFor()
  await mobile.getByLabel('Nickname').waitFor({ timeout: 8500 })
  assert.equal(await mobile.getByLabel('Nickname').inputValue(), '')
  assert.equal(await mobile.locator('.vault.open').count(), 0)
  for (let i = 0; i < 8; i++) {
    const entered = await fetch(url + 'api/start', {
      method: 'POST', headers: { 'Content-Type': 'application/json', Origin: new URL(url).origin },
      body: JSON.stringify({ mode: 'daily', nickname: 'Booth QA ' + (i + 1) }),
    })
    assert.equal(entered.status, 201)
    const { ticket } = await entered.json()
    offset += 80000
    const completed = await fetch(url + 'api/round', { headers: { Authorization: 'Bearer ' + ticket } })
    assert.equal((await completed.json()).outcome, 'timeExpired')
  }
  await display.locator('#completed').getByText('10 rounds').waitFor()
  assert.equal(await display.locator('.standings li').count(), 10)
  assert.ok(await display.locator('.standings li').last()
    .evaluate((item) => item.getBoundingClientRect().bottom <= window.innerHeight))
  await still(display, 'fullscreen-top-ten.png')
  assert.deepEqual(issues, [])
  assert.deepEqual(external, [])
  for (const [ctx, tab, name] of [[station, page, 'arena-playthrough.webm'], [monitor, display, 'arena-spectator.webm']]) {
    const video = tab.video()
    await ctx.close()
    if (video) await video.saveAs(join(evidence, name))
  }
  const report = 'Browser checks passed: real-time gameplay in Chrome, mobile touch emulation, fullscreen, manual and timed reset, disconnect and reconnect, live scores, zero external requests or JS errors. ' +
    (lan ? 'Spectator used a separate browser context through the laptop’s LAN IP. LAN organizer access was rejected.' :
      'No LAN adapter was available. Spectator used a separate context on loopback.')
  if (capture) await writeFile(join(evidence, 'browser-results.txt'), report + '\n')
  console.log(report)
} finally {
  await browser?.close()
  if (app?.server.listening) await new Promise((done) => app.server.close(done))
  await rm(dir, { recursive: true, force: true })
}
