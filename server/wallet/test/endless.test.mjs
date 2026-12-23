import { advanceActivity, publicStats } from '../legacy.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { syncCampaign } from '../campaign.mjs';
import { generateLevel } from '../level-generator.mjs';
import { createChallenge, loadChallenge } from '../challenge.mjs';

const vectors = JSON.parse(readFileSync(new URL('../../../test/fixtures/campaign_v2.json',import.meta.url)));
const score = (stars=2, ranked=true) => ({stars,ranked,bestScore:600,bestTimeSec:24});
const upload = (chapter,generated={},claimedMilestoneChests=[]) => ({schemaVersion:2,chapter,
  progression:{campaignVersion:2,levels:{},generated,claimedMilestoneChests,highestUnlockedLevel:2147483647,unlockedAchievements:[]}});

test('v2 deterministic vectors and historical challenge isolation',async()=>{
  for (const config of vectors) assert.deepEqual(generateLevel(config.levelId), config);
  const docs = new Map();
  const store = {run: fn=>fn({set:(key,data)=>docs.set(key,data),get:key=>docs.get(key)})};
  const input = {level:100,seed:generateLevel(100).canonicalSeed,version:2,name:'QA',points:500,misses:1,combo:3};
  const {id} = await createChallenge(store,'player',input);
  const saved = await loadChallenge(store,id);
  assert.deepEqual(saved.config,{...generateLevel(100),timerSec:60});
  await assert.rejects(createChallenge(store,'player',{...input,seed:3}),{status:400});
  await assert.rejects(createChallenge(store,'player',{...input,level:2147483648}),{status:400});
});

test('v2 invalid progress is rejected before Firestore or wallet access',async()=>{
  for (const payload of [upload(1,{11:score()}),upload(1,{1:score(4)}),upload(1,{},[3]),
    upload(1,{1:{...score(),bestScore:90000}}),{...upload(1),coins:50},
    {...upload(1),uid:'another'},upload(214748366),upload(1,{1:{...score(),mode:'practice'}})]) {
    await assert.rejects(syncCampaign({},'qa',payload), {status:400});
  }
});

if (process.env.MFLIP_REFERRAL_EMULATOR === '1') {
  test('isolated migration, concurrent mobile and PC pages, old client rejection and deletion', async()=>{
    assert.equal(process.env.FIRESTORE_EMULATOR_HOST,'127.0.0.1:8917');
    const {initializeApp,deleteApp} = await import('firebase-admin/app');
    const {getFirestore} = await import('firebase-admin/firestore');
    const app = initializeApp({projectId:'demo-mflip-endless'},'endless');
    const db=getFirestore(app);
    const uid=randomUUID(),other=randomUUID();
    const root=db.collection('phase5Progress').doc(uid);
    const sync=data=>syncCampaign(db,uid,data);
    const legacy={schemaVersion:1,progression:{highestUnlockedLevel:20,
      levels:Object.fromEntries(Array.from({length:20},(_,i)=>[i+1,score()])),
      claimedMilestoneChests:[3,7,20],unlockedAchievements:['m_first_flip']}};
    try {
      await root.set(legacy);
      const migrated=await sync(upload(1));
      assert.equal(migrated.highest,21);
      assert.deepEqual((await root.get()).get('progression'),legacy.progression);
      await assert.rejects(sync(legacy),{status:409});
      await assert.rejects(sync(upload(3,{22:score()})),{status:400});
      const mobile=upload(3,{21:score(3,false)});
      const pc=upload(3,{21:score(1),22:score(),23:score()},[23]);
      pc.progression.perfectLevels=[22,22];
      pc.progression.activity=22;
      await assert.rejects(sync({...mobile,progression:{...mobile.progression,perfectLevels:[21]}}),{status:400});
      await assert.rejects(sync({...mobile,progression:{...mobile.progression,legacyStats:{daily:365}}}),{status:400});
      await Promise.all([sync(mobile),sync(pc)]);
      const snapshot=await sync({schemaVersion:2,after:0});
      assert.equal(snapshot.highest,24);
      const last=snapshot.pages.at(-1).page;
      assert.equal(snapshot.legacyStats.days,1);
      assert.deepEqual(last.perfectLevels,[22]);
      assert.equal(last.generated[21].stars,1);
      assert.equal(last.generated[21].unrankedResult.stars,3);
      assert.deepEqual(last.claimedMilestoneChests,[23]);
      assert.equal((await sync(mobile)).revision,snapshot.revision);
      assert.equal((await sync(pc)).revision,snapshot.revision);
      assert.equal((await syncCampaign(db,other,upload(1))).highest,1);
      assert.equal((await db.collection('phase6Ledger').limit(1).get()).size,0);
      const item=(chapter,generated)=>({chapter,progression:upload(chapter,generated).progression});
      const full=n=>Object.fromEntries(Array.from({length:10},(_,i)=>[(n-1)*10+i+1,score()]));
      const payload={schemaVersion:2,batch:[item(3,full(3)),item(4,full(4)),item(5,full(5))]};
      const invalid=structuredClone(payload);
      invalid.batch[2].progression.wallet=123;
      await assert.rejects(sync(invalid),{status:400});
      await assert.rejects(sync({...payload,batch:[item(3,full(3)),item(5,full(5))]}),{status:400});
      assert.equal((await sync({schemaVersion:2,after:0})).highest,24);
      const [a,b]=await Promise.all([sync(payload),sync(payload)]);
      assert.equal(a.highest,51);
      assert.equal(a.revision,b.revision);
      const newer=await sync(upload(5,{50:score(3)}));
      assert.equal((await sync(payload)).revision,newer.revision);
      const page=await sync({schemaVersion:2,after:0,limit:2,byteLimit:16384});
      assert.equal(page.pages.length,2);
      const rest=await sync({schemaVersion:2,after:page.pages.at(-1).revision,limit:32});
      assert.equal(rest.pages.at(-1).page.generated[50].stars,3);
      assert.ok(rest.pages.every(x=>x.revision>page.pages.at(-1).revision));
      for(const bad of [{batch:Array(33).fill(payload.batch[0])},{batch:[]},
        {batch:payload.batch.toReversed()},{after:newer.revision+1},{after:0,limit:33},
        {after:0,byteLimit:100000},{batch:payload.batch,uid:other}]){
        await assert.rejects(sync({schemaVersion:2,...bad}),{status:400});
      }
      await db.recursiveDelete(root);
      assert.equal((await root.collection('legacy').get()).size,0);
      assert.equal((await root.collection('chapters').get()).size,0);
    } finally {await deleteApp(app);}
  });
}

test('UTC activity, verified Daily deduplication, expiry and permanent dated bests',()=>{
  const day=86400000;
  let stats;
  for(let i=1;i<=365;i++){
    const now=(21000+i)*day;
    stats=advanceActivity(stats,now,true);
    assert.deepEqual(advanceActivity(stats,now+1,true),stats);
    assert.deepEqual(advanceActivity(stats,now-day,true),stats);
    assert.equal(stats.days,i);
    assert.equal(stats.daily,i);
    for(const n of [14,30,90,365])assert.equal(stats['days'+n],i>=n?21000+n:undefined);
    for(const n of [30,100,200,365])assert.equal(stats['daily'+n],i>=n?21000+n:undefined);
  }
  const after=advanceActivity(stats,21367*day);
  assert.equal(after.streak,1);
  assert.equal(after.days,365);
  assert.deepEqual(publicStats(after),publicStats(stats));
});
