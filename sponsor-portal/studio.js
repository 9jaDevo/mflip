'use strict';

const $ = id => document.getElementById(id);
const home = '/sponsor-portal/';
const element = (tag, text) => {
  const node = document.createElement(tag);
  if (text) node.textContent = text;
  return node;
};
const button = (label, action) => {
  const node = element('button', label);
  node.type = 'button';
  node.addEventListener('click', action);
  return node;
};
const statusLabel = state => state.replaceAll('_', ' ');
const placement = {
  mystery: 'Branded Mystery Box', theme: 'Sponsored Vault Theme', tournament: 'Sponsored Weekend Tournament',
};
const money = new Intl.NumberFormat('en-NG', { style: 'currency', currency: 'NGN', maximumFractionDigits: 0 });
const params = new URLSearchParams(location.search);
const intentKey = 'mflip.sponsor.placement';
function remember(slot) {
  try {
    if (slot) localStorage.setItem(intentKey, slot);
    else localStorage.removeItem(intentKey);
  } catch { /* The URL still carries the selection when storage is unavailable. */ }
}
function selectedPlacement() {
  let slot = params.get('placement');
  if (!slot) {
    try { slot = localStorage.getItem(intentKey); } catch { /* Optional browser storage. */ }
  }
  return Object.hasOwn(placement, slot) ? slot : null;
}
const intent = selectedPlacement();
if (intent) remember(intent);

async function request(action, body = {}) {
  const response = await fetch('/studio-api/' + action, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body), credentials: 'same-origin', redirect: 'error',
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    const error = Error(data.error ?? 'Sponsor Studio is temporarily unavailable.');
    error.status = response.status;
    throw error;
  }
  return data;
}

async function run(control, output, action) {
  control.disabled = true;
  output.textContent = '';
  try { await action(); }
  catch (error) { output.textContent = error.message; }
  finally { control.disabled = false; }
}

for (const close of document.querySelectorAll('.close-dialog')) {
  close.addEventListener('click', () => close.closest('dialog').close());
}

function publicStudio() {
  const dialog = $('studio-auth');
  const form = $('studio-auth-form');
  const message = $('auth-message');
  const submit = $('auth-submit');
  const labels = { register: 'Create Account', signin: 'Sign In', reset: 'Send Password Reset', resend: 'Resend Verification' };
  let action = 'signin';
  function open(mode) {
    action = mode;
    $('auth-title').textContent = labels[mode];
    submit.textContent = labels[mode];
    $('switch-auth').textContent = mode === 'signin' ? 'Create Account' : 'Sign In';
    $('chosen-placement').hidden = !intent;
    if (intent) $('chosen-placement').textContent = 'Selected placement · ' + placement[intent];
    const password = form.elements.password;
    password.disabled = mode === 'reset';
    $('credential').hidden = password.disabled;
    password.autocomplete = mode === 'register' ? 'new-password' : 'current-password';
    password.minLength = mode === 'register' ? 12 : 1;
    password.value = '';
    message.textContent = mode === 'register' ? 'Use a password of at least 12 characters.' : '';
    if (!dialog.open) dialog.showModal();
  }
  for (const trigger of document.querySelectorAll('[data-auth]')) {
    trigger.addEventListener('click', () => open(trigger.dataset.auth));
  }
  $('switch-auth').onclick = () => open(action === 'signin' ? 'register' : 'signin');
  form.addEventListener('submit', event => {
    event.preventDefault();
    const input = Object.fromEntries(new FormData(form));
    void run(submit, message, async () => {
      if (intent && action === 'register') input.placement = intent;
      const result = await request(action, input);
      if (result.signedIn) return location.assign(home + 'dashboard/' + (intent ? '?placement=' + intent : ''));
      message.textContent = result.message;
    }).finally(() => { form.elements.password.value = ''; });
  });
  if (params.has('signin')) open('signin');
  else if (params.has('register')) open('register');
}

