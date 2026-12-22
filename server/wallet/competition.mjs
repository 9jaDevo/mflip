import { createHash, randomUUID } from 'node:crypto';
import { creditEarnedCoins } from './ledger.mjs';
import { SettlementError } from './ledger.mjs';
import { activeTitles } from './seasonal.mjs';

export const leagueTiers = Object.freeze(['bronze', 'silver', 'gold', 'sapphire', 'diamond']);
const stamp = (ms) => new Date(ms).toISOString().slice(0, 10);
const dayMs = 86400000;
function week(ms) {
  const date = new Date(ms);
  return stamp(ms - (date.getUTCDay() + 6) % 7 * dayMs);
}
function check(condition, message) {
  if (!condition) throw new SettlementError(400, message);
}
function random(seed) {
  let state = seed % 2147483646 + 1;
  return (bound) => {
    const limit = 2147483646 - 2147483646 % bound;
    do { state = state * 48271 % 2147483647; } while (state - 1 >= limit);
    return (state - 1) % bound;
  };
}
export function replayDaily(date, taps, elapsedMs, details = false) {
  check(/^\d{4}-\d{2}-\d{2}$/.test(date) && Array.isArray(taps) && taps.length <= 55 &&
    Number.isSafeInteger(elapsedMs) && elapsedMs >= 0 && elapsedMs < 120000, 'invalid replay');
  const seed = Number(date.replaceAll('-', ''));
  const rotation = Math.floor(Date.parse(date + 'T00:00:00Z') / dayMs) % 3;
  const next = random(seed);
  const shake = random(seed + 104729);
  const slots = Array.from({ length: 24 }, (_, id) => ({
    relic: Math.floor(id / 2), matched: false, modifier: '',
  }));
  for (let i = 23; i > 0; i--) {
    const j = next(i + 1);
    [slots[i], slots[j]] = [slots[j], slots[i]];
  }
  if (rotation === 0) for (const id of [8, 15]) slots[id].modifier = 'chain';
  if (rotation === 1) for (const id of [4, 13, 19]) slots[id].modifier = 'frost';
  const adjacent = (a, b) => Math.abs(a % 6 - b % 6) + Math.abs(Math.floor(a / 6) - Math.floor(b / 6)) === 1;
  let first = null, pairs = 0, moves = 26, combo = 0, max = 0, points = 0, minMs = 0, misses = 0;
  for (const id of taps) {
    check(Number.isInteger(id) && id >= 0 && id < 24 && moves > 0 && pairs < 12, 'invalid tap');
    const slot = slots[id];
    check(!slot.matched && id !== first && slot.modifier !== 'chain', 'unavailable vault');
    if (slot.modifier === 'frost') {
      slot.modifier = '';
      continue;
    }
    minMs += 180;
    if (first === null) {
      first = id;
      continue;
    }
    moves--;
    if (slots[first].relic !== slot.relic) {
      combo = 0;
      misses++;
      minMs += 550;
    } else {
      slots[first].matched = slot.matched = true;
      pairs++;
      combo++;
      max = Math.max(max, combo);
      points += 100 + 50 * Math.min(combo - 1, 5);
      for (let i = 0; i < 24; i++) {
        if (slots[i].modifier === 'chain' && (adjacent(i, first) || adjacent(i, id))) slots[i].modifier = '';
      }
      if (rotation === 2 && pairs === 6) {
        const pool = slots.flatMap((s, i) => s.matched ? [] : [i]);
        const a = pool.splice(shake(pool.length), 1)[0];
        const others = pool.filter(i => slots[i].relic !== slots[a].relic);
        if (others.length > 0) {
          const b = others[shake(others.length)];
          [slots[a], slots[b]] = [slots[b], slots[a]];
          minMs += 2100;
        }
      }
    }
    first = null;
  }
  check(pairs === 12 && elapsedMs >= minMs, 'incomplete or implausibly fast run');
  const stars = moves * 100 >= 26 * 35 && max >= 3 ? 3 : moves * 100 >= 26 * 20 ? 2 : 1;
  return { stars, score: points + moves * 75 + Math.floor((120000 - elapsedMs) / 1000) * 10,
    ...(details ? { maxCombo:max, maxMisses:misses } : {}) };
}

export class Competition {
  constructor(store, ledger, clock = Date.now) {
    this.store = store;
    this.ledger = ledger;
    this.clock = clock;
  }

