import { test } from 'node:test';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { createHmac, generateKeyPairSync, sign } from 'node:crypto';
import { Ledger, spinReward } from '../ledger.mjs';
import { Competition, replayDaily } from '../competition.mjs';
import { admobEvent, revenueCatEvent } from '../providers.mjs';

class MemoryTransactions {
  records = new Map();
  queue = Promise.resolve();
  run(fn) {
    const operation = this.queue.then(async () => {
      const staged = new Map();
      const result = await fn({
        get: async (key) => structuredClone(this.records.get(key)),
        set: (key, data) => staged.set(key, structuredClone(data)),
      });
      for (const [key, data] of staged) this.records.set(key, data);
      return result;
    });
    this.queue = operation.catch(() => {});
    return operation;
  }
}
const day = 86400000;
const start = Date.UTC(2026, 11, 5);
const product = (overrides = {}) => ({
  uid: 'player', id: 'delivery1', key: 'sandbox-store-tx1', product: 'mflip_coins_small',
  action: 'grant', at: start, from: start, ...overrides,
});
const op = (i) => 'operation-id-' + String(i).padStart(5, '0');
const fails = (promise, status) => assert.rejects(promise, { status });

test('shop receipt lookup is owner and SKU bound and reflects reversals', async () => {
  const ledger = new Ledger(new MemoryTransactions(), {clock: () => start, legacyStarterCutoff: start+day});
  const starter = product({product:'mflip_starter_pack', key:'SANDBOX:TEST_STORE:order'});
  await ledger.purchase(starter);
  const read = (uid, sku) => ledger.purchaseStatus(uid, sku, 'order');
  assert.deepEqual(await read('player', starter.product), {state:'verified'});
  assert.deepEqual(await read('other', starter.product), {state:'pending'});
  assert.deepEqual(await read('player', 'mflip_coins_small'), {state:'pending'});
  assert.deepEqual((await ledger.wallet('player')).owned, [starter.product]);
  await ledger.purchase({...starter, action:'refund',id:'reversal',at:start+1});
  assert.deepEqual(await read('player', starter.product), {state:'reversed'});
  assert.deepEqual((await ledger.wallet('player')).owned, []);
});

