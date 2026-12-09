import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import test from "node:test";

const scripts = fileURLToPath(new URL("../scripts/", import.meta.url));
const quote = (value) => `'${value.replaceAll("'", "'\\''")}'`;

async function appStatus(context, { commands, savedExecutable = "" }) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), "dreamskin-app-status-"));
  context.after(() => fs.rm(root, { recursive: true, force: true }));
  const fixtureHome = path.join(root, "home");
  const stateRoot = path.join(fixtureHome, "Library/Application Support/CodexDreamSkinStudio");
  await fs.mkdir(stateRoot, { recursive: true });
  await fs.writeFile(path.join(stateRoot, "state.json"), JSON.stringify({
    schemaVersion: 4, session: "off", codexExe: savedExecutable,
  }, null, 2));
  await fs.copyFile(path.join(scripts, "localization-macos.sh"), path.join(root, "localization-macos.sh"));
  const stub = path.join(root, "processes");
  await fs.writeFile(stub, `#!/bin/bash
printf '%s\\n' "$*" >> "$FIXTURE_CALLS"
case "$1" in
  pgrep) exit 1 ;;
  ps) /bin/cat "$FIXTURE_COMMANDS" ;;
  *) exit 99 ;;
esac
`, { mode: 0o700 });
  const source = (await fs.readFile(path.join(scripts, "status-dream-skin-macos.sh"), "utf8"))
    .replaceAll("/usr/bin/pgrep", `${quote(stub)} pgrep`)
    .replaceAll("/bin/ps", `${quote(stub)} ps`);
  const statusPath = path.join(root, "status-dream-skin-macos.sh");
  await fs.writeFile(statusPath, source);
  const commandPath = path.join(root, "commands");
  const callsPath = path.join(root, "calls");
  const commandLines = typeof commands === "function" ? commands(fixtureHome) : commands;
  await fs.writeFile(commandPath, commandLines.join("\n") + "\n");
  await fs.writeFile(callsPath, "");
  const result = spawnSync("/bin/bash", [statusPath, "--json"], {
    env: { ...process.env, HOME: fixtureHome, DREAMSKIN_LANG: "en",
      FIXTURE_COMMANDS: commandPath, FIXTURE_CALLS: callsPath },
    encoding: "utf8", timeout: 5000,
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
  return { value: JSON.parse(result.stdout), calls: await fs.readFile(callsPath, "utf8") };
}

for (const executable of [
  "/Applications/ChatGPT.app/Contents/MacOS/ChatGPT",
  "/Applications/Codex.app/Contents/MacOS/Codex",
  "/custom/应用程序/ChatGPT.app/Contents/MacOS/ChatGPT",
]) {
  test(`status recognizes the full executable despite an unmatched process name: ${executable}`, async (context) => {
    const result = await appStatus(context, {
      commands: [`${executable} --remote-debugging-port=9341`],
      savedExecutable: executable.startsWith("/custom/") ? executable : "",
    });
    assert.equal(result.value.codexRunning, true);
    assert.equal(result.value.injectorAlive, false);
    assert.equal(result.value.session, "off");
    assert.equal(result.calls.trim(), "ps -axo command=");
  });
}

test("status ignores helpers, filename suffixes and a main path mentioned in another process", async (context) => {
  const executable = "/custom/应用程序/ChatGPT.app/Contents/MacOS/ChatGPT";
  const result = await appStatus(context, {
    savedExecutable: executable,
    commands: [
      `${executable}.helper --type=renderer`, `${executable}-other`,
      `/usr/bin/printf ${executable}`,
      "/Applications/ChatGPT.app/Contents/Frameworks/ChatGPT Helper.app/Contents/MacOS/ChatGPT Helper",
    ],
  });
  assert.equal(result.value.codexRunning, false);
  assert.equal(result.calls.trim(), "ps -axo command=");
});

for (const app of ["ChatGPT", "Codex"]) {
  test(`status recognizes a user Applications ${app} installation without a saved executable`, async (context) => {
    const result = await appStatus(context, {
      commands: (fixtureHome) => [`${fixtureHome}/Applications/${app}.app/Contents/MacOS/${app}`],
    });
    assert.equal(result.value.codexRunning, true);
    assert.equal(result.value.injectorAlive, false);
  });
}

test("status reports no running app for an empty process table", async (context) => {
  const result = await appStatus(context, { commands: [] });
  assert.equal(result.value.codexRunning, false);
});
