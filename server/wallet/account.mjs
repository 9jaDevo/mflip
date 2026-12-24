import { createHash } from 'node:crypto';
import { FieldPath } from 'firebase-admin/firestore';
import { SettlementError } from './ledger.mjs';

export const deletionRef = (db, uid) => db.collection('deletedAccounts').doc(uid);
const digest = value => createHash('sha256').update(value).digest('hex');
const ledgerDoc = (db, key) => db.collection('phase6Ledger').doc(digest(key));

export async function assertActive(transaction, db, uid) {
  if ((await transaction.get(deletionRef(db, uid))).exists) {
    throw new SettlementError(410, 'account closed');
  }
}

function receipt(db, proof) {
  if (typeof proof !== 'string' || !/^[a-f0-9]{64}$/.test(proof)) {
    throw new SettlementError(400, 'invalid deletion receipt');
  }
  return db.collection('accountDeletionReceipts').doc(digest(proof));
}

export async function beginDeletion(db, user, proof, now = Date.now()) {
  const {uid, auth_time: authenticated, firebase} = user;
  // Anonymous accounts have no provider credential to reauthenticate with.
  const unlinkedAnonymous = firebase?.sign_in_provider === 'anonymous' &&
    Object.keys(firebase.identities ?? {}).length === 0;
  if (!unlinkedAnonymous &&
      (!Number.isSafeInteger(authenticated) || Math.abs(now / 1000 - authenticated) > 300)) {
    throw new SettlementError(403, 'recent authentication required');
  }
  const ref = receipt(db, proof), closed = deletionRef(db, uid);
  await db.runTransaction(async tx => {
    const [existing, previous] = await Promise.all([tx.get(ref), tx.get(closed)]);
    if (existing.exists && existing.get('uid') !== uid ||
        previous.exists && previous.get('receipt') !== ref.id) {
      throw new SettlementError(409, 'deletion already requested');
    }
    if (!existing.exists) {
      tx.create(ref, { uid, state: 'pending' });
      tx.create(closed, { receipt: ref.id, requestedAt: now });
    }
  });
}

async function clearLedgerPersonalData(db, uid) {
  const ledger = db.collection('phase6Ledger');
  // The original schema hashes paths. Invitations still hold an owner and can
  // be used to find legacy public challenges without publishing a UID.
  let cursor;
  for (;;) {
    let query = ledger.where('uid', '==', uid).orderBy(FieldPath.documentId()).limit(100);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    if (page.empty) break;
    for (const entry of page.docs) {
      const data = entry.data();
      if (typeof data.created === 'number' && (typeof data.expires === 'number' || data.alias)) {
        // Keep the invite as a disabled fraud record. It also enables retries.
        await entry.ref.update({ disabled: true });
        // Keep a non-identifying reservation so a stale URL never points to a new owner.
        if (data.alias) await ledgerDoc(db, 'inviteCode:' + data.alias).set({ retired:true });
        if (data.code) await ledgerDoc(db, 'inviteCode:' + data.code).delete();
      } else if (data.mode==='daily' && data.rules===1 && data.verifiedAt) {
        await entry.ref.delete();
      } else if (data.placement && data.device && data.issued) {
        await entry.ref.delete();
      }
    }
    cursor = page.docs.at(-1);
  }
  cursor = undefined;
  for (;;) {
    let query = ledger.orderBy(FieldPath.documentId()).limit(100);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    if (page.empty) break;
    for (const entry of page.docs) {
      const row = entry.data();
      if (row.payload?.token && row.payload?.config) {
        const invite = await ledgerDoc(db, 'invite:' + row.payload.token).get();
        if (invite.get('uid') === uid) await entry.ref.delete();
      } else if (Array.isArray(row.pending) && row.pending.some(item => item.uid === uid)) {
        await db.runTransaction(async tx => {
          const pending = (await tx.get(entry.ref)).get('pending');
          if (pending) tx.update(entry.ref, { pending:pending.filter(item => item.uid !== uid) });
        });
      } else if (row.players?.some?.(player => player.uid === uid) ||
                 row.uids?.includes?.(uid)) {
        // Do not overwrite concurrent changes from other players.
        await db.runTransaction(async tx => {
          const current = (await tx.get(entry.ref)).data();
          if (current?.players) tx.update(entry.ref, {
            players: current.players.filter(player => player.uid !== uid),
          });
          if (current?.uids) tx.update(entry.ref, {
            uids: current.uids.filter(friend => friend !== uid),
          });
        });
      }
    }
    cursor = page.docs.at(-1);
  }
  await Promise.all(['best:', 'friends:', 'seasonalTitles:', 'loginCursor:', 'directInvite:', 'inviteHint:', 'refStats:',
    'verifiedInstall:', 'verifiedFirstClear:'].map(
    prefix => ledgerDoc(db, prefix + uid).delete(),
  ));
}

