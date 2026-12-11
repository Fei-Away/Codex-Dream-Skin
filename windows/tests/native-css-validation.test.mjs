import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const script = fileURLToPath(new URL('../scripts/validate-native-css.mjs', import.meta.url));
const validate = (input) => spawnSync(process.execPath, [script], { input, encoding: 'utf8' });
test('native source validation uses the shared policy for all 19 parts and three states', () => {
  const parts = ['root', 'nav-rail', 'sidebar', 'sidebar-item', 'header', 'main', 'home', 'home-hero', 'project-list', 'thread', 'message', 'code-block', 'tool-card', 'composer', 'composer-context', 'composer-toolbar', 'button', 'popover', 'dialog'];
  const css = parts.flatMap(part => ['', ':hover', ':focus-visible'].map(state => `[data-ds-part="${part}"]${state} { opacity: .65; backdrop-filter: blur(30px); border-radius: 28px; border-width: 4px; font-size: 20px; }`)).join('\n');
  const result = validate(css);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(JSON.parse(result.stdout), { valid: true });
});
test('native source validation refuses empty, excessive, malformed and unsafe CSS', () => {
  for (const css of ['', ' '.repeat(256 * 1024 + 1), Buffer.from([255]), 'body { color: red; }',
    '[data-ds-part="root"] { background-image: url(https://example.com); }',
    '[data-ds-part="root"] { opacity: .64; }', '[data-ds-part="root"] { border-radius: 29px; }',
    '[data-ds-part="root"] { font-size: 11px; }']) {
    const result = validate(css);
    assert.notEqual(result.status, 0);
    assert.equal(result.stdout, '');
    assert.ok(result.stderr.length > 0 && result.stderr.length <= 240);
  }
});
