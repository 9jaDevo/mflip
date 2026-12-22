import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { acceptInstall, dashboard, publicInvite, submitCode } from '../referrals.mjs';
import { createChallenge, landing, loadChallenge, practicePage } from '../challenge.mjs';
import { lookupLimiter } from '../challenge_host.mjs';
import { Ledger } from '../ledger.mjs';
import { ledgerStore } from '../store.mjs';
import { beginDeletion, finishDeletion } from '../account.mjs';

const tokenFor = async (store, uid) => (await store.run(tx=>tx.get('directInvite:'+uid))).token;
const day = 86400000;
const now = 1800000000000;
function memory() {
  let records = new Map(), queue = Promise.resolve();
  return {run(fn) {
    const next = queue.then(async () => {
      const tx = structuredClone(records);
      const result = await fn(tx);
      records = tx;
      return result;
    });
    queue = next.catch(()=>{});
    return next;
  }};
}
test('stable direct link, limited guesses, expiry, revocation and private practice', async () => {
  const store = memory();
  const get = (rotate=false) => dashboard(store,'private-owner',rotate,now);
  const row = await get();
  assert.match(row.code,/^[A-HJ-NP-Z2-9]{6}$/);
  assert.equal('token' in row,false);
  assert.equal((await dashboard(store,'private-owner',false,now+365*day)).code,row.code);
  assert.equal((await get()).created,false);
  assert.equal(await publicInvite(store,row.code,now),row.code);
  assert.equal(await publicInvite(store,row.code.toLowerCase(),now+365*day),row.code);
  for (const bad of ['O001II','B2!!22','ABCDE','abcdeff','ſAAAAA']) {
    assert.equal(await publicInvite(store,bad,now),null);
  }
  assert.equal(await publicInvite(store,'a'.repeat(32),now),null);
  assert.equal(await publicInvite(store,'../',now),null);
  const html = landing(row.code,row.code,'Android',{MFLIP_PLAY_URL:'https://invalid.example'});
  assert.match(html,/Coming soon/);
  assert.ok(html.includes('/r/'+row.code+'/play'));
  assert.ok(!html.includes('private-owner'));
  assert.match(practicePage('<!--CHALLENGE-->',row.code),/practice/);
  await assert.rejects(submitCode(store,'private-owner',row.code,now),{status:403});
  for (let i=0;i<10;i++) await assert.rejects(submitCode(store,'guess','BAD',now),{status:403});
  await assert.rejects(submitCode(store,'guess',row.code,now),{status:429});
  assert.notEqual((await get(true)).code,row.code);
  assert.equal(await publicInvite(store,row.code,now),null);
  await assert.rejects(submitCode(store,'f',row.code,now),{status:403});
  for(let i=0;i<3;i++) await get(true);
  await assert.rejects(get(true),{status:429});
});

test('trusted code fallback requires independent evidence and cannot mask bad tokens', async () => {
  const store = memory();
  const {code} = await dashboard(store,'owner',false,now);
  const token = await tokenFor(store,'owner');
  const uid = 'friend';
  await submitCode(store,uid,code,now+10);
  const proof = {uid,firstInstall:true,id:'a',at:now+1,device:'d',identity:'p',
    inviterDevice:'other',inviterIdentity:'o',inviterUid:'owner'};
  await assert.rejects(acceptInstall(store,proof,now+20));
  await assert.rejects(acceptInstall(store,{...proof,allowCode:true,token:'bad'},now+20));
  await acceptInstall(store,{...proof,allowCode:true},now+20);
  assert.equal((await store.run(tx=>tx.get('verifiedInstall:'+uid))).token,token);
  await assert.rejects(submitCode(store,uid,code,now+21));
  await assert.rejects(new Ledger(store,{clock:()=>now+21}).settleReferral(uid,token));
  assert.equal((await new Ledger(store).wallet(uid)).promoCoins,0);
});

test('public enumeration is bounded per peer and in aggregate', () => {
  const allowed = lookupLimiter(2,3);
  assert.equal(allowed('a',now),true);
  assert.equal(allowed('a',now),true);
  assert.equal(allowed('a',now),false);
  assert.equal(allowed('b',now),true);
  assert.equal(allowed('c',now),false);
  assert.equal(allowed('a',now+60000),true);
});

