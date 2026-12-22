import { generateLevel } from './level-generator.mjs';
import { randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { SettlementError } from './ledger.mjs';

import { isAlias, quota } from './referrals.mjs';

const levels = JSON.parse(readFileSync(new URL('../../assets/levels/levels_1_to_20.json', import.meta.url)));
export const origin = 'https://play.mflipgame.com';
const opaque = () => randomBytes(24).toString('base64url');
const validId = value => typeof value === 'string' && /^[A-Za-z0-9_-]{32}$/.test(value);
const integer = (n, max) => Number.isSafeInteger(n) && n >= 0 && n <= max;
export async function createChallenge(store, uid, data, now = Date.now()) {
  const { level, seed, name, points, combo, misses, version } = data;
  const config = version === 2 ? generateLevel(level) : levels.find(row => row.levelId === level);
  if (!uid || !config || ![1,2].includes(version) || (version === 2 && seed !== config.canonicalSeed) || Object.keys(data).length !== 7 ||
      typeof name !== 'string' || !name.trim() || [...name].length > 32 ||
      /[\p{Cc}\p{Cs}\p{Bidi_Control}<>]/u.test(name) ||
      !integer(seed, 2147483645) || !integer(points, (config.activeSlots ?? config.rows * config.cols) * 175) ||
      points % 50 || !integer(combo, 12) || !integer(misses, 100)) {
    throw new SettlementError(400, 'invalid challenge');
  }
  const id = opaque(), token = opaque(), expires = now + 7 * 86400000;
  const payload = { name:name.trim(), seed, points, combo, misses, version, token,
    config:{ ...config, timerSec:60 } };
  await store.run(async tx => {
    await quota(tx, uid, 'CHALLENGES', now, 60);
    tx.set('challenge:'+id, { payload, expires });
    tx.set('invite:'+token, { uid, expires, created:now });
  });
  return { id };
}

export async function loadChallenge(store, id, now = Date.now()) {
  if (!validId(id)) return null;
  const row = await store.run(async tx => {
    const challenge = await tx.get('challenge:'+id);
    if (!challenge?.payload) return null;
    const invite = await tx.get('invite:'+challenge.payload.token);
    if (!invite || invite.disabled) return null;
    try { await tx.assertActive?.(invite.uid); }
    catch (error) { if (error.status === 410) return null; throw error; }
    return challenge;
  });
  return row?.expires > now && [1,2].includes(row.payload.version) ? row.payload : null;
}

export function practicePage(template, token) {
  if (!validId(token) && !isAlias(token)) throw new SettlementError(404, 'invalid invite');
  const data = { version:1, practice:true, token, name:'Vault practice', points:0,
    seed:1, config:{ ...levels[0], timerSec:60 } };
  return template.replace('<!--CHALLENGE-->', () =>
    `<meta name="mflip-challenge" content="${escape(JSON.stringify(data))}">`);
}

export function landing(token, code, agent, env = process.env) {
  if (!(isAlias(token) && token === code) && !(validId(token) && /^[0-9A-F]{12}$/.test(code))) throw new SettlementError(404,'invalid invite');
  const android = /Android/i.test(agent);
  const [label, destination] = android ? ['Google Play', env.MFLIP_PLAY_URL]
    : /iPhone|iPad|iPod/i.test(agent) ? ['App Store', env.MFLIP_IOS_URL]
    : /Windows/i.test(agent) ? ['Play Games on PC', env.MFLIP_PC_URL] : ['Native app', null];
  let cta = label + ' · Coming soon';
  if (destination && URL.canParse(destination)) {
    const url = new URL(destination);
    const allowed = android ? url.host === 'play.google.com' && url.pathname === '/store/apps/details' &&
      url.searchParams.getAll('id').join() === 'com.mflip.game'
      : label === 'App Store' ? url.host === 'apps.apple.com' && /\/id\d+$/.test(url.pathname)
      : url.host === 'play.google.com' && url.pathname.startsWith('/googleplaygames');
    if (allowed && url.protocol === 'https:' && !url.username && !url.password && !url.hash) {
      const params = new URLSearchParams({utm_source:'mflip',utm_medium:'invite',utm_campaign:'friends',ref:token});
      for (const [key,value] of params) url.searchParams.set(key,value);
      if (android) url.searchParams.set('referrer',params.toString());
      cta = `<a href="${escape(url.href)}">Get mFlip on ${label}</a>`;
    }
  }
  return `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>mFlip · A vault invitation</title><style>
body{margin:0;background:radial-gradient(ellipse at top,#513123,#17101e 70%);color:#ffe1a4;font:18px/1.55 system-ui;display:grid;place-items:center;min-height:100svh}
main{margin:16px;max-width:440px;padding:28px;text-align:center;border:1px solid #ac784a;border-radius:28px;background:#211825}
p{color:#f3e8da}strong{color:#89f3d8;letter-spacing:3px}a{display:block;border-radius:28px;padding:13px;background:#89f3d8;color:#152420;font-weight:bold;text-decoration:none;margin:18px 0}
</style><main><strong>mFlip</strong><h1>You're invited!</h1>
<p>Each of you can earn 250 Vault Coins and a Flash Peek after we verify your first install and Level 1 clear in the app ${isAlias(code) ? 'within 30 days of installation' : 'before the invite expires'}.</p>
Invite code<br><strong>${code}</strong><p>QA preview · Live rewards are off.</p>${cta}
<a href="/r/${token}/play">Try the vaults in your browser</a>
<small>Practice only · No install or sign-in needed</small></main></html>`;
}

function escape(value) {
  return value.replaceAll('&','&amp;').replaceAll('"','&quot;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll("'",'&#39;');
}
export function socialPage(template, id, payload) {
  if (!validId(id)) throw new SettlementError(404,'invalid link');
  const url = origin+'/c/'+id;
  const title = escape(payload.name)+' challenges you • '+payload.points+' match points | mFlip';
  const description = 'Unverified campaign target. Match the same vaults in 60 seconds. No install or sign-in.';
  return template.replace('<!--CHALLENGE-->', () => `
<link rel="canonical" href="${url}">
<meta property="og:url" content="${url}">
<meta property="og:type" content="website">
<meta property="og:title" content="${title}">
<meta property="og:description" content="${description}">
<meta property="og:image" content="${origin}/challenge.jpg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${title}">
<meta name="twitter:description" content="${description}">
<meta name="twitter:image" content="${origin}/challenge.jpg">
<meta name="mflip-challenge" content="${escape(JSON.stringify(payload))}">`);
}
