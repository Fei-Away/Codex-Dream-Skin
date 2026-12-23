import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const testsRoot = path.dirname(fileURLToPath(import.meta.url));

test("StatusRefreshPolicy backs off in background and ignores log writes", { skip: process.platform !== "darwin" }, () => {
  const temporary = mkdtempSync(path.join(os.tmpdir(), "dreamskin-refresh-policy-"));
  try {
    const sdk = execFileSync("xcrun", ["--show-sdk-path"], { encoding: "utf8" }).trim();
    const core = path.join(testsRoot, "../menubar-app/Sources/DreamSkinCore");
    const executable = path.join(temporary, "checks");
    execFileSync("/usr/bin/swiftc", [
      "-sdk", sdk, "-parse-as-library",
      path.join(core, "StatusRefreshPolicy.swift"),
      path.join(testsRoot, "status-refresh-policy.test.swift"),
      "-o", executable,
    ], { timeout: 90_000 });
    const output = execFileSync(executable, [], { encoding: "utf8", timeout: 30_000 });
    assert.match(output, /^PASS: status refresh policy and state directory stamp/m);
  } finally {
    rmSync(temporary, { recursive: true, force: true });
  }
});

test("AppDelegate wires event-driven observers and policy-driven refresh cadence", () => {
  const appDelegate = readFileSync(
    path.join(testsRoot, "../menubar-app/Sources/CodexDreamSkinMenuBar/AppDelegate.swift"),
    "utf8",
  );
  assert.match(appDelegate, /installStatusRefreshObservers\(\)/);
  assert.match(appDelegate, /StatusRefreshPolicy\.cadence\(/);
  assert.match(appDelegate, /timer\.tolerance = next\.toleranceSeconds/);
  assert.match(appDelegate, /NSWorkspace\.didLaunchApplicationNotification/);
  assert.match(appDelegate, /NSWorkspace\.didTerminateApplicationNotification/);
  assert.match(appDelegate, /StateDirectoryStamp\.capture\(/);
  assert.match(appDelegate, /DispatchSource\.makeFileSystemObjectSource\(/);
});
