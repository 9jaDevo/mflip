import { createServer } from 'node:http';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { assertActive } from './account.mjs';
import { lookupLimiter } from './challenge_host.mjs';
import { SettlementError } from './ledger.mjs';
import { fields, sponsorIdentity, SponsorWorkspace, sponsorWorkspace } from './sponsor_workspace.mjs';
import { catalog } from './sponsors.mjs';

const origin = 'https://sponsors.mflipgame.com';
const sessionName = '__Host-mflip-sponsor';
const registrationMessage = 'Check your email to verify your address, then sign in. If you already have an account, you can sign in or reset your password.';
const cookie = (value, seconds) =>
  `${sessionName}=${value}; Path=/; Max-Age=${seconds}; Secure; HttpOnly; SameSite=Strict`;
const reject = (status, message) => { throw new SettlementError(status, message); };

function emailAddress(email) {
  if (typeof email !== 'string' || email.length > 128 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    reject(400, 'Enter a valid business email.');
  }
  return email.toLowerCase();
}

async function jsonBody(req) {
  if (!/^application\/json(?:\s*;|$)/i.test(req.headers['content-type'] ?? '')) {
    reject(415, 'Use JSON for this request.');
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > 65_536) reject(413, 'The request is too large.');
    chunks.push(chunk);
  }
  let data;
  try { data = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
  catch { reject(400, 'Invalid request.'); }
  if (!data || typeof data !== 'object' || Array.isArray(data)) reject(400, 'Invalid request.');
  return data;
}

