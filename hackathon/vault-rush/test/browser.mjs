import assert from 'node:assert/strict'
import { mkdir, writeFile, readFile } from 'node:fs/promises'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { fileURLToPath, pathToFileURL } from 'node:url'

const { chromium, devices } = await import(process.env.MFLIP_PLAYWRIGHT
  ? pathToFileURL(process.env.MFLIP_PLAYWRIGHT).href : 'playwright')
const root = fileURLToPath(new URL('../', import.meta.url))
const evidence = fileURLToPath(new URL('../evidence/', import.meta.url))
const capture = process.argv.includes('--capture')
const url = 'http://127.0.0.1:4178/vault-rush/?board=1409'
const server = spawn(process.execPath, ['tool/serve.mjs'], { cwd: root, stdio: ['ignore', 'pipe', 'inherit'] })
let browser
try {
  await Promise.race([
    once(server.stdout, 'data'),
    once(server, 'exit').then(([code]) => { throw new Error('Server exited ' + code) }),
  ])
  await mkdir(evidence, { recursive: true })
  browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || undefined,
    args: ['--no-sandbox'],
  })
  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    permissions: ['clipboard-read', 'clipboard-write'],
    ...(capture && { recordVideo: { dir: evidence, size: { width: 1440, height: 900 } } }),
  })
  const page = await context.newPage()
  const errors = []
  const outbound = []
  page.on('pageerror', (error) => errors.push(error.message))
  page.on('request', (request) => {
    if (!request.url().startsWith('http://127.0.0.1:4178/') && !request.url().startsWith('data:')) {
      outbound.push(request.url())
    }
  })
  const screenshot = async (name, target = page) => {
    if (capture) await target.screenshot({ path: evidence + name + '.png', fullPage: true })
  }
  const hold = (ms) => capture ? page.waitForTimeout(ms) : Promise.resolve()
  const tile = (n) => page.locator('.vault').nth(n)
  const ready = () => page.waitForFunction(() => [...document.querySelectorAll('.vault')].some(
    (button) => button.getAttribute('aria-disabled') === 'false'))
  await page.goto(url)
  await page.getByRole('button', { name: 'Start Vault Rush' }).waitFor()
  await screenshot('01-desktop-entry')
  await hold(2200)
  await page.getByRole('button', { name: 'Start Vault Rush' }).focus()
  await page.keyboard.press('Enter')
  await page.getByText('Study the relics before the vaults close.', { exact: true }).waitFor()
  const readLayout = () => page.locator('.vault').evaluateAll((buttons) =>
    buttons.map((b) => b.getAttribute('aria-label').split(', ')[1]))
  const original = await readLayout()
  assert.equal(new Set(original).size, 6)
  const layout = [...original]
  await screenshot('02-opening-peek')
  await ready()
  assert.ok((await readLayout()).every((relic) => relic === 'closed'))
  assert.equal(await tile(0).evaluate((element) => element === document.activeElement), true)
  await page.keyboard.press('ArrowRight')
  assert.equal(await tile(1).evaluate((element) => element === document.activeElement), true)
  await tile(5).click()
  await page.getByText('Ice broken.', { exact: false }).waitFor()
  assert.equal(await tile(5).getAttribute('aria-label'), 'Vault 6, closed')
  const wrong = layout.findIndex((relic) => relic !== layout[0])
  await tile(0).click()
  await tile(wrong).click()
  await page.getByText('Different relics.', { exact: false }).waitFor()
  await ready()
  await hold(900)
  for (const [index, relic] of [...new Set(original)].entries()) {
    const pair = layout.flatMap((value, i) => value === relic ? [i] : [])
    await tile(pair[0]).click()
    await hold(500)
    await tile(pair[1]).click()
    if (index === 2) {
      const marked = page.locator('.vault.warning')
      await marked.first().waitFor()
      const targets = await marked.evaluateAll((buttons) =>
        buttons.sort((a, b) => Number(a.dataset.swapOrder) - Number(b.dataset.swapOrder))
          .map((button) => Number(button.getAttribute('aria-label').match(/Vault (\d+)/)[1]) - 1))
      assert.ok(targets.length >= 2 && targets.length <= 4)
      const moving = targets.map((target) => layout[target])
      targets.forEach((_, index) => {
        layout[targets[(index + 1) % targets.length]] = moving[index]
      })
      await screenshot('03-sentinel-telegraph')
      await page.getByText('The Sentinel moved those relics.').waitFor()
    }
    if (index < 5) await ready()
    if (index === 3) await screenshot('04-combo-and-matched-vaults')
    await hold(650)
  }
  await page.getByRole('heading', { name: 'Sentinel defeated' }).waitFor()
  assert.ok(Number((await page.locator('#final-score').textContent()).replaceAll(',', '')) > 0)
  assert.match(await page.locator('#result-detail').textContent(), /6 \/ 6 pairs · 6×/)
  await screenshot('05-score-and-rematch')
  await hold(2400)
  await page.getByRole('button', { name: 'Copy board link' }).click()
  assert.equal(await page.evaluate(() => navigator.clipboard.readText()), url)
  await page.getByRole('button', { name: 'Replay same board' }).click()
  assert.deepEqual(await readLayout(), original)
  assert.deepEqual(errors, [])
  assert.deepEqual(outbound, [])
  await hold(1800)
  const video = page.video()
  await context.close()
  if (video) await video.saveAs(evidence + 'vault-rush-gameplay.webm')

  const mobileContext = await browser.newContext({ ...devices['iPhone 13'], reducedMotion: 'reduce' })
  const mobile = await mobileContext.newPage()
  await mobile.clock.install()
  await mobile.goto(url)
  await mobile.getByRole('button', { name: 'Start Vault Rush' }).tap()
  assert.equal(await mobile.locator('.cover img').evaluate((node) => getComputedStyle(node).animationName), 'none')
  assert.equal(await mobile.evaluate(() => document.documentElement.scrollWidth === innerWidth), true)
  await mobile.clock.runFor(4200)
  await mobile.locator('.vault').nth(0).tap()
  await mobile.clock.runFor(190)
  await screenshot('06-mobile-touch-round', mobile)
  await mobile.clock.fastForward(76000)
  await mobile.getByRole('heading', { name: 'Time ran out' }).waitFor()
  await mobile.getByRole('button', { name: 'New board' }).tap()
  await mobile.locator('#time').getByText('75', { exact: true }).waitFor()
  await mobileContext.close()

  if (capture) {
    const thumb = await browser.newPage({ viewport: { width: 1280, height: 720 } })
    const background = (await readFile(new URL('../web/art/temple.avif', import.meta.url))).toString('base64')
    const guardian = (await readFile(new URL('../web/art/sentinel.avif', import.meta.url))).toString('base64')
    await thumb.setContent('<title>Vault Rush thumbnail</title><style>body{margin:0;background:#180f22;color:#f5d89d;font-family:Georgia}.frame{height:720px;display:grid;grid-template-columns:57% 43%;align-items:center;position:relative;isolation:isolate;background:linear-gradient(90deg,#170d22 10%,#170d2277),url(data:image/avif;base64,' + background + ') center/cover}.type{padding-left:86px;z-index:1}p{font:700 28px system-ui;letter-spacing:8px;color:#a3f6dd}h1{font-size:128px;margin:13px 0;line-height:.82}em{color:#a3f6dd}.portrait{width:100%;height:100%;object-fit:cover;object-position:55%;mask-image:linear-gradient(to right,transparent,#000 25%)}</style><div class="frame"><div class="type"><p>mFLIP · EVENT EDITION</p><h1>Vault<br><em>Rush</em></h1><p>OUTWIT THE SENTINEL</p></div><img class="portrait" alt="" src="data:image/avif;base64,' + guardian + '"></div>')
    await thumb.screenshot({ path: evidence + 'youtube-thumbnail.png' })
    await thumb.close()
  }
  const result = 'Passed desktop keyboard, frost, mismatch, combos, guardian swap, win, clipboard, deterministic replay; mobile touch, reduced motion, timeout and reset. No outbound requests or page errors in desktop run.\n'
  await writeFile(evidence + 'browser-results.txt', result)
  console.log(result)
} finally {
  await browser?.close()
  server.kill()
}