  // Read only server settlements, scoped to the authenticated account.
  async status(uid) {
    const now = this.clock(), date = stamp(now);
    return this.store.run(async tx => {
      const login = await tx.get('loginCursor:' + uid);
      const claimed = login?.day === date;
      const free = await tx.get('daily:' + uid + ':freeSpin:' + date);
      const extra = await tx.get('rewardQuota:' + uid + ':spin:' + date);
      const seat = await tx.get('leagueSeat:' + week(now) + ':' + uid);
      const priorWeek = week(now - 7 * dayMs);
      const priorSeat = await tx.get('leagueSeat:' + priorWeek + ':' + uid);
      const previous = priorSeat
        ? await tx.get('cohort:' + priorWeek + ':' + priorSeat.tier + ':' + priorSeat.group)
        : null;
      const previousIndex = previous?.players.findIndex(row => row.uid === uid) ?? -1;
      const wallet = await tx.get('wallet:' + uid);
      const titles = await tx.get('seasonalTitles:' + uid);
      const crown = await tx.get('dailyCrown:' + uid + ':' + date);
      return {
        serverNow: now, titles: activeTitles(titles?.awards, now),
        bestLoginStreak: login?.best ?? login?.streak ?? 0,
        earnedCoins: wallet?.earnedCoins ?? 0,
        placement: previousIndex < 0 ? null : previousIndex + 1,
        promoted: seat?.promoted === true,
        date, claimed, tier: seat?.tier ?? null, crown: crown?.coins ?? null,
        streak: claimed ? login.streak : login?.day === stamp(now - dayMs) ? login.streak % 7 + 1 : 1,
        free: free ? free.result ?? {} : null, extra: extra ? extra.reward ?? {} : null,
        player: createHash('sha256').update(uid).digest('hex').slice(0, 16),
      };
    });
  }

  // Trusted submission workers can use this record after a QA weekly rollup.
  // The caller cannot supply score, platform player ID, or a proof flag.
  async verifiedWeeklyStat(uid, period) {
    const now = this.clock();
    if (period !== week(now - 7 * dayMs)) return null;
    return this.store.run(async tx => {
      const board = await tx.get('board:weekly:' + period);
      const player = board?.players.find(row => row.uid === uid);
      return player ? {
        playerUid: uid, settlementId: 'weekly:' + period + ':' + uid,
        stat: 'weeklyScore', value: player.score,
      } : null;
    });
  }

  async begin(uid) {
    const id = randomUUID(), issued = this.clock();
    const date = stamp(issued);
    return this.store.run(async tx => {
      const previous = await tx.get('dailyTicket:' + uid + ':' + date);
      if (previous && issued - previous.issued < 123000) return previous;
      const ticket = { id, issued, date };
      tx.set('dailyTicket:' + uid + ':' + date, ticket);
      return ticket;
    });
  }

