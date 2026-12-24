import { mkdir, readFile, writeFile, copyFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { catalog, sponsorCategories } from '../server/wallet/sponsors.mjs';

if (!process.argv[2]) throw new Error('Provide a private output directory');
const output = resolve(process.argv[2]);
const root = new URL('./', import.meta.url);
const assets = {
  'portal.css': 'portal.css',
  'studio.css': 'studio.css',
  'studio.js': 'studio.js',
  'crypt.jpg': '../playable/src/crypt.jpg',
  'vault.jpg': '../web/challenge.jpg',
};
const descriptions = {
  mystery: 'A subtle brand emblem on closed vault lids.',
  theme: 'A branded backdrop for the Saga Map.',
  tournament: 'A sponsor banner at a verified tournament.',
};
const escape = value => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const money = new Intl.NumberFormat('en-NG', { style: 'currency', currency: 'NGN', maximumFractionDigits: 0 });
const packages = catalog();
for (const image of ['hero', ...packages.map(row => row.slot)]) {
  assets[`preview-${image}.webp`] = `artwork/${image}.webp`;
}
const cards = packages.map(row => {
  if (!Object.hasOwn(descriptions, row.slot)) throw new Error('Unknown sponsor placement');
  return `<article class="package"><figure class="placement-scene"><img src="preview-${row.slot}.webp" alt="${escape(row.label)} with fictional Jade House branding" loading="lazy"><figcaption>Illustrative placement</figcaption></figure>
    <h3>${escape(row.label)}</h3><p>${descriptions[row.slot]}</p>
    <p class="price">${money.format(row.amount)} / ${row.days === 2 ? 'weekend' : 'seven days'}</p>
    <a class="choose-placement" href="dashboard/?placement=${row.slot}" aria-label="Choose Placement: ${escape(row.label)}">Choose Placement <span aria-hidden="true">→</span></a></article>`;
}).join('\n');
const options = packages.map(row => `<option value="${row.slot}">${escape(row.label)}</option>`).join('');
const categories = sponsorCategories.map(value =>
  `<option value="${value}">${value[0].toUpperCase() + value.slice(1)}</option>`).join('');

await mkdir(join(output, 'dashboard'), { recursive: true });
const landing = await readFile(new URL('public.html', root), 'utf8');
const dashboard = await readFile(new URL('dashboard.html', root), 'utf8');
await Promise.all([
  writeFile(join(output, 'index.html'), landing.replace('__SPONSOR_CARDS__', () => cards)),
  writeFile(join(output, 'dashboard/index.html'), dashboard
    .replace('__SPONSOR_OPTIONS__', () => options).replace('__SPONSOR_CATEGORIES__', () => categories)),
  ...Object.entries(assets).map(([name, source]) => copyFile(new URL(source, root), join(output, name))),
]);
