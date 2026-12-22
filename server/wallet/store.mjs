import { createHash } from 'node:crypto';
import { assertActive } from './account.mjs';

export function ledgerStore(db, uid) {
  return {
    run: (fn) => db.runTransaction(async (transaction) => {
      const ref = (key) => db.collection('phase6Ledger').doc(createHash('sha256').update(key).digest('hex'));
      if (uid) await assertActive(transaction, db, uid);
      const writes = new Map();
      const result = await fn({
        get: async (key) => (await transaction.get(ref(key))).data(),
        assertActive: owner => assertActive(transaction, db, owner),
        set: (key, value) => writes.set(key, value),
      });
      for (const [key, value] of writes) transaction.set(ref(key), value);
      return result;
    }),
  };
}
