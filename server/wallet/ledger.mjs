import { eligible, installKeys, quota } from './referrals.mjs';
import { randomInt, randomUUID } from 'node:crypto';

export const products = Object.freeze({
  mflip_starter_pack: { coins: 1000, boosters: { flash: 3, magnet: 2 }, unlimitedMs: 3600000, permanent: true },
  mflip_starter_pack_v2: { coins: 1000, boosters: { flash: 3, magnet: 2 }, unlimitedMs: 3600000, oneTime: true, excludesAdSuppression: true },
  mflip_ad_free_annual: { annual: true },
  mflip_remove_ads: { permanent: true },
  mflip_coins_small: { coins: 500 },
  mflip_coins_med: { coins: 3000 },
  mflip_coins_large: { coins: 7000 },
  mflip_booster_kit: { boosters: { flash: 5, magnet: 3, bossShield: 3, wildcard: 2 } },
  mflip_vault_pass_monthly: { pass: true },
});

export const placements = Object.freeze(['continue', 'booster', 'doubleClear', 'key', 'spin']);
const day = (now) => new Date(now).toISOString().slice(0, 10);
const rewardLimit = (placement) => placement === 'key' ? 5 : placement === 'booster' ? Infinity : 1;
const walletKey = (uid) => 'wallet:' + uid;
const fresh = () => ({
  revision: 0, paidCoins: 0, promoCoins: 0, boosters: {},
  keys: 5, paying: 0, pass: null, unlimited: {},
});

export class SettlementError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
function requireCondition(condition, status, message) {
  if (!condition) throw new SettlementError(status, message);
}

export function spinReward(roll) {
  requireCondition(Number.isInteger(roll) && roll >= 0 && roll < 100, 400, 'invalid roll');
  if (roll < 30) return { coins: 50 };
  if (roll < 55) return { coins: 75 };
  if (roll < 75) return { coins: 100 };
  if (roll < 87) return { coins: 150 };
  if (roll < 95) return { booster: 'flash' };
  return { coins: 250 };
}
export function creditEarnedCoins(wallet, coins) {
  wallet.promoCoins += coins;
  wallet.earnedCoins = (wallet.earnedCoins ?? 0) + coins;
}
function giveSpin(wallet, roll) {
  const grant = spinReward(roll);
  if (grant.coins) creditEarnedCoins(wallet, grant.coins);
  if (grant.booster) addBooster(wallet, grant.booster, 1);
  return grant;
}
function addBooster(wallet, id, delta) {
  wallet.boosters[id] = (wallet.boosters[id] ?? 0) + delta;
}
function passActive(wallet, now) {
  return !!wallet.pass && wallet.pass.from <= now && now < wallet.pass.until;
}
function view(wallet, now) {
  const active = passActive(wallet, now);
  return {
    revision: wallet.revision,
    paidCoins: Math.max(0, wallet.paidCoins),
    promoCoins: wallet.promoCoins,
    keys: Math.min(wallet.keys, active ? 7 : 5),
    boosters: Object.fromEntries(Object.entries(wallet.boosters).map(([k, v]) => [k, Math.max(v, 0)])),
    suppressForcedAds: wallet.paying > 0 || wallet.annual?.until > now,
    permanentAdSuppression: wallet.paying > 0,
    annualUntil: wallet.annual?.until ?? null,
    annualActive: wallet.annual?.until > now,
    annualCancelled: wallet.annual?.cancelled ?? false,
    vaultPassUntil: active ? wallet.pass.until : null,
    maxKeys: active ? 7 : 5,
    goldVault: active,
    unlimitedKeysUntil: Math.max(0, ...Object.values(wallet.unlimited)),
  };
}