test('concurrent duplicate purchases and receipt theft settle only once', async () => {
  const ledger = new Ledger(new MemoryTransactions());
  await Promise.all([
    ledger.purchase(product()),
    ledger.purchase(product()),
    ledger.purchase(product({ id: 'renamed-delivery' })),
  ]);
  assert.equal((await ledger.wallet('player')).paidCoins, 500);
  await fails(ledger.purchase(product({ uid: 'different', id: 'different-delivery' })), 409);
  assert.equal((await ledger.wallet('different')).paidCoins, 0);
});
test('concurrent debits, stable retries and refund debt are atomic', async () => {
  const ledger = new Ledger(new MemoryTransactions());
  await ledger.purchase(product());
  await Promise.all([ledger.action('player', 'buyMagnet', op(1)), ledger.action('player', 'buyMagnet', op(1))]);
  const results = await Promise.allSettled([ledger.action('player', 'buyMagnet', op(2)),ledger.action('player', 'buyMagnet', op(3))]);
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
  assert.equal((await ledger.wallet('player')).paidCoins, 60);
  await fails(ledger.action('player', 'grant', op(8)), 400);
  await fails(ledger.action('player', 'freeSpin', op(1)), 409);
  const refund = product({ action:'refund', at:start+2000, id:'refund' });
  await ledger.purchase(refund);
  await ledger.purchase(refund);
  await ledger.purchase(product({ id:'late-original' }));
  assert.equal((await ledger.wallet('player')).paidCoins, 0);
  await fails(ledger.action('player', 'buyMagnet', op(4)), 409);
  await ledger.purchase(product({ action:'restore', at:start+3000,id:'refund-reversal' }));
  const restored = await ledger.wallet('player');
  assert.equal(restored.paidCoins, 60);
  assert.equal(restored.boosters.magnet, 2);
});
test('refund before purchase leaves a tombstone and starter grants exactly once', async () => {
  const ledger = new Ledger(new MemoryTransactions({}), { clock: () => start, legacyStarterCutoff: start+day });
  const starter = product({ product:'mflip_starter_pack' });
  await ledger.purchase({ ...starter,id:'refund',action:'refund',at:start+1 });
  await ledger.purchase(starter);
  assert.equal((await ledger.wallet('player')).paidCoins, 0);
  await ledger.purchase({ ...starter,id:'legitimate',key:'another-key', at:start+2 });
  await ledger.purchase({ ...starter,id:'extra',key:'third-key', at:start+3 });
  const wallet = await ledger.wallet('player');
  assert.equal(wallet.paidCoins, 1000);
  assert.deepEqual(wallet.boosters, { flash:3,magnet:2 });
  assert.equal(wallet.unlimitedKeysUntil,start+3600000);
  assert.equal(wallet.suppressForcedAds,true);
});
test('Vault Pass daily manual claims, concurrent conflict, cap and expiry', async () => {
  let now = start;
  const ledger = new Ledger(new MemoryTransactions(), { clock: () => now });
  await ledger.purchase(product({ product:'mflip_vault_pass_monthly', until:start+31*day }));
  assert.equal((await ledger.wallet('player')).promoCoins,0);
  assert.equal((await ledger.wallet('player')).maxKeys,7);
  assert.equal((await ledger.wallet('player')).goldVault,true);
  await Promise.all([ledger.action('player','passCheckIn',op(0)),fails(ledger.action('player','passCheckIn',op(101)),409)]);
  for(let i=1;i<30;i++) {
    now+=day;
    await ledger.action('player','passCheckIn',op(i));
  }
  now+=day;
  await fails(ledger.action('player','passCheckIn',op(30)),409);
  assert.equal((await ledger.wallet('player')).promoCoins,3000);
  now+=day;
  const expired = await ledger.wallet('player');
  assert.equal(expired.maxKeys,5);
  assert.equal(expired.goldVault,false);
  assert.equal(expired.suppressForcedAds,true);
  await fails(ledger.action('player','passCheckIn',op(31)),409);
});
test('weighted spin and one free spin per player UTC day', async () => {
  const counts = {};
  for(let i=0;i<100;i++){
    const reward=spinReward(i), id=reward.coins ?? reward.booster;
    counts[id]=(counts[id]??0)+1;
  }
  assert.deepEqual(counts,{50:30,75:25,100:20,150:12,250:5,flash:8});
  const ledger=new Ledger(new MemoryTransactions(),{clock:()=>start,roll:()=>90});
  await ledger.action('player','freeSpin',op(1));
  await ledger.action('player','freeSpin',op(1));
  await fails(ledger.action('player','freeSpin',op(2)),409);
  assert.equal((await ledger.wallet('player')).boosters.flash,1);
});
test('verified rewards bind challenge, device, account, ad unit and attempt', async () => {
  const ledger = new Ledger(new MemoryTransactions(), {clock:()=>start,roll:()=>0});
  const deviceA=op(1),deviceB=op(2),attempt=op(3);
  const request={ placement:'continue', device:deviceA,unit:'qa-unit',attempt };
  const one=await ledger.challenge('player', request);
  const two=await ledger.challenge('player', {...request,device:deviceB});
  const event={ id:one.id,transaction:'ad-tx1',uid:'player',unit:'qa-unit',time:start };
  await fails(ledger.reward({...event,uid:'different'}),403);
  await fails(ledger.reward({...event,unit:'wrong-unit'}),403);
  assert.equal((await ledger.rewardStatus('player',one.id,deviceA)).state,'pending');
  await ledger.reward(event);
  await ledger.reward(event);
  await fails(ledger.reward({...event,id:two.id}),409);
  await fails(ledger.reward({...event,id:two.id,transaction:'ad-tx2'}),409);
  assert.deepEqual((await ledger.rewardStatus('player',one.id,deviceA)).reward,{moves:5,seconds:15});
  await fails(ledger.rewardStatus('player',one.id,deviceB),404);
  const spin=await ledger.challenge('player',{...request,placement:'spin'});
  await ledger.reward({...event,id:spin.id,transaction:'ad-spin'});
  assert.equal((await ledger.wallet('player')).promoCoins,50);
  await fails(ledger.challenge('player',{...request,placement:'spin'}),409);
});
test('rewarded keys require zero and permit at most five daily claims', async () => {
  const store = new MemoryTransactions();
  const ledger = new Ledger(store, {clock:()=>start});
  const request={placement:'key',device:op(1),unit:'qa-unit'};
  await fails(ledger.challenge('player',request),409);
  const wallet=()=>store.records.get('wallet:player');
  // Simulate a trusted game service consuming the key. Phase 7 owns this flow.
  await ledger.purchase(product());
  for(let i=0;i<5;i++){
    wallet().keys=0;
    const challenge=await ledger.challenge('player',request);
    await ledger.reward({id:challenge.id,transaction:'key-ad-'+i,uid:'player',unit:'qa-unit',time:start});
    assert.equal((await ledger.wallet('player')).keys,1);
  }
  wallet().keys=0;
  await fails(ledger.challenge('player',request),409);
});