function dashboardStudio() {
  const status = $('studio-status');
  const profile = $('profile');
  const editor = $('campaign-editor');
  const form = $('campaign-form');
  const campaignMessage = $('campaign-message');
  const stepFields = [...form.querySelectorAll('[data-step]')];
  let data;
  let draft;
  let step = 0;
  let nextReviewPage;
  let pending = intent;
  function continueSelection() {
    if (!pending) return;
    if (!data.profile) {
      location.hash = 'account-settings';
      status.textContent = 'Complete your profile to continue with ' + placement[pending] + '.';
    } else {
      location.hash = 'campaigns';
      openEditor();
    }
  }

  function showView() {
    const sections = [...document.querySelectorAll('[data-view]')];
    const requested = location.hash.slice(1);
    const allowed = sections.some(section => section.dataset.view === requested) &&
      (requested !== 'moderation-view' || data?.moderator);
    const view = allowed ? requested : 'campaigns';
    for (const section of sections) section.hidden = section.dataset.view !== view;
    for (const link of document.querySelectorAll('.workspace-nav a')) {
      if (link.hash === '#' + view) link.setAttribute('aria-current', 'page');
      else link.removeAttribute('aria-current');
    }
  }

  function studioCard(title, details) {
    const card = element('article');
    card.className = 'panel studio-row';
    card.append(element('h2', title), element('p', details));
    return card;
  }

  async function load() {
    try { data = await request('workspace'); }
    catch (error) {
      if ([401, 403].includes(error.status)) return location.replace(home + (pending ? '?register&placement=' + pending : '?signin'));
      throw error;
    }
    $('workspace').hidden = false;
    $('sign-out').hidden = false;
    $('moderator-tab').hidden = !data.moderator;
    profile.elements.email.value = data.email;
    for (const [key, value] of Object.entries(data.profile ?? {})) profile.elements[key].value = value ?? '';
    const next = $('next-action');
    next.replaceChildren(
      element('h2', data.profile ? 'Start a campaign' : 'Complete your business profile'),
      element('p', data.profile ? 'Choose a placement and prepare a draft for review.' : 'Add your business details before creating a campaign.'),
      button(data.profile ? 'Create Campaign' : 'Complete Profile', () => {
        if (data.profile) openEditor();
        else location.hash = 'account-settings';
      }),
    );
    const list = $('campaign-list');
    const assets = $('asset-list');
    const billing = $('billing-list');
    const analytics = $('analytics-list');
    list.replaceChildren();
    assets.replaceChildren();
    billing.replaceChildren();
    analytics.replaceChildren();
    for (const row of data.campaigns) {
      const card = studioCard(row.title, placement[row.slot] + ' · ' + statusLabel(row.state));
      if (row.start) card.append(element('p', 'Preferred date: ' + row.start + ' UTC'));
      if (row.reason) card.append(element('p', 'Review note: ' + row.reason));
      if (row.state === 'approved') card.append(element('p', 'Content approved. This campaign is not published or booked.'));
      if (row.state === 'draft') {
        const edit = button('Open Draft', () => run(edit, status, async () =>
          openEditor(await request('campaign', { id: row.id }))));
        card.append(edit);
      }
      list.append(card);
      if (row.hasArtwork) {
        const asset = studioCard(row.title, 'Uploaded PNG artwork');
        const preview = button('Preview Artwork', () => run(preview, status, async () => {
          const result = await request('campaign', { id: row.id });
          const image = asset.querySelector('img') ?? element('img');
          image.className = 'studio-art-preview';
          image.alt = 'Saved campaign artwork';
          image.src = 'data:image/png;base64,' + result.asset.png;
          asset.append(image);
        }));
        asset.append(preview);
        assets.append(asset);
      }
    }
    if (!list.childElementCount) list.append(studioCard('No campaigns yet', 'Your drafts and review decisions will appear here.'));
    if (!assets.childElementCount) assets.append(studioCard('No artwork yet', 'Upload a PNG while creating a draft.'));
    for (const row of data.bookings) {
      const booking = studioCard(placement[row.slot], money.format(row.amount) + ' · ' + statusLabel(row.state));
      booking.append(element('p', 'Payment: ' + statusLabel(row.payment)));
      billing.append(booking);
      const metric = studioCard(placement[row.slot], 'Impressions and clicks');
      const report = button('View Metrics', () => run(report, status, async () => {
        const result = await request('report', { id: row.id });
        metric.querySelector('p').textContent = `${result.impression} impressions · ${result.click} clicks`;
      }));
      metric.append(report);
      analytics.append(metric);
    }
    if (!billing.childElementCount) billing.append(studioCard('No bookings yet', 'A saved or approved draft does not create a booking.'));
    if (!analytics.childElementCount) analytics.append(studioCard('No campaign metrics yet', 'There are no booking records to report on.'));
    showView();
  }

  function showStep() {
    stepFields.forEach((field, index) => { field.hidden = field.disabled = index !== step; });
    $('wizard-step').textContent = `Step ${step + 1} of 3`;
    $('wizard-back').hidden = step === 0;
    $('wizard-next').hidden = step === 2;
    $('wizard-submit').hidden = step !== 2;
    $('campaign-summary').textContent =
      `${form.elements.title.value} · ${placement[form.elements.slot.value]}${form.elements.start.value ? ' · ' + form.elements.start.value + ' UTC' : ''}`;
  }

  function openEditor(record) {
    draft = record;
    step = 0;
    form.reset();
    if (!record && pending) form.elements.slot.value = pending;
    campaignMessage.textContent = '';
    for (const key of ['slot', 'title', 'message', 'start', 'url']) {
      if (record) form.elements[key].value = record[key] ?? '';
    }
    const image = $('current-art');
    image.hidden = !record?.asset;
    if (record?.asset) image.src = 'data:image/png;base64,' + record.asset.png;
    else image.removeAttribute('src');
    showStep();
    editor.showModal();
  }

  async function saveDraft() {
    const body = Object.fromEntries(['slot', 'title', 'message', 'start', 'url'].map(key => [key, form.elements[key].value]));
    if (draft) Object.assign(body, { id: draft.id, revision: draft.revision });
    const artwork = form.elements.creative.files[0];
    if (artwork) {
      if (artwork.size > 36_000) throw Error('Choose a PNG no larger than 36 KB.');
      body.png = btoa(String.fromCharCode(...new Uint8Array(await artwork.arrayBuffer())));
    }
    draft = await request('draft', body);
    pending = null;
    remember(null);
    history.replaceState(null, '', location.pathname + location.hash);
    form.elements.creative.value = '';
    await load();
    return draft;
  }

  async function loadQueue(after) {
    const result = await request('moderation/queue', after ? { after } : {});
    nextReviewPage = result.next;
    $('review-next').hidden = !nextReviewPage;
    const queue = $('review-list');
    queue.replaceChildren();
    if (!result.items.length) queue.append(studioCard('No submissions', 'New submissions appear here for review.'));
    for (const row of result.items) {
      const card = studioCard(row.title, row.company + ' · ' + placement[row.slot]);
      const open = button('Review Submission', () => run(open, status, async () => {
        const result = await request('moderation/review', { id: row.id });
        const image = element('img');
        image.className = 'studio-art-preview';
        image.alt = 'Submitted sponsor artwork';
        image.src = 'data:image/png;base64,' + result.campaign.asset.png;
        const note = element('p', [result.category, result.website, result.campaign.start,
          result.campaign.message, result.campaign.url].filter(Boolean).join(' · '));
        const checkbox = element('input');
        checkbox.type = 'checkbox';
        const reviewed = element('label');
        reviewed.className = 'check';
        reviewed.append(checkbox, ' Confirm family-safe artwork, text and destination review');
        const reason = element('textarea');
        reason.maxLength = 160;
        reason.setAttribute('aria-label', 'Reason for rejection');
        async function decision(value) {
          await request('moderation/decision', {
            id: row.id, decision: value, policyReviewed: checkbox.checked, reason: reason.value,
          });
          await loadQueue();
          status.textContent = 'Review decision saved.';
        }
        const approve = button('Approve Content', () => run(approve, status, () => decision('approve')));
        const reject = button('Reject', () => run(reject, status, () => decision('reject')));
        card.append(note, image, reviewed, reason, approve, reject);
        open.remove();
      }));
      card.append(open);
      queue.append(card);
    }
  }

  $('wizard-back').onclick = () => { step--; showStep(); };
  $('wizard-next').onclick = () => {
    if (form.reportValidity()) { step++; showStep(); }
  };
  $('wizard-save').onclick = event => run(event.currentTarget, campaignMessage, async () => {
    await saveDraft();
    campaignMessage.textContent = 'Draft saved.';
  });
  form.addEventListener('submit', event => {
    event.preventDefault();
    if (step !== 2 || !form.elements.policy.checked) {
      campaignMessage.textContent = 'Complete the campaign review and accept the content policy.';
      return;
    }
    void run(event.submitter, campaignMessage, async () => {
      const record = await saveDraft();
      await request('submit', { id: record.id, revision: record.revision, policy: true });
      editor.close();
      await load();
      status.textContent = 'Campaign submitted for moderation.';
    });
  });
  profile.addEventListener('submit', event => {
    event.preventDefault();
    const values = Object.fromEntries(new FormData(profile));
    delete values.email;
    void run(event.submitter, status, async () => {
      await request('profile', values);
      await load();
      status.textContent = 'Business profile saved.';
      location.hash = 'campaigns';
      continueSelection();
    });
  });
  window.addEventListener('hashchange', () => {
    showView();
    if (data?.moderator && location.hash === '#moderation-view') {
      loadQueue().catch(error => { status.textContent = error.message; });
    }
  });
  $('review-next').onclick = event => run(event.currentTarget, status, () => loadQueue(nextReviewPage));
  $('sign-out').onclick = event => run(event.currentTarget, status, async () => {
    await request('logout');
    remember(null);
    location.replace(home);
  });
  load().then(() => {
    if (!data) return;
    status.textContent = '';
    pending ??= data.preferredPlacement;
    if (pending) return continueSelection();
    if (data?.moderator && location.hash === '#moderation-view') return loadQueue();
  }).catch(error => { status.textContent = error.message; });
}

if (document.body.dataset.studio === 'public') publicStudio();
else dashboardStudio();
