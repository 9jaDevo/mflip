import assert from 'node:assert/strict';
import { test } from 'node:test';
import { syncCampaign } from '../campaign.mjs';

function database() {
  const documents = new Map();
  let writes = 0;
  return {
    documents,
    get writes() { return writes; },
    collection(name) {
      assert.equal(name, 'phase5Progress');
      return { doc: (uid) => uid };
    },
    async runTransaction(operation) {
      return operation({
        get: async (uid) => ({ data: () => structuredClone(documents.get(uid)) }),
        set: (uid, value) => { writes++; documents.set(uid, structuredClone(value)); },
      });
    },
  };
}

const result = (bestScore, stars, ranked = true, bestTimeSec = null) =>
  ({ bestScore, stars, ranked, bestTimeSec });
const save = (levels = {}, highestUnlockedLevel = 1, unlockedAchievements = [], claimedMilestoneChests = []) =>
  ({ schemaVersion: 1, progression: { highestUnlockedLevel, levels, claimedMilestoneChests, unlockedAchievements } });

test('campaign merges ranked and Assist independently, and replaying older saves does not write', async () => {
  const db = database();
  const older = save({ 1: result(800, 2, true, 17.25) }, 2, ['first']);
  const newer = save({
    1: { ...result(600, 3, true, 12.125), unrankedResult: result(990, 3, false) },
    2: result(1300, 2, false),
    3: result(1700, 3),
  }, 4, ['third'], [3]);
  await syncCampaign(db, 'player', newer);
  const merged = await syncCampaign(db, 'player', older);
  assert.equal(merged.progression.highestUnlockedLevel, 4);
  assert.deepEqual(merged.progression.claimedMilestoneChests, [3]);
  assert.deepEqual(merged.progression.unlockedAchievements, ['first', 'third']);
  assert.deepEqual(merged.progression.levels[1], {
    ...result(800, 3, true, 12.125), bestTimeMicros: 12125000,
    unrankedResult: { ...result(990, 3, false), bestTimeMicros: null },
  });
  assert.equal(merged.progression.levels[2].ranked, false);
  assert.deepEqual(await syncCampaign(db, 'player', older), merged);
  assert.deepEqual(await syncCampaign(db, 'player', newer), merged);
  assert.equal(db.writes, 2);
});

test('campaign document ownership comes from the caller and payload fields are allowlisted', async () => {
  const db = database();
  await syncCampaign(db, 'one', save({ 1: result(500, 2) }, 2));
  assert.equal((await syncCampaign(db, 'two', save())).progression.highestUnlockedLevel, 1);
  for (const payload of [
    { ...save(), uid: 'one' },
    { ...save(), wallet: {} },
    { ...save(), progression: { ...save().progression, entitlements: [] } },
    save({ 1: { ...result(100, 1), coins: 500 } }),
    save({ 1: result(100, 1) }, 3),
    save({ 1: result(100, 1, false, 146) }),
    save({ 1: result(100, 1) }, 2, [], [3]),
  ]) {
    await assert.rejects(syncCampaign(db, 'two', payload), { status: 400 });
  }
  assert.equal(db.writes, 2);
});

test('an invalid stored campaign is preserved and the write fails closed', async () => {
  const db = database();
  db.documents.set('one', { schemaVersion: 2 });
  await assert.rejects(syncCampaign(db, 'one', save()), { status: 409 });
  assert.deepEqual(db.documents.get('one'), { schemaVersion: 2 });
  assert.equal(db.writes, 0);
});
