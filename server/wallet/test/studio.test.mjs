import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { catalog } from '../sponsors.mjs';

test('published studio includes a real preview and a wizard entry for every catalog placement', async t => {
  const output = await mkdtemp(join(tmpdir(), 'mflip-studio-'));
  t.after(() => rm(output, { recursive: true, force: true }));
  const build = fileURLToPath(new URL('../../../sponsor-portal/build-studio.mjs', import.meta.url));
  execFileSync(process.execPath, [build, output]);
  const landing = await readFile(join(output, 'index.html'), 'utf8');
  const dashboard = await readFile(join(output, 'dashboard/index.html'), 'utf8');
  const prices = new Intl.NumberFormat('en-NG', {
    style: 'currency', currency: 'NGN', maximumFractionDigits: 0,
  });
  for (const offer of catalog()) {
    assert.ok(landing.includes(`href="dashboard/?placement=${offer.slot}"`));
    assert.ok(landing.includes(`${prices.format(offer.amount)} / ${offer.days === 2 ? 'weekend' : 'seven days'}`));
    assert.ok(dashboard.includes(`<option value="${offer.slot}">${offer.label}</option>`));
    assert.ok(landing.includes(`src="preview-${offer.slot}.webp"`));
    const image = await readFile(join(output, `preview-${offer.slot}.webp`));
    assert.equal(image.toString('ascii', 8, 12), 'WEBP');
  }
  assert.match(landing, /fictional sample brand/i);
});