export class Ledger {
  constructor(store, { clock = Date.now, roll = () => randomInt(100), legacyStarterCutoff = null } = {}) {
    this.store = store;
    this.clock = clock;
    this.roll = roll;
    this.legacyStarterCutoff = legacyStarterCutoff;
  }
  // Internal only. No HTTP writer for either proof. A future trusted verifier
  // must bind the first install to a stable device and provider identity.
  async settleReferral(uid, token) {
    requireCondition(typeof uid === 'string' && uid.length > 0 &&
      typeof token === 'string' && /^[A-Za-z0-9_-]{32}$/.test(token), 400, 'invalid referral');
    return this.store.run(async tx => {
      const invite = await tx.get('invite:' + token);
      const now = this.clock();
      requireCondition(invite && !invite.disabled && invite.uid !== uid, 403, 'invalid invite');
      await tx.assertActive?.(uid);
      await tx.assertActive?.(invite.uid);
      const previous = await tx.get('referred:' + uid);
      if (previous) {
        requireCondition(previous.token === token, 409, 'already referred');
        return { duplicate:true };
      }
      const install = await tx.get('verifiedInstall:' + uid);
      const clear = await tx.get('verifiedFirstClear:' + uid);
      requireCondition(eligible(install,uid,invite,token,now) &&
        Number.isSafeInteger(clear?.at) &&
        clear?.uid === uid && clear.level === 1 && clear.verified === true &&
        clear.installId && clear.installId === install.id &&
        invite.created <= install.at && install.at <= clear.at && clear.at <= now,
        403, 'verified install and first clear required');
      const keys = installKeys(install);
      for (const key of keys) {
        const used = await tx.get(key);
        requireCondition(!used || used.reserved === uid && used.token === token, 409, 'referral used');
      }
      await quota(tx, invite.uid, 'REWARDS', now, 20);
      const statsKey = 'refStats:' + invite.uid;
      const stats = await tx.get(statsKey) ?? {};
      tx.set(statsKey, {
        pending:(stats.pending ?? []).filter(item => item.uid !== uid && item.expires > now),
        verified:(stats.verified ?? 0)+1, coins:(stats.coins ?? 0)+250, flashes:(stats.flashes ?? 0)+1,
      });
      const receipt = { uid, token, inviter:invite.uid, at:now };
      for (const id of [uid, invite.uid]) {
        const wallet = await tx.get(walletKey(id)) ?? fresh();
        creditEarnedCoins(wallet, 250);
        addBooster(wallet, 'flash', 1);
        wallet.revision++;
        tx.set(walletKey(id), wallet);
      }
      for (const key of [...keys, 'referred:' + uid]) tx.set(key, receipt);
      return { duplicate:false };
    });
  }

  async wallet(uid) {
    return this.store.run(async (tx) => {
      const now = this.clock();
      const wallet = await tx.get(walletKey(uid)) ?? fresh();
      const oneTimeProducts = Object.keys(products).filter(id => products[id].permanent || products[id].oneTime);
      const [ownership, daily, period] = await Promise.all([
        Promise.all(oneTimeProducts.map(product => tx.get('permanent:' + uid + ':' + product))),
        tx.get('daily:' + uid + ':passCheckIn:' + day(now)),
        wallet.pass && tx.get('passClaims:' + uid + ':' + wallet.pass.key),
      ]);
      const owned = oneTimeProducts.filter((_, index) => ownership[index]?.active);
      return {
        ...view(wallet, now), owned, passExpired: !passActive(wallet, now) && wallet.latestPassPeriod != null,
        claimedToday: !!daily, periodCoins: period?.coins ?? 0,
      };
    });
  }

  async purchaseStatus(uid, product, transaction) {
    requireCondition(Object.hasOwn(products, product) && typeof transaction === 'string' &&
      transaction.length > 0 && transaction.length <= 256, 400, 'invalid purchase reference');
    return this.store.run(async tx => {
      const receipt = await tx.get('purchase:SANDBOX:TEST_STORE:' + transaction);
      if (receipt?.uid !== uid || receipt.product !== product) return { state: 'pending' };
      return { state: receipt.active && !receipt.refunded ? 'verified' : 'reversed' };
    });
  }
  newWallet() { return fresh(); }

  writeWallet(tx, uid, wallet) {
    wallet.revision++;
    tx.set(walletKey(uid), wallet);
  }

