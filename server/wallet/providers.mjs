import { createHmac, timingSafeEqual, verify } from 'node:crypto';
import { products, SettlementError } from './ledger.mjs';

const equal = (a, b) => a.length === b.length && timingSafeEqual(a, b);
const bad = (message) => { throw new SettlementError(403, message); };

export function revenueCatEvent(raw, headers, config, now = Date.now()) {
  if (!config.authorization || !config.signingSecret || !config.appIds.length) bad('provider disabled');
  if (!equal(Buffer.from(headers.authorization ?? ''), Buffer.from(config.authorization))) bad('bad provider authorization');
  const sig = /^t=(\d{10}),v1=([a-fA-F0-9]{64})$/.exec(headers['x-revenuecat-webhook-signature'] ?? '');
  if (!sig || Math.abs(now - Number(sig[1]) * 1000) > 300000) bad('stale or missing provider signature');
  const expected = createHmac('sha256', config.signingSecret).update(sig[1] + '.').update(raw).digest();
  if (!equal(expected, Buffer.from(sig[2], 'hex'))) bad('invalid provider signature');
  const envelope = JSON.parse(raw.toString('utf8'));
  const event = envelope.event;
  if (!event || envelope.api_version !== '1.0') bad('invalid envelope');
  if (event.type === 'TEST') return null;
  if (event.environment !== 'SANDBOX' || !config.appIds.includes(event.app_id)) bad('provider environment mismatch');
  // QA is configured with RevenueCat's Keep with original App User ID
  // restore policy. Transfers require operator reconciliation.
  if (event.type === 'TRANSFER') throw new SettlementError(409, 'purchase transfer requires reconciliation');
  const uid = event.app_user_id;
  if (typeof uid !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(uid)) bad('invalid player');
  if (!Object.hasOwn(products, event.product_id)) return null;
  const spec = products[event.product_id];
  let action;
  switch (event.type) {
    case 'INITIAL_PURCHASE':
      action = 'grant'; break;
    case 'NON_RENEWING_PURCHASE': if (!spec.annual) action = 'grant'; break;
    case 'UNCANCELLATION': if (spec.annual) action = 'grant'; break;
    case 'RENEWAL':
    case 'SUBSCRIPTION_EXTENDED': if (spec.pass || spec.annual) action = 'grant'; break;
    case 'CANCELLATION':
      if (['CUSTOMER_SUPPORT','DEVELOPER_INITIATED'].includes(event.cancel_reason)) action = 'refund';
      else if (spec.annual) action = 'grant';
      break;
    case 'EXPIRATION':
      if (['CUSTOMER_SUPPORT','DEVELOPER_INITIATED'].includes(event.expiration_reason)) action = 'refund';
      else if (spec.pass || spec.annual) action = 'expire';
      break;
    case 'REFUND_REVERSED': action = 'restore'; break;
  }
  if (!action) return null;
  if (![event.transaction_id,event.store,event.id].every((value) => typeof value === 'string' && value.length && value.length <= 256)) bad('invalid provider transaction');
  return {
    ...(spec.annual ? { cancelled: event.type === 'CANCELLATION' } : {}),
    uid, product: event.product_id, action, at: event.event_timestamp_ms, from: event.purchased_at_ms,
    until: event.expiration_at_ms, id: event.id,
    key: [event.environment, event.store, event.transaction_id].join(':'),
  };
}

let keyCache = new Map(), keyExpiry = 0;
export async function googleKey(id) {
  if (Date.now() >= keyExpiry) {
    const response = await fetch('https://www.gstatic.com/admob/reward/verifier-keys.json', {
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new SettlementError(503, 'ad verification keys unavailable');
    const result = await response.json();
    keyCache = new Map(result.keys.map((key) => [String(key.keyId), key.pem]));
    keyExpiry = Date.now() + 60 * 60000;
  }
  if (!keyCache.has(id)) throw new SettlementError(503, 'ad verification key unavailable');
  return keyCache.get(id);
}

export async function admobEvent(rawQuery, findKey = googleKey) {
  const suffix = /&signature=([a-zA-Z0-9_-]+={0,2})&key_id=(\d{1,20})$/.exec(rawQuery);
  if (!suffix) bad('invalid AdMob signature fields');
  const signed = rawQuery.slice(0, suffix.index);
  const decoded = decodeURIComponent(signed);
  const fields = new URLSearchParams(signed);
  const expected = new URLSearchParams(decoded);
  if (new Set(fields.keys()).size !== [...fields.keys()].length ||
      fields.has('signature') || fields.has('key_id') || [...fields.keys()].length !== [...expected.keys()].length) bad('ambiguous signed query');
  const key = await findKey(suffix[2]);
  if (!key || !verify('sha256', Buffer.from(decoded), key, Buffer.from(suffix[1], 'base64url'))) bad('invalid AdMob signature');
  const id = fields.get('custom_data'), uid = fields.get('user_id'), unit = fields.get('ad_unit');
  if (!unit) bad('invalid ad unit');
  // AdMob's console verifies a URL without optional user_id or custom_data.
  // The HTTPS route may acknowledge this signed probe but cannot settle it.
  if (!id && !uid) return { consoleProbe: true, unit };
  if (!id || !/^[a-f0-9-]{36}$/.test(id) || !uid || !/^\d+$/.test(fields.get('timestamp') ?? '')) bad('invalid ad claims');
  const timestamp = Number(fields.get('timestamp'));
  if (!Number.isSafeInteger(timestamp)) bad('invalid ad timestamp');
  // The documented SSV sample uses epoch microseconds. Accept millisecond
  // timestamps as well and let the ledger enforce the challenge time window.
  const time = timestamp >= 1000000000000000 ? Math.floor(timestamp / 1000) : timestamp;
  return { id, uid, unit, transaction: fields.get('transaction_id'), time };
}
