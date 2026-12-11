import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

export function themePreferencesPath(platform = process.platform, env = process.env, home = os.homedir()) {
  const stateRoot = platform === "win32"
    ? path.join(env.LOCALAPPDATA || path.join(home, "AppData", "Local"), "CodexDreamSkin")
    : path.join(home, "Library", "Application Support", "CodexDreamSkinStudio");
  return path.join(stateRoot, "theme-preferences.json");
}

const MAX_BYTES = 256 * 1024;
const warned = new Set();
const SURFACE_KEYS = new Set(["composer", "composerFocused", "sidebar", "message", "messageFocused"]);
const COLOR_KEYS = new Set(["overlayColor", "textColor", "mutedColor", "composerColor", "menuColor", "accentColor", "caretColor"]);
const NUMBER_LIMITS = new Map([
  ["overlayOpacity", 100], ["composerBlur", 60], ["menuBlur", 60], ["menuTransparency", 100], ["borderOpacity", 100], ["imageFocusX", 100], ["imageFocusY", 100], ["imageZoom", 200],
]);
const SHELLS = new Set(["auto", "light", "dark"]);
const PRESETS = new Set([
  "author", "hacker-green", "heavy-frost", "night-glaze", "readability-first", "true-color", "purple-mood",
]);
const PROFILE_FIELDS = new Set([
  "transparency", "surfaceTransparency", "transparencyEnabled", "followTheme", "appearanceOverrides",
]);
const ENTRY_FIELDS = new Set([...PROFILE_FIELDS, "appearancePreset", "appearancePresetEditable"]);

function invalid() {
  throw new Error("invalid preferences");
}

function object(value) {
  return value !== null && typeof value === "object"
    && (Object.getPrototypeOf(value) === Object.prototype || Object.getPrototypeOf(value) === null);
}

function exactKeys(value, allowed, required = []) {
  if (!object(value) || Object.keys(value).some((key) => !allowed.has(key))
    || required.some((key) => !Object.hasOwn(value, key))) invalid();
}

function number(value, maximum = 100, minimum = 0) {
  if (typeof value !== "number" || !Number.isFinite(value) || value < minimum || value > maximum) invalid();
}

function validateEntry(entry, { profile = false } = {}) {
  exactKeys(entry, profile ? PROFILE_FIELDS : ENTRY_FIELDS);
  if (!profile && !Object.keys(entry).some((key) => key !== "appearancePresetEditable")) invalid();
  if (Object.hasOwn(entry, "transparency")) number(entry.transparency);
  for (const key of ["transparencyEnabled", "followTheme", "appearancePresetEditable"]) {
    if (Object.hasOwn(entry, key) && typeof entry[key] !== "boolean") invalid();
  }
  if (Object.hasOwn(entry, "surfaceTransparency")) {
    exactKeys(entry.surfaceTransparency, SURFACE_KEYS);
    if (Object.keys(entry.surfaceTransparency).length === 0) invalid();
    for (const value of Object.values(entry.surfaceTransparency)) number(value);
  }
  if (Object.hasOwn(entry, "appearanceOverrides")) {
    const appearance = entry.appearanceOverrides;
    exactKeys(appearance, new Set([...COLOR_KEYS, ...NUMBER_LIMITS.keys(), "shell"]));
    if (Object.keys(appearance).length === 0) invalid();
    for (const [key, value] of Object.entries(appearance)) {
      if (COLOR_KEYS.has(key)) {
        if (typeof value !== "string" || !/^#[0-9a-f]{6}$/i.test(value)) invalid();
      } else if (key === "shell") {
        if (!SHELLS.has(value)) invalid();
      } else number(value, NUMBER_LIMITS.get(key), key === "imageZoom" ? 100 : 0);
    }
  }
  if (Object.hasOwn(entry, "appearancePreset") && !PRESETS.has(entry.appearancePreset)) invalid();
}

function validateProfileLibrary(library) {
  exactKeys(library, new Set(["profiles", "selected"]), ["profiles"]);
  if (!object(library.profiles) || Object.keys(library.profiles).length > 32) invalid();
  const names = new Set();
  for (const [name, settings] of Object.entries(library.profiles)) {
    if (!name.length || name.length > 64 || name.trim() !== name || name.normalize("NFC") !== name
      || /[\p{Cc}\p{Cf}]/u.test(name)) invalid();
    const folded = name.replace(/[A-Z]/g, (letter) => letter.toLowerCase());
    if (names.has(folded)) invalid();
    names.add(folded);
    validateEntry(settings, { profile: true });
  }
  if (Object.hasOwn(library, "selected")
    && (typeof library.selected !== "string" || !Object.hasOwn(library.profiles, library.selected))) invalid();
}

export function validateThemePreferences(data) {
  exactKeys(data, new Set(["schemaVersion", "themes", "appearanceProfiles"]), ["schemaVersion", "themes"]);
  if (data.schemaVersion !== 1 || !object(data.themes)) invalid();
  for (const entry of Object.values(data.themes)) validateEntry(entry);
  if (Object.hasOwn(data, "appearanceProfiles")) {
    if (!object(data.appearanceProfiles)) invalid();
    for (const library of Object.values(data.appearanceProfiles)) validateProfileLibrary(library);
  }
  return data;
}

export function serializeThemePreferences(data) {
  validateThemePreferences(data);
  const source = `${JSON.stringify(data, null, 2)}\n`;
  if (Buffer.byteLength(source, "utf8") > MAX_BYTES) invalid();
  return source;
}

export function validateAppearancePresets(data) {
  exactKeys(data, PRESETS, [...PRESETS]);
  for (const entry of Object.values(data)) {
    exactKeys(entry, new Set(["transparency", "surfaceTransparency", "appearanceOverrides"]),
      ["transparency", "surfaceTransparency", "appearanceOverrides"]);
    validateEntry(entry);
    exactKeys(entry.surfaceTransparency, SURFACE_KEYS, [...SURFACE_KEYS]);
  }
  return data;
}

export async function readThemePreferences(themeId, {
  preferencesPath = themePreferencesPath(),
  warn = (message) => console.error(message),
} = {}) {
  let handle;
  try {
    handle = await fs.open(preferencesPath, "r");
    const stat = await handle.stat();
    if (!stat.isFile() || stat.size > MAX_BYTES) throw new Error("invalid preferences");
    const bytes = Buffer.alloc(MAX_BYTES + 1);
    let length = 0;
    while (length < bytes.length) {
      const result = await handle.read(bytes, length, bytes.length - length, null);
      if (!result.bytesRead) break;
      length += result.bytesRead;
    }
    if (length > MAX_BYTES) throw new Error("invalid preferences");
    const data = validateThemePreferences(JSON.parse(bytes.subarray(0, length).toString("utf8")));
    warned.delete(preferencesPath);
    return Object.hasOwn(data.themes, themeId) ? data.themes[themeId] : {};
  } catch (error) {
    if (error.code !== "ENOENT" && !warned.has(preferencesPath)) {
      warned.add(preferencesPath);
      warn("[dream-skin] Local theme preferences unavailable or invalid; using theme defaults.");
    }
    return {};
  } finally {
    await handle?.close();
  }
}

export async function readThemeTransparency(themeId, options) {
  return (await readThemePreferences(themeId, options)).transparency;
}