  // This method is called exclusively by the provider-authenticated route.
  async purchase(event) {
    const spec = Object.hasOwn(products, event.product) ? products[event.product] : null;
    requireCondition(spec && event.uid && event.key && event.id &&
      Number.isSafeInteger(event.at) && Number.isSafeInteger(event.from) &&
      ['grant', 'refund', 'restore', 'expire'].includes(event.action), 400, 'invalid purchase');
    if (spec.pass || spec.annual) requireCondition(Number.isSafeInteger(event.until) && (event.until > event.from || (spec.annual && ['refund', 'expire'].includes(event.action))), 400, 'invalid period');
    const receiptKey = 'purchase:' + event.key;
    const deliveryKey = 'delivery:rc:' + event.id;
    const now = this.clock();
    return this.store.run(async (tx) => {
      const receipt = await tx.get(receiptKey);
      requireCondition(!receipt || (receipt.uid === event.uid && receipt.product === event.product), 409, 'receipt ownership mismatch');
      // Unseen legacy transactions require a signed purchase date before retirement.
      // Keep applying lifecycle events to receipts already in the ledger.
      if (event.product === 'mflip_starter_pack' && !receipt) {
        requireCondition(Number.isSafeInteger(this.legacyStarterCutoff) &&
          event.from < this.legacyStarterCutoff, 409, 'retired starter product');
      }
      const previousDelivery = await tx.get(deliveryKey);
      if (previousDelivery) {
        requireCondition(previousDelivery.key === event.key && previousDelivery.uid === event.uid, 409, 'delivery conflict');
        return { duplicate: true };
      }
      const wallet = await tx.get(walletKey(event.uid)) ?? fresh();
      const lifetimeKey = 'permanent:' + event.uid + ':' + event.product;
      const isOneTime = spec.permanent || spec.oneTime;
      const oneTime = isOneTime ? await tx.get(lifetimeKey) : null;
      const purchaseRecord = receipt ?? { uid: event.uid, product: event.product, active: false, at: -1, priority: -1 };
      const priority = event.action === 'refund' ? 3 : event.action === 'expire' ? 2 : event.action === 'restore' ? 1 : 0;
      tx.set(deliveryKey, { key: event.key, uid: event.uid });
      if (event.at < purchaseRecord.at || (event.at === purchaseRecord.at && priority <= purchaseRecord.priority)) return { stale: true };
      if (purchaseRecord.refunded && event.action !== 'restore' && event.action !== 'refund') return { stale: true };
      const active = event.action !== 'refund' && (spec.pass || event.action !== 'expire');
      if (isOneTime && active && oneTime?.active && oneTime.key !== event.key) {
        return { duplicate: true };
      }
      const delta = Number(active) - Number(purchaseRecord.active);
      // A refund may leave a signed debt after spending. Future purchases
      // repay it and no additional spending is allowed against that debt.
      if (delta !== 0) {
        wallet.paidCoins += delta * (spec.coins ?? 0);
        for (const [id, count] of Object.entries(spec.boosters ?? {})) addBooster(wallet, id, delta * count);
        if (!spec.annual && !spec.excludesAdSuppression) wallet.paying += delta;
        if (spec.unlimitedMs) {
          if (active) wallet.unlimited[event.key] = event.from + spec.unlimitedMs;
          else delete wallet.unlimited[event.key];
        }
      }
      if (isOneTime && (active || oneTime?.key === event.key)) tx.set(lifetimeKey, { key: event.key, active });
      // Annual access never increments the permanent paying-user counter.
      // Keep the latest period even after revocation to reject delayed deliveries.
      if (spec.annual && (!wallet.annual || event.from > wallet.annual.from ||
          (event.from === wallet.annual.from && event.key === wallet.annual.key))) {
        wallet.annual = {
          key: event.key, from: event.from, until: active ? event.until : 0,
          cancelled: event.cancelled === true,
        };
      }
      if (spec.pass) {
        if (wallet.pass?.key === event.key || (active && (!wallet.pass || event.from > wallet.pass.from))) {
          wallet.pass = active && event.action !== 'expire'
            ? { key: event.key, from: event.from, until: event.until }
            : null;
        }
        // Tombstone the expired period so an older delayed renewal cannot
        // replace a later period when no pass is currently active.
        if (event.from >= (wallet.latestPassPeriod ?? -1)) wallet.latestPassPeriod = event.from;
        if (wallet.pass && wallet.pass.from < wallet.latestPassPeriod) wallet.pass = null;
      }
      tx.set(receiptKey, { ...purchaseRecord, active, refunded:event.action==='refund', at: event.at, priority });
      this.writeWallet(tx, event.uid, wallet);
      return { wallet: view(wallet, now) };
    });
  }

