import assert from "node:assert/strict";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import os from "node:os";
import { execFileSync, spawnSync } from "node:child_process";

const here = path.dirname(fileURLToPath(import.meta.url));
const workflowPath = path.resolve(here, "../../.github/workflows/release.yml");
const workflow = await fs.readFile(workflowPath, "utf8");

assert.match(
  workflow,
  /^\s+ref: \$\{\{ github\.sha \}\}\s*$/m,
  "The release guard must check out the immutable event commit.",
);
assert.doesNotMatch(
  workflow,
  /^\s+ref: main\s*$/m,
  "The release guard must not check out moving main.",
);
assert.match(
  workflow,
  /^\s+event_sha="\$\(git rev-parse HEAD\)"\s*$/m,
  "The release candidate must derive from the checked-out event commit.",
);
assert.match(workflow, /^\s+release_sha="\$event_sha"\s*$/m);
assert.doesNotMatch(
  workflow,
  /main_sha="\$\(git rev-parse origin\/main\)"/,
  "The release candidate must not be rebound to a later origin/main tip.",
);

assert.match(workflow, /cat "docs\/releases\/v\$\{VERSION\}-en\.md" > release-notes\.md/,
  "The full version-specific English notes must lead the public release notes.");

const generateNotes = workflow.split("      - name: Generate checksums and release notes\n")[1]
  .split("        run: |\n")[1].split("\n      - name:")[0]
  .replace(/^ {10}/gm, "");
const notesFixture = await fs.mkdtemp(path.join(os.tmpdir(), "dreamskin-release-notes-"));
try {
  const version = "9.8.7";
  const releaseSha = "0123456789abcdef0123456789abcdef01234567";
  const baseUrl = "https://github.com/Fei-Away/Codex-Dream-Skin";
  const chinesePath = path.join(notesFixture, `docs/releases/v${version}.md`);
  const englishPath = path.join(notesFixture, `docs/releases/v${version}-en.md`);
  const englishNotes = `# Release v${version}\n\n**English** · [中文](${baseUrl}/blob/v${version}/docs/releases/v${version}.md)\n\nEnglish changes and contributor credits.\n`;
  const chineseNotes = `# Release v${version}\n\n**中文** · [English](${baseUrl}/blob/v${version}/docs/releases/v${version}-en.md)\n\n中文更新与贡献者致谢。\n`;
  await fs.mkdir(path.dirname(chinesePath), { recursive: true });
  await fs.mkdir(path.join(notesFixture, "dist"));
  await fs.writeFile(chinesePath, chineseNotes);
  await fs.writeFile(englishPath, englishNotes);
  for (const name of [`CodexDreamSkin-v${version}.dmg`, `CodexDreamSkin-Setup-v${version}.exe`]) {
    await fs.writeFile(path.join(notesFixture, "dist", name), "Fixture artifact.\n");
  }
  const runGenerateNotes = () => spawnSync("bash", ["-c", generateNotes], {
    cwd: notesFixture,
    encoding: "utf8",
    env: { ...process.env, VERSION: version, RELEASE_SHA: releaseSha },
  });
  const generated = runGenerateNotes();
  assert.equal(generated.status, 0, generated.stderr);
  const notes = await fs.readFile(path.join(notesFixture, "release-notes.md"), "utf8");
  assert.ok(notes.startsWith(englishNotes), "The entire English document, including the Chinese translation link, must be preserved.");
  assert.ok(!notes.includes("中文更新与贡献者致谢。"), "The Chinese document must remain separately linked.");
  assert.ok(notes.includes("## Downloads and installation"));
  assert.ok(notes.includes("| Platform | Package | Guide |"));
  assert.ok(notes.includes("Packages are currently unsigned;"),
    "The installation warning must use English.");
  assert.ok(!notes.includes("安装包目前未签名"),
    "Chinese installation text belongs in the linked translation.");
  for (const name of [`CodexDreamSkin-v${version}.dmg`, `CodexDreamSkin-Setup-v${version}.exe`, "SHA256SUMS.txt"]) {
    assert.ok(notes.includes(`${baseUrl}/releases/download/v${version}/${name}`), `${name} must link to the release version.`);
  }
  for (const platform of ["macos", "windows"]) {
    assert.ok(notes.includes(`${baseUrl}/blob/v${version}/docs/install-${platform}.md`));
  }
  assert.ok(notes.includes(`${baseUrl}/commit/${releaseSha}`));
  for (const filename of [chinesePath, englishPath]) {
    const content = await fs.readFile(filename);
    await fs.writeFile(filename, "");
    assert.notEqual(runGenerateNotes().status, 0, "An empty document in either language must block publication.");
    await fs.rm(filename);
    assert.notEqual(runGenerateNotes().status, 0, "A missing document in either language must block publication.");
    await fs.writeFile(filename, content);
  }
} finally {
  await fs.rm(notesFixture, { recursive: true, force: true });
}

