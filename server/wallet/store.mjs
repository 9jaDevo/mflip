import { createHash } from 'node:crypto';

export function ledgerStore(db) {
  return {
    run: (fn) => db.runTransaction(async (transaction) => {
      const ref = (key) => db.collection('phase6Ledger').doc(createHash('sha256').update(key).digest('hex'));
      const writes = new Map();
      const result = await fn({
        get: async (key) => (await transaction.get(ref(key))).data(),
        set: (key, value) => writes.set(key, value),
      });
      for (const [key, value] of writes) transaction.set(ref(key), value);
      return result;
    }),
  };
}
