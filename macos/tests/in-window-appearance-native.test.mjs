import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import { fileURLToPath } from "node:url";

const execute = promisify(execFile);
const root = fileURLToPath(new URL("../", import.meta.url));

test("native subprocess transport validates frames, saves only through its callback, and redacts failures", {
  skip: process.platform !== "darwin", timeout: 120000,
}, async (context) => {
  const directory = await fs.mkdtemp(path.join(os.tmpdir(), "dreamskin-in-window-"));
  try {
    const core = path.join(root, "menubar-app", "Sources", "DreamSkinCore");
    const coreFiles = (await fs.readdir(core)).filter((name) => name.endsWith(".swift")).map((name) => path.join(core, name));
    const sdk = (await execute("/usr/bin/xcrun", ["--show-sdk-path"])).stdout.trim();
    await execute("/usr/bin/swiftc", ["-sdk", sdk, "-emit-library", "-emit-module", "-module-name", "DreamSkinCore",
      "-emit-module-path", path.join(directory, "DreamSkinCore.swiftmodule"),
      "-o", path.join(directory, "libDreamSkinCore.dylib"), ...coreFiles], { timeout: 60000 });
    const executable = path.join(directory, "native-fixture");
    await execute("/usr/bin/swiftc", ["-sdk", sdk, "-parse-as-library", "-I", directory, "-L", directory,
      "-lDreamSkinCore", "-Xlinker", "-rpath", "-Xlinker", directory, "-o", executable,
      path.join(root, "menubar-app", "Sources", "CodexDreamSkinMenuBar", "InWindowAppearanceSession.swift"),
      path.join(root, "menubar-app", "Sources", "CodexDreamSkinMenuBar", "AppearanceSettings.swift"),
      path.join(root, "menubar-app", "Sources", "CodexDreamSkinMenuBar", "NativeAppearanceWorkspaceSession.swift"),
      path.join(root, "tests", "in-window-appearance-fixture.swift")], { timeout: 60000 });
    const cases = [
      ["success", 1, 22, false], ["reject", 2, 33, false], ["reset", 1, null, false], ["cancel", 0, 11, false],
      ["malformed", 0, 11, true], ["oversize", 0, 11, true], ["unknown-entry", 0, 11, true],
      ["unknown-nested", 0, 11, true], ["null-entry", 0, 11, true], ["boolean-number", 0, 11, true],
      ["extra-envelope", 0, 11, true], ["save-before-ready", 0, 11, true], ["duplicate-ready", 0, 11, true],
      ["unknown-message", 0, 11, true], ["eof", 0, 11, true], ["private-error", 0, 11, true],
    ];
    for (const [mode, expected, failed] of [["workspace-async", 49, false], ["workspace-async-disconnect", 11, true], ["workspace-async-cancel", 11, true], ["native-main-queue-save", 42, false], ["workspace-transitions", 49, false], ["workspace-retry", 66, true], ["workspace-offline", 42, false], ["workspace-save", 48, false], ["workspace-cancel", 11, false], ["workspace-conflict", 66, true], ["workspace-disconnect", 11, true], ["native-save", 42, false], ["native-cancel", 11, false],
      ["native-conflict", 66, true], ["native-modal-save", 42, false], ["native-modal-cancel", 11, false],
      ["native-modal-conflict", 66, true], ["native-disconnect", 11, true], ["native-bad-ack", 11, true]]) {
      const child = path.join(directory, `${mode}.mjs`);
      const script = path.join(directory, `${mode}.sh`);
      await fs.writeFile(child, `
import readline from 'node:readline';
import assert from 'node:assert/strict';
const mode = ${JSON.stringify(mode)};
const lines = readline.createInterface({input:process.stdin});
const send = value => process.stdout.write(JSON.stringify(value)+'\\n');
let initial = true;
let id;
lines.on('line', line => {
  const value = JSON.parse(line);
  if (initial) { initial=false; assert.equal(value.controlMode,'native'); if (mode.startsWith('workspace-async')) setTimeout(()=>send({kind:'ready'}),200); else send({kind:'ready'}); return; }
  if (value.kind==='preview') {
    if (mode==='native-disconnect' || mode==='workspace-disconnect' || mode==='workspace-async-disconnect') process.exit(1);
    if (mode==='workspace-async') { assert.equal(value.entry.transparency,49); setTimeout(()=>send({kind:'control-result',id:value.id,saved:true}),150); }
    else send({kind:'control-result',id: mode==='native-bad-ack' ? value.id+1 : value.id,saved:true});
  } else if (value.kind==='save') { id=value.id; send({kind:'save',entry:value.entry}); }
  else if (value.kind==='save-result') {
    send({kind:'control-result',id,saved:value.saved});
    if (value.saved) { send({kind:'finishing'}); send({kind:'finished'}); process.exit(0); }
  } else throw Error('unexpected');
});
lines.on('close',()=>process.exit(0));
`);
      const quote = value => "'" + value.replaceAll("'", "'\\''") + "'";
      await fs.writeFile(script, `#!/bin/bash\nexec ${quote(process.execPath)} ${quote(child)}\n`);
      if (mode === "workspace-retry") await fs.writeFile(script + ".first", "#!/bin/bash\nexit 1\n");
      const result = JSON.parse((await execute(executable, [script, mode, path.join(directory, `${mode}.json`)], { timeout: 10000 })).stdout);
      assert.equal(result.transparency, expected, mode);
      assert.equal(result.failed, failed, mode);
      assert.equal(result.unchanged, expected === 11, mode);
      if (!mode.startsWith("workspace-")) assert.equal(result.saves, ["native-save", "native-conflict", "native-modal-save", "native-modal-conflict", "native-main-queue-save"].includes(mode) ? 1 : 0, mode);
    }
    for (const [mode, saves, transparency, failure] of cases) {
      await context.test(mode, async () => {
        const child = path.join(directory, `${mode}.mjs`);
        const script = path.join(directory, `${mode}.sh`);
        const preferences = path.join(directory, `${mode}.json`);
        await fs.writeFile(child, `
import assert from 'node:assert/strict';
import readline from 'node:readline';
const mode = ${JSON.stringify(mode)};
const lines = readline.createInterface({ input: process.stdin });
const send = value => process.stdout.write(JSON.stringify(value) + '\\n');
let initial = true;
let saves = 0;
lines.on('line', line => {
  const message = JSON.parse(line);
  if (!initial) {
    assert.equal(message.kind, 'save-result');
    assert.equal(typeof message.saved, 'boolean');
    assert.ok(!JSON.stringify(message).includes('/private/secret'));
    saves += 1;
    if (mode === 'reject' && saves === 1) {
      assert.equal(message.saved, false);
      send({kind:'save',entry:{transparency:33}});
      return;
    }
    assert.equal(message.saved, true);
    send({kind:'finishing'});
    send({kind:'finished'});
    process.exit(0);
  }
  initial = false;
  assert.deepEqual(message, {themeID:'fixture',entry:{},language:'en'});
  process.stderr.write('/private/secret/diagnostics\\n'.repeat(10000));
  if (mode === 'eof') { process.exit(1); }
  if (mode === 'malformed') { process.stdout.write('{bad}\\n'); return; }
  if (mode === 'oversize') { process.stdout.write('x'.repeat(16385)); return; }
  if (mode === 'save-before-ready') { send({kind:'save',entry:{transparency:22}}); return; }
  if (mode === 'private-error') { send({kind:'error',message:'/private/secret/preferences.json'}); process.exit(1); }
  send({kind:'ready'});
  if (mode === 'cancel') return;
  if (mode === 'duplicate-ready') { send({kind:'ready'}); return; }
  if (mode === 'unknown-message') { send({kind:'write-file',path:'/private/secret'}); return; }
  if (mode === 'unknown-entry') { send({kind:'save',entry:{transparency:22,path:'/private/secret'}}); return; }
  if (mode === 'unknown-nested') { send({kind:'save',entry:{surfaceTransparency:{sidebar:20,unknown:1}}}); return; }
  if (mode === 'null-entry') { send({kind:'save',entry:{transparency:null}}); return; }
  if (mode === 'boolean-number') { send({kind:'save',entry:{transparency:true}}); return; }
  if (mode === 'extra-envelope') { send({kind:'save',entry:{transparency:22},path:'/private/secret'}); return; }
  send({kind:'save',entry:mode === 'reset' ? {} : {transparency:22}});
});
lines.on('close', () => process.exit(0));
`);
        const quote = (value) => "'" + value.replaceAll("'", "'\\''") + "'";
        await fs.writeFile(script, `#!/bin/bash\nexec ${quote(process.execPath)} ${quote(child)}\n`);
        const result = await execute(executable, [script, mode, preferences], { timeout: 10000 });
        const parsed = JSON.parse(result.stdout);
        assert.equal(parsed.saves, saves);
        assert.equal(parsed.completions, 1);
        assert.equal(parsed.transparency, transparency);
        assert.equal(parsed.error !== null, failure);
        assert.equal(parsed.unchanged, saves === 0);
        assert.ok(!result.stdout.includes("/private/secret"));
        assert.equal(result.stderr, "");
      });
    }
  } finally {
    await fs.rm(directory, { recursive: true, force: true });
  }
});