async function concurrent(store) {
  const first = await Promise.all(Array.from({length:4},()=>dashboard(store,'shared',false,now)));
  assert.equal(first.filter(row=>row.created).length,1);
  assert.equal(new Set(first.map(row=>row.code)).size,1);
  const winners = await Promise.all(['B','C'].map(prefix=>{
    // Retry the same collision even when Firestore restarts the entire transaction.
    return dashboard(store,'player'+prefix,false,now,attempt=>attempt===0?'TT7777':prefix+'77889');
  }));
  assert.equal(new Set(winners.map(row=>row.code)).size,2);
  assert.ok(winners.some(row=>row.code==='TT7777'));
  let draws=0;
  await assert.rejects(dashboard(store,'collision',false,now,()=>{draws++;return 'TT7777';}),{status:503});
  assert.equal(draws,8);
  assert.equal(await store.run(tx=>tx.get('directInvite:collision')),undefined);
}
test('atomic per-owner creation, collisions and bounded retries',()=>concurrent(memory()));

test('legacy tokens and codes retain their deadline while aliases survive it',async()=>{
  const store=memory(), token='X'.repeat(32), code='A01B2C3D4E5F', uid='old';
  await store.run(async tx=>{
    tx.set('directInvite:'+uid,{token});
    tx.set('invite:'+token,{uid,code,created:now,expires:now+day});
    tx.set('inviteCode:'+code,{token});
  });
  const alias=(await dashboard(store,uid,false,now+1)).code;
  assert.equal(await tokenFor(store,uid),token);
  assert.equal(await publicInvite(store,token,now+2),code);
  assert.match(landing(token,code,'Android',{}),/before the invite expires/);
  await submitCode(store,'friend',code.toLowerCase(),now+2);
  await submitCode(store,'second',alias.toLowerCase(),now+2);
  const proof = {uid:'friend',allowCode:true,firstInstall:true,id:'a',at:now+1,device:'d',identity:'p',
    inviterDevice:'other',inviterIdentity:'o',inviterUid:uid};
  await acceptInstall(store,proof,now+3);
  await store.run(async tx=>tx.set('verifiedFirstClear:friend',
    {uid:'friend',level:1,verified:true,installId:'a',at:now+4}));
  await assert.rejects(new Ledger(store,{clock:()=>now+day}).settleReferral('friend',token));
  assert.equal(await publicInvite(store,token,now+day),null);
  await assert.rejects(submitCode(store,'third',code,now+day));
  assert.equal((await dashboard(store,uid,false,now+day)).code,alias);
  assert.equal(await publicInvite(store,alias,now+day),alias);
  assert.equal((await dashboard(store,uid,false,now+day)).pending,0);
  await dashboard(store,uid,true,now+day);
  assert.equal(await publicInvite(store,alias,now+day),null);
  await assert.rejects(acceptInstall(store,{...proof,uid:'second',id:'b',device:'e',identity:'q'},now+day));
});

test('each verified install has its own non-renewable 30-day window', async()=>{
  const store=memory();
  const {code}=await dashboard(store,'owner',false,now);
  const token=await tokenFor(store,'owner');
  for (const [user,offset] of [['early',1],['later',2]]) {
    const at=now+offset*day;
    const proof={uid:user,token:code,firstInstall:true,id:user,at,device:user,identity:user,
      inviterDevice:'x',inviterIdentity:'y',inviterUid:'owner'};
    await acceptInstall(store,proof,at);
    await store.run(async tx=>tx.set('verifiedFirstClear:'+user,
      {uid:user,level:1,verified:true,installId:user,at:at+10}));
  }
  const clock=()=>now+31*day;
  const ledger=new Ledger(store,{clock});
  assert.equal((await dashboard(store,'owner',false,clock())).pending,1);
  await assert.rejects(ledger.settleReferral('early',token));
  assert.equal((await ledger.settleReferral('later',token)).duplicate,false);
  assert.equal((await ledger.settleReferral('later',token)).duplicate,true);
  assert.equal((await ledger.wallet('owner')).promoCoins,250);
});

