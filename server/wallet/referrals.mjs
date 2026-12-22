import { randomBytes, randomInt } from 'node:crypto';
import { SettlementError } from './ledger.mjs';

const day = 86400000;
function deny() { throw new SettlementError(403, 'invite unavailable'); }

export async function quota(tx, uid, action, now, fallback) {
  const limit = Number(process.env['MFLIP_REFERRAL_' + action] ?? fallback);
  if (!Number.isSafeInteger(limit) || limit < 0) throw Error('invalid referral limit');
  const key = 'inviteQuota:' + action + ':' + Math.floor(now/day) + ':' + uid;
  const count = (await tx.get(key))?.count ?? 0;
  if (count >= limit) throw new SettlementError(429, 'daily limit');
  tx.set(key, { count: count + 1 });
}

const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const isAlias = value => typeof value === 'string' && /^[A-HJ-NP-Z2-9]{6}$/.test(value);
const legacyCode = value => /^[A-F0-9]{12}$/.test(value);
const internal = value => typeof value === 'string' && /^[\w-]{32}$/.test(value);
const normalize = value => typeof value === 'string' && /^[a-zA-Z0-9]+$/.test(value)
  ? value.toUpperCase() : '';

function generateAlias() {
  return Array.from({length:6}, () => alphabet[randomInt(alphabet.length)]).join('');
}

// Read and reserve in the same transaction as the owner pointer. Firestore
// retries a concurrent create against the winning reservation.
async function reserve(tx, token, generate) {
  for (let attempt = 0; attempt < 8; attempt++) {
    const code = generate(attempt);
    if (!isAlias(code)) throw Error('invalid generated alias');
    const key = 'inviteCode:' + code;
    if (await tx.get(key)) continue;
    tx.set(key, { token });
    return code;
  }
  throw new SettlementError(503, 'invite unavailable');
}

async function active(tx, token, now, alias = null) {
  if (!internal(token)) return null;
  const row = await tx.get('invite:' + token);
  if (!row || row.disabled) return null;
  if (alias ? row.alias !== alias : !(row.expires > now)) return null;
  try { await tx.assertActive?.(row.uid); }
  catch (e) { if (e.status === 410) return null; throw e; }
  return row;
}

async function lookup(tx, value, now) {
  const code = normalize(value);
  if (!isAlias(code) && !legacyCode(code)) return null;
  const token = (await tx.get('inviteCode:' + code))?.token;
  const alias = isAlias(code) ? code : null;
  const invite = await active(tx, token, now, alias);
  if (!invite || (!alias && invite.code !== code)) return null;
  return {token, invite, alias};
}

export function publicInvite(store, value, now = Date.now()) {
  return store.run(async tx => {
    if (isAlias(normalize(value))) return (await lookup(tx,value,now))?.alias ?? null;
    return (await active(tx,value,now))?.code ?? null;
  });
}

export function dashboard(store, uid, rotate = false, now = Date.now(), generate = generateAlias) {
  return store.run(async tx => {
    if (!uid) deny();
    await tx.assertActive?.(uid);
    await quota(tx, uid, 'READS', now, 240);
    const key = 'directInvite:' + uid;
    let token = (await tx.get(key))?.token;
    let invite = internal(token) ? await tx.get('invite:' + token) : null;
    if (invite && invite.uid !== uid) deny();
    if (rotate || invite?.disabled || (!invite?.alias && !(invite?.expires > now))) {
      if (rotate && invite) tx.set('invite:' + token, { ...invite, disabled:true });
      invite = null;
    }
    const created = !invite?.alias;
    if (created) {
      await quota(tx, uid, 'LINKS', now, 5);
      if (!invite) {
        token = randomBytes(24).toString('base64url');
        invite = { uid, created:now };
        tx.set(key, { token });
      }
      // A legacy invite retains both its original code and its absolute deadline.
      const alias = await reserve(tx, token, generate);
      invite = { ...invite, alias, aliasCreated:now };
      tx.set('invite:' + token, invite);
    }
    const stats = await tx.get('refStats:' + uid) ?? {};
    const pending = await livePending(tx, stats, now);
    return { code:invite.alias, created,
      pending:pending.length, verified:stats.verified ?? 0, coins:stats.coins ?? 0,
      flashes:stats.flashes ?? 0 };
  });
}

