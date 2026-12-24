// Run from the repository root under Firebase emulators:exec with the demo project.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { resolve } from 'node:path';
import { once } from 'node:events';
import { createRequire } from 'node:module';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const projectId = 'demo-mflip-l2a';
assert.equal(process.env.GCLOUD_PROJECT, projectId);
assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, '127.0.0.1:9099');
assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^127\.0\.0\.1:\d+$/);
const env = {
  SystemRoot: process.env.SystemRoot,
  PATH: process.env.PATH,
  GCLOUD_PROJECT: projectId,
  FIREBASE_AUTH_EMULATOR_HOST: process.env.FIREBASE_AUTH_EMULATOR_HOST,
  FIRESTORE_EMULATOR_HOST: process.env.FIRESTORE_EMULATOR_HOST,
  PORT: '8797',
  MFLIP_ENABLE_SPONSOR_QA: 'true',
  MFLIP_ENABLE_REFERRAL_QA: 'true',
  MFLIP_QA_WEB_ARTIFACT_DIRECTORY: resolve('website/review/l2a-play-build'),
};
const base = 'http://127.0.0.1:8797';
assert.equal(await fetch(base + '/healthz', { signal: AbortSignal.timeout(1000) })
  .then(() => true, () => false), false, 'QA port already in use');
const child = spawn(process.execPath, ['server/wallet/http.mjs'], { env, stdio: 'inherit' });
const finished = once(child, 'exit');
const request = (path, data, token, headers = {}) => fetch(base + path, {
  method: data === undefined ? 'GET' : 'POST',
  headers: { ...headers, ...(token ? { authorization: 'Bearer ' + token } : {}),
    ...(data === undefined ? {} : { 'content-type': 'application/json' }) },
  body: data === undefined ? undefined : JSON.stringify(data),
  signal: AbortSignal.timeout(5000),
});
async function check(expected, path, data, token, headers) {
  const response = await request(path, data, token, headers);
  assert.equal(response.status, expected, path);
  return response;
}
async function identity(admin = false) {
  const email = randomUUID() + '@qa.invalid';
  const password = randomUUID();
  const account = await getAuth().createUser({ email, password });
  if (admin) await getAuth().setCustomUserClaims(account.uid, { sponsorAdmin: true });
  const response = await check(200, '/sponsors/session', { email, password });
  const session = await response.json();
  assert.equal(session.admin, admin);
  return session.token;
}
async function mobileBrowser(id, code) {
  const require = createRequire(new URL('../../website/package.json', import.meta.url));
  const { chromium, devices } = require('playwright');
  const browser = await chromium.launch({ channel: 'chrome', args: ['--enable-unsafe-swiftshader'] });
  try {
    const context = await browser.newContext(devices['Pixel 7']);
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/c/' + id);
    await page.waitForFunction(() => performance.getEntriesByName('mflip-playable').length > 0);
    await page.screenshot({ path: 'website/review/l2a-local-challenge-ready.png' });
    await page.locator('flt-semantics-placeholder').click({ force: true, timeout: 5000 });
    const play = page.getByRole('button', { name: /Play now/ });
    await play.tap({ timeout: 8000 });
    await play.waitFor({ state: 'hidden' });
    await page.screenshot({ path: 'website/review/l2a-local-gameplay.png' });
    await page.goto(base + '/r/' + code);
    await page.getByRole('link', { name: 'Try the vaults in your browser' }).tap();
    await page.waitForURL('**/play');
    await page.waitForFunction(() => performance.getEntriesByName('mflip-playable').length > 0);
    assert.deepEqual(errors, []);
  } finally {
    await browser.close();
  }
}
try {
  let health;
  for (let i = 0; i < 30 && !health; i++) {
    health = await request('/healthz').catch(() => null);
    if (!health) await delay(200);
  }
  assert.equal(health?.status, 200);
  assert.equal(health.headers.get('cache-control'), 'no-store');
  initializeApp({ projectId });
  await check(401, '/wallet');
  await check(401, '/wallet', undefined, 'invalid-token');
  await check(503, '/providers/admob');
  await check(200, '/sponsor-portal/');
  const catalog = await (await check(200, '/sponsors/catalog')).json();
  assert.equal(catalog.sandboxCheckout, false);
  const advertiser = await identity();
  const moderator = await identity(true);
  await check(403, '/sponsors/admin-list', { state: 'pending_review' }, advertiser);
  await check(200, '/sponsors/admin-list', { state: 'pending_review' }, moderator);
  await check(404, '/leaderboard', {}, advertiser);
  const { id } = await (await check(201, '/challenges', {
    name: 'Local QA', level: 10, version: 1, points: 2000, combo: 5, misses: 2, seed: 41,
  }, advertiser)).json();
  const challenge = await check(200, '/c/' + id);
  assert.match(await challenge.text(), /og:title.*Local QA/);
  assert.equal(challenge.headers.get('cache-control'), 'no-store');
  await check(200, '/main.dart.js');
  await check(404, '/c/unavailable');
  const { code } = await (await check(200, '/invites', {}, advertiser)).json();
  const landing = await check(200, '/r/' + code, undefined, undefined, { 'user-agent': 'Android' });
  assert.match(await landing.text(), /Google Play · Coming soon/);
  assert.match(landing.headers.get('x-robots-tag'), /noindex/);
  assert.match(await (await check(200, '/r/' + code + '/play')).text(), /mflip-challenge/);
  if (process.argv.includes('--browser')) await mobileBrowser(id, code);
  let limited;
  for (let i = 0; i < 122 && !limited; i++) {
    const response = await request('/r/unavailable');
    if (response.status === 429) limited = response;
    else assert.equal(response.status, 404);
    await response.text();
  }
  assert.ok(limited, 'local referral lookup limiter must reject excess requests');
  assert.equal(limited.headers.get('retry-after'), '60');
  console.log('QA checks passed for health, auth, role isolation, inactive providers, challenge, referral and local limits.');
} finally {
  child.kill();
  await finished;
}
await assert.rejects(fetch(base + '/healthz', { signal: AbortSignal.timeout(1000) }));