async function verify(store, db) {
  const uid = 'new-player', owner = 'inviter';
  const ledger = new Ledger(store,{clock:()=>now+200});
  const read = () => dashboard(store,owner,false,now+100);
  const {code} = await dashboard(store,owner,false,now);
  const token = await tokenFor(store,owner);
  await submitCode(store,uid,code,now+1);
  assert.equal((await read()).pending,0);
  const {id} = await createChallenge(store,'second',{name:'Friend',level:1,version:1,
    seed:3,points:100,combo:1,misses:1},now);
  const other = (await loadChallenge(store,id,now)).token;
  const proof = {uid,token:code.toLowerCase(),firstInstall:true,id:'i',at:now+10,device:'a',identity:'b',
    inviterDevice:'c',inviterIdentity:'d',inviterUid:owner};
  for (const bad of [{uid:owner},{token:'z'.repeat(32)},{identity:'d'},{device:'c'},{firstInstall:false}]) {
    await assert.rejects(acceptInstall(store,{...proof,...bad},now+20),{status:403});
  }
  await assert.rejects(acceptInstall(store,proof,now+31*86400000),{status:403});
  await acceptInstall(store,proof,now+20);
  assert.equal((await acceptInstall(store,proof,now+20)).duplicate,true);
  await assert.rejects(acceptInstall(store,{...proof,token:other,inviterUid:'second'},now+30));
  await assert.rejects(ledger.settleReferral(uid,token));
  assert.equal((await read()).pending,1);
  for (const user of [uid,owner]) assert.equal((await ledger.wallet(user)).promoCoins,0);
  await store.run(async tx=>tx.set('verifiedFirstClear:'+uid,
    {uid,level:1,verified:true,installId:proof.id,at:now+50}));
  const results = await Promise.all(Array.from({length:4},()=>ledger.settleReferral(uid,token)));
  assert.equal(results.filter(r=>!r.duplicate).length,1);
  await assert.rejects(ledger.settleReferral(uid,other),{status:409});
  const stats = await read();
  assert.deepEqual([stats.pending,stats.verified,stats.coins,stats.flashes],[0,1,250,1]);
  assert.ok(!JSON.stringify(stats).includes(uid));
  for (const user of [uid,owner]) {
    const w = await ledger.wallet(user);
    assert.deepEqual([w.paidCoins,w.promoCoins,w.boosters.flash],[0,250,1]);
  }
  if (db) {
    const close = async user => {
      const key = randomBytes(32).toString('hex');
      await beginDeletion(db,{uid:user,auth_time:now/1000},key,now);
      await finishDeletion(db,{deleteUser:async()=>{}},key);
    };
    await close(uid);
    assert.equal(await store.run(tx=>tx.get('inviteHint:'+uid)),undefined);
    await acceptInstall(store,{...proof,uid:'pending',device:'x',identity:'y',id:'z'},now+30);
    await close('pending');
    assert.equal((await read()).pending,0);
    await close(owner);
    assert.equal(await publicInvite(store,code,now+100),null);
    assert.deepEqual(await store.run(tx=>tx.get('inviteCode:'+code)),{retired:true});
    await assert.rejects(dashboard(store,'other',false,now,()=>code),{status:503});
    assert.equal((await store.run(tx=>tx.get('wallet:'+owner))).promoCoins,250);
  }
  for (const replay of [{device:'a'},{identity:'b'},{id:'i'}]) {
    await assert.rejects(acceptInstall(store,{...proof,token:other,inviterUid:'second',
      uid:'recreated',id:'new',device:'fresh',identity:'other',...replay},now+100));
  }
}
test('first attribution, pending evidence and cross-funnel settlement',()=>verify(memory()));
if (process.env.MFLIP_REFERRAL_EMULATOR === '1') {
  test('Firestore direct referral race, deletion and recreation',async()=>{
    assert.equal(process.env.FIRESTORE_EMULATOR_HOST,'127.0.0.1:8917');
    const {initializeApp,deleteApp} = await import('firebase-admin/app');
    const {getFirestore} = await import('firebase-admin/firestore');
    const app = initializeApp({projectId:'demo-direct-'+Date.now()},'direct');
    const db = getFirestore(app);
    try { await concurrent(ledgerStore(db)); await verify(ledgerStore(db),db); } finally { await deleteApp(app); }
  });
}
