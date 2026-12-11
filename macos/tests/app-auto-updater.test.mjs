import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const testsRoot = path.dirname(fileURLToPath(import.meta.url));

test("AppAutoUpdater enforces HTTPS host allowlist, SHA-256 verification, codesign, symlink refusal, and atomic rollback", { skip: process.platform !== "darwin" }, () => {
  const temporary = mkdtempSync(path.join(os.tmpdir(), "dreamskin-auto-updater-"));
  try {
    const sdk = execFileSync("xcrun", ["--show-sdk-path"], { encoding: "utf8" }).trim();
    const core = path.join(testsRoot, "../menubar-app/Sources/DreamSkinCore");
    const executable = path.join(temporary, "checks");
    execFileSync("/usr/bin/swiftc", [
      "-sdk", sdk, "-parse-as-library",
      path.join(core, "AppAutoUpdater.swift"),
      path.join(testsRoot, "app-auto-updater.test.swift"),
      "-o", executable,
    ], { timeout: 90_000 });
    const output = execFileSync(executable, [], { encoding: "utf8", timeout: 30_000 });
    assert.match(output, /^PASS: app auto updater/m);
  } finally {
    rmSync(temporary, { recursive: true, force: true });
  }
});
