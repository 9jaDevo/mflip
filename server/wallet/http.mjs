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
import { lookupLimiter, serveChallenge } from './challenge_host.mjs';

import { Sponsors, catalog, flutterwaveSandbox, sponsorAdmin } from './sponsors.mjs';
import { Events, compiledReplay } from './events.mjs';
import { serveSponsorPortal } from './sponsor_portal.mjs';
import { dashboard, submitCode } from './referrals.mjs';

const env = process.env;
const project = env.GCLOUD_PROJECT ?? 'demo-mflip-phase5b';
const production = env.MFLIP_RUNTIME === 'production';
const local = !!env.FIRESTORE_EMULATOR_HOST && !!env.FIREBASE_AUTH_EMULATOR_HOST && project.startsWith('demo-');
const hostedQa = env.MFLIP_ENABLE_ISOLATED_QA === 'true' && project === env.MFLIP_APPROVED_QA_PROJECT &&
  !env.FIRESTORE_EMULATOR_HOST && !env.FIREBASE_AUTH_EMULATOR_HOST;
if (production) {
  if (project !== 'mflip-production' ||
      env.GOOGLE_CLOUD_PROJECT && env.GOOGLE_CLOUD_PROJECT !== project ||
      Object.keys(env).some(key => /EMULATOR_HOST$/.test(key) && env[key]) ||
      env.MFLIP_ENABLE_ISOLATED_QA === 'true') {
    throw new Error('Production requires mflip-production without emulator or isolated QA settings');
  }
} else if (!local && !hostedQa) {
  throw new Error('Use local Firebase emulators or an explicitly configured isolated QA project');
}
initializeApp({ projectId: project });
const db = getFirestore();
const store = ledgerStore(db);
const sponsorsEnabled = local && env.MFLIP_ENABLE_SPONSOR_QA === 'true';
const sponsorPayment = sponsorsEnabled ? flutterwaveSandbox({
  secret: env.MFLIP_FLW_TEST_SECRET, webhook:env.MFLIP_FLW_WEBHOOK_HASH, redirect:env.MFLIP_FLW_QA_RETURN,
}) : null;
const sponsors = new Sponsors(db,{ enabled:sponsorsEnabled, payment:sponsorPayment,
  capacity:Number(env.MFLIP_SPONSOR_QA_CAPACITY ?? 1) });
