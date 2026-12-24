import { mkdir, readFile, writeFile, copyFile } from 'node:fs/promises';
import { resolve, join } from 'node:path';
import { catalog } from '../server/wallet/sponsors.mjs';

if (!process.argv[2]) throw new Error('Provide a private output directory');
const output = resolve(process.argv[2]);
const directory = new URL('./', import.meta.url);
const files = {
  'portal.css': 'portal.css',
  'portal.js': 'portal.js',
  'crypt.jpg': '../playable/src/crypt.jpg',
  'vault.jpg': '../web/challenge.jpg',
};
let html = (await readFile(new URL('index.html', directory), 'utf8')).replaceAll('\r\n', '\n');

function replace(original, replacement) {
  if (html.split(original).length !== 2) {
    throw new Error('Sponsor Studio template no longer matches: ' + original);
  }
  html = html.replace(original, () => replacement);
}

const descriptions = {
  mystery: 'An emblem on closed vaults in eligible runs.',
  theme: 'A branded banner on the Saga Map.',
  tournament: 'A sponsored event with verified rankings.',
};
const packages = catalog();
const escape = text => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const price = new Intl.NumberFormat('en-NG', {
  style: 'currency', currency: 'NGN', maximumFractionDigits: 0,
});
const cards = packages.map(pkg => {
  if (!Object.hasOwn(descriptions, pkg.slot)) throw new Error('Unknown sponsor placement');
  return `<article class="package">
    <div class="art ${pkg.slot}" aria-hidden="true"></div>
    <h2>${escape(pkg.label)}</h2>
    <p>${descriptions[pkg.slot]}</p>
    <p class="price">${price.format(pkg.amount)} / ${pkg.days === 2 ? 'weekend' : 'seven days'}</p>
    <button type="button" data-invite-sign-in>Sign in to request</button>
  </article>`;
}).join('\n');

replace('<title>mFlip · Sponsor Portal</title>', '<title>mFlip · Sponsor Studio</title>');
replace('<body>', '<body data-access="invite-preview">');
replace('Sponsorships &nbsp; / &nbsp; Isolated QA', 'Sponsorships &nbsp; / &nbsp; Invitation only');
replace('<dialog id="login">', '<dialog id="login" aria-labelledby="login-heading">');
replace('<h2>Sponsor sign-in</h2>', '<h2 id="login-heading">Sponsor sign-in</h2>');
replace('<p>Use a synthetic account from the local Firebase emulator.</p>',
  '<p>Access is invitation-only. Sign-in is currently unavailable while invited accounts are being provisioned.</p>\n<fieldset disabled>');
replace('<label>QA email<input name="email" type="email" required autocomplete="off"></label>',
  '<label>Email<input name="email" type="email" required autocomplete="username"></label>');
replace('type="password" required autocomplete="off"', 'type="password" required autocomplete="current-password"');
replace('<button>Sign in</button></form></dialog>', '<button>Sign in</button></fieldset></form></dialog>');
replace('<section id="catalog" class="catalog" aria-label="Sponsorship packages"></section>',
  `<noscript><p class="hint">Sponsor access is invitation-only. Sign-in is currently unavailable.</p></noscript>
  <section id="catalog" class="catalog" aria-label="Sponsorship packages">${cards}</section>`);
replace('<form id="booking">', '<p class="hint">Invited advertisers will be able to request placements once sign-in is available.</p>\n<form id="booking"><fieldset disabled>');
replace('<select required name="slot" id="package"></select>',
  `<select required name="slot" id="package">${packages.map(pkg => `<option value="${pkg.slot}">${escape(pkg.label)}</option>`).join('')}</select>`);
replace('<button>Reserve dates</button>\n      </form>', '<button>Reserve dates</button>\n      </fieldset></form>');
replace('Check the status of an existing reservation.', 'Order lookup and checkout are currently unavailable.');
replace('<form id="status">', '<form id="status"><fieldset disabled>');
replace('<button>Check order</button>\n      </form>', '<button>Check order</button>\n      </fieldset></form>');
replace('  <p role="status" id="notice"', '  <p><a class="site-link" href="https://mflipgame.com/">Visit the official mFlip website</a></p>\n  <p role="status" id="notice"');

await mkdir(output, { recursive: true });
await writeFile(join(output, 'index.html'), html);
await Promise.all(Object.entries(files).map(([name, source]) =>
  copyFile(new URL(source, directory), join(output, name))));