test('provider adapters verify signatures and reject client or production events', async () => {
  const secret='ephemeral-fixture';
  const settings={ signingSecret:secret,authorization:'fixture-auth',appIds:['qa-app'] };
  const event={
    type:'NON_RENEWING_PURCHASE',app_id:'qa-app',environment:'SANDBOX',
    app_user_id:'player',id:'event',transaction_id:'tx',store:'TEST_STORE',
    product_id:'mflip_coins_small',event_timestamp_ms:start,purchased_at_ms:start,
  };
  const timestamp=Math.floor(start/1000);
  function input(value){
    const raw=Buffer.from(JSON.stringify({api_version:'1.0',event:value}));
    const digest=createHmac('sha256',secret).update(timestamp+'.').update(raw).digest('hex');
    return [raw,{authorization:'fixture-auth','x-revenuecat-webhook-signature':'t='+timestamp+',v1='+digest},settings,start];
  }
  const annual = {...event, product_id:'mflip_ad_free_annual',expiration_at_ms:start+365*day};
  for (const type of ['INITIAL_PURCHASE','UNCANCELLATION','SUBSCRIPTION_EXTENDED','RENEWAL']) {
    assert.equal(revenueCatEvent(...input({...annual,type})).action,'grant');
  }
  assert.equal(revenueCatEvent(...input(annual)),null);
  assert.equal(revenueCatEvent(...input({...annual,type:'CANCELLATION',cancel_reason:'UNSUBSCRIBE'})).cancelled,true);
  assert.equal(revenueCatEvent(...input({...annual,type:'EXPIRATION'})).action,'expire');
  assert.equal(revenueCatEvent(...input({...annual,type:'CANCELLATION',cancel_reason:'CUSTOMER_SUPPORT'})).action,'refund');
  const original=input(event);
  assert.equal(revenueCatEvent(...original).action,'grant');
  assert.throws(()=>revenueCatEvent(...input({...event,environment:'PRODUCTION'})),{status:403});
  assert.throws(()=>revenueCatEvent(original[0],{},settings,start),{status:403});
  const changed=input({...event,app_user_id:'different'});
  assert.throws(()=>revenueCatEvent(changed[0],original[1],settings,start),{status:403});
  const {privateKey,publicKey}=generateKeyPairSync('ec',{namedCurve:'prime256v1'});
  const query='ad_unit=123&custom_data=8b394dd9-74bb-42ef-b761-cafca6b0c990&timestamp='+start+'&transaction_id=signed&user_id=player';
  const suffix='&signature='+sign('sha256',Buffer.from(query),privateKey).toString('base64url')+'&key_id=1';
  const key=async()=>publicKey;
  assert.equal((await admobEvent(query+suffix,key)).transaction,'signed');
  const probe='ad_unit=123&timestamp='+start+'&transaction_id=console';
  const signedProbe=probe+'&signature='+sign('sha256',Buffer.from(probe),privateKey).toString('base64url')+'&key_id=1';
  assert.deepEqual(await admobEvent(signedProbe,key),{consoleProbe:true,unit:'123'});
  const incomplete=probe+'&user_id=player';
  const incompleteSignature=incomplete+'&signature='+sign('sha256',Buffer.from(incomplete),privateKey).toString('base64url')+'&key_id=1';
  await fails(admobEvent(incompleteSignature,key),403);
  const micros=query.replace(String(start),String(start*1000));
  const microsSignature='&signature='+sign('sha256',Buffer.from(micros),privateKey).toString('base64url')+'&key_id=1';
  assert.equal((await admobEvent(micros+microsSignature,key)).time,start);
  await fails(admobEvent(query.replace('player','different')+suffix,key),403);
});

test('UTC daily login uses a server cursor, and day seven settles once', async () => {
  let now = start;
  const ledger = new Ledger(new MemoryTransactions(), { clock: () => now });
  for (const [index, coins] of [50,75,100,125,150,200,600].entries()) {
    now = start + index * day;
    assert.equal((await ledger.action('player','dailyLogin',op(index))).coins,coins);
    await fails(ledger.action('player','dailyLogin',op(index+20)),409);
  }
  const wallet=await ledger.wallet('player');
  assert.equal(wallet.promoCoins,1300);
  assert.equal(wallet.boosters.flash,2);
  assert.equal(wallet.boosters.wildcard,1);
  now -= 2*day;
  await fails(ledger.action('player','dailyLogin',op(45)),409);
  const moved=await ledger.action('player','takeFlash',op(50));
  assert.equal(moved.wallet.boosters.flash,1);
  assert.equal((await ledger.action('player','takeFlash',op(50))).wallet.boosters.flash,1);
  const paid=await ledger.action('player','takeMagnet',op(51));
  assert.equal(paid.wallet.promoCoins,1080);
});