const events = new Events(db,{
  replay:sponsorsEnabled && env.MFLIP_QA_BOSS_VERIFIER ? compiledReplay(env.MFLIP_QA_BOSS_VERIFIER) : null,
  coinRewards:local && env.MFLIP_ENABLE_CONTEST_PRIZE_QA === 'true'});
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
const allowProductionRequest = lookupLimiter(120, 1200);
function productionRoute(req, path) {
  if (req.method === 'POST') return path === '/campaign-sync' || path === '/challenges';
  if (req.method !== 'GET') return false;
  return path.startsWith('/c/') || /^\/(?:favicon\.png|icons\/mflip-(?:192|512)\.png|manifest\.json|main\.dart\.js|flutter_bootstrap\.js|flutter\.js|challenge\.jpg|(?:assets|canvaskit)\/)/.test(path);
}
const server = createServer(async (req, res) => {
  try {
    const [path, query = ''] = req.url.split('?');
    if (path === '/healthz' && req.method === 'GET') {
      return reply(res, 200, { status: 'ok' });
    }
    if (production && !productionRoute(req, path)) {
      return reply(res, 404, { error: 'route unavailable' });
    }
    if (production && (req.method === 'POST' || path.startsWith('/c/')) &&
        !allowProductionRequest(req.socket.remoteAddress)) {
      res.setHeader('Retry-After', '60');
      return reply(res, 429, { error: 'try again later' });
    }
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
        return reply(res, 200, await new Ledger(ledgerStore(db, event.uid), {
          legacyStarterCutoff: Date.parse(env.MFLIP_LEGACY_STARTER_RETIRED_AT ?? ''),
        }).purchase(event));
      }
      return reply(res, 200, { ignored: true });
    }
    if (path.startsWith('/sponsor-portal/') && sponsorsEnabled && serveSponsorPortal(req,res,path)) return;
    if (path === '/providers/flutterwave' && req.method === 'POST' && sponsorsEnabled && sponsorPayment) {
      const notice = sponsorPayment.webhook(req.headers,parse(await body(req)));
      if (notice) await sponsors.verify(notice.id,notice.transaction);
      return reply(res,200,{received:true});
    }
    if (path === '/sponsors/session' && req.method === 'POST' && sponsorsEnabled &&
        env.FIREBASE_AUTH_EMULATOR_HOST === '127.0.0.1:9099') {
      const { email, password } = parse(await body(req));
      if (typeof email !== 'string' || typeof password !== 'string' ||
          email.length > 160 || password.length > 256 || !email.endsWith('.invalid')) {
        throw new SettlementError(400, 'Use a synthetic .invalid QA account');
      }
      const result = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo', {
        method:'POST', redirect:'error', signal:AbortSignal.timeout(4000),
        headers:{'Content-Type':'application/json'}, body:JSON.stringify({email,password,returnSecureToken:true}),
      });
      if (!result.ok) throw new SettlementError(401,'Check your QA sign-in details');
      const {idToken} = await result.json();
      const identity = await getAuth().verifyIdToken(idToken,true);
      return reply(res,200,{token:idToken,admin:identity.sponsorAdmin===true});
    }
    if (path === '/sponsors/catalog' && req.method==='GET' && sponsorsEnabled) {
      return reply(res,200,{ packages:catalog(), sandboxCheckout:!!sponsorPayment });
    }
    if (path === '/sponsors/placements' && req.method==='GET') {
      return reply(res,200,await sponsors.available());
    }
    if (path === '/sponsors/creative' && req.method==='GET' && sponsorsEnabled) {
      return reply(res,200,await sponsors.asset(new URLSearchParams(query).get('id')));
    }
    if (path === '/contests' && req.method==='GET' && sponsorsEnabled) {
      return reply(res,200,await events.current((await sponsors.available()).placements));
    }
    if (await serveChallenge(req, res, store)) return;
    if (req.method === 'POST' && ['/account/delete', '/account/deletion-receipt'].includes(path)) {
      if (!deletions) throw new SettlementError(404, 'route unavailable');
      const data = parse(await body(req));
      if (Object.keys(data).length !== 1) throw new SettlementError(400, 'invalid request');
      if (path === '/account/delete') await beginDeletion(db, await user(req), data.proof);
      return reply(res, 200, await finishDeletion(db, getAuth(), data.proof));
    }
    const identity = await user(req);
    const { uid } = identity;
    const ownerStore = ledgerStore(db, uid);
    const ledger = new Ledger(ownerStore);
    const competition = new Competition(ownerStore, ledger);
    if (path === '/wallet' && req.method === 'GET') return reply(res, 200, await ledger.wallet(uid));
    if (req.method !== 'POST') throw new SettlementError(404, 'route unavailable');
    const data = parse(await body(req));
    if(path.startsWith('/sponsors/') && sponsorsEnabled){
      const action=path.slice('/sponsors/'.length);
      if(action==='reserve')return reply(res,201,await sponsors.reserve(identity,data));
      if(action==='status')return reply(res,200,await sponsors.status(identity,data.id));
      if(action==='checkout')return reply(res,200,await sponsors.checkout(identity,data.id,data.email));
      if(action==='reconcile')return reply(res,200,await sponsors.verify(data.id,data.transaction,identity));
      if(action==='moderate')return reply(res,200,await sponsors.moderate(identity,data.id,data.decision));
      if(action==='admin-list')return reply(res,200,await sponsors.adminOrders(identity,data.state,data.after));
      if(action==='admin-asset')return reply(res,200,await sponsors.asset(data.id,identity));
      if(action==='switch')return reply(res,200,await sponsors.setEnabled(identity,data.enabled));
      if(action==='metric')return reply(res,200,await sponsors.metric(identity,data));
      if(action==='report')return reply(res,200,await sponsors.report(identity,data.id));
    }
    if(path==='/profile')return reply(res,200,await events.profile(uid));
    if(path==='/titles/preference')return reply(res,200,await events.preference(uid,data));
    if(path.startsWith('/contests/') && sponsorsEnabled){
      const action=path.slice('/contests/'.length);
      if(action==='boss-start')return reply(res,200,await events.startBoss(uid,data.id));
      if(action==='boss-finish')return reply(res,200,await events.finishBoss(uid,data));
      if(action==='join')return reply(res,200,await events.join(uid,data.id));
      if(action==='submit')return reply(res,200,await events.submit(uid,data.id));
      if(action==='scores')return reply(res,200,await events.scores(uid,data.id));
      sponsorAdmin(identity);
      if(action==='schedule')return reply(res,200,await events.schedule(identity,data));
      if(action==='close')return reply(res,200,await events.close(identity,data.id));
      if(action==='settle')return reply(res,200,await events.settle(identity,data.id));
      if(action==='rollup')return reply(res,200,await events.rollup(identity,data.period));
      if(action==='cleanup')return reply(res,200,await events.cleanup(identity));
    }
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
const loopback = production || local || env.MFLIP_QA_LOOPBACK_ONLY === 'true';
server.listen(Number(env.PORT ?? 8787), loopback ? '127.0.0.1' : '0.0.0.0');
