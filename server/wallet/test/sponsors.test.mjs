import { randomUUID } from 'node:crypto';
import { deflateSync } from 'node:zlib';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Sponsors, catalog, creative, destination, flutterwaveSandbox, phase } from '../sponsors.mjs';
import { Events, compiledReplay, recordRank, week } from '../events.mjs';

const day=86400000;
function chunk(name,data){
  const body=Buffer.concat([Buffer.from(name),data]);
  let crc=0xffffffff;
  for(const byte of body){
    crc^=byte;
    for(let i=0;i<8;i++)crc=(crc>>>1)^(crc&1?0xedb88320:0);
  }
  const out=Buffer.alloc(data.length+12);
  out.writeUInt32BE(data.length);body.copy(out,4);
  out.writeUInt32BE((crc^0xffffffff)>>>0,out.length-4);
  return out;
}
function png(){
  const h=Buffer.alloc(13);h.writeUInt32BE(32);h.writeUInt32BE(32,4);h[8]=8;h[9]=2;
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',h),
    chunk('IDAT',deflateSync(Buffer.alloc(97*32))),chunk('IEND',Buffer.alloc(0))]).toString('base64');
}
test('sponsor catalog, PNG boundaries and safe links',()=>{
  assert.deepEqual(catalog().map(i=>i.amount),[5000,10000,15000]);
  assert.equal(creative(png()).width,32);
  assert.throws(()=>creative(Buffer.from('<svg/>').toString('base64')));
  assert.throws(()=>creative(png().slice(0,-8)));
  for(const url of ['javascript:alert(1)','https://127.0.0.1/test','https://name@valid.example','https://a.local']){
    assert.throws(()=>destination(url));
  }
  assert.equal(phase({state:'approved',start:1,end:2},2),'expired');
});

test('Flutterwave v3 uses the test key, current webhook contract and independent provider verification',async()=>{
  const calls=[], ref=randomUUID(), hash='synthetic-fixture-webhook-value';
  const env={secret:['FLWSECK','TEST-fixture'].join('_'),webhook:hash,redirect:'https://qa.example.test/sponsor-portal/',
    fetcher:async(url,request)=>{
      calls.push({url,request});
      return {ok:true,json:async()=>({status:'success',data:url.endsWith('/payments')
        ?{link:'https://checkout.flutterwave.com/v3/hosted/pay/fixture'}
        :{id:99,tx_ref:ref,amount:5000,currency:'NGN',status:'successful'}})};
    }};
  assert.throws(()=>flutterwaveSandbox({...env,secret:'live-fixture'}));
  const adapter=flutterwaveSandbox(env);
  assert.throws(()=>adapter.webhook({'flutterwave-signature':hash},{event:'charge.completed'}),{status:401});
  const notice=adapter.webhook({'verif-hash':hash},{event:'charge.completed',data:{tx_ref:ref,id:99}});
  assert.deepEqual(notice,{id:ref,transaction:99});
  assert.equal((await adapter.verify(notice.transaction)).tx_ref,ref);
  assert.match(await adapter.checkout({id:ref,amount:5000,currency:'NGN'},'owner@example.invalid'),/flutterwave.com/);
  assert.equal(JSON.parse(calls[1].request.body).amount,5000);
  assert.equal(calls[0].request.redirect,'error');
});

