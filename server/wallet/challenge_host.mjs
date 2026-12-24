import { readFile, stat } from 'node:fs/promises';
import { extname, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { promisify } from 'node:util';
import { gzip } from 'node:zlib';
import { publicInvite } from './referrals.mjs';
import { landing, practicePage, loadChallenge, socialPage } from './challenge.mjs';

// Per-process QA guard. Count misses and hits before doing any Firestore reads.
// Trust only the socket peer. No forwarded headers, persistent IP logs or cookies.
export function lookupLimiter(perPeer = 60, total = 1200) {
  let minute, count;
  const peers = new Map();
  return (peer, now = Date.now()) => {
    const bucket = Math.floor(now / 60000);
    if (minute !== bucket) {
      peers.clear();
      minute = bucket;
      count = 0;
    }
    const hits = peers.get(peer) ?? 0;
    if (hits >= perPeer || count >= total) return false;
    peers.set(peer, hits + 1);
    count++;
    return true;
  };
}
const allowLookup = lookupLimiter();

const compress = promisify(gzip);
const artifactDirectory = process.env.MFLIP_QA_WEB_ARTIFACT_DIRECTORY;
const root = artifactDirectory
  ? new URL('./', pathToFileURL(resolve(artifactDirectory) + '/'))
  : new URL('../../build/web/', import.meta.url);
const types = {'.js':'text/javascript','.wasm':'application/wasm','.jpg':'image/jpeg',
  '.json':'application/json','.ttf':'font/ttf','.otf':'font/otf','.png':'image/png','.bin':'application/octet-stream'};
const cache = new Map();
export async function serveChallenge(req,res,store) {
  const path = req.url.split('?')[0];
  if (req.method !== 'GET') return false;
  const direct = path.startsWith('/r/');
  if (direct || path.startsWith('/c/')) {
    res.setHeader('Content-Type','text/html; charset=utf-8');
    res.setHeader('Cache-Control','no-store');
    res.setHeader('Referrer-Policy','no-referrer');
    res.setHeader('X-Frame-Options','DENY');
    try {
      if (direct) {
        if (!allowLookup(req.socket.remoteAddress)) {
          res.writeHead(429, {'Retry-After':'60'});
          res.end('Please try again later.');
          return true;
        }
        const match = /^\/r\/([a-zA-Z0-9]{6}|[\w-]{32})(\/play)?$/.exec(path);
        const code = match && await publicInvite(store, match[1]);
        res.setHeader('X-Robots-Tag','noindex, nofollow');
        if (!code) {
          res.statusCode = 404;
          res.end('<title>mFlip</title>Invite expired or unavailable. Ask for a new link.');
        } else {
          const ref = match[1].length === 6 ? code : match[1];
          res.end(match[2] ? practicePage(await readFile(new URL('index.html',root),'utf8'),ref)
            : landing(ref,code,req.headers['user-agent']));
        }
        return true;
      }
      const id = path.slice(3);
      const payload = await loadChallenge(store,id);
      if (payload) {
        const template = await readFile(new URL('index.html',root),'utf8');
        res.end(socialPage(template,id,payload));
        return true;
      }
      res.statusCode = 404;
    } catch { res.statusCode = 503; }
    res.end('<meta name="viewport" content="width=device-width"><body style="background:#160f19;color:#ffda85;text-align:center;padding:12vh 12px;font:20px system-ui"><h1>mFlip</h1>Challenge expired or unavailable. Ask your friend for a fresh link or try again later.</body>');
    return true;
  }
  if (!/^\/(?:favicon\.png|icons\/mflip-(?:192|512)\.png|manifest\.json|main\.dart\.js|flutter_bootstrap\.js|flutter\.js|challenge\.jpg|(?:assets|canvaskit)\/[a-zA-Z0-9_./-]+)$/.test(path) ||
      path.includes('..') || !Object.hasOwn(types,extname(path))) return false;
  const file = new URL(path.slice(1),root);
  const info = await stat(file).catch(()=>null);
  if (!info?.isFile()) return false;
  const zip = /\bgzip\b/.test(req.headers['accept-encoding']??'');
  const key = file.href+zip;
  if (cache.get(key)?.mtime !== info.mtimeMs) {
    const raw = await readFile(file);
    cache.set(key,{mtime:info.mtimeMs, bytes:zip ? await compress(raw) : raw});
  }
  res.setHeader('Content-Type',types[extname(path)]);
  res.setHeader('Cache-Control','public, max-age=0, must-revalidate');
  res.setHeader('Vary','Accept-Encoding');
  const tag = '"'+info.mtimeMs+'-'+zip+'"';
  res.setHeader('ETag',tag);
  if(req.headers['if-none-match']===tag){res.writeHead(304);res.end();return true;}
  if(zip) res.setHeader('Content-Encoding','gzip');
  res.end(cache.get(key).bytes);
  return true;
}
