import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, readdirSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const macos = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
test('legacy active-only theme can enter library without changing current theme or settings', { skip: process.platform !== 'darwin' }, () => {
  const temporary = mkdtempSync(path.join(os.tmpdir(), 'dreamskin-legacy-check-'));
  try {
    const sdk = execFileSync('xcrun', ['--show-sdk-path'], { encoding: 'utf8' }).trim();
    const core = path.join(macos, 'menubar-app/Sources/DreamSkinCore');
    execFileSync('swiftc', ['-sdk', sdk, '-parse-as-library', '-emit-module', '-emit-library', '-static', '-module-name', 'DreamSkinCore',
      ...readdirSync(core).filter(x => x.endsWith('.swift')).map(x => path.join(core, x)),
      '-emit-module-path', path.join(temporary, 'DreamSkinCore.swiftmodule'), '-o', path.join(temporary, 'libDreamSkinCore.a')], { timeout: 90000 });
    const executable = path.join(temporary, 'checks');
    execFileSync('swiftc', ['-sdk', sdk, '-parse-as-library', '-I', temporary, '-L', temporary, '-lDreamSkinCore',
      path.join(macos, 'tests/legacy-theme-recovery.test.swift'), '-o', executable], { timeout: 90000 });
    const output = execFileSync(executable, [path.join(macos, 'presets/preset-gothic-void-crusade/background.jpg')], { encoding: 'utf8', timeout: 15000 });
    assert.match(output, /PASS: legacy recovery/);
  } finally { rmSync(temporary, { recursive: true, force: true }); }
});
