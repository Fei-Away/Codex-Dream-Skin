import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import vm from 'node:vm';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const workflow = fs.readFileSync(path.join(root, '.github/workflows/ci.yml'), 'utf8');
const job = (name) => {
  const match = workflow.match(new RegExp(`^  ${name}:\\n[\\s\\S]*?(?=^  [\\w-]+:|$(?![\\s\\S]))`, 'm'));
  assert.ok(match, `Missing CI job: ${name}`);
  return match[0];
};
const step = (source, name) => {
  const start = source.indexOf(`      - name: ${name}\n`);
  assert.notEqual(start, -1, `Missing CI step: ${name}`);
  const end = source.indexOf('\n      - ', start + 1);
  return source.slice(start, end === -1 ? undefined : end);
};
const staticJob = job('static-checks');
const classifierStep = step(staticJob, 'Decide whether installers are needed');
const classifier = classifierStep.match(/node <<'NODE'\n([\s\S]*?)^          NODE$/m)?.[1]
  .replace(/^          /gm, '');
assert.ok(classifier, 'Exercise the actual embedded installer classifier.');
const base = 'a'.repeat(40);

function classify({ event = 'pull_request', requested = '', sha = base, changes = [], absentBase = false, failDiff = false, failFetch = false } = {}) {
  let output = '';
  const calls = [];
  vm.runInNewContext(classifier, {
    require(name) {
      if (name === 'node:fs') return { appendFileSync(file, value) {
        assert.equal(file, 'job-output');
        output += value;
      } };
      assert.equal(name, 'node:child_process');
      return { execFileSync(command, args) {
        assert.equal(command, 'git');
        calls.push(args);
        if (args[0] === 'cat-file' && absentBase) throw new Error('Shallow checkout');
        if (args[0] === 'fetch' && failFetch) throw new Error('Unavailable base');
        if (args[0] === 'diff') {
          if (failDiff) throw new Error('Comparison failed');
          return changes.map(([status, file]) => `${status}\0${file}\0`).join('');
        }
        return '';
      } };
    },
    process: { env: { GITHUB_EVENT_NAME: event, REQUEST_INSTALLERS: requested, BASE_SHA: sha, GITHUB_OUTPUT: 'job-output' } },
    console: { log() {} },
  });
  assert.match(output, /^build_installers=(true|false)\n$/);
  return { build: output === 'build_installers=true\n', calls };
}

test('ordinary runtime, selector, documentation and test edits retain regressions without installers', () => {
  const changes = [
    ['M', 'runtime/renderer-inject.js'],
    ['M', 'tools/selectors.json'],
    ['M', 'macos/assets/dream-skin.css'],
    ['M', 'windows/scripts/injector.mjs'],
    ['M', 'macos/scripts/switch-theme-macos.sh'],
    ['M', 'macos/CHANGELOG.md'],
    ['M', 'windows/CHANGELOG.md'],
    ['A', 'macos/tests/new-contract.test.mjs'],
    ['A', 'docs/releases/v1.5.23.md'],
    ['M', 'README.zh-CN.md'],
  ];
  assert.equal(classify({ changes }).build, false);
  assert.equal(classify({ event: 'push', changes }).build, false);
});

test('every version declaration, packaging input and native app change builds both installers', () => {
  for (const file of [
    'macos/VERSION', 'windows/VERSION', 'macos/package.json',
    'macos/scripts/common-macos.sh', 'macos/scripts/injector.mjs', 'windows/scripts/injector.mjs',
  ]) {
    assert.equal(classify({ changes: [['M', 'macos/VERSION'], ['M', file]] }).build, true, file);
  }
  for (const file of [
    'windows/VERSION', 'macos/package.json', 'macos/scripts/common-macos.sh',
    'windows/scripts/common-windows.ps1', 'macos/scripts/build-dmg.sh',
    'macos/scripts/build-client-release.sh', 'macos/scripts/generate-app-icon.sh',
    'macos/scripts/prepare-standalone-docs.sh', 'macos/scripts/install-menubar-macos.sh',
    'windows/installer/node-runtime.json', 'windows/installer/setup-bootstrap.ps1',
    'tools/build-theme-manager.mjs', 'windows/theme-manager/App/Program.cs',
    'macos/menubar-app/Resources/Info.plist.template', 'macos/presets/preset-gothic-void-crusade/theme.json',
    '.github/workflows/ci.yml', 'future-shared-config.json',
  ]) {
    assert.equal(classify({ changes: [['M', file]] }).build, true, file);
  }
});