export async function submitCode(store, uid, code, now = Date.now()) {
  if (!uid) deny();
  // Invalid guesses consume quota even when the lookup fails.
  await store.run(tx => quota(tx, uid, 'CODES', now, 10));
  if (typeof code !== 'string') deny();
  return store.run(async tx => {
    await tx.assertActive?.(uid);
    const {token,invite,alias} = await lookup(tx,code.trim(),now) ?? {};
    if (!invite || invite.uid === uid || await tx.get('referred:' + uid) ||
        await tx.get('verifiedInstall:' + uid)) deny();
    // A hint for an independent install verifier, never an attribution.
    tx.set('inviteHint:' + uid, { token, alias, at:now, expires:alias ? now + 30*day : invite.expires });
    return { recorded:true };
  });
}

async function livePending(tx, stats, now) {
  const pending = [];
  for (const item of stats.pending ?? []) {
    if (item.expires <= now || !(await active(tx, item.token, now, item.alias))) continue;
    try { await tx.assertActive?.(item.uid); }
    catch (e) { if (e.status === 410) continue; throw e; }
    pending.push(item);
  }
  return pending;
}

export function installKeys(i) {
  return ['refDevice:' + i.device, 'refIdentity:' + i.identity, 'refInstall:' + i.id];
}

export function deadline(invite, install) {
  if (!install?.alias) return invite.expires;
  if (invite.alias !== install.alias || !(install.at >= invite.aliasCreated)) return 0;
  return install.at + 30*day;
}

export function eligible(i, uid, invite, token, now) {
  return i?.uid === uid && deadline(invite,i) > now && i.token === token && invite.uid !== uid &&
    i.firstInstall === true && i.inviterUid === invite.uid &&
    [i.id,i.device,i.identity,i.inviterDevice,i.inviterIdentity].every(
      v => typeof v === 'string' && v.length > 0 && v.length <= 256) &&
    i.device !== i.inviterDevice && i.identity !== i.inviterIdentity &&
    Number.isSafeInteger(i.at) && invite.created <= i.at && i.at <= now;
}

// Trusted verifier boundary only. No HTTP proof writer.
export function acceptInstall(store, proof, now = Date.now()) {
  return store.run(async tx => {
    const { uid } = proof;
    if (!uid) deny();
    // Only the trusted verifier may explicitly authorize manual fallback.
    // A supplied provider token always wins, including when it is invalid.
    const hint = proof.token === undefined && proof.allowCode === true
      ? await tx.get('inviteHint:' + uid) : null;
    if (hint && (hint.at < proof.at || hint.at > now || hint.expires <= now)) deny();
    const resolved = isAlias(normalize(proof.token)) ? await lookup(tx, proof.token, now) : null;
    const token = resolved?.token ?? proof.token ?? hint?.token;
    const alias = resolved?.alias ?? hint?.alias ?? null;
    const invite = resolved?.invite ?? await active(tx, token, now, alias);
    const install = {...proof,token,alias};
    if (!invite || !eligible(install, uid, invite, token, now)) deny();
    await tx.assertActive?.(uid);
    const previous = await tx.get('verifiedInstall:' + uid);
    if (previous?.id === proof.id && previous.token === token) return {duplicate:true};
    if (previous || await tx.get('referred:' + uid)) deny();
    for (const key of installKeys(proof)) {
      if (await tx.get(key)) deny();
      tx.set(key, { reserved:uid, token });
    }
    const key = 'refStats:' + invite.uid;
    const stats = await tx.get(key) ?? {};
    const pending = await livePending(tx, stats, now);
    if (pending.length >= 32) throw new SettlementError(429, 'pending limit');
    await quota(tx, invite.uid, 'INSTALLS', now, 20);
    pending.push({ uid, token, alias, expires:deadline(invite,install) });
    tx.set(key, {...stats,pending});
    const {id,identity,device,inviterIdentity,inviterDevice,inviterUid,at} = proof;
    tx.set('verifiedInstall:' + uid, {uid,token,alias,id,identity,device,inviterIdentity,
      inviterDevice,inviterUid,at,firstInstall:true});
    return {duplicate:false};
  });
}