if(process.env.MFLIP_REFERRAL_EMULATOR==='1'){
  test('isolated sponsor reservation, verification, moderation, contest settlement and expiry',async()=>{
    assert.equal(process.env.FIRESTORE_EMULATOR_HOST,'127.0.0.1:8917');
    const {initializeApp,deleteApp}=await import('firebase-admin/app');
    const {getFirestore}=await import('firebase-admin/firestore');
    const projectId='demo-mflip-sponsor-'+randomUUID().slice(0,8);
    const app=initializeApp({projectId},'sponsor-test');
    try{
      const db=getFirestore(app);
      const owner={uid:randomUUID()},other={uid:randomUUID()},admin={uid:randomUUID(),sponsorAdmin:true};
      const start=Date.parse('2027-01-09T00:00:00Z');
      let now=start-2*day, proof;
      const sponsors=new Sponsors(db,{clock:()=>now,enabled:true,payment:{verify:async()=>proof}});
      const events=new Events(db,{clock:()=>now,coinRewards:true});
      const input={slot:'tournament',start:'2027-01-09',business:'Copper Library',message:'More stories await',
        category:'culture',url:'https://library.example',png:png(),policy:true};
      await assert.rejects(sponsors.reserve(owner,{...input,total:1}),{status:400});
      const race=await Promise.allSettled([sponsors.reserve(owner,input),sponsors.reserve(other,input)]);
      assert.equal(race.filter(x=>x.status==='fulfilled').length,1);
      const order=race.find(x=>x.status==='fulfilled').value;
      const buyer=race[0].status==='fulfilled'?owner:other, stranger=buyer===owner?other:owner;
      await assert.rejects(sponsors.status(stranger,order.id),{status:404});
      const base='http://127.0.0.1:8917/v1/projects/'+projectId+'/databases/(default)/documents';
      for(const path of ['sponsorOrders/'+order.id,'sponsorCreatives/'+order.id,'contests/'+order.id,'phase5Progress/'+buyer.uid]){
        const read=await fetch(base+'/'+path);
        assert.equal(read.status,403);
      }
      const direct=await fetch(base+'/sponsorControl/global',{method:'PATCH',
        headers:{'Content-Type':'application/json'},body:JSON.stringify({fields:{enabled:{booleanValue:true}}})});
      assert.equal(direct.status,403);
      proof={tx_ref:order.id,id:22,amount:1,currency:'NGN',status:'successful'};
      await assert.rejects(sponsors.verify(order.id,22),{status:400});
      proof.amount=15000;
      const paid=await Promise.all([sponsors.verify(order.id,22),sponsors.verify(order.id,22)]);
      assert.ok(paid.every(x=>x.state==='pending_review'));
      assert.deepEqual((await sponsors.available()).placements,[]);
      await assert.rejects(sponsors.moderate(buyer,order.id,{action:'approve',policyReviewed:true}),{status:403});
      await sponsors.moderate(admin,order.id,{action:'approve',policyReviewed:true});
      await sponsors.setEnabled(admin,true);
      await events.schedule(admin,{id:order.id});
      now=start+5000;
      const active=await sponsors.available();
      assert.equal(active.placements.length,1);
      assert.equal(active.placements[0].uid,undefined);
      assert.equal((await events.current(active.placements)).contests.length,1);
      proof={...proof,id:23};
      assert.equal((await sponsors.verify(order.id,23)).duplicateRefunds,1);
      assert.equal((await sponsors.verify(order.id,23)).duplicateRefunds,1);
      assert.equal((await sponsors.available()).placements.length,1);
      const recordRefund={action:'confirmRefund',transaction:23,reason:'QA operator reconciliation'};
      await assert.rejects(sponsors.moderate(buyer,order.id,recordRefund),{status:403});
      assert.equal((await sponsors.moderate(admin,order.id,recordRefund)).duplicateRefunds,0);
      await assert.rejects(sponsors.moderate(admin,order.id,recordRefund),{status:409});
      await assert.rejects(sponsors.metric(buyer,{id:order.id,kind:'impression',consent:false}),{status:403});
      const metric={id:order.id,kind:'impression',consent:true};
      const metrics=await Promise.all([sponsors.metric(buyer,metric),sponsors.metric(buyer,metric)]);
      assert.equal(metrics.filter(r=>r.recorded).length,1);
      assert.equal((await sponsors.report(buyer,order.id)).impression,1);
      await events.join(buyer.uid,order.id);
      await assert.rejects(events.submit(buyer.uid,order.id),{status:409});
      const {createHash}=await import('node:crypto');
      const ref=db.collection('phase6Ledger').doc(createHash('sha256').update('dailyEvidence:'+buyer.uid+':2027-01-09').digest('hex'));
      const replay={uid:buyer.uid,mode:'daily',rules:1,score:1200,stars:2,elapsedMs:48000,
        issued:now+10,verifiedAt:now+49000,maxCombo:6,maxMisses:1};
      await ref.set({...replay,mode:'practice'});
      await assert.rejects(events.submit(buyer.uid,order.id),{status:409});
      now+=50000;
      await ref.set(replay);
      await db.runTransaction(tx=>recordRank(db,tx,replay));
      assert.equal((await events.submit(buyer.uid,order.id)).score,1200);
      const bossId=randomUUID();
      await db.collection('sponsorOrders').doc(bossId).set({slot:'tournament',state:'approved',
        start,end:start+2*day,payment:'verified',refund:'none'});
      const vector=[0,2,1,6,3,5,4,7];
      const replayWorker=process.env.MFLIP_QA_BOSS_VERIFIER
        ? compiledReplay(process.env.MFLIP_QA_BOSS_VERIFIER)
        : async (taps,elapsedMs)=>{
            assert.deepEqual(taps,vector);
            assert.equal(elapsedMs,35000);
            return {score:2740,stars:3,bossMs:31000,maxCombo:4,maxMisses:0};
          };
      const cup=new Events(db,{clock:()=>now,replay:replayWorker,coinRewards:true});
      await cup.schedule(admin,{id:bossId});
      await cup.join(buyer.uid,bossId);
      const ticket=await cup.startBoss(buyer.uid,bossId);
      const submission={id:bossId,ticket:ticket.id,taps:vector};
      now+=35000;
      await assert.rejects(cup.finishBoss(stranger.uid,submission),{status:409});
      await assert.rejects(cup.finishBoss(buyer.uid,{...submission,assist:true}),{status:400});
      if(process.env.MFLIP_QA_BOSS_VERIFIER){
        await assert.rejects(cup.finishBoss(buyer.uid,{...submission,taps:[0,0]}),{status:400});
      }
      const verified=await Promise.all([cup.finishBoss(buyer.uid,submission),cup.finishBoss(buyer.uid,submission)]);
      assert.ok(verified.every(x=>x.score===2740));
      assert.equal((await cup.scores(buyer.uid,bossId)).players.length,1);
      await sponsors.setEnabled(admin,false);
      assert.equal((await sponsors.available()).placements.length,0);
      await sponsors.setEnabled(admin,true);
      await sponsors.moderate(admin,order.id,{action:'suspend',reason:'QA content withdrawal'});
      assert.equal((await sponsors.available()).placements.length,0);
      now=start+2*day;
      await events.close(admin,order.id);
      await assert.rejects(events.settle(admin,order.id),{status:409});
      await cup.close(admin,bossId);
      await Promise.all([cup.settle(admin,bossId),cup.settle(admin,bossId)]);
      assert.equal((await db.collection('contests').doc(bossId).collection('grants').get()).size,1);
      await events.preference(buyer.uid,{humorousTitles:false});
      const period='weekly-'+week(now-7*day);
      assert.equal((await events.rollup(admin,period)).duplicate,false);
      assert.equal((await events.rollup(admin,period)).duplicate,true);
      const titles=(await events.profile(buyer.uid)).titles.map(x=>x.id);
      assert.ok(titles.includes('speedDemon'));
      assert.ok(titles.includes('vaultMaster') && titles.includes('comboKing') && !titles.includes('clown'));
      await events.preference(buyer.uid,{humorousTitles:false});
      assert.ok((await events.profile(buyer.uid)).titles.some(t=>t.id==='vaultMaster'));
      now+=7*day;
      assert.equal((await events.profile(buyer.uid)).titles.length,0);
      assert.ok((await events.cleanup(admin)).removed>=1);
      const month=Date.parse('2027-02-01T00:00:00Z');
      now=month+day;
      await events.rollup(admin,'monthly-2027-01');
      const monthly=(await events.profile(buyer.uid)).titles.find(t=>t.id==='monthlySovereign');
      assert.equal(monthly.expiresAt-monthly.awardedAt,30*day);
      const {beginDeletion,finishDeletion}=await import('../account.mjs');
      const deletionProof='ab'.repeat(32);
      await beginDeletion(db,{uid:buyer.uid,auth_time:Math.floor(Date.now()/1000),firebase:{sign_in_provider:'anonymous'}},deletionProof);
      await finishDeletion(db,{deleteUser:async()=>{}},deletionProof);
      const retained=(await db.collection('sponsorOrders').doc(order.id).get()).data();
      assert.equal(retained.uid,undefined);
      assert.equal(retained.payment,'verified');
      assert.equal(retained.refund,'required');
      proof={...proof,id:24};
      assert.equal((await sponsors.verify(order.id,24)).duplicateRefunds,1);
      assert.equal((await db.collection('sponsorCreatives').doc(order.id).get()).exists,false);
      assert.equal((await db.collection('contests').doc(order.id).collection('entries').doc(buyer.uid).get()).exists,false);
    }finally{await deleteApp(app);}
  });
}
