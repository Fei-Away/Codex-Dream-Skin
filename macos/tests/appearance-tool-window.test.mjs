import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const testsRoot = path.dirname(fileURLToPath(import.meta.url));
const repository = path.resolve(testsRoot, "../..");

test("standalone non-modal Appearance Tool Window handles live preview, repeated save, conflict reload and close guards", { skip: process.platform !== "darwin" }, () => {
  const temporary = mkdtempSync(path.join(os.tmpdir(), "dreamskin-appearance-tool-"));
  try {
    const sdk = execFileSync("xcrun", ["--show-sdk-path"], { encoding: "utf8" }).trim();
    const sources = path.join(testsRoot, "../menubar-app/Sources");
    const core = path.join(sources, "DreamSkinCore");
    execFileSync("/usr/bin/swiftc", [
      "-sdk", sdk, "-parse-as-library", "-emit-module", "-emit-library", "-static",
      "-module-name", "DreamSkinCore",
      ...["SavedThemeLibrary.swift", "StatusSnapshot.swift", "ThemeArtworkLoader.swift", "ThemeTransparency.swift", "InMemoryAppearanceEdit.swift", "ThemePartStyles.swift"].map((file) => path.join(core, file)),
      "-emit-module-path", path.join(temporary, "DreamSkinCore.swiftmodule"),
      "-o", path.join(temporary, "libDreamSkinCore.a"),
    ], { timeout: 90_000 });
    const executable = path.join(temporary, "appearance-tool-checks");
    execFileSync("/usr/bin/swiftc", [
      "-sdk", sdk, "-parse-as-library", "-I", temporary, "-L", temporary, "-lDreamSkinCore",
      path.join(sources, "CodexDreamSkinMenuBar/InWindowAppearanceSession.swift"),
      path.join(sources, "CodexDreamSkinMenuBar/NativeAppearanceWorkspaceSession.swift"),
      path.join(sources, "CodexDreamSkinMenuBar/AppearanceSettings.swift"),
      path.join(testsRoot, "appearance-tool-window.test.swift"),
      "-o", executable,
    ], { timeout: 90_000 });
    const captures = process.env.DREAMSKIN_APPEARANCE_CAPTURE_DIR || path.join(temporary, "captures");
    const output = execFileSync(executable, [captures, repository], { encoding: "utf8", timeout: 30_000 });
    assert.match(output, /^PASS: standalone non-modal Appearance Tool Window checks/m);
  } finally {
    rmSync(temporary, { recursive: true, force: true });
  }
});
