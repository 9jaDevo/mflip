import { readFile, stat } from 'node:fs/promises';
import { extname } from 'node:path';
import { promisify } from 'node:util';
import { gzip } from 'node:zlib';
import { loadChallenge, socialPage } from './challenge.mjs';

const compress = promisify(gzip);
const root = new URL('../../build/web/', import.meta.url);
const types = {'.js':'text/javascript','.wasm':'application/wasm','.jpg':'image/jpeg',
  '.json':'application/json','.ttf':'font/ttf','.otf':'font/otf','.png':'image/png','.bin':'application/octet-stream'};
const cache = new Map();
export async function serveChallenge(req,res,store) {
  const path = req.url.split('?')[0];
  if (req.method !== 'GET') return false;
  if (path.startsWith('/c/')) {
    res.setHeader('Content-Type','text/html; charset=utf-8');
    res.setHeader('Cache-Control','no-store');
    res.setHeader('Referrer-Policy','no-referrer');
    res.setHeader('X-Frame-Options','DENY');
    try {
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
  if (!/^\/(?:main\.dart\.js|flutter_bootstrap\.js|flutter\.js|challenge\.jpg|(?:assets|canvaskit)\/[a-zA-Z0-9_./-]+)$/.test(path) ||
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