const guard = workflow.split("      - name: Match main versions and release state\n")[1]
  .split("        run: |\n")[1].split("\n  regressions:")[0]
  .replace(/^ {10}/gm, "");
const fixtureRoot = await fs.mkdtemp(path.join(os.tmpdir(), "dreamskin-release-guard-"));
const fixtureBin = path.join(fixtureRoot, "bin");
await fs.mkdir(fixtureBin);
await fs.writeFile(path.join(fixtureBin, "gh"), `#!/bin/bash
printf 'called\\n' >> "$TEST_GH_LOG"
if [[ "$TEST_RELEASE_STATE" == missing ]]; then exit 1; fi
if [[ "$TEST_RELEASE_STATE" == draft ]]; then
  printf '{"isDraft":true}\\n'
else
  printf '{"isDraft":false}\\n'
fi
`, { mode: 0o755 });

let fixtureCount = 0;
async function runGuard({ event = "push", previousVersion = "1.5.23", version = "1.5.24", tag = "none", release = "missing", inconsistent = false } = {}) {
  fixtureCount += 1;
  const directory = path.join(fixtureRoot, String(fixtureCount));
  const remote = path.join(directory, "remote.git");
  const checkout = path.join(directory, "checkout");
  await fs.mkdir(directory);
  execFileSync("git", ["init", "--bare", "--quiet", remote]);
  execFileSync("git", ["init", "--quiet", checkout]);
  const git = (...args) => execFileSync("git", args, { cwd: checkout, encoding: "utf8" }).trim();
  git("config", "user.email", "release-test@example.invalid");
  git("config", "user.name", "Release Guard Test");
  git("remote", "add", "origin", remote);
  async function writeVersion(value) {
    const contents = {
      "macos/VERSION": `${value}\n`,
      "windows/VERSION": `${value}\n`,
      "macos/package.json": JSON.stringify({ version: value }),
      "macos/scripts/common-macos.sh": `SKIN_VERSION="${value}"\n`,
      "macos/scripts/injector.mjs": `const SKIN_VERSION = "${value}";\n`,
      "windows/scripts/injector.mjs": `const SKIN_VERSION = "${value}";\n`,
    };
    for (const [filename, contentsValue] of Object.entries(contents)) {
      const target = path.join(checkout, filename);
      await fs.mkdir(path.dirname(target), { recursive: true });
      await fs.writeFile(target, contentsValue);
    }
    git("add", ".");
    git("commit", "--quiet", "--allow-empty", "-m", `Prepare ${value}`);
    return git("rev-parse", "HEAD");
  }
  const before = await writeVersion(previousVersion);
  if (tag === "previous") {
    git("tag", `v${version}`);
    git("push", "--quiet", "origin", `v${version}`);
  }
  await writeVersion(version);
  if (inconsistent) {
    await fs.writeFile(path.join(checkout, "windows/VERSION"), "9.9.9\n");
    git("add", ".");
    git("commit", "--quiet", "-m", "Prepare inconsistent versions");
  }
  const head = git("rev-parse", "HEAD");
  if (tag === "current") {
    git("tag", `v${version}`);
    git("push", "--quiet", "origin", `v${version}`);
  }
  const outputPath = path.join(directory, "outputs");
  await fs.writeFile(outputPath, "");
  const result = spawnSync("bash", ["-c", guard], {
    cwd: checkout,
    encoding: "utf8",
    env: {
      ...process.env,
      PATH: `${fixtureBin}${path.delimiter}${process.env.PATH}`,
      EVENT_NAME: event,
      BEFORE_SHA: before,
      GITHUB_OUTPUT: outputPath,
      TEST_RELEASE_STATE: release,
      TEST_GH_LOG: path.join(directory, "gh.log"),
    },
  });
  const ghCalls = await fs.readFile(path.join(directory, "gh.log"), "utf8").catch(() => "");
  return { ...result, head, ghCalls, outputs: Object.fromEntries((await fs.readFile(outputPath, "utf8"))
    .trim().split("\n").filter(Boolean).map((line) => line.split("="))) };
}

