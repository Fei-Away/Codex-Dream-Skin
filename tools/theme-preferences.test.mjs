import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { readThemePreferences, readThemeTransparency, serializeThemePreferences,
  themePreferencesPath, validateAppearancePresets, validateThemePreferences } from "../runtime/theme-preferences.mjs";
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
  assert.deepEqual(await readThemePreferences("test", options), {});
  assert.equal(await readThemeTransparency("test", options), undefined);
  const document = (entry) => ({ schemaVersion: 1, themes: { test: entry } });
  const accept = async (entry) => {
    const data = document(entry);
    const before = structuredClone(data);
    const source = serializeThemePreferences(data);
    assert.deepEqual(validateThemePreferences(JSON.parse(source)), data);
    assert.deepEqual(data, before, "validation must preserve missing fields and explicit values");
    await fs.writeFile(preferencesPath, source);
    assert.deepEqual(await readThemePreferences("test", options), entry);
    assert.equal(await fs.readFile(preferencesPath, "utf8"), source, "reading must not migrate or rewrite preferences");
  };
  const reject = async (data, label) => {
    assert.throws(() => serializeThemePreferences(data), /invalid preferences/, label);
    await fs.writeFile(preferencesPath, JSON.stringify(data));
    assert.deepEqual(await readThemePreferences("test", options), {}, label);
    assert.equal(await readThemeTransparency("test", options), undefined, label);
  };

  await accept({ transparency: 60 });
  await write({});
  assert.deepEqual(await readThemePreferences("test", options), {}, "no entry must stay unset, without 37% or a preset");
  for (const flag of [true, false]) {
    for (const key of ["transparencyEnabled", "followTheme"]) await accept({ [key]: flag });
    await accept({ transparency: 60, appearancePresetEditable: flag });
  }
  const surfaceKeys = ["composer", "composerFocused", "sidebar", "message", "messageFocused"];
  const colorKeys = ["overlayColor", "textColor", "mutedColor", "composerColor", "menuColor", "accentColor", "caretColor"];
  const numberLimits = { overlayOpacity: 100, composerBlur: 60, menuBlur: 60, menuTransparency: 100, borderOpacity: 100, imageFocusX: 100, imageFocusY: 100, imageZoom: 200 };
  const presets = ["author", "hacker-green", "heavy-frost", "night-glaze", "readability-first", "true-color", "purple-mood"];
  for (const value of [0, 37.5, 100]) {
    await accept({ transparency: 60, surfaceTransparency: Object.fromEntries(surfaceKeys.map((key) => [key, value])) });
  }
  await accept({ surfaceTransparency: { message: 0 } });
  for (const key of colorKeys) await accept({ appearanceOverrides: { [key]: "#aB12Ef" } });
  for (const [key, maximum] of Object.entries(numberLimits)) {
    for (const value of key === "imageZoom" ? [100, 150.5, maximum] : [0, 0.5, maximum]) await accept({ appearanceOverrides: { [key]: value } });
  }
  for (const shell of ["auto", "light", "dark"]) await accept({ appearanceOverrides: { shell } });
  for (const appearancePreset of presets) {
    await accept({ appearancePreset });
    await accept({ appearancePreset, appearancePresetEditable: true, transparency: 60, surfaceTransparency: { sidebar: 0 } });
  }

  for (const [label, entry] of [
    ["empty entry", {}], ["array entry", []], ["null entry", null], ["numeric entry", 0],
    ["unknown only", { unknown: 0 }], ["unknown alongside supported", { transparency: 60, unknown: 0 }],
    ["retired diagnostics only", { renderDiagnostics: {} }],
    ["retired diagnostics alongside supported", { transparency: 60, renderDiagnostics: false }],
    ["editable only", { appearancePresetEditable: true }],
  ]) await reject(document(entry), label);
  for (const bad of [null, false, true, "0", -0.1, 100.1]) {
    await reject(document({ transparency: bad }), `transparency ${bad}`);
    for (const key of surfaceKeys) {
      await reject(document({ surfaceTransparency: { [key]: bad } }), `surface ${key} ${bad}`);
    }
  }
  for (const bad of [null, false, 0, [], {}, { general: 0 }, { sidebar: 0, unknown: 0 }]) {
    await reject(document({ surfaceTransparency: bad }), "surface shape");
  }
  for (const bad of [null, false, 0, [], {}, { unknown: 0 }]) {
    await reject(document({ appearanceOverrides: bad }), "appearance shape");
  }
  for (const key of colorKeys) {
    for (const bad of [null, true, 0, "red", "#abc", "#12345678", "#12345g", " #123456", "#123456\n", "url(secret)"]) {
      await reject(document({ appearanceOverrides: { [key]: bad } }), `color ${key}`);
    }
  }
  for (const [key, maximum] of Object.entries(numberLimits)) {
    for (const bad of [null, true, false, "0", -0.1, maximum + 0.1, ...(key === "imageZoom" ? [0, 99.9] : [])]) {
      await reject(document({ appearanceOverrides: { [key]: bad } }), `number ${key}`);
    }
  }
  for (const key of ["transparencyEnabled", "followTheme", "appearancePresetEditable"]) {
    for (const bad of [null, 0, 1, "true", {}, []]) {
      await reject(document({ transparency: 60, [key]: bad }), `mode ${key}`);
    }
  }
  for (const bad of [null, true, 0, "none", "Author", "", {}, []]) {
    await reject(document({ appearancePreset: bad }), "preset enum");
  }
  for (const bad of [null, true, 0, "system", "Dark", "", {}, []]) {
    await reject(document({ appearanceOverrides: { shell: bad } }), "shell enum");
  }
  for (const bad of [NaN, Infinity, -Infinity, undefined]) {
    assert.throws(() => serializeThemePreferences(document({ transparency: bad })), /invalid preferences/);
    assert.throws(() => serializeThemePreferences(document({ surfaceTransparency: { sidebar: bad } })), /invalid preferences/);
    assert.throws(() => serializeThemePreferences(document({ appearanceOverrides: { composerBlur: bad } })), /invalid preferences/);
  }

  const withLibrary = (library) => ({ ...document({ transparency: 60 }), appearanceProfiles: { test: library } });
  const profileSettings = { transparency: 60, surfaceTransparency: { messageFocused: 0 },
    appearanceOverrides: { menuBlur: 0, shell: "auto", caretColor: "#123abc" }, followTheme: false };
  const library = { profiles: { "中文方案": profileSettings, Original: {} }, selected: "中文方案" };
  const complete = withLibrary(library);
  await fs.writeFile(preferencesPath, serializeThemePreferences(complete));
  assert.deepEqual(await readThemePreferences("test", options), { transparency: 60 }, "profile selection must not replace the active entry");
  assert.deepEqual(validateThemePreferences(JSON.parse(serializeThemePreferences(complete))), complete);
  assert.deepEqual(validateThemePreferences(withLibrary({ profiles: {} })), withLibrary({ profiles: {} }));
  for (const names of [["ı", "I"], ["ß", "ẞ"], ["ß", "SS"], ["é", "É"], ["中文", "😀"]]) {
    const data = withLibrary({ profiles: Object.fromEntries(names.map((name) => [name, {}])) });
    assert.deepEqual(validateThemePreferences(data), data);
  }
  for (const name of ["a".repeat(64), "😀".repeat(32), "中 文", "a\u00a0b", "__proto__"]) {
    const data = withLibrary({ profiles: { [name]: {} }, selected: name });
    assert.deepEqual(validateThemePreferences(JSON.parse(serializeThemePreferences(data))), data);
  }
  for (const name of ["", "a".repeat(65), "😀".repeat(33), " leading", "trailing ", "\u00a0name", "name\u3000", "e\u0301",
    "a\u0000b", "a\u001fb", "a\u007fb", "a\u0085b", "a\u200bb", "a\u202eb", "a\nline"]) {
    await reject(withLibrary({ profiles: { [name]: {} } }), "profile name");
  }
  for (const bad of [null, false, [], {}, { profiles: null }, { profiles: [] }, { profiles: {}, unknown: 0 },
    { profiles: {}, selected: null }, { profiles: {}, selected: 0 }, { profiles: {}, selected: "missing" },
    { profiles: { Name: {}, name: {} } }, { profiles: { Name: {} }, selected: "name" },
    { profiles: { bad: { appearancePreset: "author" } } }, { profiles: { bad: { appearancePresetEditable: false } } },
    { profiles: { bad: { renderDiagnostics: false } } }, { profiles: { bad: { transparency: null } } },
    { profiles: { bad: null } }, { profiles: { bad: { surfaceTransparency: {} } } },
    { profiles: { bad: { appearanceOverrides: { menuBlur: true } } } }]) {
    await reject(withLibrary(bad), "profile library");
  }
  const atLimit = Object.fromEntries(Array.from({ length: 32 }, (_, index) => [`Profile ${index}`, profileSettings]));
  serializeThemePreferences(withLibrary({ profiles: atLimit }));
  await reject(withLibrary({ profiles: { ...atLimit, Overflow: {} } }), "33 profiles");
  for (const bad of [null, false, 0, []]) {
    await reject({ ...document({ transparency: 60 }), appearanceProfiles: bad }, "profile root");
  }
  for (const data of [null, [], {}, { schemaVersion: true, themes: {} }, { schemaVersion: 1, themes: null },
    { schemaVersion: 1, themes: [] }, { ...document({ transparency: 60 }), unknown: 0 },
    { schemaVersion: 1, themes: { test: { transparency: 60 }, other: { transparency: null } } }]) {
    await reject(data, "document shape and unrelated invalid entries");
  }
  await reject({ schemaVersion: 1, themes: { other: { transparency: false } } }, "invalid documents fail even for an absent theme");

  const sourceCatalog = await fs.readFile(path.join(root, "runtime/appearance-presets.json"), "utf8");
  const catalog = validateAppearancePresets(JSON.parse(sourceCatalog));
  assert.deepEqual(Object.keys(catalog).sort(), [...presets].sort());
  for (const platform of ["macos", "windows"]) {
    assert.equal(await fs.readFile(path.join(root, platform, "assets/appearance-presets.json"), "utf8"), sourceCatalog);
    const api = await import(`../${platform}/assets/theme-preferences.mjs`);
    assert.deepEqual(api.validateAppearancePresets(catalog), catalog);
    assert.deepEqual(JSON.parse(api.serializeThemePreferences(complete)), complete);
    await fs.writeFile(preferencesPath, api.serializeThemePreferences(complete));
    assert.deepEqual(await api.readThemePreferences("test", options), { transparency: 60 });
  }
  for (const mutate of [
    (value) => { delete value.author; },
    (value) => { value.unknown = value.author; },
    (value) => { value.author.transparency = true; },
    (value) => { value.author.transparencyEnabled = false; },
    (value) => { delete value.author.surfaceTransparency.composerFocused; },
    (value) => { value.author.surfaceTransparency.general = 37; },
    (value) => { value.author.appearanceOverrides.menuBlur = 61; },
    (value) => { value.author.appearanceOverrides.menuColor = "red"; },
  ]) {
    const invalidCatalog = structuredClone(catalog);
    mutate(invalidCatalog);
    assert.throws(() => validateAppearancePresets(invalidCatalog), /invalid preferences/);
  }

  const maximumBytes = 256 * 1024;
  const minimalSource = JSON.stringify(document({ transparency: 60 }));
  await fs.writeFile(preferencesPath, minimalSource.padEnd(maximumBytes));
  assert.deepEqual(await readThemePreferences("test", options), { transparency: 60 }, "256KiB reader boundary");
  const warningCount = warnings.length;
  await fs.writeFile(preferencesPath, minimalSource.padEnd(maximumBytes + 1));
  assert.deepEqual(await readThemePreferences("test", options), {}, "256KiB + 1 must fail closed");
  assert.equal(warnings.length, warningCount + 1);
  assert.deepEqual(await readThemePreferences("test", options), {});
  assert.equal(warnings.length, warningCount + 1, "repeated invalid reads warn once");
  const writerBase = serializeThemePreferences({ schemaVersion: 1, themes: { "": { transparency: 0 } } });
  const exactSize = { schemaVersion: 1, themes: { ["a".repeat(maximumBytes - Buffer.byteLength(writerBase))]: { transparency: 0 } } };
  assert.equal(Buffer.byteLength(serializeThemePreferences(exactSize)), maximumBytes);
  assert.throws(() => serializeThemePreferences({ schemaVersion: 1,
    themes: { ["a".repeat(maximumBytes)]: { transparency: 0 } } }), /invalid preferences/);
  assert.throws(() => serializeThemePreferences({ schemaVersion: 1,
    themes: { ["中".repeat(maximumBytes / 2)]: { transparency: 0 } } }), /invalid preferences/, "size is UTF-8 bytes");

  for (const transparency of [0, 30, 100]) {
    await write({ test: { transparency }, other: { transparency: 75 } });
    assert.equal(await readThemeTransparency("test", options), transparency);
    assert.equal(await readThemeTransparency("other", options), 75);
    assert.equal(await readThemeTransparency("absent", options), undefined);
  }
  for (const transparency of [-1, 101, "30", null]) {
    await write({ test: { transparency } });
    assert.equal(await readThemeTransparency("test", options), undefined);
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
  }));
  for (const [name, api] of [["macOS", mac], ["Windows", windows]]) {
    await write({});
    const absent = await api.loadTheme(themeDir, options);
    assert.equal(Object.hasOwn(absent.theme, "userTransparency"), false, `${name} must ignore package-supplied override`);
    const revisions = [];
    const fingerprints = [];
    for (const transparency of [0, 60, 100]) {
      await write({ test: { transparency } });
      const loaded = await api.loadTheme(themeDir, options);
      assert.equal(loaded.theme.userTransparency, transparency);
      const payload = name === "macOS"
        ? await api.loadPayload(themeDir, options)
        : await api.loadPayload(themeDir, loaded);
      revisions.push(payload.revision);
      fingerprints.push(loaded.fingerprint);
    }
    assert.equal(new Set(revisions).size, 3, `${name} preference changes must invalidate renderer revision`);
    if (name === "Windows") assert.equal(new Set(fingerprints).size, 3, "Polling must detect preference-only changes");
  }
  console.log("PASS: strict local appearance preferences, profiles, catalog, byte bounds, and legacy injector revisions");
} finally {
  await fs.rm(temp, { recursive: true, force: true });
}