test('daily challenge rejects ineligible, forged and unranked records', async () => {
  const store = new MemoryTransactions();
  let now = start;
  const ledger = new Ledger(store,{clock:()=>now});
  const competition = new Competition(store,ledger,()=>now);
  const ticket = await competition.begin('player');
  now += 18000;
  await fails(competition.submit('player',{id:ticket.id,assist:true,taps:[]}),400);
  await fails(competition.submit('stranger',{id:ticket.id,assist:false,taps:[]}),400);
  await fails(competition.submit('player',{id:ticket.id,assist:false,taps:[0,0]}),400);
  assert.throws(()=>replayDaily(ticket.date,[],0),{status:400});
  assert.deepEqual(await competition.scores('player','weekly'),[]);
  assert.equal((await ledger.wallet('player')).promoCoins,0);
});

test('Dart daily replays settle all three variants and fill weekly cohorts of 30', async () => {
  const fixtures = JSON.parse(readFileSync(new URL('./daily-replays.json', import.meta.url)));
  for (const {date,taps,rotation} of fixtures) {
    const start = Date.parse(date+'T12:00:00Z');
    let now = start;
    const store = new MemoryTransactions();
    const ledger = new Ledger(store,{clock:()=>now});
    const service = new Competition(store,ledger,()=>now);
    const count = rotation === 0 ? 31 : 1;
    const tickets=await Promise.all(Array.from({length:count},(_,i)=>service.begin('player'+i)));
    now += 20000;
    for (const [i,ticket] of tickets.entries()) {
      const uid='player'+i;
      const result=await service.submit(uid,{id:ticket.id,taps,assist:false});
      assert.equal(result.crown,date);
      assert.equal(result.coins,300);
      assert.deepEqual(await service.submit(uid,{id:ticket.id,taps,assist:false}),result);
      assert.equal((await ledger.wallet(uid)).promoCoins,300);
    }
    assert.equal((await service.scores('player0','cohort')).length,Math.min(count,30));
    if (count===31) assert.equal((await service.scores('player30','cohort')).length,1);
    assert.equal((await service.scores('player0','weekly')).length,count);
  }
});

test('retention view reflects only this player’s settled prizes on the server UTC day', async () => {
  let now = start;
  const store = new MemoryTransactions();
  const ledger = new Ledger(store, { clock: () => now, roll: () => 90 });
  const competition = new Competition(store, ledger, () => now);
  await ledger.action('one','dailyLogin',op(1));
  await ledger.action('one','freeSpin',op(2));
  const status = await competition.status('one');
  assert.equal(status.claimed,true);
  assert.deepEqual(status.free,{booster:'flash'});
  assert.equal(status.extra,null);
  assert.equal((await competition.status('two')).free,null);
  now += day;
  assert.equal((await competition.status('one')).streak,2);
  assert.equal((await competition.status('one')).claimed,false);
  assert.equal((await competition.status('one')).free,null);
});

test('QA leaderboard flair expires, protects private humor and omits raw identities', async () => {
  const { seasonalTitle } = await import('../seasonal.mjs');
  const store = new MemoryTransactions();
  let now = start;
  const competition = new Competition(store, new Ledger(store), () => now);
  const crown = seasonalTitle('vaultMaster', start);
  const clown = seasonalTitle('clown', start);
  await store.run(async tx => {
    tx.set('board:all-time', {players:[{uid:'owner', score:200, stars:2, elapsedMs:20000}]});
    tx.set('seasonalTitles:owner', {awards:[crown,clown]});
  });
  const [row] = await competition.scores('guest', 'allTime');
  assert.deepEqual(row.titles, [crown]);
  assert.equal(row.stars, 2);
  assert.ok(!JSON.stringify(row).includes('owner'));
  assert.deepEqual((await competition.scores('owner', 'allTime'))[0].titles, [crown,clown]);
  now += 7 * day;
  assert.deepEqual((await competition.scores('guest', 'allTime'))[0].titles, []);
});

