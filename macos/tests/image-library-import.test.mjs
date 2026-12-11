import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const macos = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

test("image creation for the library preserves the configured theme and never applies", { skip: process.platform !== "darwin" }, () => {
  const temporary = mkdtempSync(path.join(os.tmpdir(), "dreamskin-image-library-"));
  try {
    const scripts = path.join(temporary, "scripts");
    const state = path.join(temporary, "state");
    const active = path.join(state, "theme");
    mkdirSync(scripts, { recursive: true });
    mkdirSync(active, { recursive: true });
    const originals = { "theme.json": '{"name":"Keep my active theme"}', "background.jpg": "original wallpaper", "theme.css": "original CSS" };
    for (const [name, bytes] of Object.entries(originals)) writeFileSync(path.join(active, name), bytes);
    writeFileSync(path.join(state, "state.json"), '{"themeId":"original","port":9341}');
    for (const name of ["load-image-theme-macos.sh", "write-theme.mjs", "check-image-dimensions.mjs", "image-metadata.mjs"]) {
      copyFileSync(path.join(macos, "scripts", name), path.join(scripts, name));
    }
    writeFileSync(path.join(scripts, "common-macos.sh"), [
      'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"',
      'STATE_ROOT="$DREAMSKIN_FIXTURE_ROOT"',
      'STATE_PATH="$STATE_ROOT/state.json"',
      'THEME_DIR="$STATE_ROOT/theme"',
      'ensure_state_root() { /bin/mkdir -p "$STATE_ROOT"; }',
      'ensure_node_runtime() { NODE="$DREAMSKIN_FIXTURE_NODE"; }',
      'dreamskin_text() { printf "%s" "$1"; }',
      'notify_user() { true; }',
      'fail() { printf "%s\\n" "$*" >&2; exit 1; }',
      'hot_reapply_theme() { printf "Unexpected apply\\n" >&2; exit 91; }',
    ].join("\n"));
    const source = path.join(macos, "presets/preset-gothic-void-crusade/background.jpg");
    execFileSync("/bin/bash", [path.join(scripts, "load-image-theme-macos.sh"), "--file", source, "--no-apply"], {
      env: { ...process.env, DREAMSKIN_FIXTURE_ROOT: state, DREAMSKIN_FIXTURE_NODE: process.execPath },
      timeout: 15_000, stdio: "pipe",
    });
    for (const [name, bytes] of Object.entries(originals)) assert.equal(readFileSync(path.join(active, name), "utf8"), bytes);
    assert.equal(readFileSync(path.join(state, "state.json"), "utf8"), '{"themeId":"original","port":9341}');
    const themes = readdirSync(path.join(state, "themes"));
    assert.equal(themes.length, 1);
    const saved = path.join(state, "themes", themes[0]);
    const config = JSON.parse(readFileSync(path.join(saved, "theme.json"), "utf8"));
    assert.equal(config.image, "background.jpg");
    assert.deepEqual(readFileSync(path.join(saved, "background.jpg")), readFileSync(source));
  } finally { rmSync(temporary, { recursive: true, force: true }); }
});
