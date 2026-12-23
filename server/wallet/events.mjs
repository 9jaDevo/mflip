import { advanceActivity, legacyRef } from './legacy.mjs';
import { execFile } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { assertActive, deletionRef } from './account.mjs';
import { creditEarnedCoins, Ledger, SettlementError } from './ledger.mjs';
import { activeTitles, seasonalTitle } from './seasonal.mjs';

export function compiledReplay(executable) {
  let running = 0;
  return async (taps, elapsedMs) => {
    check(running < 4,'verification busy',503);
    running++;
    try {
      return await new Promise((resolve,reject)=>{
        const child=execFile(executable,[],{timeout:3000,maxBuffer:4096,windowsHide:true,env:{}},
          (error,stdout)=>{
            if (error) return reject(new SettlementError(error.code===1?400:503,'boss replay rejected'));
            try { resolve(JSON.parse(stdout)); }
            catch { reject(new SettlementError(503,'verification unavailable')); }
          });
        child.stdin.on('error',reject);
        child.stdin.end(JSON.stringify({taps,elapsedMs}));
      });
    } finally { running--; }
  };
}

const day = 86_400_000;
const date = ms => new Date(ms).toISOString().slice(0,10);
export function week(ms) {
  return date(ms - (new Date(ms).getUTCDay()+6)%7*day);
}
const hash = string => createHash('sha256').update(string).digest('hex');
const player = uid => hash(uid).slice(0,16);
const check = (ok, reason, status=400) => { if(!ok)throw new SettlementError(status,reason); };
const idCheck = id => {
  check(typeof id==='string' && /^[0-9a-f-]{36}$/.test(id),'invalid contest');
  return id;
};
const admin = user => check(user?.sponsorAdmin===true,'administrator required',403);
const byScore = (a,b)=>b.score-a.score || a.elapsedMs-b.elapsedMs || (a.uid<b.uid?-1:a.uid>b.uid?1:0);
export const publicScore = (row,uid,titles=[])=>({
  player:player(row.uid),score:row.score,elapsedMs:row.elapsedMs,
  stars:row.stars,mine:row.uid===uid,titles,
});
const ledgerDoc = (db,key)=>db.collection('phase6Ledger').doc(hash(key));
export const rankCollection = (db,period)=>db.collection('competitionPeriods').doc(period).collection('scores');

export async function recordRank(db,tx,evidence){
  // Called solely from the existing authenticated Daily replay settlement.
  // v1 is the Daily rule set, independent of campaign rules and its Level 100.
  check(evidence.mode==='daily' && evidence.rules===1,'unknown verified replay rules');
  const periods=['weekly-'+week(evidence.verifiedAt),'monthly-'+date(evidence.verifiedAt).slice(0,7),'all-time'];
  const refs=periods.map(period=>rankCollection(db,period).doc(evidence.uid));
  const activity=legacyRef(db,evidence.uid);
  const [prior,...before]=await tx.getAll(activity,...refs);
  tx.set(activity,advanceActivity(prior.data(),evidence.verifiedAt,true));
  for(const doc of before){
    const prior=doc.data();
    const best=prior?.score!=null && byScore(prior,evidence)<=0 ? prior:evidence;
    tx.set(doc.ref,{...best,
      ...(prior?.bossMs && {bossMs:prior.bossMs}),
      maxCombo:Math.max(prior?.maxCombo??0,evidence.maxCombo),
      maxMisses:Math.max(prior?.maxMisses??0,evidence.maxMisses),
    });
  }
}

export async function readRank(db,period,uid,now,tx) {
  const result=await tx.get(rankCollection(db,period).orderBy('score','desc').orderBy('elapsedMs').limit(50));
  if(result.empty)return null; // Existing bounded snapshot remains the fallback.
  const rows=result.docs.map(doc=>doc.data());
  const legacyKey=period==='all-time'?'board:all-time':'board:weekly:'+period.slice(7);
  const legacy=(await tx.get(ledgerDoc(db,legacyKey))).data()?.players??[];
  const best=new Map();
  for(const row of [...rows,...legacy]){
    if(!best.has(row.uid)||byScore(row,best.get(row.uid))<0)best.set(row.uid,row);
  }
  const combined=[...best.values()].sort(byScore).slice(0,50);
  const titles=await tx.getAll(...combined.map(row=>ledgerDoc(db,'seasonalTitles:'+row.uid)));
  return combined.map((row,i)=>publicScore(row,uid,activeTitles(titles[i].data()?.awards,now)
    .filter(award=>award.id!=='clown'||row.uid===uid||titles[i].data()?.publicHumor===true)));
}