  async submit(uid, { id, taps, assist }) {
    const now = this.clock(), date = stamp(now);
    check(assist === false && typeof id === 'string' && id.length === 36, 'unranked or invalid run');
    return this.store.run(async tx => {
      const claim = 'dailyCrown:' + uid + ':' + date;
      const previous = await tx.get(claim);
      if (previous?.id === id) return previous;
      check(!previous, 'daily reward already claimed');
      const ticket = await tx.get('dailyTicket:' + uid + ':' + date);
      check(ticket?.id === id, 'server run ticket required');
      const elapsedMs = now - ticket.issued - 3000;
      const {maxCombo,maxMisses,...result} = replayDaily(date,taps,elapsedMs,true);
      const period = week(now);
      const seatKey = 'leagueSeat:' + period + ':' + uid;
      const seat = await tx.get(seatKey);
      const priorWeek = week(now - 7 * dayMs);
      const priorSeat = seat ? null : await tx.get('leagueSeat:' + priorWeek + ':' + uid);
      let tier = seat?.tier ?? priorSeat?.tier ?? leagueTiers[0];
      if (priorSeat) {
        const prior = await tx.get('cohort:' + priorWeek + ':' + tier + ':' + priorSeat.group);
        const place = prior?.players.findIndex(player => player.uid === uid) ?? -1;
        if (place >= 0 && place < 5 && prior.players.length === 30) {
          tier = leagueTiers[Math.min(leagueTiers.length - 1, leagueTiers.indexOf(tier) + 1)];
        }
      }
      const prefix = 'cohort:' + period + ':' + tier + ':';
      const head = await tx.get(prefix + 'head');
      let group = seat?.group ?? head?.group ?? 0;
      let cohort = await tx.get(prefix + group);
      if (!seat && (cohort?.players.length ?? 0) >= 30) {
        group++;
        cohort = await tx.get(prefix + group);
      }
      const weeklyKey = 'board:weekly:' + period;
      const weekly = tx.recordRank ? null : await tx.get(weeklyKey);
      const all = tx.recordRank ? null : await tx.get('board:all-time');
      const playerKey = 'best:' + uid;
      const best = await tx.get(playerKey);
      const wallet = await tx.get('wallet:' + uid) ?? this.ledger.newWallet();
      const row = { uid, score: result.score, elapsedMs, stars: result.stars };
      const update = (rows, limit) => {
        const prior = rows.find(player => player.uid === uid);
        const pick = prior && (prior.score > row.score ||
          (prior.score === row.score && prior.elapsedMs <= row.elapsedMs)) ? prior : row;
        return [...rows.filter(player => player.uid !== uid), pick]
          .sort((a, b) => b.score - a.score || a.elapsedMs - b.elapsedMs || a.uid.localeCompare(b.uid)).slice(0, limit);
      };
      const evidence={...row,mode:'daily',rules:1,issued:ticket.issued,verifiedAt:now,maxCombo,maxMisses};
      if(tx.recordRank)await tx.recordRank(evidence);
      tx.set('dailyEvidence:'+uid+':'+date,evidence);
      const reward = { id, ...result, coins: [150, 225, 300][result.stars - 1], crown: date };
      creditEarnedCoins(wallet, reward.coins);
      this.ledger.writeWallet(tx, uid, wallet);
      tx.set(claim, reward);
      if(!tx.recordRank){
        tx.set(weeklyKey, { players: update(weekly?.players ?? [], 50) });
        tx.set('board:all-time', { players: update(all?.players ?? [], 50) });
      }
      tx.set(playerKey, { players: update(best?.players ?? [], 1) });
      tx.set(prefix + group, { players: update(cohort?.players ?? [], 30) });
      if (!seat) {
        tx.set(seatKey, { group, tier, promoted: priorSeat != null && tier !== priorSeat.tier });
        tx.set(prefix + 'head', { group: Math.max(group, head?.group ?? 0) });
      }
      return reward;
    });
  }

  async scores(uid, category) {
    check(['weekly', 'allTime', 'friends', 'cohort'].includes(category), 'invalid leaderboard');
    const now=this.clock();
    if(this.store.readRank && ['weekly','allTime'].includes(category)){
      const latest=await this.store.readRank(category==='weekly'?'weekly-'+week(now):'all-time',uid,now);
      if(latest)return latest;
    }
    const rows = await this.store.run(async tx => {
      const period = week(this.clock());
      if (category === 'weekly') return (await tx.get('board:weekly:' + period))?.players ?? [];
      if (category === 'allTime') return (await tx.get('board:all-time'))?.players ?? [];
      if (category === 'cohort') {
        const seat = await tx.get('leagueSeat:' + period + ':' + uid);
        return seat ? (await tx.get('cohort:' + period + ':' + seat.tier + ':' + seat.group))?.players ?? [] : [];
      }
      const friends = (await tx.get('friends:' + uid))?.uids ?? [];
      const rows = [];
      for (const friend of [uid, ...friends.slice(0, 50)]) {
        const best = (await tx.get('best:' + friend))?.players?.[0];
        if (best) rows.push(best);
      }
      return rows.sort((a,b)=>b.score-a.score || a.elapsedMs-b.elapsedMs || a.uid.localeCompare(b.uid));
    });
    if (!rows.length) return [];
    // QA boards are capped at 51 entries. Read current awards separately
    // from score validation. Never send a private UID or a stale title.
    return this.store.run(async tx => {
      const now = this.clock();
      return Promise.all(rows.map(async ({uid: player, score, elapsedMs, stars}) => {
        const record = await tx.get('seasonalTitles:' + player);
        const titles = activeTitles(record?.awards, now).filter(award =>
          award.id !== 'clown' || player === uid || record?.publicHumor === true);
        return {score, elapsedMs, stars, titles,
          player: createHash('sha256').update(player).digest('hex').slice(0, 16)};
      }));
    });
  }
}