test('unknown paths and runtime file-set changes build conservatively, including unusual filenames', () => {
  for (const status of ['A', 'D', 'T']) {
    assert.equal(classify({ changes: [[status, 'runtime/new-module.mjs']] }).build, true);
    assert.equal(classify({ changes: [[status, 'windows/scripts/entry.ps1']] }).build, true);
  }
  assert.equal(classify({ changes: [['M', 'runtime/path with spaces\nand-newline.mjs']] }).build, false);
  assert.equal(classify({ changes: [['M', 'unknown\nmacos/tests/hidden.test.mjs']] }).build, true);
});

test('manual requests build both installers and a regression-only dispatch does not build them', () => {
  assert.equal(classify({ event: 'workflow_dispatch', requested: 'true' }).build, true);
  assert.equal(classify({ event: 'workflow_dispatch', requested: 'false' }).build, false);
  assert.equal(classify({ event: 'workflow_dispatch' }).build, false);
  assert.equal(classify({ event: 'future-event' }).build, true);
});

test('missing, initial-push, unreachable or invalid comparison bases never suppress installers', () => {
  for (const sha of ['', '0'.repeat(40), 'bad-ref', '--help']) {
    const result = classify({ sha });
    assert.equal(result.build, true);
    assert.equal(result.calls.length, 0, 'Invalid bases must not become git arguments.');
  }
  assert.equal(classify({ failDiff: true }).build, true);
  assert.equal(classify({ absentBase: true, failFetch: true }).build, true);
  const result = classify({ absentBase: true, changes: [['M', 'runtime/renderer-inject.js']] });
  assert.equal(result.build, false);
  assert.deepEqual(result.calls.map(args => [...args]), [
    ['cat-file', '-e', `${base}^{commit}`],
    ['fetch', '--no-tags', '--depth=1', 'origin', base],
    ['diff', '--name-status', '--no-renames', '-z', base, 'HEAD', '--'],
  ]);
});

