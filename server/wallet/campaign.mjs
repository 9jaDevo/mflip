import { isDeepStrictEqual } from 'node:util';
import { SettlementError } from './ledger.mjs';

const fields = ['highestUnlockedLevel', 'levels', 'claimedMilestoneChests', 'unlockedAchievements'];
const recordFields = ['stars', 'bestScore', 'ranked', 'bestTimeMicros', 'bestTimeSec'];

function requireValid(condition) {
  if (!condition) throw new SettlementError(400, 'invalid campaign');
}

function object(value, allowed) {
  requireValid(value !== null && typeof value === 'object' && !Array.isArray(value));
  requireValid(Object.keys(value).every((key) => allowed.includes(key)));
}

function integer(value, min, max) {
  requireValid(Number.isInteger(value) && value >= min && value <= max);
  return value;
}

function record(value, primary) {
  object(value, primary ? [...recordFields, 'unrankedResult'] : recordFields);
  const { stars, bestScore, ranked, bestTimeSec } = value;
  requireValid(typeof ranked === 'boolean');
  requireValid(bestTimeSec == null || (typeof bestTimeSec === 'number' &&
    Number.isFinite(bestTimeSec) && bestTimeSec >= 0 && bestTimeSec <= 145));
  const micros = value.bestTimeMicros ?? (bestTimeSec == null ? null : Math.round(bestTimeSec * 1e6));
  return {
    stars: integer(stars, 1, 3),
    bestScore: integer(bestScore, 0, 100000),
    ranked,
    bestTimeMicros: micros == null ? null : integer(micros, 0, 145000000),
    bestTimeSec: micros == null ? null : micros / 1e6,
  };
}

const unique = (a, b, sort) => [...new Set([...a, ...b])].sort(sort);
const ascending = (a, b) => a - b;

function campaign(value) {
  object(value, fields);
  const highest = integer(value.highestUnlockedLevel, 1, 20);
  const levelIds = Array.from({ length: highest }, (_, i) => String(i + 1));
  object(value.levels, levelIds);
  const levels = {};
  for (const [id, entry] of Object.entries(value.levels)) {
    levels[id] = record(entry, true);
    if ('unrankedResult' in entry) {
      const assist = record(entry.unrankedResult, false);
      requireValid(levels[id].ranked && !assist.ranked);
      levels[id].unrankedResult = assist;
    }
  }
  for (let id = 1; id < highest; id++) requireValid(Object.hasOwn(levels, id));
  const { claimedMilestoneChests: claims, unlockedAchievements: achievements } = value;
  requireValid(Array.isArray(claims) && claims.length <= 6 && claims.every((id) =>
    Number.isInteger(id) && [3, 7, 10, 13, 17, 20].includes(id) && Object.hasOwn(levels, id)));
  requireValid(Array.isArray(achievements) && achievements.length <= 128 && achievements.every((id) =>
    typeof id === 'string' && id.length >= 1 && id.length <= 80 && !/[^A-Za-z0-9_]/.test(id)));
  return {
    highestUnlockedLevel: highest,
    levels,
    claimedMilestoneChests: unique(claims, [], ascending),
    unlockedAchievements: unique(achievements, []),
  };
}

function best(a, b) {
  if (!a || !b) return a ?? b;
  const x = a.bestTimeMicros, y = b.bestTimeMicros;
  const micros = x == null ? y : y == null ? x : Math.min(x, y);
  return {
    stars: Math.max(a.stars, b.stars),
    bestScore: Math.max(a.bestScore, b.bestScore),
    ranked: a.ranked,
    bestTimeMicros: micros,
    bestTimeSec: micros == null ? null : micros / 1e6,
  };
}

function merge(a, b) {
  const levels = {};
  for (const id of unique(Object.keys(a.levels), Object.keys(b.levels), ascending)) {
    const x = a.levels[id], y = b.levels[id];
    const ranked = best(x?.ranked ? record(x, true) : null, y?.ranked ? record(y, true) : null);
    const assist = best(x?.ranked ? x.unrankedResult : x, y?.ranked ? y.unrankedResult : y);
    levels[id] = ranked && assist ? { ...ranked, unrankedResult: assist } : ranked ?? assist;
  }
  const achievements = unique(a.unlockedAchievements, b.unlockedAchievements);
  if (achievements.length > 128) throw new SettlementError(409, 'campaign exceeds schema limits');
  return {
    highestUnlockedLevel: Math.max(a.highestUnlockedLevel, b.highestUnlockedLevel),
    levels,
    claimedMilestoneChests: unique(a.claimedMilestoneChests, b.claimedMilestoneChests, ascending),
    unlockedAchievements: achievements,
  };
}

export async function syncCampaign(db, uid, request, guard) {
  object(request, ['schemaVersion', 'progression']);
  requireValid(request.schemaVersion === 1);
  const incoming = campaign(request.progression);
  const ref = db.collection('phase5Progress').doc(uid);
  return db.runTransaction(async (transaction) => {
    if (guard) await guard(transaction, db, uid);
    const remote = (await transaction.get(ref)).data();
    let progression = incoming;
    if (remote !== undefined) {
      try {
        object(remote, ['schemaVersion', 'progression']);
        requireValid(remote.schemaVersion === 1);
        progression = merge(campaign(remote.progression), incoming);
      } catch (error) {
        if (error instanceof SettlementError && error.status === 409) throw error;
        throw new SettlementError(409, 'stored campaign requires review');
      }
    }
    const result = { schemaVersion: 1, progression };
    if (!isDeepStrictEqual(remote, result)) transaction.set(ref, result);
    return result;
  });
}