test('server title contract enforces the award window and humor preference', async () => {
  const { seasonalTitle, activeTitles } = await import('../seasonal.mjs');
  const award = seasonalTitle('monthlySovereign', start);
  const clown = seasonalTitle('clown', start);
  assert.equal(award.expiresAt - start, 30 * day);
  assert.equal(clown.expiresAt - start, 7 * day);
  assert.equal(seasonalTitle('clown', start, { humorousTitles: false }), null);
  assert.deepEqual(activeTitles([award, clown, {...award, expiresAt: start+99*day}], start+7*day), [award]);
});

test('annual suppression is period-bound, owner-scoped and independent of lifetime purchases', async () => {
  let now = start;
  const ledger = new Ledger(new MemoryTransactions(), {clock:()=>now});
  const year = 365*day;
  const order = product({product:'mflip_ad_free_annual',until:start+year});
  const read = () => ledger.wallet('player');
  await fails(ledger.purchase({...order,until:null}),400);
  await ledger.purchase(order);
  assert.equal((await read()).suppressForcedAds,true);
  assert.equal((await read()).permanentAdSuppression,false);
  assert.equal((await ledger.wallet('other')).suppressForcedAds,false);
  await fails(ledger.purchase({...order,uid:'other',id:'transfer'}),409);
  await ledger.purchase({...order,id:'cancel',cancelled:true,at:++now});
  assert.equal((await read()).annualCancelled,true);
  assert.equal((await read()).suppressForcedAds,true);
  now=start+year;
  assert.equal((await read()).suppressForcedAds,false);
  const renewal = {...order,key:'next',id:'renewal',from:now,at:now,until:now+year};
  await ledger.purchase(renewal);
  assert.equal((await ledger.purchase(renewal)).duplicate,true);
  await ledger.purchase({...order,id:'old',action:'expire',at:++now});
  assert.equal((await read()).annualActive,true);
  await ledger.purchase({...renewal,id:'refund',action:'refund',at:++now});
  assert.equal((await read()).suppressForcedAds,false);
  await ledger.purchase({...renewal,id:'restore',action:'restore',at:++now});
  assert.equal((await read()).annualActive,true);
  await ledger.purchase(product({product:'mflip_remove_ads',key:'original',id:'legacy'}));
  await ledger.purchase({...renewal,id:'expired',action:'expire',at:++now});
  assert.equal((await read()).annualActive,false);
  assert.equal((await read()).suppressForcedAds,true);
  assert.deepEqual((await read()).owned,['mflip_remove_ads']);
});

test('revised starter grants the same items once and leaves forced-ad eligibility intact', async () => {
  const ledger = new Ledger(new MemoryTransactions(), {clock:()=>start});
  const starter = product({product:'mflip_starter_pack_v2'});
  await ledger.purchase(starter);
  assert.equal((await ledger.purchase({...starter,id:'another',key:'distinct'})).duplicate,true);
  let wallet = await ledger.wallet('player');
  assert.deepEqual(wallet.owned,[starter.product]);
  assert.deepEqual(wallet.boosters,{flash:3,magnet:2});
  assert.equal(wallet.paidCoins,1000);
  assert.equal(wallet.unlimitedKeysUntil,start+3600000);
  assert.equal(wallet.suppressForcedAds,false);
  await ledger.purchase({...starter,id:'refund',at:start+1,action:'refund'});
  wallet = await ledger.wallet('player');
  assert.equal(wallet.paidCoins,0);
  assert.equal(wallet.unlimitedKeysUntil,0);
  assert.equal(wallet.suppressForcedAds,false);
  assert.deepEqual(wallet.owned,[]);
});

test('legacy starter validates the signed purchase date but preserves known receipts', async () => {
  const store = new MemoryTransactions();
  const ledger = new Ledger(store, {clock:()=>start+day,legacyStarterCutoff:start+1});
  const legacy = product({product:'mflip_starter_pack',at:start+day});
  await fails(ledger.purchase({...legacy,key:'late',id:'late',from:start+1}),409);
  await ledger.purchase(legacy);
  const withoutCutoff = new Ledger(store, {clock:()=>start+day});
  await fails(withoutCutoff.purchase({...legacy,key:'unknown',id:'unknown'}),409);
  await withoutCutoff.purchase({...legacy,id:'refund',at:start+day+1,action:'refund'});
  await withoutCutoff.purchase({...legacy,id:'restore',at:start+day+2,action:'restore'});
  assert.equal((await withoutCutoff.wallet('player')).suppressForcedAds,true);
  assert.deepEqual((await withoutCutoff.wallet('player')).owned,[legacy.product]);
});