  // Action names are the authority boundary. No endpoint takes a price,
  // quantity, grant, clock, or destination identity from a client.
  async action(uid, action, id) {
    const now = this.clock(), today = day(now);
    requireCondition(typeof id === 'string' && /^[a-zA-Z0-9_-]{16,80}$/.test(id), 400, 'invalid idempotency key');
    requireCondition(['buyMagnet', 'freeSpin', 'passCheckIn', 'dailyLogin', 'takeFlash', 'takeMagnet', 'takeShield', 'takeWildcard', 'takeExtraMoves', 'takeKey', 'takeFullKeys'].includes(action), 400, 'invalid action');
    const spinRoll = action === 'freeSpin' ? this.roll() : null;
    return this.store.run(async (tx) => {
      const operation = 'action:' + uid + ':' + id;
      const prior = await tx.get(operation);
      const wallet = await tx.get(walletKey(uid)) ?? fresh();
      if (prior) {
        requireCondition(prior.action === action, 409, 'idempotency conflict');
        return { ...prior.result, wallet: view(wallet, now) };
      }
      const before = Math.max(0, wallet.paidCoins) + wallet.promoCoins;
      const dayKey = 'daily:' + uid + ':' + action + ':' + today;
      let result;
      const exchange = {
        takeFlash: ['flash', 0], takeMagnet: ['magnet', 220],
        takeShield: ['bossShield', 250], takeWildcard: ['wildcard', 300],
        takeExtraMoves: ['extraMoves', 200], takeKey: [null, 150], takeFullKeys: [null, 500],
      }[action];
      if (exchange) {
        const [booster, price] = exchange;
        if (booster && (wallet.boosters[booster] ?? 0) > 0) {
          addBooster(wallet, booster, -1);
        } else {
          requireCondition(price > 0 && wallet.paidCoins >= 0 &&
            wallet.paidCoins + wallet.promoCoins >= price, 409, 'insufficient coins or inventory');
          const promo = Math.min(wallet.promoCoins, price);
          wallet.promoCoins -= promo;
          wallet.paidCoins -= price - promo;
        }
        result = booster ? { booster } : { keys: action === 'takeKey' ? 1 : 7 };
      } else if (action === 'buyMagnet') {
        requireCondition(wallet.paidCoins >= 0 && wallet.paidCoins + wallet.promoCoins >= 220, 409, 'insufficient coins');
        const promo = Math.min(220, wallet.promoCoins);
        wallet.promoCoins -= promo;
        wallet.paidCoins -= 220 - promo;
        addBooster(wallet, 'magnet', 1);
        result = { booster: 'magnet' };
      } else {
        const daily = await tx.get(dayKey);
        requireCondition(!daily, 409, 'already claimed today');
        if (action === 'freeSpin') {
          result = giveSpin(wallet, spinRoll);
        } else if (action === 'dailyLogin') {
          const cursorKey = 'loginCursor:' + uid;
          const previous = await tx.get(cursorKey);
          requireCondition(!previous || previous.day < today, 409, 'already claimed today');
          const yesterday = day(now - 86400000);
          const streak = previous?.day === yesterday ? previous.streak % 7 + 1 : 1;
          const coins = [50, 75, 100, 125, 150, 200, 600][streak - 1];
          creditEarnedCoins(wallet, coins);
          if (streak === 7) {
            addBooster(wallet, 'flash', 2);
            addBooster(wallet, 'wildcard', 1);
          }
          tx.set(cursorKey, { day: today, streak, best: Math.max(previous?.best ?? previous?.streak ?? 0, streak) });
          result = { coins, streak };
        } else {
          requireCondition(passActive(wallet, now), 409, 'vault pass inactive');
          const periodKey = 'passClaims:' + uid + ':' + wallet.pass.key;
          const period = await tx.get(periodKey) ?? { coins: 0 };
          requireCondition(period.coins < 3000, 409, 'subscription period cap');
          creditEarnedCoins(wallet, 100);
          tx.set(periodKey, { coins: period.coins + 100 });
          result = { coins: 100 };
        }
        tx.set(dayKey, { claimed: true, result });
      }
      tx.set(operation, { action, result });
      this.writeWallet(tx, uid, wallet);
      const balanceAfter = Math.max(0, wallet.paidCoins) + wallet.promoCoins;
      return { ...result, wallet: view(wallet, now), coinDelta: balanceAfter - before };
    });
  }