export function createSponsorServer({ auth, db, apiKey, fetcher = fetch }) {
  const workspace = new SponsorWorkspace(db);
  const requests = lookupLimiter(100, 700);
  const emailRequests = lookupLimiter(5, 160);
  const registrationRequests = lookupLimiter(10, 20);
  const api = new Map([
    ['workspace', (user, data) => { fields(data, []); return workspace.read(user); }],
    ['profile', (user, data) => workspace.saveProfile(user, data)],
    ['campaign', (user, data) => workspace.get(user, data)],
    ['draft', (user, data) => workspace.save(user, data)],
    ['submit', (user, data) => workspace.submit(user, data)],
    ['report', (user, data) => workspace.report(user, data)],
    ['moderation/queue', (user, data) => workspace.queue(user, data)],
    ['moderation/review', (user, data) => workspace.review(user, data)],
    ['moderation/decision', (user, data) => workspace.review(user, data, true)],
  ]);

  async function provider(action, body) {
    const url = new URL('https://identitytoolkit.googleapis.com/v1/accounts:' + action);
    url.searchParams.set('key', apiKey);
    let response;
    try {
      response = await fetcher(url, {
        method: 'POST', redirect: 'error', signal: AbortSignal.timeout(10_000),
        headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      });
    } catch { reject(503, 'The identity service is temporarily unavailable.'); }
    const data = await response.json();
    if (response.ok) return data;
    const code = data.error?.message?.split(' ')[0];
    if (response.status === 429 || code === 'TOO_MANY_ATTEMPTS_TRY_LATER') reject(429, 'Please try again later.');
    return { failure: code ?? 'UNAVAILABLE' };
  }

  async function verify(token) {
    if (typeof token !== 'string' || !/^[\w.-]{100,6000}$/.test(token)) reject(401, 'Sign in to continue.');
    try { return await auth.verifyIdToken(token, true); }
    catch { reject(401, 'Your session expired. Sign in again.'); }
  }

  async function identityAction(action, data, response, peer) {
    const email = emailAddress(data.email);
    if (!emailRequests(email)) reject(429, 'Please try again later.');
    if (action === 'reset') {
      fields(data, ['email']);
      const result = await provider('sendOobCode', { requestType: 'PASSWORD_RESET', email });
      if (result.failure && !['EMAIL_NOT_FOUND', 'USER_DISABLED'].includes(result.failure)) {
        reject(503, 'Password recovery is temporarily unavailable.');
      }
      return { message: 'If that address has an account, Firebase will send a reset link.' };
    }
    fields(data, action === 'register' ? ['email', 'password', 'placement'] : ['email', 'password']);
    if (data.placement !== undefined && !catalog().some(item => item.slot === data.placement)) {
      reject(400, 'Choose an available placement.');
    }
    if (typeof data.password !== 'string' || data.password.length < (action === 'register' ? 12 : 1) ||
        data.password.length > 128) reject(400, 'Enter a valid password (12 characters minimum for new accounts).');
    if (action === 'register' && !registrationRequests(peer)) reject(429, 'Please try again later.');
    const result = await provider(action === 'register' ? 'signUp' : 'signInWithPassword',
      { email, password: data.password, returnSecureToken: true });
    if (action === 'register' && result.failure === 'EMAIL_EXISTS') {
      return { message: registrationMessage };
    }
    if (result.failure) {
      if (action === 'register' && result.failure === 'WEAK_PASSWORD') reject(400, 'Choose a stronger password.');
      if (['INVALID_LOGIN_CREDENTIALS', 'EMAIL_NOT_FOUND', 'INVALID_PASSWORD', 'USER_DISABLED'].includes(result.failure)) {
        reject(401, 'The email or password was not accepted.');
      }
      reject(503, 'The identity service is temporarily unavailable.');
    }
    const user = await verify(result.idToken);
    if (action === 'register' && data.placement) {
      await db.runTransaction(async tx => {
        await assertActive(tx, db, user.uid);
        tx.set(sponsorWorkspace(db, user.uid), { preferredPlacement: data.placement }, { merge: true });
      });
    }
    if (action === 'register' || action === 'resend') {
      if (!user.email_verified) {
        const sent = await provider('sendOobCode', { requestType: 'VERIFY_EMAIL', idToken: result.idToken });
        if (sent.failure) reject(503, 'Verification email is temporarily unavailable. Use Resend verification to try again.');
      }
      return { message: action === 'register' ? registrationMessage : 'Check your email to verify your address, then sign in.' };
    }
    sponsorIdentity(user);
    await db.runTransaction(tx => assertActive(tx, db, user.uid));
    response.setHeader('Set-Cookie', cookie(result.idToken, 3600));
    return { signedIn: true };
  }

  return createServer(async (req, res) => {
    res.setHeader('Cache-Control', 'no-store, no-transform');
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    function reply(status, value) {
      res.statusCode = status;
      res.end(JSON.stringify(value));
    }
    try {
      if (req.method === 'GET' && req.url === '/studio-api/health') return reply(200, { status: 'ok' });
      const match = /^\/studio-api\/([a-z]+(?:\/[a-z]+)?)$/.exec(req.url ?? '');
      if (req.method !== 'POST' || !match) reject(404, 'Route unavailable.');
      if (req.headers.origin !== origin) reject(403, 'Request origin was not accepted.');
      const peer = req.socket.remoteAddress ?? 'local';
      if (!requests(peer)) {
        res.setHeader('Retry-After', '60');
        reject(429, 'Please try again later.');
      }
      const action = match[1];
      const data = await jsonBody(req);
      if (action === 'logout') {
        fields(data, []);
        res.setHeader('Set-Cookie', cookie('', 0));
        return reply(200, { signedIn: false });
      }
      if (['register','signin','resend','reset'].includes(action)) {
        return reply(200, await identityAction(action, data, res, peer));
      }
      const handle = api.get(action);
      if (!handle) reject(404, 'Route unavailable.');
      const token = (req.headers.cookie ?? '').split(';').map(value => value.trim())
        .find(value => value.startsWith(sessionName + '='))?.slice(sessionName.length + 1);
      return reply(200, await handle(sponsorIdentity(await verify(token)), data));
    } catch (error) {
      if (error instanceof SettlementError) return reply(error.status, { error: error.message });
      console.error('Sponsor Studio request failed', error?.code ?? 'unexpected');
      return reply(503, { error: 'Sponsor Studio is temporarily unavailable.' });
    }
  });
}

export function startSponsorServer(env = process.env) {
  if (env.GCLOUD_PROJECT !== 'mflip-production' || !/^[\w-]{20,100}$/.test(env.MFLIP_SPONSOR_WEB_KEY ?? '') ||
      Object.keys(env).some(key => /EMULATOR_HOST$/.test(key) && env[key])) {
    throw new Error('Sponsor Studio requires its production Firebase configuration.');
  }
  initializeApp({ projectId: env.GCLOUD_PROJECT });
  const server = createSponsorServer({ auth: getAuth(), db: getFirestore(), apiKey: env.MFLIP_SPONSOR_WEB_KEY });
  server.listen(Number(env.PORT ?? 18790), '127.0.0.1');
}
