import { createHash, randomUUID, timingSafeEqual } from 'node:crypto';
import { inflateSync } from 'node:zlib';
import { assertActive } from './account.mjs';
import { SettlementError } from './ledger.mjs';

const day = 86_400_000;
const hold = 30 * 60_000;
const packages = Object.freeze({
  mystery: Object.freeze({ amount: 5000, days: 7, label: 'Branded Mystery Box' }),
  theme: Object.freeze({ amount: 10000, days: 7, label: 'Sponsored Vault Theme' }),
  tournament: Object.freeze({ amount: 15000, days: 2, label: 'Sponsored Weekend Tournament' }),
});
export const catalog = () => Object.entries(packages).map(([slot, item]) => ({
  slot, ...item, currency: 'NGN',
}));
export const sponsorCategories = ['education','retail','food','technology','culture','other'];
const check = (condition, message, status = 400) => {
  if (!condition) throw new SettlementError(status, message);
};
const shape = (value, keys) => check(value && typeof value === 'object' &&
  !Array.isArray(value) && Object.keys(value).every(key => keys.includes(key)), 'invalid fields');
const text = (value, max) => {
  check(typeof value === 'string' && value.trim().length > 0 && value.length <= max &&
    !/[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]/u.test(value), 'invalid text');
  return value.trim();
};
const key = (value) => {
  check(typeof value === 'string' && /^[0-9a-f-]{36}$/.test(value), 'invalid order');
  return value;
};
const prohibited = /\b(gambling|betting|casino|alcohol|tobacco|vape|adult|crypto|scam|porn)\b/i;
export function checkSponsorContent(business, message, category) {
  check(sponsorCategories.includes(category) &&
    !prohibited.test(business + ' ' + message), 'campaign violates sponsor policy');
}
export function destination(raw) {
  if (raw == null || raw === '') return null;
  let url;
  try { url = new URL(text(raw, 240)); }
  catch { check(false, 'invalid destination'); }
  check(url.protocol === 'https:' && !url.username && !url.password && !url.port &&
    /^[a-z][a-z0-9.-]*\.[a-z]{2,}$/i.test(url.hostname) &&
    !/\.(local|localhost|internal|invalid)$/i.test(url.hostname), 'invalid destination');
  return url.href;
}
function crc(bytes) {
  let n = 0xffffffff;
  for (const byte of bytes) {
    n ^= byte;
    for (let i = 0; i < 8; i++) n = (n >>> 1) ^ (n & 1 ? 0xedb88320 : 0);
  }
  return (n ^ 0xffffffff) >>> 0;
}
// Restrict formats so the service never fetches remote files or stores executable
// markup, APNG, metadata or arbitrary compressed content.
export function creative(raw) {
  check(typeof raw === 'string' && raw.length <= 48_000 &&
    /^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(raw), 'invalid PNG encoding');
  const bytes = Buffer.from(raw, 'base64');
  check(bytes.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex')), 'PNG required');
  let width, height, channels, end = false;
  const pixels = [];
  for (let i = 8; i + 12 <= bytes.length;) {
    const length = bytes.readUInt32BE(i);
    check(length <= bytes.length - i - 12, 'invalid PNG chunk');
    const name = bytes.toString('ascii', i + 4, i + 8);
    const next = i + 12 + length;
    check(crc(bytes.subarray(i + 4, next - 4)) === bytes.readUInt32BE(next - 4), 'invalid PNG checksum');
    if (i === 8) {
      check(name === 'IHDR' && length === 13, 'invalid PNG header');
      width = bytes.readUInt32BE(i + 8);
      height = bytes.readUInt32BE(i + 12);
      const color = bytes[i + 17];
      channels = color === 2 ? 3 : color === 6 ? 4 : 0;
      check(width >= 32 && width <= 640 && height >= 32 && height <= 360 &&
        bytes[i + 16] === 8 && channels && bytes.subarray(i + 18, i + 21).every(x => x === 0),
      'use non-interlaced 8-bit RGB/RGBA PNG, 32–640 × 32–360');
    } else if (name === 'IDAT') {
      pixels.push(bytes.subarray(i + 8, next - 4));
    } else if (name === 'IEND') {
      check(length === 0 && next === bytes.length && pixels.length, 'invalid PNG ending');
      end = true;
    } else {
      check(false, 'export PNG without metadata or animation');
    }
    i = next;
  }
  check(end, 'invalid PNG ending');
  const stride = 1 + width * channels;
  let data;
  try {
    data = inflateSync(Buffer.concat(pixels), { maxOutputLength: stride * height });
  } catch {
    check(false, 'invalid PNG raster');
  }
  check(data.length === stride * height, 'invalid PNG raster length');
  for (let i = 0; i < data.length; i += stride) check(data[i] <= 4, 'invalid PNG filter');
  return { png: raw, width, height };
}
export function sponsorAdmin(user) {
  check(user?.sponsorAdmin === true && typeof user.uid === 'string', 'administrator required', 403);
}
export function phase(order, now) {
  if (order.state === 'reserved' && order.holdUntil <= now) return 'reservation_expired';
  if (order.state !== 'approved') return order.state;
  if (order.end <= now) return 'expired';
  return order.start <= now ? 'active' : 'scheduled';
}
function ownerView(order, now) {
  const { id, slot, amount, currency, start, end, payment, refund, reason, holdUntil } = order;
  return { id, slot, amount, currency, start, end, payment, refund, reason, holdUntil,
    duplicateRefunds:order.duplicateRefunds??0, state:phase(order,now) };
}
const reserved = (order, now) => ['pending_review', 'approved', 'suspended'].includes(order.state)
  || (order.state === 'reserved' && order.holdUntil > now);

export class Sponsors {
  constructor(db, { payment, enabled = false, capacity = 1, clock = Date.now } = {}) {
    check(Number.isInteger(capacity) && capacity >= 1 && capacity <= 3, 'invalid capacity');
    this.db = db;
    this.payment = payment;
    this.enabled = enabled;
    this.capacity = capacity;
    this.clock = clock;
    this.cachedSnapshot = null;
  }
  orders = () => this.db.collection('sponsorOrders');
  ref = id => this.orders().doc(key(id));
  inventory = (slot, date) => this.db.collection('sponsorInventory').doc(slot + ':' + date);
  config = () => this.db.collection('sponsorControl').doc('global');

  async reserve(user, input) {
    shape(input, ['slot', 'start', 'business', 'message', 'url', 'category', 'png', 'policy']);
    check(Object.hasOwn(packages, input.slot), 'invalid placement');
    const pkg = packages[input.slot], now = this.clock();
    const business = text(input.business, 60), message = text(input.message, 90);
    check(input.policy === true, 'campaign violates sponsor policy');
    checkSponsorContent(business, message, input.category);
    check(typeof input.start === 'string' && /^\d{4}-\d\d-\d\d$/.test(input.start), 'invalid start');
    const start = Date.parse(input.start + 'T00:00:00Z');
    check(Number.isFinite(start) && new Date(start).toISOString().slice(0,10) === input.start &&
      start >= now + day && start <= now + 90 * day &&
      (input.slot !== 'tournament' || new Date(start).getUTCDay() === 6), 'select a future UTC date (Saturday for tournaments)');
    const asset = creative(input.png), url = destination(input.url);
    const id = randomUUID();
    const dates = Array.from({ length: pkg.days }, (_, i) => new Date(start + i * day).toISOString().slice(0, 10));
    const order = { id, uid: user.uid, slot: input.slot, business, category: input.category,
      message, url, amount: pkg.amount, currency:'NGN', start, end: start + pkg.days * day,
      created: now, policyVersion: 1, holdUntil: now + hold, state:'reserved', payment:'unpaid',
      refund:'none', dates, audit:[{ action:'reserve', at:now }] };
    await this.db.runTransaction(async tx => {
      await assertActive(tx, this.db, user.uid);
      const guard = this.db.collection('sponsorBookingGuards').doc(user.uid);
      const last = (await tx.get(guard)).data();
      check(!last || last.next <= now, 'please wait before reserving again', 429);
      const slots = await tx.getAll(...dates.map(date => this.inventory(order.slot, date)));
      const records = slots.map(doc => (doc.data()?.reservations ?? []).filter(row => row.until > now));
      check(records.every(rows => rows.length < this.capacity), 'dates unavailable', 409);
      for (const [i, doc] of slots.entries()) {
        tx.set(doc.ref, { reservations:[...records[i], { id, until: order.holdUntil }] });
      }
      tx.set(guard, { next: now + 60_000 });
      tx.create(this.ref(id), order);
      tx.create(this.db.collection('sponsorCreatives').doc(id), asset);
    });
    return ownerView(order, now);
  }

  async status(user, id) {
    return this.db.runTransaction(async tx => {
      await assertActive(tx, this.db, user.uid);
      const order = (await tx.get(this.ref(id))).data();
      check(order?.uid === user.uid, 'order unavailable', 404);
      return ownerView(order, this.clock());
    });
  }

  async checkout(user, id, email) {
    check(this.payment, 'sandbox checkout unavailable', 503);
    email = text(email, 128);
    check(/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email), 'invalid email');
    const order = await this.db.runTransaction(async tx => {
      await assertActive(tx, this.db, user.uid);
      const ref = this.ref(id), value = (await tx.get(ref)).data();
      check(value?.uid === user.uid, 'order unavailable', 404);
      check(phase(value, this.clock()) === 'reserved', 'reservation unavailable', 409);
      if (value.checkout) return value;
      check((value.checkoutRetry ?? 0) <= this.clock(), 'checkout is initializing, retry shortly', 409);
      tx.update(ref, { checkoutRetry: this.clock() + 20_000 });
      return value;
    });
    if (order.checkout) return { link: order.checkout };
    const link = await this.payment.checkout(order, email);
    await this.db.runTransaction(async tx => {
      await assertActive(tx, this.db, user.uid);
      const ref = this.ref(id), value = (await tx.get(ref)).data();
      check(value?.uid === user.uid && phase(value, this.clock()) === 'reserved', 'reservation unavailable', 409);
      tx.update(ref, { checkout: link });
    });
    return { link };
  }

  async verify(id, transactionId, user) {
    check(this.payment, 'sandbox verification unavailable', 503);
    const ref = this.ref(id);
    check(/^\d{1,20}$/.test(String(transactionId)), 'invalid transaction');
    if (user) await this.status(user, id);
    const proof = await this.payment.verify(transactionId);
    check(proof.tx_ref === id && String(proof.id) === String(transactionId), 'provider reference mismatch');
    const now = this.clock();
    this.cachedSnapshot=null;
    return this.db.runTransaction(async tx => {
      const order = (await tx.get(ref)).data();
      check(order, 'order unavailable', 404);
      if (user) {
        check(order.uid === user.uid, 'order unavailable', 404);
        await assertActive(tx, this.db, user.uid);
      }
      check(proof.currency === order.currency && Number(proof.amount) === order.amount, 'provider amount mismatch');
      if (proof.status !== 'successful') return ownerView(order, now);
      const marker = this.db.collection('sponsorPayments').doc(String(transactionId));
      const prior = (await tx.get(marker)).data();
      if (prior) {
        check(prior.order === id, 'duplicate provider transaction', 409);
        return ownerView(order, now);
      }
      if (order.payment === 'verified') {
        const duplicateRefunds=(order.duplicateRefunds??0)+1;
        tx.create(marker,{order:id,at:now,amount:order.amount,currency:order.currency,refund:'required'});
        tx.update(ref,{duplicateRefunds,
          audit:[...order.audit,{action:'duplicate_charge_refund_review',at:now,transaction:String(transactionId)}].slice(-32)});
        return ownerView({...order,duplicateRefunds},now);
      }
      const slots = await tx.getAll(...order.dates.map(date => this.inventory(order.slot,date)));
      const rows = slots.map(doc => doc.data()?.reservations ?? []);
      const accepted = phase(order, now) === 'reserved' && order.start > now &&
        rows.every(entries => entries.some(entry => entry.id === id && entry.until > now));
      tx.create(marker, { order:id, at:now, amount:order.amount, currency:order.currency });
      if (accepted) {
        for (const [i, doc] of slots.entries()) tx.update(doc.ref, {
          reservations: rows[i].map(row => row.id === id ? { id, until:order.end } : row),
        });
      }
      const next = {state:accepted ? 'pending_review' : 'cancelled', payment:'verified',
        refund:accepted ? 'none' : 'required', paymentId:String(transactionId)};
      tx.update(ref, { ...next, audit:[...order.audit,{ action:accepted ? 'verified' : 'payment_refund_review', at:now }].slice(-32) });
      return ownerView({ ...order,...next },now);
    });
  }

  async moderate(user, id, input) {
    shape(input, ['action','reason','policyReviewed','transaction']);
    if (input.action !== 'cancel') sponsorAdmin(user);
    const now = this.clock();
    this.cachedSnapshot=null;
    return this.db.runTransaction(async tx => {
      await assertActive(tx, this.db, user.uid);
      const ref = this.ref(id), order = (await tx.get(ref)).data();
      check(order, 'order unavailable', 404);
      let state, reason = null, refund = order.refund;
      if (input.action === 'approve') {
        check(order.state === 'pending_review' && order.payment === 'verified' && order.start > now &&
          input.policyReviewed === true, 'approval requires verified payment, policy review and future dates', 409);
        state = 'approved';
      } else if (input.action === 'reject') {
        check(order.state === 'pending_review', 'order is not awaiting moderation', 409);
        state = 'rejected'; refund = 'required'; reason = text(input.reason,160);
      } else if (input.action === 'suspend') {
        check(['active','scheduled'].includes(phase(order,now)), 'campaign unavailable', 409);
        state = 'suspended'; reason = text(input.reason,160);
      } else if (input.action === 'cancel') {
        check(order.uid === user.uid && order.state === 'reserved', 'cancellation unavailable', 403);
        state = 'cancelled';
      } else if (input.action === 'confirmRefund') {
        if (input.transaction != null) {
          check(/^\d{1,20}$/.test(String(input.transaction)),'invalid transaction');
          const receipt=this.db.collection('sponsorPayments').doc(String(input.transaction));
          const extra=(await tx.get(receipt)).data();
          check(extra?.order===id && extra.refund==='required','refund review unavailable',409);
          const reason=text(input.reason,160), duplicateRefunds=Math.max(0,(order.duplicateRefunds??0)-1);
          tx.update(receipt,{refund:'recorded'});
          tx.update(ref,{duplicateRefunds,
            audit:[...order.audit,{action:'confirmDuplicateRefund',at:now,transaction:String(input.transaction),actor:user.uid,reason}].slice(-32)});
          return ownerView({...order,duplicateRefunds},now);
        }
        check(order.refund === 'required' && ['rejected','cancelled','suspended'].includes(order.state), 'refund review unavailable', 409);
        state=order.state; refund='recorded'; reason=text(input.reason,160);
      } else { check(false,'invalid moderation action'); }
      const release = ['rejected','cancelled'].includes(state);
      const slots = release ? await tx.getAll(...order.dates.map(date => this.inventory(order.slot,date))) : [];
      for (const doc of slots) {
        if (doc.exists) tx.update(doc.ref, { reservations:doc.data().reservations.filter(row => row.id !== id) });
      }
      const update={ state, reason, refund,
        audit:[...order.audit,{ action:input.action, at:now, actor:user.uid, reason }].slice(-32) };
      tx.update(ref,update);
      return ownerView({...order,...update},now);
    });
  }

  async setEnabled(user, enabled) {
    sponsorAdmin(user);
    check(typeof enabled === 'boolean', 'invalid switch');
    await this.db.runTransaction(async tx => {
      await assertActive(tx,this.db,user.uid);
      tx.set(this.config(), { enabled, updated:this.clock(), actor:user.uid });
    });
    this.cachedSnapshot=null;
    return { enabled };
  }

  async adminOrders(user, state, after) {
    sponsorAdmin(user);
    check(['pending_review','approved','suspended','rejected','cancelled','reserved'].includes(state), 'invalid queue');
    return this.db.runTransaction(async tx => {
      await assertActive(tx,this.db,user.uid);
      let query=this.orders().where('state','==',state).orderBy('__name__');
      if (after) query=query.startAfter(key(after));
      const rows=await tx.get(query.limit(20));
      return { orders:rows.docs.map(d=>d.data()).map(o=>({...ownerView(o,this.clock()),
        business:o.business, message:o.message, category:o.category, url:o.url, audit:o.audit })),
        next:rows.size===20 ? rows.docs.at(-1).id : null };
    });
  }

  async available(){
    const now=this.clock();
    if(this.cachedSnapshot?.until>now){
      const cached=await this.cachedSnapshot.result;
      return {serverNow:now,placements:cached.placements.filter(row=>row.start<=now && row.end>now)};
    }
    const result=this.loadPlacements(now);
    this.cachedSnapshot={until:now+10_000,result};
    try{return await result;}catch(error){
      if(this.cachedSnapshot?.result===result)this.cachedSnapshot=null;
      throw error;
    }
  }
  async loadPlacements(now) {
    if (!this.enabled || (await this.config().get()).data()?.enabled !== true) return { serverNow:now, placements:[] };
    const date=new Date(now).toISOString().slice(0,10);
    const days=await this.db.getAll(...Object.keys(packages).map(slot=>this.inventory(slot,date)));
    const ids=[...new Set(days.flatMap(doc=>doc.data()?.reservations ?? [])
      .filter(row=>row.until>now).map(row=>row.id))].slice(0,9);
    const orders=ids.length ? await this.db.getAll(...ids.map(id=>this.ref(id))) : [];
    return { serverNow:now, placements:orders.map(doc=>doc.data()).filter(order=>
      order?.payment==='verified' && order.refund==='none' && phase(order,now)==='active'
    ).map(({id,slot,business,message,url,start,end})=>({id,slot,business,message,
      url:slot==='mystery'?null:url,start,end})) };
  }

  async asset(id, admin) {
    key(id);
    if (admin) {
      sponsorAdmin(admin);
      await this.db.runTransaction(tx=>assertActive(tx,this.db,admin.uid));
    } else {
      const live=await this.available();
      check(live.placements.some(item=>item.id===id), 'creative unavailable',404);
    }
    const asset=(await this.db.collection('sponsorCreatives').doc(id).get()).data();
    check(asset,'creative unavailable',404);
    return asset;
  }

  async metric(user, {id,kind,consent}) {
    check(consent===true && ['impression','click'].includes(kind), 'consent required',403);
    const item=(await this.available()).placements.find(row=>row.id===id);
    check(item && (kind!=='click' || item.url), 'placement unavailable',404);
    const date=new Date(this.clock()).toISOString().slice(0,10);
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      const ref=this.ref(id), order=(await tx.get(ref)).data();
      const enabled=(await tx.get(this.config())).data()?.enabled;
      check(enabled && order?.refund==='none' && phase(order,this.clock())==='active','placement unavailable',404);
      const dedup=this.db.collection('sponsorMetricOwners').doc(user.uid).collection('events').doc(id+':'+kind+':'+date);
      const shard=createHash('sha256').update(user.uid).digest()[0]%16;
      const bucket=this.db.collection('sponsorMetrics').doc(id+':'+date+':'+shard);
      if((await tx.get(dedup)).exists)return { recorded:false };
      const prior=(await tx.get(bucket)).data()??{impression:0,click:0};
      tx.create(dedup,{expiresAt:new Date(this.clock()+2*day)});
      tx.set(bucket,{...prior,[kind]:prior[kind]+1});
      return { recorded:true };
    });
  }
  async report(user,id) {
    return this.db.runTransaction(async tx=>{
      await assertActive(tx,this.db,user.uid);
      const order=(await tx.get(this.ref(id))).data();
      check(order && (order.uid===user.uid || user.sponsorAdmin===true),'order unavailable',404);
      const rows=await tx.getAll(...order.dates.flatMap(date=>Array.from({length:16},(_,shard)=>this.db.collection('sponsorMetrics').doc(id+':'+date+':'+shard))));
      return { impression:rows.reduce((n,d)=>n+(d.data()?.impression??0),0),
        click:rows.reduce((n,d)=>n+(d.data()?.click??0),0) };
    });
  }
}

