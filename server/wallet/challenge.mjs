import { randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { SettlementError } from './ledger.mjs';

const levels = JSON.parse(readFileSync(new URL('../../assets/levels/levels_1_to_20.json', import.meta.url)));
export const origin = 'https://play.mflipgame.com';
const opaque = () => randomBytes(24).toString('base64url');
const validId = value => typeof value === 'string' && /^[A-Za-z0-9_-]{32}$/.test(value);
const integer = (n, max) => Number.isSafeInteger(n) && n >= 0 && n <= max;
export async function createChallenge(store, uid, data, now = Date.now()) {
  const { level, seed, name, points, combo, misses, version } = data;
  const config = levels.find(row => row.levelId === level);
  if (!uid || !config || version !== 1 || Object.keys(data).length !== 7 ||
      typeof name !== 'string' || !name.trim() || [...name].length > 32 ||
      /[\p{Cc}\p{Cs}\p{Bidi_Control}<>]/u.test(name) ||
      !integer(seed, 2147483645) || !integer(points, config.rows * config.cols * 175) ||
      points % 50 || !integer(combo, 12) || !integer(misses, 100)) {
    throw new SettlementError(400, 'invalid challenge');
  }
  const id = opaque(), token = opaque(), expires = now + 7 * 86400000;
  const payload = { name:name.trim(), seed, points, combo, misses, version, token,
    config:{ ...config, timerSec:60 } };
  await store.run(async tx => {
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
  return row?.expires > now && row.payload.version === 1 ? row.payload : null;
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
