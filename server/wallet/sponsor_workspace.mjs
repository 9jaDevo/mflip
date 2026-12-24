import { randomUUID } from 'node:crypto';
import { assertActive } from './account.mjs';
import { SettlementError } from './ledger.mjs';
import { catalog, checkSponsorContent, creative, destination, phase, sponsorAdmin, Sponsors } from './sponsors.mjs';

const slots = new Map(catalog().map(item => [item.slot, item]));
export const sponsorWorkspace = (db, uid) => db.collection('sponsorWorkspaces').doc(uid);
export const sponsorReviewItem = (db, id) => db.collection('sponsorReviewQueue').doc(id);
const campaignRef = (db, uid, id) => sponsorWorkspace(db, uid).collection('campaigns').doc(id);
const day = 86_400_000;

function requireValue(ok, reason, status = 400) {
  if (!ok) throw new SettlementError(status, reason);
}

export function fields(value, allowed) {
  requireValue(value && typeof value === 'object' && !Array.isArray(value) &&
    Object.keys(value).every(key => allowed.includes(key)), 'Invalid fields.');
}

function text(value, max, required = true) {
  requireValue(typeof value === 'string' && value.length <= max &&
    !/[\p{Cc}\p{Bidi_Control}]/u.test(value) && (!required || value.trim()), 'Enter valid text.');
  return value.trim();
}

function campaignId(value) {
  requireValue(typeof value === 'string' &&
    /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(value), 'Invalid reference.');
  return value;
}

export function sponsorIdentity(user) {
  requireValue(typeof user?.uid === 'string' && typeof user.email === 'string' &&
    user.firebase?.sign_in_provider === 'password' && user.email_verified === true,
  'Sign in with a verified business email.', 403);
  return user;
}

function summary(campaign) {
  const { id, slot, title, start, state, revision, updated, reason, asset } = campaign;
  return { id, slot, title, start, state, revision, updated, reason, hasArtwork: Boolean(asset) };
}

export class SponsorWorkspace {
  constructor(db, clock = Date.now) {
    this.db = db;
    this.clock = clock;
  }

  transaction(user, run) {
    return this.db.runTransaction(async tx => {
      await assertActive(tx, this.db, user.uid);
      return run(tx);
    });
  }

  async read(user) {
    return this.transaction(user, async tx => {
      const workspace = (await tx.get(sponsorWorkspace(this.db, user.uid))).data();
      const bookings = await tx.get(this.db.collection('sponsorOrders').where('uid', '==', user.uid).limit(20));
      return {
        email: user.email,
        moderator: user.sponsorAdmin === true,
        profile: workspace?.profile ?? null,
        preferredPlacement: slots.has(workspace?.preferredPlacement) ? workspace.preferredPlacement : null,
        campaigns: Object.values(workspace?.campaigns ?? {}).sort((a, b) => b.updated - a.updated),
        bookings: bookings.docs.map(doc => {
          const { id, slot, amount, currency, start, end, payment } = doc.data();
          return { id, slot, amount, currency, start, end, payment, state: phase(doc.data(), this.clock()) };
        }),
      };
    });
  }

  async saveProfile(user, input) {
    fields(input, ['company', 'contact', 'country', 'website', 'category', 'about']);
    const profile = {
      company: text(input.company, 60), contact: text(input.contact, 80), country: text(input.country, 80),
      website: destination(input.website), category: input.category, about: text(input.about ?? '', 300, false),
    };
    requireValue(profile.website, 'Enter a public HTTPS business website.');
    checkSponsorContent(profile.company, profile.about, profile.category);
    await this.transaction(user, async tx => {
      tx.set(sponsorWorkspace(this.db, user.uid), { profile }, { merge: true });
    });
    return { profile };
  }

  async get(user, input) {
    fields(input, ['id']);
    const id = campaignId(input.id);
    return this.transaction(user, async tx => {
      const campaign = (await tx.get(campaignRef(this.db, user.uid, id))).data();
      requireValue(campaign, 'Campaign unavailable.', 404);
      const { reviewedBy, ...ownerCampaign } = campaign;
      return ownerCampaign;
    });
  }

