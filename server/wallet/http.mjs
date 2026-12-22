import { createServer } from 'node:http';
import { ledgerStore } from './store.mjs';
import { assertActive, beginDeletion, finishDeletion } from './account.mjs';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { Ledger, SettlementError } from './ledger.mjs';
import { syncCampaign } from './campaign.mjs';
import { Competition } from './competition.mjs';
import { admobEvent, revenueCatEvent } from './providers.mjs';

import { createChallenge } from './challenge.mjs';
import { serveChallenge } from './challenge_host.mjs';

import { dashboard, submitCode } from './referrals.mjs';

const env = process.env;
const project = env.GCLOUD_PROJECT ?? 'demo-mflip-phase5b';
const local = !!env.FIRESTORE_EMULATOR_HOST && !!env.FIREBASE_AUTH_EMULATOR_HOST && project.startsWith('demo-');
const hostedQa = env.MFLIP_ENABLE_ISOLATED_QA === 'true' && project === env.MFLIP_APPROVED_QA_PROJECT &&
  !env.FIRESTORE_EMULATOR_HOST && !env.FIREBASE_AUTH_EMULATOR_HOST;
if (!local && !hostedQa) throw new Error('Use local Firebase emulators or an explicitly configured isolated QA project');
initializeApp({ projectId: project });
const db = getFirestore();
const store = ledgerStore(db);
const deletions = local && env.MFLIP_ENABLE_DELETION_QA === 'true';
const units = new Map((env.MFLIP_QA_SSV_UNITS ?? '').split(',').filter(
  (unit) => /^ca-app-pub-\d{16}\/\d{10}$/.test(unit),
).map((unit) => [unit.split('/').at(-1), unit]));
const callbackUnit = (unit) => /^\d{10}$/.test(unit) ? units.get(unit) : units.get(unit.split('/').at(-1)) === unit ? unit : null;
const revenueCat = {
  authorization: env.MFLIP_RC_AUTHORIZATION,
  signingSecret: env.MFLIP_RC_SIGNING_SECRET,
  appIds: (env.MFLIP_RC_QA_APPS ?? '').split(',').filter(Boolean),
};

async function body(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > 65536) throw new SettlementError(413, 'request too large');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

