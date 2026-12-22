import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createChallenge, loadChallenge, socialPage } from '../challenge.mjs';
import { Ledger } from '../ledger.mjs';

const input = { name:'Em & "Jo" $&', level:10, version:1, points:2000, combo:5, misses:2, seed:41 };
const now = 1700000000000;
async function setup(store) {
  const ledger = new Ledger(store, { clock:()=> now+500 });
  const {id} = await createChallenge(store,'owner',input,now);
  const payload = await loadChallenge(store,id,now);
  return { ledger,id,payload };
}
function memory() {
  let queue = Promise.resolve();
  let records = new Map();
  return { run(fn) {
    const next = queue.then(async()=>{
      const tx = structuredClone(records);
      const result = await fn(tx);
      records = tx;
      return result;
    });
    queue = next.catch(()=>{});
    return next;
  }};
}
test('canonical metadata escapes text, freezes rules and hides identity',async()=>{
  const store = memory();
  const {id,payload} = await setup(store);
  const html = socialPage(readFileSync(new URL('../../../web/index.html',import.meta.url),'utf8'),id,payload);
  assert.ok(html.includes('Em &amp; &quot;Jo&quot; $&amp; challenges you • 2000'));
  assert.ok(html.includes('https://play.mflipgame.com/c/'+id));
  assert.match(html,/summary_large_image/);
  assert.ok(!html.includes('owner'));
  assert.equal(payload.config.timerSec,60);
  assert.equal(payload.config.boss.name,'Runic Sentinel');
  assert.equal(payload.seed,41);
  assert.equal(await loadChallenge(store,id,now+7*86400000),null);
  for(const bad of ['../',id+'?points=900', '','x'.repeat(32)]) assert.equal(await loadChallenge(store,bad),null);
});
test('rejects injected names, invalid rules and wallet fields',async()=>{
  for(const bad of [{name:'<script>'},{name:'a'.repeat(33)},{name:'x\n'},{name:'\u202e'},
    {version:2},{seed:-1},{points:9999999},{level:100},{uid:'bad'},{promoCoins:250},{combo:1.1}])
    await assert.rejects(createChallenge(memory(),'owner',{...input,...bad}),{status:400});
});
async function evidence(store,uid,token,changes={}) {
  await store.run(async tx=>{
    tx.set('verifiedInstall:'+uid,{uid,token,firstInstall:true,device:'device',identity:'identity',
      inviterIdentity:'original',inviterDevice:'originalDevice',inviterUid:'owner',id:'install',at:now+10,...changes});
    tx.set('verifiedFirstClear:'+uid,{uid,verified:true,level:1,installId:'install',at:now+20});
  });
}
test('no credit for browser, self, forged or mismatched install evidence',async()=>{
  const store=memory();
  const {ledger,payload:{token}}=await setup(store);
  for(const [uid,t] of [['owner',token],['friend','x'.repeat(32)],['friend',token]])
    await assert.rejects(ledger.settleReferral(uid,t),{status:403});
  for(const bad of [{identity:'original'},{device:'originalDevice'},{firstInstall:false},{token:'bad'},{id:'different'},{at:now-1}]){
    await evidence(store,'friend',token,bad);
    await assert.rejects(ledger.settleReferral('friend',token),{status:403});
  }
  assert.equal((await ledger.wallet('owner')).promoCoins,0);
});
async function race(store) {
  const {ledger,payload:{token}}=await setup(store);
  await evidence(store,'friend',token);
  const results=await Promise.all(Array.from({length:4},()=>ledger.settleReferral('friend',token)));
  assert.equal(results.filter(x=>!x.duplicate).length,1);
  for(const uid of ['friend','owner']){
    const w=await ledger.wallet(uid);
    assert.deepEqual([w.paidCoins,w.promoCoins,w.boosters.flash,w.revision],[0,250,1,1]);
  }
  for(const changes of [{identity:'new'},{device:'new'}]){
    await evidence(store,'another',token,changes);
    await assert.rejects(ledger.settleReferral('another',token),{status:409});
  }
}
test('atomic mutual settlement and reinstall deduplication',()=>race(memory()));
if(process.env.MFLIP_REFERRAL_EMULATOR==='1'){
  test('isolated Firestore transaction race',async()=>{
    assert.equal(process.env.FIRESTORE_EMULATOR_HOST,'127.0.0.1:8917');
    const { initializeApp, deleteApp } = await import('firebase-admin/app');
    const { getFirestore } = await import('firebase-admin/firestore');
    const { ledgerStore } = await import('../store.mjs');
    const app = initializeApp({projectId:'demo-mflip-'+Date.now()});
    try { await race(ledgerStore(getFirestore(app))); } finally { await deleteApp(app); }
  });
}