test('classifier executes against real git history, including a deleted runtime file', () => {
  const fixture = fs.mkdtempSync(path.join(os.tmpdir(), 'dreamskin-ci-workflow-'));
  const git = (...args) => execFileSync('git', args, { cwd: fixture, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
  try {
    git('init', '-q');
    git('config', 'user.name', 'Workflow test');
    git('config', 'user.email', 'workflow-test@example.invalid');
    fs.mkdirSync(path.join(fixture, 'runtime'));
    const runtime = path.join(fixture, 'runtime', 'fixture with spaces\nand-newline.js');
    fs.writeFileSync(runtime, 'before');
    git('add', '.');
    git('commit', '-qm', 'Add runtime fixture');
    const baseSha = git('rev-parse', 'HEAD').trim();
    const output = path.join(fixture, 'output');
    const runClassifier = () => {
      fs.writeFileSync(output, '');
      execFileSync(process.execPath, ['-e', classifier], {
        cwd: fixture,
        env: { ...process.env, GITHUB_EVENT_NAME: 'pull_request', BASE_SHA: baseSha, GITHUB_OUTPUT: output },
        stdio: ['ignore', 'pipe', 'pipe'],
      });
      return fs.readFileSync(output, 'utf8');
    };
    fs.writeFileSync(runtime, 'after');
    git('add', '.');
    git('commit', '-qm', 'Modify runtime fixture');
    assert.equal(runClassifier(), 'build_installers=false\n');
    fs.unlinkSync(runtime);
    git('add', '-u');
    git('commit', '-qm', 'Delete runtime fixture');
    assert.equal(runClassifier(), 'build_installers=true\n');
  } finally {
    fs.rmSync(fixture, { recursive: true, force: true });
  }
});

const windowsJob = job('windows-tests');
const macosJob = job('macos-tests');
const condition = source => source.match(/^        if: (.+)$/m)?.[1];
const evaluate = (expression, build, executable) => vm.runInNewContext(expression.replaceAll('needs.static-checks', 'needs.static_checks'), {
  needs: { static_checks: { outputs: { build_installers: build } } },
  matrix: { executable },
});

test('build and artifact conditions agree for both shells and fail closed when outputs are absent', () => {
  const windowsConditions = ['Install pinned Inno Setup', 'Compile Windows Setup.exe', 'Upload Setup.exe artifact']
    .map(name => condition(step(windowsJob, name)));
  const macosConditions = ['Compile and verify the universal DMG', 'Upload DMG artifact']
    .map(name => condition(step(macosJob, name)));
  assert.equal(new Set(windowsConditions).size, 1);
  assert.equal(new Set(macosConditions).size, 1);
  assert.equal(windowsConditions[0], "needs.static-checks.outputs.build_installers == 'true' && matrix.executable == 'powershell.exe'");
  assert.equal(macosConditions[0], "needs.static-checks.outputs.build_installers == 'true'");
  for (const build of ['true', 'false', '']) {
    for (const executable of ['powershell.exe', 'pwsh.exe']) {
      for (const expression of windowsConditions) assert.equal(evaluate(expression, build, executable), build === 'true' && executable === 'powershell.exe');
      for (const expression of macosConditions) assert.equal(evaluate(expression, build, executable), build === 'true');
    }
  }
  for (const [source, name] of [[windowsJob, 'Upload Setup.exe artifact'], [macosJob, 'Upload DMG artifact']]) {
    assert.match(step(source, name), /if-no-files-found: error/);
    assert.match(step(source, name), /retention-days: 7/);
  }
});

test('all PR bases retain Linux, macOS and full PowerShell 5.1/7 regressions', () => {
  assert.match(workflow, /^  pull_request:\s*\n  workflow_dispatch:/m);
  assert.match(workflow, /build_installers:\n        description: [^\n]+\n        type: boolean\n        default: false/);
  assert.match(classifierStep, /BASE_SHA: \$\{\{ github\.event\.pull_request\.base\.sha \|\| github\.event\.before \}\}/);
  assert.match(staticJob, /build_installers: \$\{\{ steps\.packages\.outputs\.build_installers \}\}/);
  assert.match(workflow, /^  cancel-in-progress: true$/m);
  assert.match(windowsJob, /needs: static-checks/);
  assert.match(macosJob, /needs: static-checks/);
  assert.deepEqual([...windowsJob.matchAll(/^            executable: (.+)$/gm)].map(match => match[1]), ['powershell.exe', 'pwsh.exe']);
  for (const source of [staticJob, windowsJob, macosJob]) assert.doesNotMatch(source, /^    if:/m);
  for (const [source, name] of [
    [staticJob, 'Run portable Node.js regressions'],
    [windowsJob, 'Run Windows regression suite'],
    [windowsJob, 'Run Windows installer static checks'],
    [macosJob, 'Run macOS regressions without installed-app checks'],
    [macosJob, 'Build and test the native menu bar app'],
  ]) assert.equal(condition(step(source, name)), undefined, `${name} must not depend on packaging.`);
  assert.match(step(windowsJob, 'Run Windows regression suite'), /run: \$\{\{ matrix\.executable \}\} -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File \.\\windows\\tests\\run-tests\.ps1/);
});

test('Windows shells retain independent native checks and builds without an artifact prerequisite', () => {
  for (const command of [
    'dotnet run --configuration Release --project windows/theme-manager/Tests/DreamSkin.ThemeManager.Tests.csproj',
    'dotnet run --configuration Release --project windows/theme-manager/NativeTests/DreamSkin.ThemeManager.NativeTests.csproj',
    'node tools/build-theme-manager.mjs',
  ]) {
    assert.equal(workflow.split(command).length - 1, 1, command);
    assert.ok(windowsJob.includes(command));
  }
  assert.doesNotMatch(workflow, /^  windows-native:/m);
  assert.doesNotMatch(windowsJob, /download-artifact|windows-native-theme-manager/);
  for (const name of ['Test native theme management', 'Test Windows mutex and Recycle Bin integration', 'Build native theme manager']) {
    assert.equal(condition(step(windowsJob, name)), undefined);
  }
  assert.ok(windowsJob.indexOf('Build native theme manager') < windowsJob.indexOf('Run Windows regression suite'));
  for (const match of workflow.matchAll(/uses: ([^\n]+)/g)) assert.match(match[1], /^[\w/-]+@[a-f0-9]{40}(?:\s|$)/);
});