  async save(user, input) {
    fields(input, ['id', 'revision', 'slot', 'title', 'message', 'start', 'url', 'png']);
    const id = input.id === undefined ? randomUUID() : campaignId(input.id);
    const slot = slots.get(input.slot);
    const title = text(input.title, 80);
    const message = text(input.message ?? '', 90, false);
    const start = text(input.start ?? '', 10, false);
    const date = Date.parse(start + 'T00:00:00Z');
    requireValue(slot && (!start || Number.isFinite(date) && new Date(date).toISOString().slice(0, 10) === start),
      'Select a valid placement and UTC date.');
    const url = destination(input.url);
    const upload = input.png === undefined ? undefined : creative(input.png);
    return this.transaction(user, async tx => {
      const parent = sponsorWorkspace(this.db, user.uid);
      const workspace = (await tx.get(parent)).data();
      const ref = campaignRef(this.db, user.uid, id);
      const existing = (await tx.get(ref)).data();
      requireValue(workspace?.profile, 'Save your business profile first.', 409);
      checkSponsorContent(workspace.profile.company, title + ' ' + message, workspace.profile.category);
      if (input.id !== undefined) {
        requireValue(existing, 'Campaign unavailable.', 404);
        requireValue(existing.state === 'draft' && existing.revision === input.revision,
          'This draft changed. Reopen it before saving.', 409);
      } else {
        requireValue(Object.keys(workspace.campaigns ?? {}).length < 20, 'The campaign limit is 20.', 409);
      }
      const campaign = {
        id, slot: slot.slot, title, message, start, url, state: 'draft', reason: null,
        revision: (existing?.revision ?? 0) + 1, updated: this.clock(), asset: upload ?? existing?.asset ?? null,
      };
      tx.set(ref, campaign);
      tx.set(parent, { preferredPlacement: null, campaigns: { [id]: summary(campaign) } }, { merge: true });
      return campaign;
    });
  }

  async submit(user, input) {
    fields(input, ['id', 'revision', 'policy']);
    const id = campaignId(input.id);
    requireValue(input.policy === true, 'Accept the sponsor content policy.');
    return this.transaction(user, async tx => {
      const parent = sponsorWorkspace(this.db, user.uid);
      const workspace = (await tx.get(parent)).data();
      const ref = campaignRef(this.db, user.uid, id);
      const campaign = (await tx.get(ref)).data();
      requireValue(campaign, 'Campaign unavailable.', 404);
      requireValue(campaign.state === 'draft' && campaign.revision === input.revision,
        'This draft changed. Reopen it before submitting.', 409);
      const now = this.clock();
      const start = Date.parse(campaign.start + 'T00:00:00Z');
      requireValue(workspace?.profile && campaign.asset && campaign.message && start >= now + day &&
        start <= now + 90 * day && (campaign.slot !== 'tournament' || new Date(start).getUTCDay() === 6),
      'Add artwork, a message and a valid future date (Saturday for tournaments).');
      checkSponsorContent(workspace.profile.company, campaign.title + ' ' + campaign.message, workspace.profile.category);
      const next = { ...campaign, state: 'pending_review', revision: campaign.revision + 1, updated: now };
      tx.set(ref, next);
      tx.set(parent, { campaigns: { [id]: summary(next) } }, { merge: true });
      tx.create(sponsorReviewItem(this.db, id), {
        uid: user.uid, id, company: workspace.profile.company, website: workspace.profile.website,
        category: workspace.profile.category, title: campaign.title, slot: campaign.slot,
      });
      return next;
    });
  }

  async queue(user, input) {
    sponsorAdmin(user);
    fields(input, ['after']);
    return this.transaction(user, async tx => {
      const queue = this.db.collection('sponsorReviewQueue').orderBy('__name__');
      const query = input.after ? queue.startAfter(campaignId(input.after)) : queue;
      const page = await tx.get(query.limit(20));
      return {
        items: page.docs.map(doc => {
          const { id, company, website, category, title, slot } = doc.data();
          return { id, company, website, category, title, slot };
        }),
        next: page.size === 20 ? page.docs.at(-1).id : null,
      };
    });
  }

  async review(user, input, decide = false) {
    sponsorAdmin(user);
    fields(input, decide ? ['id', 'decision', 'reason', 'policyReviewed'] : ['id']);
    const id = campaignId(input.id);
    return this.transaction(user, async tx => {
      const queueRef = sponsorReviewItem(this.db, id);
      const entry = (await tx.get(queueRef)).data();
      requireValue(entry, 'Submission unavailable.', 404);
      await assertActive(tx, this.db, entry.uid);
      const ref = campaignRef(this.db, entry.uid, id);
      const campaign = (await tx.get(ref)).data();
      requireValue(campaign?.state === 'pending_review', 'Submission unavailable.', 404);
      if (!decide) {
        return {
          campaign, company: entry.company, website: entry.website, category: entry.category,
        };
      }
      const approved = input.decision === 'approve';
      requireValue((approved && input.policyReviewed === true) || input.decision === 'reject',
        'Confirm the policy review or reject with a reason.');
      const reason = approved ? null : text(input.reason, 160);
      const next = {
        ...campaign, state: approved ? 'approved' : 'rejected', reason,
        revision: campaign.revision + 1, updated: this.clock(), reviewedBy: user.uid,
      };
      tx.set(ref, next);
      tx.set(sponsorWorkspace(this.db, entry.uid), { campaigns: { [id]: summary(next) } }, { merge: true });
      tx.delete(queueRef);
      return summary(next);
    });
  }

  report(user, input) {
    fields(input, ['id']);
    return new Sponsors(this.db).report({ uid: user.uid }, campaignId(input.id));
  }
}