export function flutterwaveSandbox({ secret, webhook, redirect, fetcher=fetch }) {
  if (!secret && !webhook && !redirect) return null;
  check(typeof secret==='string' && /^FLWSECK_TEST-[\w-]+$/.test(secret) &&
    typeof webhook==='string' && webhook.length>=24, 'sandbox test credentials required');
  const callback=new URL(redirect);
  check(callback.protocol==='https:' && !callback.username && !callback.password &&
    callback.pathname==='/sponsor-portal/' && !callback.search && !callback.hash, 'invalid QA callback');
  async function request(path, body) {
    const response=await fetcher('https://api.flutterwave.com/v3/'+path,{
      method:body?'POST':'GET',redirect:'error',signal:AbortSignal.timeout(12000),
      headers:{Authorization:'Bearer '+secret,'Content-Type':'application/json'},
      ...(body?{body:JSON.stringify(body)}:{}),
    });
    check(response.ok,'provider unavailable',503);
    const data=await response.json();
    check(data.status==='success' && data.data,'provider verification unavailable',503);
    return data.data;
  }
  return {
    async checkout(order,email) {
      const data=await request('payments',{tx_ref:order.id,amount:order.amount,currency:order.currency,
        redirect_url:callback.href,customer:{email},customizations:{title:'mFlip Sponsor QA'}});
      const link=new URL(data.link);
      check(link.origin==='https://checkout.flutterwave.com' && !link.username && !link.password &&
        link.pathname.startsWith('/v3/hosted/pay/'),'unexpected payment host',503);
      return link.href;
    },
    verify(id) {
      check(/^\d{1,20}$/.test(String(id)), 'invalid transaction');
      return request('transactions/'+id+'/verify');
    },
    webhook(headers, payload) {
      const candidate=headers['verif-hash'];
      const actual=typeof candidate==='string' ? Buffer.from(candidate) : Buffer.alloc(0);
      const expected=Buffer.from(webhook);
      check(actual.length===expected.length && timingSafeEqual(actual,expected),'invalid webhook',401);
      if (payload.event !== 'charge.completed') return null;
      return { id:key(payload.data?.tx_ref), transaction:payload.data?.id };
    },
  };
}