try {
  for (const release of ["missing", "draft", "published"]) {
    for (const tag of ["none", "previous"]) {
      const result = await runGuard({ version: "1.5.23", release, tag });
      assert.equal(result.status, 0, result.stderr);
      assert.equal(result.outputs.should_release, "false", `Unchanged push must skip ${release}/${tag}`);
      assert.equal(result.outputs.release_sha, result.head);
      assert.equal(result.ghCalls, "", "Unchanged pushes must not inspect release state.");
    }
  }
  const bump = await runGuard();
  assert.equal(bump.status, 0, bump.stderr);
  assert.equal(bump.outputs.should_release, "true");
  assert.equal(bump.outputs.is_prerelease, "false");
  assert.equal(bump.outputs.release_sha, bump.head);
  const prerelease = await runGuard({ previousVersion: "1.5.26", version: "1.6.0-beta.1" });
  assert.equal(prerelease.status, 0, prerelease.stderr);
  assert.equal(prerelease.outputs.should_release, "true");
  assert.equal(prerelease.outputs.is_prerelease, "true");
  const prereleaseNext = await runGuard({ previousVersion: "1.6.0-beta.1", version: "1.6.0-beta.2" });
  assert.equal(prereleaseNext.status, 0, prereleaseNext.stderr);
  assert.equal(prereleaseNext.outputs.should_release, "true");
  assert.equal(prereleaseNext.outputs.is_prerelease, "true");
  const prereleaseToStable = await runGuard({ previousVersion: "1.6.0-beta.2", version: "1.6.0" });
  assert.equal(prereleaseToStable.status, 0, prereleaseToStable.stderr);
  assert.equal(prereleaseToStable.outputs.should_release, "true");
  assert.equal(prereleaseToStable.outputs.is_prerelease, "false");
  const stableToPrereleaseDowngrade = await runGuard({ previousVersion: "1.6.0", version: "1.6.0-beta.1" });
  assert.notEqual(stableToPrereleaseDowngrade.status, 0);
  assert.match(stableToPrereleaseDowngrade.stderr, /version must increase/);
  const downgrade = await runGuard({ version: "1.5.22" });
  assert.notEqual(downgrade.status, 0);
  assert.match(downgrade.stderr, /version must increase/);
  const inconsistent = await runGuard({ inconsistent: true });
  assert.notEqual(inconsistent.status, 0);
  assert.match(inconsistent.stderr, /six release version sources do not match/);
  const collision = await runGuard({ tag: "previous" });
  assert.notEqual(collision.status, 0);
  assert.match(collision.stderr, /not /);
  const missingTag = await runGuard({ event: "workflow_dispatch" });
  assert.notEqual(missingTag.status, 0);
  assert.match(missingTag.stderr, /existing tag/);
  for (const release of ["missing", "draft", "published"]) {
    const movedHead = await runGuard({ event: "workflow_dispatch", version: "1.5.23", tag: "previous", release });
    assert.notEqual(movedHead.status, 0);
    assert.match(movedHead.stderr, /not /);
    const retry = await runGuard({ event: "workflow_dispatch", tag: "current", release });
    assert.equal(retry.status, 0, retry.stderr);
    assert.equal(retry.outputs.should_release, release === "published" ? "false" : "true");
    assert.equal(retry.outputs.release_sha, retry.head);
  }
} finally {
  await fs.rm(fixtureRoot, { recursive: true, force: true });
}

console.log("PASS: Release workflow uses version-bound English notes, requires both languages, skips unchanged pushes, and retries only the exact existing tag commit.");
