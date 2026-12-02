import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { readThemePreferences, readThemeTransparency, themePreferencesPath } from "../runtime/theme-preferences.mjs";
import * as mac from "../macos/scripts/injector.mjs";
import * as windows from "../windows/scripts/injector.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const temp = await fs.mkdtemp(path.join(os.tmpdir(), "dream-skin-preferences-"));
const preferencesPath = path.join(temp, "theme-preferences.json");
const warnings = [];
const options = { preferencesPath, warn: (message) => warnings.push(message) };
const write = (themes) => fs.writeFile(preferencesPath, JSON.stringify({ schemaVersion: 1, themes }));
try {
  assert.equal(themePreferencesPath("darwin", {}, "/test"), path.join("/test", "Library", "Application Support", "CodexDreamSkinStudio", "theme-preferences.json"));
  assert.equal(themePreferencesPath("win32", { LOCALAPPDATA: "/local" }, "/test"), path.join("/local", "CodexDreamSkin", "theme-preferences.json"));
  assert.equal(await readThemeTransparency("test", options), undefined);
  await write({ test: { transparency: 44, surfaceTransparency: { sidebar: 25 },
    transparencyEnabled: false, followTheme: true } });
  assert.deepEqual(await readThemePreferences("test", options), {
    transparency: 44, surfaceTransparency: { sidebar: 25 },
    transparencyEnabled: false, followTheme: true,
  });
  await write({ test: { transparencyEnabled: false }, other: { followTheme: true } });
  assert.deepEqual(await readThemePreferences("test", options), { transparencyEnabled: false });
  assert.deepEqual(await readThemePreferences("other", options), { followTheme: true });
  const appearanceOverrides = {
    overlayColor: "#273241", overlayOpacity: 35, textColor: "#F6F8FA", mutedColor: "#CFD6DB",
    composerColor: "#18202D", menuColor: "#111823", composerBlur: 0, menuBlur: 60,
    accentColor: "#00C800", caretColor: "#96ff00", menuTransparency: 75, borderOpacity: 90, shell: "dark",
  };
  await write({ test: { appearanceOverrides }, other: { transparency: 27 } });
  assert.deepEqual(await readThemePreferences("test", options), { appearanceOverrides });
  assert.deepEqual(await readThemePreferences("other", options), { transparency: 27 });
  // Profile libraries are UI metadata. The injectors use only the active values.
  const profileName = "True color Profile";
  const profile = { appearanceOverrides: { composerBlur: 6 }, surfaceTransparency: { composer: 42 } };
  const profileLibrary = { test: { profiles: { [profileName]: profile } } };
  const purpleMood = { appearancePreset: "purple-mood" };
  await fs.writeFile(preferencesPath, JSON.stringify({
    schemaVersion: 1, themes: { test: purpleMood }, appearanceProfiles: profileLibrary,
  }));
  assert.deepEqual(await readThemePreferences("test", options), purpleMood);
  await fs.writeFile(preferencesPath, JSON.stringify({
    schemaVersion: 1, themes: { test: profile },
    appearanceProfiles: { test: { ...profileLibrary.test, selected: profileName } },
  }));
  assert.deepEqual(await readThemePreferences("test", options), profile);
  for (const appearancePreset of [
    "author", "hacker-green", "heavy-frost", "night-glaze", "readability-first", "true-color", "purple-mood",
  ]) {
    await write({ test: { appearancePreset } });
    assert.deepEqual(await readThemePreferences("test", options), { appearancePreset });
  }
  for (const appearancePreset of ["factory-default", "unknown", "constructor", null, [], 2]) {
    await write({ test: { appearancePreset } });
    assert.deepEqual(await readThemePreferences("test", options), {});
  }
  await write({ test: { appearancePreset: "hacker-green", appearancePresetEditable: true, appearanceOverrides } });
  assert.deepEqual(await readThemePreferences("test", options), {
    appearancePreset: "hacker-green", appearancePresetEditable: true, appearanceOverrides,
  });
  await write({ test: { appearancePreset: "hacker-green", appearancePresetEditable: "true" } });
  assert.deepEqual(await readThemePreferences("test", options), {});
  for (const invalid of [
    {}, null, { overlayColor: "url(https://example.com)" }, { textColor: "#fff0" },
    { overlayOpacity: -1 }, { overlayOpacity: 101 }, { composerBlur: "0" },
    { menuBlur: 60.01 }, { menuTransparency: 100.01 }, { borderOpacity: -1 }, { shell: "native" },
    { accentColor: "#ab" }, { caretColor: "lime" }, { extra: "#000000" },
  ]) {
    await write({ test: { appearanceOverrides: invalid } });
    assert.deepEqual(await readThemePreferences("test", options), {});
  }
  await write({ test: { appearanceOverrides } });
  await readThemePreferences("test", options);
  const warningCountBeforeRetired = warnings.length;
  for (const retired of [{ disableBlur: true }, { disabledBlurParts: ["progress", "tool-results"] }, null]) {
    await write({ test: { renderDiagnostics: retired }, other: { transparency: 27 } });
    assert.deepEqual(await readThemePreferences("test", options), {});
    assert.equal(await readThemeTransparency("other", options), 27);
  }
  assert.equal(warnings.length, warningCountBeforeRetired,
    "A retired diagnostic-only entry must not report corrupt transparency preferences");
  await write({ test: { renderDiagnostics: { disableBlur: true }, transparency: 43 } });
  assert.deepEqual(await readThemePreferences("test", options), { transparency: 43 });
  for (const malformed of [
    { renderDiagnostics: {}, transparency: -1 },
    { renderDiagnostics: {}, surfaceTransparency: { invalid: 4 } },
    { renderDiagnostics: {}, followTheme: "true" },
    { renderDiagnostics: {}, unknown: true },
    {},
  ]) {
    await write({ test: malformed });
    assert.deepEqual(await readThemePreferences("test", options), {});
    assert.equal(warnings.length, warningCountBeforeRetired + 1,
      "Retired fields must not bypass validation of normal settings");
    await write({});
    await readThemePreferences("test", options);
    // Successful entries clear the one-time warning throttle. An absent theme
    // does not, so use an explicitly valid entry before the next invalid case.
    await write({ test: { transparency: 20 } });
    await readThemePreferences("test", options);
    warnings.length = warningCountBeforeRetired;
  }
  for (const transparency of [0, 30, 100]) {
    await write({ test: { transparency }, other: { transparency: 75 } });
    assert.equal(await readThemeTransparency("test", options), transparency);
    assert.equal(await readThemeTransparency("other", options), 75);
    assert.equal(await readThemeTransparency("absent", options), undefined);
  }
  await write({ test: { surfaceTransparency: { composer: 55, sidebar: 0, message: 100 } } });
  assert.deepEqual(await readThemePreferences("test", options), {
    surfaceTransparency: { composer: 55, sidebar: 0, message: 100 },
  });
  assert.equal(await readThemeTransparency("test", options), undefined);
  await write({ test: { surfaceTransparency: {
    composer: 37, composerFocused: 64, sidebar: 37, message: 37, messageFocused: 12,
  } } });
  assert.deepEqual((await readThemePreferences("test", options)).surfaceTransparency, {
    composer: 37, composerFocused: 64, sidebar: 37, message: 37, messageFocused: 12,
  });
  for (const invalid of [{ sidebar: -1 }, { message: 101 }, { composer: "55" }, { rail: 20 }, {}]) {
    await write({ test: { surfaceTransparency: invalid } });
    assert.deepEqual(await readThemePreferences("test", options), {});
  }
  for (const transparency of [-1, 101, "30", null]) {
    await write({ test: { transparency } });
    assert.equal(await readThemeTransparency("test", options), undefined);
  }
  for (const invalid of [0, 1, "true", null]) {
    await write({ test: { transparencyEnabled: invalid } });
    assert.deepEqual(await readThemePreferences("test", options), {});
    await write({ test: { followTheme: invalid } });
    assert.deepEqual(await readThemePreferences("test", options), {});
  }
  for (const invalid of ['{"secret":"DO_NOT_LOG"', JSON.stringify({ schemaVersion: 2, themes: {} }), "x".repeat(262145)]) {
    await fs.writeFile(preferencesPath, invalid);
    assert.equal(await readThemeTransparency("test", options), undefined);
  }
  assert.ok(warnings.length > 0);
  assert.ok(warnings.every((message) => !message.includes("DO_NOT_LOG")));
  const themeDir = path.join(temp, "theme");
  await fs.mkdir(themeDir);
  await fs.copyFile(path.join(root, "macos/assets/portal-hero.png"), path.join(themeDir, "background.png"));
  await fs.writeFile(path.join(themeDir, "theme.json"), JSON.stringify({
    schemaVersion: 1, id: "test", image: "background.png", userTransparency: 99,
    userSurfaceTransparency: { message: 99 },
    userAppearanceOverrides: { overlayColor: "#000000" },
    userAppearancePreset: "author",
    userAppearancePresetEditable: true,
    surfaceTransparency: { composer: 20, sidebar: 10, message: 0 },
  }));
  for (const [name, api] of [["macOS", mac], ["Windows", windows]]) {
    await write({});
    const absent = await api.loadTheme(themeDir, options);
    assert.equal(Object.hasOwn(absent.theme, "userTransparency"), false, `${name} must ignore package-supplied override`);
    assert.equal(Object.hasOwn(absent.theme, "userSurfaceTransparency"), false);
    assert.equal(Object.hasOwn(absent.theme, "userAppearanceOverrides"), false);
    assert.equal(Object.hasOwn(absent.theme, "userAppearancePreset"), false);
    assert.equal(Object.hasOwn(absent.theme, "userAppearancePresetEditable"), false);
    const loadLocal = async (appearancePreset, appearancePresetEditable) => {
      await write({ test: {
        appearancePreset, appearancePresetEditable, appearanceOverrides, surfaceTransparency: { composer: 54 },
        transparencyEnabled: false, followTheme: true,
      } });
      const loaded = await api.loadTheme(themeDir, options);
      const payload = name === "macOS"
        ? await api.loadPayload(themeDir, options)
        : await api.loadPayload(themeDir, loaded);
      return { loaded, payload };
    };
    const preset = await loadLocal("hacker-green");
    const edited = await loadLocal("hacker-green", true);
    const switched = await loadLocal("purple-mood");
    const cleared = await loadLocal(undefined);
    assert.equal(preset.loaded.theme.userAppearancePreset, "hacker-green");
    assert.equal(edited.loaded.theme.userAppearancePresetEditable, true);
    assert.deepEqual(edited.loaded.theme.userAppearanceOverrides, appearanceOverrides);
    assert.notEqual(edited.payload.revision, preset.payload.revision);
    if (name === "Windows") assert.notEqual(edited.loaded.fingerprint, preset.loaded.fingerprint);
    assert.equal(switched.loaded.theme.userAppearancePreset, "purple-mood");
    assert.equal(Object.hasOwn(cleared.loaded.theme, "userAppearancePreset"), false);
    assert.deepEqual(cleared.loaded.theme.userAppearanceOverrides, appearanceOverrides);
    assert.deepEqual(cleared.loaded.theme.userSurfaceTransparency, { composer: 54 });
    assert.equal(cleared.loaded.theme.transparencyEnabled, false);
    assert.equal(cleared.loaded.theme.followTheme, true);
    assert.equal(new Set([preset.payload.revision, switched.payload.revision, cleared.payload.revision]).size, 3);
    if (name === "Windows") {
      assert.equal(new Set([preset.loaded.fingerprint, switched.loaded.fingerprint, cleared.loaded.fingerprint]).size, 3);
    }
    await write({ test: { appearanceOverrides, surfaceTransparency: { composer: 54 } } });
    const custom = await api.loadTheme(themeDir, options);
    assert.deepEqual(custom.theme.userAppearanceOverrides, appearanceOverrides);
    assert.deepEqual(custom.theme.userSurfaceTransparency, { composer: 54 });
    await write({ test: { surfaceTransparency: { composer: 54 } } });
    const reset = await api.loadTheme(themeDir, options);
    assert.equal(Object.hasOwn(reset.theme, "userAppearanceOverrides"), false);
    if (name === "Windows") assert.notEqual(custom.fingerprint, reset.fingerprint);
    await write({ test: { appearanceOverrides, surfaceTransparency: { composer: 54 } } });
    const customPayload = name === "macOS"
      ? await api.loadPayload(themeDir, options)
      : await api.loadPayload(themeDir, custom);
    await write({ test: { surfaceTransparency: { composer: 54 } } });
    const resetPayload = name === "macOS"
      ? await api.loadPayload(themeDir, options)
      : await api.loadPayload(themeDir, reset);
    assert.notEqual(customPayload.revision, resetPayload.revision, `${name} appearance changes must reach renderer`);
    const revisions = [];
    const fingerprints = [];
    for (const transparency of [0, 100]) {
      await write({ test: { transparency } });
      const loaded = await api.loadTheme(themeDir, options);
      assert.equal(loaded.theme.userTransparency, transparency);
      const payload = name === "macOS"
        ? await api.loadPayload(themeDir, options)
        : await api.loadPayload(themeDir, loaded);
      revisions.push(payload.revision);
      fingerprints.push(loaded.fingerprint);
    }
    assert.notEqual(revisions[0], revisions[1], `${name} preference changes must invalidate renderer revision`);
    if (name === "Windows") assert.notEqual(fingerprints[0], fingerprints[1], "Polling must detect preference-only changes");
    await write({ test: { surfaceTransparency: { composer: 65 } } });
    const surfaceLoaded = await api.loadTheme(themeDir, options);
    assert.deepEqual(surfaceLoaded.theme.userSurfaceTransparency, { composer: 65 });
    assert.deepEqual(surfaceLoaded.theme.surfaceTransparency, { composer: 20, sidebar: 10, message: 0 });
    const surfacePayload = name === "macOS"
      ? await api.loadPayload(themeDir, options)
      : await api.loadPayload(themeDir, surfaceLoaded);
    assert.notEqual(surfacePayload.revision, revisions[1], `${name} surface override must change renderer revision`);
    if (name === "Windows") assert.notEqual(surfaceLoaded.fingerprint, fingerprints[1]);
    await write({ test: { transparency: 33, surfaceTransparency: { sidebar: 42 },
      transparencyEnabled: false, followTheme: true } });
    const modeLoaded = await api.loadTheme(themeDir, options);
    assert.equal(modeLoaded.theme.transparencyEnabled, false);
    assert.equal(modeLoaded.theme.followTheme, true);
    assert.equal(modeLoaded.theme.userTransparency, 33);
    assert.equal(modeLoaded.theme.userSurfaceTransparency.sidebar, 42);
    const modePayload = name === "macOS"
      ? await api.loadPayload(themeDir, options)
      : await api.loadPayload(themeDir, modeLoaded);
    assert.notEqual(modePayload.revision, surfacePayload.revision, `${name} mode change must reach renderer`);
    await write({ test: { transparency: 33, surfaceTransparency: { sidebar: 42 },
      transparencyEnabled: true, followTheme: false } });
    const restored = await api.loadTheme(themeDir, options);
    assert.equal(restored.theme.transparencyEnabled, true);
    assert.equal(restored.theme.followTheme, false);
    assert.equal(restored.theme.userSurfaceTransparency.sidebar, 42, `${name} mode exit keeps saved value`);
  }
  console.log("PASS: local per-theme transparency preferences and injector revisions");
} finally {
  await fs.rm(temp, { recursive: true, force: true });
}
