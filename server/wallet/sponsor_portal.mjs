import { readFileSync } from 'node:fs';

const files = new Map([
  ['/sponsor-portal/crypt.jpg', ['../playable/src/crypt.jpg','image/jpeg']],
  ['/sponsor-portal/vault.jpg', ['../web/challenge.jpg','image/jpeg']],
  ['/sponsor-portal/', ['index.html','text/html; charset=utf-8']],
  ['/sponsor-portal/portal.css', ['portal.css','text/css; charset=utf-8']],
  ['/sponsor-portal/portal.js', ['portal.js','text/javascript; charset=utf-8']],
]);
export function serveSponsorPortal(req,res,path) {
  const file=files.get(path);
  if(req.method!=='GET'||!file)return false;
  const content=readFileSync(new URL('../../sponsor-portal/'+file[0],import.meta.url));
  res.writeHead(200,{ 'content-type':file[1], 'cache-control':'no-store',
    'x-content-type-options':'nosniff', 'referrer-policy':'no-referrer',
    'content-security-policy':"default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
  });
  res.end(content);
  return true;
}