export class Events {
  constructor(db,{clock=Date.now,coinRewards=false,replay=null}={}){
    this.replay=replay;
    this.db=db;this.clock=clock;this.coinRewards=coinRewards;
  }
  ref=id=>this.db.collection('contests').doc(idCheck(id));
  profileRef=uid=>this.db.collection('playerPreferences').doc(uid);
  async profile(uid){
    const now=this.clock();
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,uid);
      const [pref,title]=await tx.getAll(this.profileRef(uid),ledgerDoc(this.db,'seasonalTitles:'+uid));
      const humorousTitles=pref.data()?.humorousTitles!==false;
      return { serverNow:now, humorousTitles,
        titles:activeTitles(title.data()?.awards,now).filter(t=>t.id!=='clown'||humorousTitles) };
    });
  }
  async preference(uid,data){
    check(Object.keys(data).length===1 && typeof data.humorousTitles==='boolean','invalid preference');
    await this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,uid);
      const ref=ledgerDoc(this.db,'seasonalTitles:'+uid);
      const old=(await tx.get(ref)).data();
      tx.set(this.profileRef(uid),data,{merge:true});
      if (!data.humorousTitles && old) {
        const now=this.clock();
        const awards=activeTitles(old.awards,now).filter(award=>award.id!=='clown');
        tx.set(ref,{awards,publicHumor:false,
          phase12ExpiresAt:awards.length ? Math.max(...awards.map(award=>award.expiresAt)) : now},
        {merge:true});
      }
    });
    return this.profile(uid);
  }

  async schedule(user,data){
    admin(user);
    check(Object.keys(data).length===1,'invalid contest fields');
    const ref=this.ref(data.id), now=this.clock();
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      const [order,existing]=await tx.getAll(this.db.collection('sponsorOrders').doc(data.id),ref);
      const sponsor=order.data();
      check(sponsor?.slot==='tournament' && sponsor.state==='approved' &&
        sponsor.payment==='verified' && sponsor.refund==='none' && sponsor.end>now,'sponsor not eligible',409);
      if(existing.exists)return { id:ref.id };
      tx.create(ref,{id:ref.id,start:sponsor.start,end:sponsor.end,mode:this.replay?'boss':'daily',rules:this.replay?2:1,state:'scheduled'});
      return { id:ref.id };
    });
  }

  async current(placements){
    const ids=placements.filter(x=>x.slot==='tournament').map(x=>x.id);
    const docs=ids.length ? await this.db.getAll(...ids.map(id=>this.ref(id))) : [];
    const now=this.clock();
    return { serverNow:now, contests:docs.map(d=>d.data()).filter(x=>
      x?.state==='scheduled' && x.start<=now && x.end>now).map(c=>({
      id:c.id,start:c.start,end:c.end,mode:c.mode,rules:c.rules,
      title:placements.find(p=>p.id===c.id).business+' Vault Cup',
    })) };
  }

  async _open(tx,ref,now){
    const [doc,order,control]=await tx.getAll(ref,this.db.collection('sponsorOrders').doc(ref.id),
      this.db.collection('sponsorControl').doc('global'));
    const c=doc.data(), o=order.data();
    check(c?.state==='scheduled' && c.start<=now && c.end>now && o?.state==='approved' &&
      o.payment==='verified' && o.refund==='none' && control.data()?.enabled===true,'contest unavailable',409);
    return c;
  }
  async join(uid,id){
    const ref=this.ref(id), now=this.clock(), entry=ref.collection('entries').doc(uid);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,uid);
      const contest=await this._open(tx,ref,now);
      const prior=(await tx.get(entry)).data();
      if (!prior)tx.create(entry,{uid,joined:now});
      return {joined:prior?.joined??now, mode:contest.mode,rules:contest.rules};
    });
  }
  async startBoss(uid,id) {
    check(this.replay,'verifier unavailable',503);
    const ref=this.ref(id), entry=ref.collection('entries').doc(uid);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,uid);
      const now=this.clock(), contest=await this._open(tx,ref,now);
      const prior=(await tx.get(entry)).data();
      check(prior && contest.mode==='boss' && contest.rules===2,'join a ranked boss contest first',409);
      check(!prior.ticket || now-prior.ticket.issued>=5000,'please wait before restarting',429);
      const ticket={id:randomUUID(),issued:now,level:10,rules:2};
      tx.update(entry,{ticket});
      return ticket;
    });
  }

  async finishBoss(uid,data) {
    const {id,ticket,taps}=data;
    check(this.replay && Object.keys(data).length===3 && typeof ticket==='string' &&
      Array.isArray(taps) && taps.length<=64 && taps.every(Number.isSafeInteger),'invalid replay');
    const ref=this.ref(id), entry=ref.collection('entries').doc(uid), now=this.clock();
    const read=async tx=>{
      await assertActive(tx,this.db,uid);
      const contest=await this._open(tx,ref,now);
      const previous=(await tx.get(entry)).data();
      check(contest.mode==='boss' && contest.rules===2 && previous?.ticket?.id===ticket,
        'invalid or superseded ticket',409);
      return previous;
    };
    const before=await this.db.runTransaction(read);
    if(before.ticket.used)return publicScore(before,uid);
    check(now>before.ticket.issued && now-before.ticket.issued<300000,'expired ticket');
    const result=await this.replay(taps,now-before.ticket.issued);
    check([result.score,result.bossMs,result.stars,result.maxCombo,result.maxMisses].every(Number.isSafeInteger)
      && result.bossMs>0 && result.score>0,'invalid verified result');
    return this.db.runTransaction(async tx=>{
      const prior=await read(tx);
      if(prior.ticket.used)return publicScore(prior,uid);
      const value={...result,elapsedMs:result.bossMs,uid,joined:prior.joined};
      const best=prior.score!=null && byScore(prior,value)<=0?prior:value;
      const rank=rankCollection(this.db,'weekly-'+week(now)).doc(uid);
      const old=(await tx.get(rank)).data();
      tx.set(rank,{uid,bossMs:Math.min(old?.bossMs??Infinity,result.bossMs),
        maxCombo:Math.max(old?.maxCombo??0,result.maxCombo),
        maxMisses:Math.max(old?.maxMisses??0,result.maxMisses)},{merge:true});
      tx.set(entry,{...best,ticket:{...prior.ticket,used:true}});
      return publicScore(best,uid);
    });
  }

  async submit(uid,id){
    const ref=this.ref(id), now=this.clock(), entry=ref.collection('entries').doc(uid);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,uid);
      const c=await this._open(tx,ref,now);
      const [e,d]=await tx.getAll(entry,ledgerDoc(this.db,'dailyEvidence:'+uid+':'+date(now)));
      const joined=e.data(), proof=d.data();
      check(joined && proof?.mode===c.mode && proof.rules===c.rules &&
        proof.issued>=joined.joined && proof.verifiedAt>=c.start &&
        proof.verifiedAt<=now && proof.verifiedAt<c.end,
      'complete a verified ranked Daily Vault after joining',409);
      const next=joined.score!=null && byScore(joined,proof)<=0 ? joined:{...proof,joined:joined.joined};
      if(next!==joined)tx.set(entry,next);
      return publicScore(next,uid);
    });
  }
  async scores(uid,id){
    const ref=this.ref(id);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,uid);
      const contest=(await tx.get(ref)).data();
      check(contest && contest.start<=this.clock(),'contest unavailable',404);
      const results=await tx.get(ref.collection('entries').orderBy('score','desc').orderBy('elapsedMs').limit(50));
      return { players:results.docs.map(d=>publicScore(d.data(),uid)) };
    });
  }
  async close(user,id) {
    admin(user);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      const ref=this.ref(id), c=(await tx.get(ref)).data();
      check(c && c.end<=this.clock(),'contest still open',409);
      if(c.state!=='scheduled')return { state:c.state };
      tx.update(ref,{state:'closed'});
      return {state:'closed'};
    });
  }
  async settle(user,id){
    admin(user);
    check(this.coinRewards,'contest rewards disabled',403);
    const ref=this.ref(id);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      const c=(await tx.get(ref)).data();
      check(c?.state==='closed' || c?.state==='settled','contest must close first',409);
      if(c.state==='settled')return { settled:true };
      const [order,config]=await tx.getAll(this.db.collection('sponsorOrders').doc(id),
        this.db.collection('sponsorControl').doc('global'));
      const sponsor=order.data();
      check(config.data()?.enabled===true && sponsor?.state==='approved' &&
        sponsor.payment==='verified' && sponsor.refund==='none','settlement suspended',409);
      const top=await tx.get(ref.collection('entries').orderBy('score','desc').orderBy('elapsedMs').limit(3));
      const winners=top.docs.map(d=>d.data());
      const grants=[];
      for(const row of winners){
        const mark=ref.collection('grants').doc(row.uid);
        const wallet=ledgerDoc(this.db,'wallet:'+row.uid);
        const [receipt,balance,deleted]=await tx.getAll(mark,wallet,deletionRef(this.db,row.uid));
        if(!receipt.exists && !deleted.exists){
          grants.push({mark,wallet,value:balance.data()??new Ledger(null).newWallet(),uid:row.uid});
        }
      }
      for(const grant of grants){
        // These QA coins use the existing authoritative earned-wallet bucket.
        creditEarnedCoins(grant.value,150);
        new Ledger(null).writeWallet({set:(_,value)=>tx.set(grant.wallet,value)},grant.uid,grant.value);
        tx.create(grant.mark,{coins:150,settled:this.clock()});
      }
      tx.update(ref,{state:'settled'});
      return {settled:true};
    });
  }

  async rollup(user,period){
    admin(user);
    const now=this.clock();
    const monday=week(now), previous=week(now-7*day);
    const currentMonth=date(now).slice(0,7);
    const prevMonth=date(Date.parse(currentMonth+'-01T00:00:00Z')-day).slice(0,7);
    const weekly=period==='weekly-'+previous;
    check(weekly || period==='monthly-'+prevMonth,'only the last closed period is available');
    const awardedAt=Date.parse((weekly?monday:currentMonth+'-01')+'T00:00:00Z');
    const ranks=rankCollection(this.db,period), job=this.db.collection('competitionRollups').doc(period);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      if((await tx.get(job)).exists)return {duplicate:true};
      const top=await tx.get(ranks.orderBy('score','desc').orderBy('elapsedMs').limit(50));
      const rows=top.docs.map(d=>d.data());
      const candidates=new Map();
      function add(row,title){
        if(row)candidates.set(row.uid,[...(candidates.get(row.uid)??[]),title]);
      }
      if(weekly){
        add(rows[0],'vaultMaster');
        const [combo,clown,speed]=await Promise.all([
          tx.get(ranks.orderBy('maxCombo','desc').limit(1)),
          tx.get(ranks.orderBy('maxMisses','desc').limit(50)),
          tx.get(ranks.where('bossMs','>',0).orderBy('bossMs').limit(1)),
        ]);
        add(combo.docs[0]?.data(),'comboKing');
        add(speed.docs[0]?.data(),'speedDemon');
        for(const row of clown.docs.map(d=>d.data())){
          if(row.maxMisses>0 && (await tx.get(this.profileRef(row.uid))).data()?.humorousTitles!==false &&
            !(await tx.get(deletionRef(this.db,row.uid))).exists){add(row,'clown');break;}
        }
      }else add(rows[0],'monthlySovereign');
      const changes=[];
      for(const [uid,ids] of candidates){
        const ref=ledgerDoc(this.db,'seasonalTitles:'+uid);
        const [prior,deleted]=await tx.getAll(ref,deletionRef(this.db,uid));
        if(!deleted.exists){
          const awards=activeTitles(prior.data()?.awards,now).filter(a=>!ids.includes(a.id));
          const valid=ids.map(id=>seasonalTitle(id,awardedAt)).filter(a=>a.expiresAt>now);
          changes.push({ref,uid,awards:[...awards,...valid]});
        }
      }
      for(const {ref,uid,awards} of changes)tx.set(ref,{awards,uid,
        phase12ExpiresAt:awards.length?Math.max(...awards.map(a=>a.expiresAt)):now});
      tx.create(job,{period,at:now});
      tx.set(ledgerDoc(this.db,'board:'+(weekly?'weekly:'+previous:'monthly:'+prevMonth)),{players:rows});
      return {duplicate:false,players:rows.length};
    });
  }

  async cleanup(user){
    admin(user);
    const now=this.clock();
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      const rows=await tx.get(this.db.collection('phase6Ledger').where('phase12ExpiresAt','<=',now).limit(100));
      for(const row of rows.docs)tx.delete(row.ref);
      return {removed:rows.size};
    });
  }
}
