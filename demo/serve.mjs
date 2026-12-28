import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const build = resolve(root, 'build/challenge-demo');
const token = '00000000000000000000000000000000';
const game = '/c/' + token;
const types = {
  '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml',
  '.html': 'text/html; charset=utf-8', '.ttf': 'font/ttf', '.otf': 'font/otf',
};
const cards = [
  ['mystery.webp', 'Branded Mystery Box', 'A sample emblem in an eligible non-boss run.'],
  ['theme.webp', 'Sponsored Vault Theme', 'A sample vault world placement.'],
  ['tournament.webp', 'Sponsored Weekend Tournament', 'A sample tournament presentation.'],
];
const photoNames = new Set(cards.map(([image]) => image));
const escape = value => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('"', '&quot;');

function page(title, body) {
  return '<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>' +
    title + '</title><style>body{background:#18101f;color:#faeedb;font:17px system-ui;margin:2rem auto;max-width:70rem;padding:0 1rem}' +
    'h1,h2{color:#f4d393}a{color:#98efd4}section{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:1rem}' +
    'article{border:1px solid #68513b;padding:1rem}img{width:100%;height:auto}</style><main>' + body + '</main></html>';
}

const placements = cards.map(([image, title, description]) =>
  '<article><img src="/studio-art/' + image + '" alt="Illustrative placement"><h2>' + title +
  '</h2><p>' + description + '</p></article>').join('');

createServer(async (req, res) => {
  if (!['GET', 'HEAD'].includes(req.method)) {
    res.writeHead(405, { Allow: 'GET, HEAD' }).end();
    return;
  }
  try {
    const path = new URL(req.url, 'http://localhost').pathname;
    let body, type = types['.html'];
    if (path === '/') {
      body = page('mFlip local demonstrations',
        '<h1>mFlip local demonstrations</h1><ul><li><a href="' + game +
        '">Play a campaign browser challenge</a></li><li><a href="/sponsor-studio/">Explore Sponsor Studio</a></li></ul>');
    } else if (path === '/sponsor-studio/') {
      body = page('mFlip Sponsor Studio preview',
        '<h1>Sponsor Studio</h1><p>Illustrative placements. Fictional branding. Browse this local catalogue without an account.</p><section>' +
        placements + '</section>');
    } else if (path === game) {
      const rows = JSON.parse(await readFile(resolve(root, 'assets/levels/levels_1_to_20.json'), 'utf8'));
      const config = { ...rows.find(row => row.levelId === 10), timerSec: 60 };
      const fixture = { name: 'Local demo', practice: true, points: 0,
        seed: config.canonicalSeed ?? 1409, version: config.rules ?? 1, token, config };
      const template = await readFile(resolve(build, 'index.html'), 'utf8');
      body = template.replace('<!--CHALLENGE-->',
        '<meta name="mflip-challenge" content="' + escape(JSON.stringify(fixture)) + '">');
    } else if (path.startsWith('/studio-art/') && photoNames.has(path.slice(12))) {
      type = 'image/webp';
      body = await readFile(resolve(root, 'sponsor-portal/artwork', path.slice(12)));
    } else {
      const file = resolve(build, '.' + path);
      if (!file.startsWith(build + sep) || !Object.hasOwn(types, extname(file))) {
        res.writeHead(404).end();
        return;
      }
      type = types[extname(file)];
      body = await readFile(file);
    }
    res.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
    res.end(req.method === 'HEAD' ? undefined : body);
  } catch (error) {
    const missing = error.code === 'ENOENT';
    res.writeHead(missing ? 404 : 500, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end(missing ? 'Not found. Build the browser challenge before opening it.' : 'Local fixture unavailable.');
  }
}).listen(4184, '127.0.0.1', () => console.log('mFlip demos at http://127.0.0.1:4184/'));
