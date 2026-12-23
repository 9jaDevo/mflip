import { advanceActivity, legacyRef, publicStats } from './legacy.mjs';
import { generateLevel, maxLevel } from './level-generator.mjs';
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

function record(value, primary, limit = 145) {
  object(value, primary ? [...recordFields, 'unrankedResult'] : recordFields);
  const { stars, bestScore, ranked, bestTimeSec } = value;
  requireValid(typeof ranked === 'boolean');
  requireValid(bestTimeSec == null || (typeof bestTimeSec === 'number' &&
    Number.isFinite(bestTimeSec) && bestTimeSec >= 0 && bestTimeSec <= limit));
  const micros = value.bestTimeMicros ?? (bestTimeSec == null ? null : Math.round(bestTimeSec * 1e6));
  return {
    stars: integer(stars, 1, 3),
    bestScore: integer(bestScore, 0, 100000),
    ranked,
    bestTimeMicros: micros == null ? null : integer(micros, 0, limit * 1000000),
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
    const ranked = best(x?.ranked ? record(x, true, 600) : null, y?.ranked ? record(y, true, 600) : null);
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
  if (request?.schemaVersion === 2) return syncPage(db, uid, request, guard);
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

const empty = () => ({levels:{}, generated:{}, claimedMilestoneChests:[]});
function validatePage(p, chapter) {
  object(p, [...fields, 'campaignVersion','generated','perfectLevels','activity']);
  requireValid(p.campaignVersion === 2);
  const highest = integer(p.highestUnlockedLevel, 1, maxLevel);
  const page = empty();
  for (const key of ['levels','generated']) {
    const ids = Array.from({length:10}, (_,i) => (chapter-1)*10+i+1)
      .filter(id => id <= highest && (key === 'generated' || id <= 20));
    object(p[key], ids.map(String));
    for (const [id, row] of Object.entries(p[key])) {
      const config = generateLevel(Number(id));
      const limit = key === 'generated' ? config.timerSec+15 : 145;
      const normalized = record(row,true,limit);
      if ('unrankedResult' in row) {
        const other = record(row.unrankedResult,false,limit);
        requireValid(normalized.ranked && !other.ranked);
        normalized.unrankedResult = other;
      }
      if (key === 'generated') {
        const pairs = (config.activeSlots ?? config.rows*config.cols)/2;
        for (const r of [normalized, normalized.unrankedResult].filter(Boolean)) {
          const maxMoves = Math.ceil(config.moves*1.4)+7;
          requireValid(r.bestScore <= pairs*350+maxMoves*75+limit*10);
        }
      }
      page[key][id] = normalized;
    }
  }
  const qualifies = id => Number.isInteger(id) && (page.generated[id] || page.levels[id]);
  if (p.activity !== undefined) requireValid(qualifies(p.activity));
  if (p.perfectLevels !== undefined) {
    requireValid(Array.isArray(p.perfectLevels) && p.perfectLevels.length<=10 &&
      p.perfectLevels.every(id => qualifies(id) && (page.generated[id]?.ranked || page.levels[id]?.ranked)));
    page.perfectLevels = unique([],p.perfectLevels,ascending);
  }
  const claims = p.claimedMilestoneChests;
  requireValid(Array.isArray(claims) && claims.length<=3 && claims.every(id =>
    Number.isInteger(id) && [3,7,0].includes(id%10) && (page.levels[id] || page.generated[id])));
  page.claimedMilestoneChests = unique([],claims,ascending);
  const badges = p.unlockedAchievements;
  requireValid(Array.isArray(badges) && badges.length<=128 &&
    badges.every(id => typeof id==='string' && /^[a-zA-Z0-9_]{1,80}$/.test(id)));
  return page;
}

function mergePages(a,b) {
  const wrap = levels => ({levels,highestUnlockedLevel:1,unlockedAchievements:[],claimedMilestoneChests:[]});
  const combine = key => merge(wrap(a[key]),wrap(b[key])).levels;
  const perfectLevels=unique(a.perfectLevels??[],b.perfectLevels??[],ascending);
  return {...(perfectLevels.length ? {perfectLevels}:{}),levels:combine('levels'),generated:combine('generated'),
    claimedMilestoneChests:unique(a.claimedMilestoneChests,b.claimedMilestoneChests,ascending)};
}

// Progress is never purchase, referral, competition or wallet evidence.
// Retain the original v1 payload. The marker makes subsequent v1 writes fail closed.
async function syncPage(db, uid, request, guard) {
  const maxPages = 32, maxBytes = 60 * 1024;
  const bytes = value => Buffer.byteLength(JSON.stringify(value));
  requireValid(bytes(request)<=65536);
  const pull = request.after !== undefined;
  let limit, budget, incoming;
  if (pull) {
    object(request,['schemaVersion','after','limit','byteLimit']);
    integer(request.after,0,Number.MAX_SAFE_INTEGER);
    limit=integer(request.limit ?? 6,1,maxPages);
    budget=integer(request.byteLimit ?? maxBytes,16384,maxBytes);
  } else {
    const batch = request.batch !== undefined;
    object(request,batch?['schemaVersion','batch']:['schemaVersion','chapter','progression']);
    const items = batch?request.batch:[{chapter:request.chapter,progression:request.progression}];
    requireValid(Array.isArray(items)&&items.length>0&&items.length<=maxPages);
    let last=0;
    incoming=items.map(item=>{
      object(item,['chapter','progression']);
      const n=integer(item.chapter,last+1,Math.ceil(maxLevel/10));
      last=n;
      return {n,page:validatePage(item.progression,n),activity:item.progression.activity,badges:item.progression.unlockedAchievements.filter(id=>!id.startsWith("legacy_"))};
    });
  }
  const root = db.collection('phase5Progress').doc(uid);
  const pages = root.collection('chapters');
  return db.runTransaction(async tx => {
    if (guard) await guard(tx, db, uid);
    const data = (await tx.get(root)).data();
    let state = data?.campaignV2 && {...data.campaignV2};
    const imported = new Map();
    if (!state) {
      requireValid(!data || data.schemaVersion===1);
      const original = data ? campaign(data.progression) : null;
      state = {highest:1,revision:0,badges:(original?.unlockedAchievements ?? []).filter(id=>!id.startsWith("legacy_"))};
      for (const [id,row] of Object.entries(original?.levels ?? {})) {
        const chapter = Math.ceil(Number(id)/10);
        if (!imported.has(chapter)) imported.set(chapter,empty());
        const page=imported.get(chapter);
        page.levels[id]=row;
        if (original.claimedMilestoneChests.includes(Number(id))) page.claimedMilestoneChests.push(Number(id));
        state.highest=Math.max(state.highest,Number(id)+1);
      }
    }
    if (pull) {
      requireValid(data?.campaignV2 && request.after <= state.revision);
      const changes = await tx.get(pages.where('revision','>',request.after).orderBy('revision').limit(limit));
      const stats=(await tx.get(legacyRef(db,uid))).data();
      const result={schemaVersion:2,pages:[],...state,legacyStats:publicStats(stats)};
      for(const doc of changes.docs){
        result.pages.push(doc.data());
        if(bytes(result)>budget){
          result.pages.pop();
          requireValid(result.pages.length>0);
          break;
        }
      }
      requireValid(bytes(result)<=budget);
      return result;
    }
    // All reads precede writes. Import and the whole ordered batch commit together.
    const stored = await tx.getAll(...incoming.map(({n})=>pages.doc(String(n))));
    let active=false;
    for(const [i,{n,page,badges,activity}] of incoming.entries()){
      const before=stored[i].data()?.page;
      const prior=before ?? imported.get(n) ?? empty();
      if(activity && !prior.levels[activity] && !prior.generated[activity]) active=true;
      const merged=mergePages(prior,page);
      for(const id of unique(Object.keys(merged.levels),Object.keys(merged.generated),ascending)){
        requireValid(Number(id)<=state.highest);
        state.highest=Math.max(state.highest,Math.min(maxLevel,Number(id)+1));
      }
      state.badges=unique(state.badges,badges);
      requireValid(state.badges.length<=128);
      if(!isDeepStrictEqual(before,merged) &&
        (Object.keys(merged.levels).length || Object.keys(merged.generated).length)) imported.set(n,merged);
    }
    if(active){
      const ref=legacyRef(db,uid);
      const prior=(await tx.get(ref)).data();
      const stats=advanceActivity(prior,Date.now());
      if(!isDeepStrictEqual(prior,stats)) tx.set(ref,stats);
    }
    for (const [chapter,page] of imported) {
      tx.set(pages.doc(String(chapter)),{chapter,page,revision:++state.revision});
    }
    if (!data?.campaignV2 || imported.size || !isDeepStrictEqual(data.campaignV2,state)) {
      tx.set(root,{campaignV2:state},{merge:true});
    }
    return {schemaVersion:2,...state};
  });
}
