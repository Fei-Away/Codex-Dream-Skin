import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";
import * as mac from "../macos/scripts/injector.mjs";
import * as windows from "../windows/scripts/injector.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const temp = await fs.mkdtemp(path.join(os.tmpdir(), "dream-skin-appearance-injector-"));
const preferencesPath = path.join(temp, "preferences.json");
const catalogPath = path.join(temp, "catalog.json");
const options = { preferencesPath, warn() {} };
const write = (entry) => fs.writeFile(preferencesPath, JSON.stringify({ schemaVersion: 1, themes: { fixture: entry } }));
try {
  await fs.copyFile(path.join(root, "macos/assets/portal-hero.png"), path.join(temp, "background.png"));
  await fs.writeFile(path.join(temp, "theme.json"), JSON.stringify({
    schemaVersion: 1, id: "fixture", image: "background.png",
    userAppearancePreset: "author", userSurfaceTransparency: { sidebar: 100 },
    userAppearanceOverrides: { textColor: "#123456" }, transparencyEnabled: false, followTheme: true, communityCssOffset: 0,
  }));
  for (const [name, api] of [["macOS", mac], ["Windows", windows]]) {
    await fs.rm(preferencesPath, { force: true });
    const unconfigured = await api.loadTheme(temp, options);
    for (const field of ["userAppearancePreset", "userSurfaceTransparency", "userAppearanceOverrides", "transparencyEnabled", "followTheme", "communityCssOffset"]) {
      assert.equal(Object.hasOwn(unconfigured.theme, field), false, `${name} must ignore package-supplied local preferences`);
    }
    const revisions = new Set();
    const fingerprints = new Set();
    const settings = [
      { transparency: 60 },
      { surfaceTransparency: { sidebar: 0, message: 60, composer: 100, messageFocused: 100, composerFocused: 0 } },
      { appearanceOverrides: { menuTransparency: 100, menuBlur: 0, composerBlur: 60, overlayOpacity: 0, shell: "auto" } },
      { appearancePreset: "author" },
      { appearancePreset: "author", appearancePresetEditable: true },
      { transparencyEnabled: false },
      { followTheme: true },
    ];
    for (const entry of settings) {
      await write(entry);
      const loaded = await api.loadTheme(temp, options);
      assert.deepEqual(loaded.preferences, entry);
      for (const [field, target] of Object.entries({
        transparency: "userTransparency", surfaceTransparency: "userSurfaceTransparency",
        appearanceOverrides: "userAppearanceOverrides", appearancePreset: "userAppearancePreset",
        appearancePresetEditable: "userAppearancePresetEditable", transparencyEnabled: "transparencyEnabled", followTheme: "followTheme",
      })) {
        assert.deepEqual(loaded.theme[target], entry[field]);
      }
      const result = name === "macOS" ? await api.loadPayload(temp, options) : await api.loadPayload(temp, loaded);
      new vm.Script(result.payload);
      assert.doesNotMatch(result.payload, /__DREAM_SKIN_[A-Z0-9_]+_JSON__/);
      assert.match(result.payload, /"heavy-frost"/);
      assert.match(result.payload, /"purple-mood"/);
      revisions.add(result.revision);
      fingerprints.add(loaded.fingerprint);
    }
    assert.equal(revisions.size, settings.length, `${name} every local entry change must invalidate payload revision`);
    if (name === "Windows") assert.equal(fingerprints.size, settings.length);
    const valid = await api.loadAppearancePresets();
    assert.equal(Object.keys(valid).length, 7);
    await fs.writeFile(catalogPath, JSON.stringify(valid));
    assert.deepEqual(await api.loadAppearancePresets(catalogPath), valid);
    for (const invalid of [
      {}, { ...valid, extra: valid.author },
      { ...valid, author: { ...valid.author, transparency: true } },
      { ...valid, author: { ...valid.author, appearanceOverrides: { composerBlur: 61 } } },
      { ...valid, author: { ...valid.author, surfaceTransparency: { sidebar: 30 } } },
    ]) {
      await fs.writeFile(catalogPath, JSON.stringify(invalid));
      await assert.rejects(api.loadAppearancePresets(catalogPath));
    }
    await fs.writeFile(catalogPath, " ".repeat(65537));
    await assert.rejects(api.loadAppearancePresets(catalogPath));
    await fs.writeFile(catalogPath, "");
    await assert.rejects(api.loadAppearancePresets(catalogPath));
  }
  console.log("PASS: complete local appearance entries, bounded catalogs, payload revisions and Windows fingerprints");
} finally {
  await fs.rm(temp, { recursive: true, force: true });
}
