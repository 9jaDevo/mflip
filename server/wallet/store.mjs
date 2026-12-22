import { createHash } from 'node:crypto';
import { readRank, recordRank } from './events.mjs';
import { assertActive } from './account.mjs';

export function ledgerStore(db, uid) {
  return {
    readRank:(period,owner,now)=>db.runTransaction(async tx=>{
      await assertActive(tx,db,owner);
      return readRank(db,period,owner,now,tx);
    }),
    run: (fn) => db.runTransaction(async (transaction) => {
      const ref = (key) => db.collection('phase6Ledger').doc(createHash('sha256').update(key).digest('hex'));
      if (uid) await assertActive(transaction, db, uid);
      const writes = new Map();
      const result = await fn({
        get: async (key) => (await transaction.get(ref(key))).data(),
        assertActive: owner => assertActive(transaction, db, owner),
        recordRank: evidence=>recordRank(db,transaction,evidence),
        set: (key, value) => writes.set(key, value),
      });
      for (const [key, value] of writes) transaction.set(ref(key), value);
      return result;
    }),
  };
}