  async challenge(uid, { placement, attempt, booster, unit, device, campaignKeys = false }) {
    requireCondition(placements.includes(placement) && unit && typeof device === 'string' && /^[a-zA-Z0-9_-]{16,80}$/.test(device), 400, 'invalid placement or device');
    const attemptBound = placement === 'continue' || placement === 'doubleClear';
    requireCondition(!attemptBound || (typeof attempt === 'string' && /^[a-zA-Z0-9_-]{16,80}$/.test(attempt)), 400, 'invalid attempt');
    requireCondition(placement !== 'booster' || ['flash', 'magnet'].includes(booster), 400, 'invalid booster');
    const id = randomUUID(), now = this.clock();
    const scope = attemptBound ? attempt : day(now);
    const quota = 'rewardQuota:' + uid + ':' + placement + ':' + scope;
    return this.store.run(async (tx) => {
      const count = (await tx.get(quota))?.count ?? 0;
      requireCondition(count < rewardLimit(placement), 409, 'reward limit');
      const wallet = await tx.get(walletKey(uid)) ?? fresh();
      requireCondition(placement !== 'key' || campaignKeys === true || wallet.keys === 0, 409, 'rewarded key requires zero keys');
      tx.set('challenge:' + id, {
        uid, placement, attempt: attemptBound ? attempt : null,
        booster: placement === 'booster' ? booster : null,
        campaignKeys: placement === 'key' && campaignKeys === true,
        unit, device, issued: now, expires: now + 20 * 60000,
      });
      return { id, expires: now + 20 * 60000 };
    });
  }

  // Only the verified SSV handler can settle reward challenges.
  async reward({ id, transaction, uid, unit, time }) {
    const now = this.clock();
    const roll = this.roll();
    requireCondition(typeof transaction === 'string' && transaction.length > 0 && transaction.length <= 128, 400, 'invalid ad transaction');
    return this.store.run(async (tx) => {
      const nonce = 'challenge:' + id;
      const grantKey = 'delivery:ad:' + transaction;
      const previous = await tx.get(grantKey);
      const challenge = await tx.get(nonce);
      requireCondition(challenge && challenge.uid === uid && challenge.unit === unit, 403, 'reward binding mismatch');
      if (previous) {
        requireCondition(previous.id === id, 409, 'ad transaction conflict');
        return { duplicate: true };
      }
      if (challenge.reward) return { duplicate: true };
      requireCondition(Number.isSafeInteger(time) && time >= challenge.issued - 60000 &&
        time <= challenge.expires && time <= now + 60000 && now - time < 86400000, 409, 'expired reward');
      const quota = 'rewardQuota:' + uid + ':' + challenge.placement + ':' + (challenge.attempt ?? day(time));
      const count = (await tx.get(quota))?.count ?? 0;
      requireCondition(count < rewardLimit(challenge.placement), 409, 'reward limit');
      const wallet = await tx.get(walletKey(uid)) ?? fresh();
      let reward = {};
      switch (challenge.placement) {
        case 'continue': reward = { moves: 5, seconds: 15 }; break;
        case 'doubleClear': reward = { doubleClear: true }; break;
        case 'booster': addBooster(wallet, challenge.booster, 1); reward = { booster: challenge.booster }; break;
        case 'key':
          if (!challenge.campaignKeys) {
            requireCondition(wallet.keys === 0, 409, 'rewarded key requires zero keys');
            wallet.keys++;
          }
          reward = { keys: 1 };
          break;
        case 'spin': reward = giveSpin(wallet, roll); break;
      }
      tx.set(grantKey, { id });
      tx.set(quota, { count: count + 1, reward });
      tx.set(nonce, { ...challenge, reward });
      this.writeWallet(tx, uid, wallet);
      return { reward };
    });
  }

  async rewardStatus(uid, id, device) {
    return this.store.run(async (tx) => {
      const challenge = await tx.get('challenge:' + id);
      requireCondition(challenge?.uid === uid && challenge.device === device, 404, 'reward unavailable');
      return {
        state: challenge.reward ? 'settled' : this.clock() > challenge.expires ? 'expired' : 'pending',
        reward: challenge.reward ?? null,
      };
    });
  }
}