async function clearCompetitionAndSponsorData(db,uid){
  // The tombstone is already committed, so owner-scoped writes are blocked.
  const workspace=db.collection('sponsorWorkspaces').doc(uid);
  const campaigns=(await workspace.get()).get('campaigns') ?? {};
  const sponsorBatch=db.batch();
  for(const id of Object.keys(campaigns)){
    sponsorBatch.delete(db.collection('sponsorReviewQueue').doc(id));
    sponsorBatch.delete(workspace.collection('campaigns').doc(id));
  }
  sponsorBatch.delete(workspace);
  await sponsorBatch.commit();
  for(const group of ['scores','entries']){
    for(;;){
      const page=await db.collectionGroup(group).where('uid','==',uid).limit(100).get();
      if(page.empty)break;
      const batch=db.batch();
      for(const doc of page.docs)batch.delete(doc.ref);
      await batch.commit();
    }
  }
  for(;;){
    const page=await db.collection('sponsorOrders').where('uid','==',uid).limit(100).get();
    if(page.empty)break;
    for(const doc of page.docs){
      await db.runTransaction(async tx=>{
      const order=(await tx.get(doc.ref)).data();
      if(order?.uid!==uid)return;
      const dates=Array.isArray(order.dates)?order.dates.slice(0,7):[];
      const slots=dates.length?await tx.getAll(...dates.map(date=>
        db.collection('sponsorInventory').doc(order.slot+':'+date))):[];
      // Preserve the transaction reference, paid amount and refund obligation.
      tx.set(doc.ref,{id:doc.id,slot:order.slot,state:'cancelled',payment:order.payment,
        refund:order.payment==='verified' && order.refund!=='recorded'?'required':order.refund,
        audit:[],duplicateRefunds:order.duplicateRefunds??0,
        amount:order.amount,currency:order.currency,start:order.start,end:order.end,dates:order.dates});
      tx.delete(db.collection('sponsorCreatives').doc(doc.id));
      for(const record of slots)if(record.exists){
        tx.update(record.ref,{reservations:record.data().reservations.filter(row=>row.id!==doc.id)});
      }
      });
    }
  }
  await Promise.all([
    db.collection('playerPreferences').doc(uid).delete(),
    db.collection('sponsorBookingGuards').doc(uid).delete(),
    db.recursiveDelete(db.collection('sponsorMetricOwners').doc(uid)),
  ]);
}

export async function finishDeletion(db, auth, proof) {
  const ref = receipt(db, proof);
  const job = (await ref.get()).data();
  if (!job) throw new SettlementError(404, 'deletion request unavailable');
  if (job.state === 'complete') return { deleted: true };
  const uid = job.uid;
  await clearLedgerPersonalData(db, uid);
  await clearCompetitionAndSponsorData(db,uid);
  await db.recursiveDelete(db.collection('phase5Progress').doc(uid));
  try { await auth.deleteUser(uid); }
  catch (error) { if (error.code !== 'auth/user-not-found') throw error; }
  await ref.update({ state: 'complete' });
  return { deleted: true };
}
