import assert from 'node:assert/strict';
import test from 'node:test';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { fixtureFor, validateFixture, renderFixture, scenarios } from './visual-fixtures.mjs';
import { comparePixels, validateBaseline, parseArgs, run } from './visual-regression.mjs';

test('reviewed synthetic fixtures cover both appearances, all routes and four widths', () => {
  assert.equal(scenarios.length, 12);
  assert.deepEqual([...new Set(scenarios.map(s => s.width))].sort((a,b) => a-b), [320,768,1280,1920]);
  for (const route of ['home','thread','settings']) {
    for (const shell of ['light','dark']) assert.ok(scenarios.some(s => s.route === route && s.shell === shell));
  }
  for (const scenario of scenarios) {
    assert.ok(scenario.readinessCase);
    assert.equal(scenario.scopeLevel,scenario.route === 'settings' ? 'L0' : 'L1');
    const fixture = fixtureFor(scenario);
    assert.equal(validateFixture(fixture), undefined);
    assert.equal(renderFixture(fixture), renderFixture(fixture));
  }
});

test('privacy gate rejects unknown text/keys/attributes before HTML generation', () => {
  for (const mutate of [
    f => { f.tree.children[0].text = 'PRIVATE_CANARY_282'; },
    f => { f.tree.children[0].text = 'x'.repeat(200); },
    f => { f.tree.children[0].attrs.title = 'PRIVATE_CANARY_282'; },
    f => { f.tree.children[0].attrs['data-secret'] = 'PRIVATE_CANARY_282'; },
    f => { f.tree.children[0].attrs.class = 'PRIVATE_CANARY_282'; },
    f => { f.tree.children[0].tag = 'script'; },
    f => { f.url = 'https://private.example'; },
  ]) {
    const fixture = fixtureFor(scenarios[0]); mutate(fixture);
    assert.throws(() => renderFixture(fixture), /Synthetic fixture rejected/);
  }
});

test('pixel threshold counts pixels rather than channels and includes alpha', () => {
  const a = Buffer.alloc(400, 100), b = Buffer.from(a);
  assert.equal(comparePixels(a,b).pass, true);
  b[0] += 16;
  assert.equal(comparePixels(a,b).changedPixels, 0);
  b[0] += 1;
  assert.equal(comparePixels(a,b).changedPixels, 1);
  assert.equal(comparePixels(a,b).pass, false);
  b.set(a); b[3] = 0;
  assert.equal(comparePixels(a,b).changedPixels, 1);
  assert.throws(() => comparePixels(a, Buffer.alloc(4)), /dimensions/);
  const large = Buffer.alloc(4000), boundary = Buffer.from(large);
  boundary[0] = 17; assert.equal(comparePixels(large,boundary).pass,true);
  boundary[4] = 17; assert.equal(comparePixels(large,boundary).pass,false);
});

test('baseline update requires a review reason and a new candidate directory', () => {
  assert.throws(() => parseArgs(['--update']), /reason/);
  assert.throws(() => parseArgs(['--update','--reason','reviewed']), /candidate/);
  assert.throws(() => parseArgs(['--url','http://localhost']), /Unknown/);
  assert.equal(parseArgs([]).update, false);
});

test('baseline identity rejects environment drift and incomplete matrices', () => {
  const current = { schema: 1, environment: { browser: 'Chrome/test', platform: 'darwin', arch: 'arm64' }, cases: { a: { width: 1, height: 1 } } };
  assert.doesNotThrow(() => validateBaseline(current, structuredClone(current)));
  for (const mutate of [m => {m.environment.browser = 'Chrome/other';}, m => {delete m.cases.a;}, m => {m.cases.a.width = 2;}]) {
    const bad = structuredClone(current); mutate(bad);
    assert.throws(() => validateBaseline(current,bad), /Baseline/);
  }
});

if (process.env.DREAM_SKIN_VISUAL_BROWSER_TESTS === '1') test('isolated browser detects visual failures and actual screenshot changes', async () => {
  const { browserPath, launchBrowser, page, payloadFor, screenshot, diffImages } = await import('./visual-regression.mjs');
  const browser = await launchBrowser(await browserPath(process.env.DREAM_SKIN_TEST_BROWSER));
  try {
    const scenario = scenarios.find(s => s.id === 'thread-dark-768');
    const html = renderFixture(fixtureFor(scenario));
    const { payload } = await payloadFor('macos',scenario);
    const capture = async extra => {
      const target = await page(browser);
      try { return await screenshot(target.send,'macos',scenario,html,payload + '\n;' + extra); }
      finally { await target.close(); }
    };
    const original = await capture('');
    const repeat = await capture('');
    const changed = await capture("document.body.style.filter='invert(1)'");
    const target = await page(browser);
    try {
      assert.equal((await diffImages(target.send,original.bytes,repeat.bytes)).changedPixels,0);
      const diff = await diffImages(target.send,original.bytes,changed.bytes);
      assert.equal(diff.pass,false); assert.ok(diff.diff); assert.ok(diff.ratio > 0.1);
    } finally { await target.close(); }
    for (const mutation of [
      "document.querySelector('[data-ds-part=composer]').style.display='none'",
      "document.querySelector('[data-ds-part=composer]').style.transform='translateX(5000px)'",
      "document.body.style.width='3000px'",
      "document.querySelector('main').style.visibility='hidden'",
    ]) await assert.rejects(capture(mutation), /Synthetic render invariant failed/);
  } finally { await browser.close(); }
});


test('update cannot overwrite an existing candidate or write into reviewed baseline', async () => {
  const directory = await fs.mkdtemp(path.join(os.tmpdir(),'synthetic-baseline-'));
  try {
    await fs.writeFile(path.join(directory,'marker'),'keep');
    const options = parseArgs(['--update','--candidate',directory,'--reason','Intentional synthetic test']);
    await assert.rejects(run(options), {code:'EEXIST'});
    assert.equal(await fs.readFile(path.join(directory,'marker'),'utf8'),'keep');
    await assert.rejects(run({...parseArgs([]),out:directory,baseline:directory}), /separate/);
  } finally { await fs.rm(directory,{recursive:true,force:true}); }
});
