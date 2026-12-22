import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { beginDeletion, finishDeletion } from '../account.mjs';
import { Ledger } from '../ledger.mjs';
import { ledgerStore } from '../store.mjs';
import { createChallenge, loadChallenge } from '../challenge.mjs';

const proof = () => randomBytes(32).toString('hex');
test('deletion refuses malformed receipts and stale linked authentication', async () => {
  const db = {collection() { throw Error('No database access expected'); }};
  await assert.rejects(beginDeletion(db, {uid:'a',auth_time:100},proof(),500000), {status:403});
  await assert.rejects(finishDeletion(db, {}, 'not-a-receipt'), {status:400});
});

if (process.env.MFLIP_REFERRAL_EMULATOR === '1') {
  test('Firestore deletion survives interruption and preserves frozen wallet receipts', async () => {
    assert.equal(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:8917');
    const {initializeApp,deleteApp} = await import('firebase-admin/app');
    const {getFirestore} = await import('firebase-admin/firestore');
    const app = initializeApp({projectId:'demo-mflip-deletion'}, 'deletion');
    const db = getFirestore(app);
    const uid = proof(), other = proof(), key = proof();
    const now = Date.now();
    const digest = value => createHash('sha256').update(value).digest('hex');
    const store = ledgerStore(db);
    const closedWallet = new Ledger(ledgerStore(db, uid));
    const wallet = new Ledger(store);
    await wallet.purchase({
      uid, id:'synthetic-delivery:'+uid, key:'SANDBOX:TEST_STORE:'+uid,
      product:'mflip_coins_small', action:'grant', at:now, from:now,
    });
    const walletBefore = await wallet.wallet(uid);
    assert.equal(walletBefore.paidCoins,500);
    const identify = owner => ({uid:owner, auth_time:Math.floor(now/1000)});
    try {
      const input = {name:'QA Only',level:10,version:1,points:2000,combo:5,misses:2,seed:41};
      const {id} = await createChallenge(store,uid,input);
      const publicChallenge = await loadChallenge(store,id);
      const ref = db.collection('phase5Progress').doc(uid);
      await ref.set({schemaVersion:1,progression:{}});
      const chapter = ref.collection('chapters').doc('3');
      await chapter.set({revision:1,page:{}});
      await db.collection('phase5Progress').doc(other).set({schemaVersion:1,progression:{}});
      await store.run(async tx => {
        tx.set('board:all-time',{players:[{uid,score:10},{uid:other,score:20}]});
        tx.set('seasonalTitles:'+uid,{awards:[{id:'qa'}]});
        tx.set('delivery:qa:'+uid,{uid,key:'receipt'});
        tx.set('friends:'+other,{uids:[uid]});
      });
      await beginDeletion(db,identify(uid),key,now);
      await beginDeletion(db,identify(uid),key,now);
      await assert.rejects(beginDeletion(db,identify(other),key,now),{status:409});
      await assert.rejects(closedWallet.wallet(uid),{status:410});
      await assert.rejects(finishDeletion(db,{},proof()),{status:404});
      await assert.rejects(finishDeletion(db,{deleteUser:async()=>{throw Error('offline');}},key),/offline/);
      let deletes = 0;
      const auth = {deleteUser:async owner=>{assert.equal(owner,uid); deletes++;}};
      assert.deepEqual(await finishDeletion(db,auth,key),{deleted:true});
      assert.deepEqual(await finishDeletion(db,auth,key),{deleted:true});
      assert.equal(deletes,1);
      assert.equal((await ref.get()).exists,false);
      assert.equal((await chapter.get()).exists,false);
      assert.equal((await db.collection('phase5Progress').doc(other).get()).exists,true);
      assert.equal(await loadChallenge(store,id),null);
      assert.equal((await store.run(tx=>tx.get('invite:'+publicChallenge.token))).disabled,true);
      assert.deepEqual(await store.run(tx=>tx.get('board:all-time')),{players:[{uid:other,score:20}]});
      assert.deepEqual(await store.run(tx=>tx.get('friends:'+other)),{uids:[]});
      assert.deepEqual(await wallet.wallet(uid),walletBefore);
      assert.equal((await db.collection('phase6Ledger').doc(digest('delivery:qa:'+uid)).get()).exists,true);
    } finally { await deleteApp(app); }
  });
}