function reply(res, status, data) {
  res.writeHead(status, { 'content-type': 'application/json', 'cache-control': 'no-store' });
  res.end(JSON.stringify(data));
}
async function user(req) {
  const token = /^Bearer (\S+)$/.exec(req.headers.authorization ?? '')?.[1];
  if (!token) throw new SettlementError(401, 'authentication required');
  try { return await getAuth().verifyIdToken(token, true); }
  catch { throw new SettlementError(401, 'invalid authentication'); }
}
function parse(raw) {
  const value = JSON.parse(raw.toString('utf8'));
  if (!value || Array.isArray(value) || typeof value !== 'object') throw new SettlementError(400, 'invalid body');
  return value;
}
const server = createServer(async (req, res) => {
  try {
    const [path, query = ''] = req.url.split('?');
    if (path === '/providers/admob' && req.method === 'GET') {
      if (!units.size) throw new SettlementError(503, 'SSV disabled');
      const grant = await admobEvent(query);
      const unit = callbackUnit(grant.unit);
      // The dashboard uses a sample unit for its signed URL check. Probes
      // with no player or challenge never reach the wallet ledger.
      if (grant.consoleProbe && (unit || grant.unit === '1234567890')) {
        return reply(res, 200, { verified: true, settled: false });
      }
      if (!unit || grant.consoleProbe) throw new SettlementError(403, 'unapproved ad unit');
      const result = await new Ledger(ledgerStore(db, grant.uid)).reward({ ...grant, unit });
      console.info('AdMob SSV', result.duplicate ? 'duplicate' : 'settled');
      return reply(res, 200, result);
    }
    if (path === '/providers/revenuecat' && req.method === 'POST') {
      const event = revenueCatEvent(await body(req), req.headers, revenueCat);
      if (event) {
        try { await getAuth().getUser(event.uid); }
        catch (error) {
          if (error.code === 'auth/user-not-found') throw new SettlementError(404, 'unknown player');
          throw error;
        }
        return reply(res, 200, await new Ledger(ledgerStore(db, event.uid)).purchase(event));
      }
      return reply(res, 200, { ignored: true });
    }
    if (await serveChallenge(req, res, store)) return;
    if (req.method === 'POST' && ['/account/delete', '/account/deletion-receipt'].includes(path)) {
      if (!deletions) throw new SettlementError(404, 'route unavailable');
      const data = parse(await body(req));
      if (Object.keys(data).length !== 1) throw new SettlementError(400, 'invalid request');
      if (path === '/account/delete') await beginDeletion(db, await user(req), data.proof);
      return reply(res, 200, await finishDeletion(db, getAuth(), data.proof));
    }
    const { uid } = await user(req);
    const ownerStore = ledgerStore(db, uid);
    const ledger = new Ledger(ownerStore);
    const competition = new Competition(ownerStore, ledger);
    if (path === '/wallet' && req.method === 'GET') return reply(res, 200, await ledger.wallet(uid));
    if (req.method !== 'POST') throw new SettlementError(404, 'route unavailable');
    const data = parse(await body(req));
    if (path === '/invites' || path === '/invite-code') {
      if (!local || env.MFLIP_ENABLE_REFERRAL_QA !== 'true') throw new SettlementError(404, 'route unavailable');
      if (Object.keys(data).length === 0 && path === '/invites') {
        return reply(res, 200, await dashboard(ownerStore, uid));
      }
      if (Object.keys(data).length === 1 && path === '/invite-code' && typeof data.code === 'string') {
        return reply(res, 200, await submitCode(ownerStore, uid, data.code));
      }
      throw new SettlementError(400, 'invalid request');
    }
    if (path === '/challenges') return reply(res, 201, await createChallenge(ownerStore, uid, data));
    if (path === '/campaign-sync') return reply(res, 200, await syncCampaign(db, uid, data, assertActive));
    if (['/retention-status', '/daily-start', '/daily-submit', '/leaderboard'].includes(path)) {
      if (!local || env.MFLIP_ENABLE_RETENTION_QA !== 'true') throw new SettlementError(404, 'route unavailable');
      const result = path === '/retention-status' ? await competition.status(uid)
        : path === '/daily-start' ? await competition.begin(uid)
        : path === '/daily-submit' ? await competition.submit(uid, data)
        : { players: await competition.scores(uid, data.category) };
      return reply(res, 200, result);
    }
    if (path === '/purchase-status') return reply(res, 200, await ledger.purchaseStatus(uid, data.product, data.transaction));
    if (path === '/actions') return reply(res, 200, await ledger.action(uid, data.action, data.id));
    if (path === '/ad-challenges') {
      if (typeof data.unit !== 'string' || callbackUnit(data.unit) !== data.unit) throw new SettlementError(503, 'verified ads unavailable for this unit');
      return reply(res, 201, await ledger.challenge(uid, data));
    }
    if (path === '/ad-status') return reply(res, 200, await ledger.rewardStatus(uid, data.id, data.device));
    throw new SettlementError(404, 'route unavailable');
  } catch (error) {
    if (!(error instanceof SettlementError || error instanceof SyntaxError || error instanceof URIError)) {
      console.error('Wallet operation failed', error.code ?? error.name);
    }
    const status = error.status ?? (error instanceof SyntaxError || error instanceof URIError ? 400 : 503);
    reply(res, status, { error: status === 503 ? 'temporarily unavailable' : error.message });
  }
});
const loopback = local || env.MFLIP_QA_LOOPBACK_ONLY === 'true';
server.listen(Number(env.PORT ?? 8787), loopback ? '127.0.0.1' : '0.0.0.0');
