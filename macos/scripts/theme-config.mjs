import fs from "node:fs/promises";
import path from "node:path";
import { randomUUID } from "node:crypto";

const [mode, configPath, backupPath, appearanceArg] = process.argv.slice(2);
// Backup these keys so Restore can put them back. When the active theme pins an
// appearance (light|dark), install also pins Codex appearanceTheme to match —
// native token surfaces (dropdown/popover, #233) follow appearanceTheme, not the
// skin. "auto" themes restore the user's original line instead.
const settings = new Map([
  ["appearanceTheme", null],
  ["appearanceDarkCodeThemeId", null],
]);

if (!["install", "restore"].includes(mode) || !configPath || !backupPath) {
  throw new Error("Usage: theme-config.mjs <install|restore> <config-path> <backup-path> [appearance]");
}
const appearance = appearanceArg || "auto";
if (!["auto", "light", "dark"].includes(appearance)) {
  throw new Error(`Unsupported appearance "${appearanceArg}"; expected auto, light, or dark.`);
}

function tomlStructureForLine(line, state = { quote: null, multiline: false }) {
  let result = "";
  for (let index = 0; index < line.length; index += 1) {
    const character = line[index];
    if (state.quote) {
      if (!state.multiline && (character === "\r" || character === "\n")) {
        throw new Error("Refusing to rewrite TOML containing an unterminated string.");
      }
      if (state.quote === '"' && character === "\\") {
        if (!state.multiline && /[\r\n]/.test(line[index + 1] ?? "\n")) {
          throw new Error("Refusing to rewrite TOML containing an unterminated string.");
        }
        index += 1;
      } else if (character === state.quote) {
        if (!state.multiline) {
          state.quote = null;
        } else {
          let end = index;
          while (line[end] === character) end += 1;
          const count = end - index;
          if (count > 5) throw new Error("Refusing to rewrite malformed TOML multiline quotes.");
          if (count >= 3) {
            state.quote = null;
            state.multiline = false;
          }
          index = end - 1;
        }
      }
      continue;
    }
    if (character === '"' || character === "'") {
      state.quote = character;
      state.multiline = line.startsWith(character.repeat(3), index);
      if (state.multiline) index += 2;
    } else if (character === "#") {
      break;
    } else {
      result += character;
    }
  }
  if (state.quote && !state.multiline) {
    throw new Error("Refusing to rewrite TOML containing an unterminated string.");
  }
  return result;
}

function isTomlTableHeader(structure) {
  const value = structure.trim();
  if (value.startsWith("[[")) {
    return value.endsWith("]]")
      && !value.slice(2, -2).includes("[")
      && !value.slice(2, -2).includes("]");
  }
  return value.startsWith("[")
    && !value.startsWith("[[")
    && value.endsWith("]")
    && !value.slice(1, -1).includes("[")
    && !value.slice(1, -1).includes("]");
}

function updateTomlArrayDepth(structure, initialDepth) {
  let depth = initialDepth;
  for (const character of structure) {
    if (character === "[") depth += 1;
    if (character === "]") depth -= 1;
    if (depth < 0) {
      throw new Error("Refusing to rewrite TOML containing an unmatched array bracket.");
    }
  }
  return depth;
}

function tomlTableHeaders(content) {
  const headers = [];
  const lines = content.match(/[^\n]*\n|[^\n]+$/g) ?? [];
  let offset = 0;
  let arrayDepth = 0;
  let rootDesktopKey = false;
  const state = { quote: null, multiline: false };

  for (const line of lines) {
    const continuedString = state.quote !== null;
    const structure = tomlStructureForLine(line, state).trim();
    // `desktop.key = …` or `desktop = { … }` before any header already defines
    // the desktop table, so a [desktop] header must not be appended later.
    if (
      !continuedString && arrayDepth === 0 && headers.length === 0
      && /^\uFEFF?[\t ]*(?:desktop|"desktop"|'desktop')[\t ]*[.=]/.test(line)
    ) {
      rootDesktopKey = true;
    }
    if (arrayDepth === 0 && isTomlTableHeader(structure)) {
      headers.push({
        index: offset,
        bodyStart: offset + line.length,
        desktop: /^[\t ]*\[[\t ]*desktop[\t ]*\][\t ]*(?:#[^\r\n]*)?(?:\r?\n)?$/.test(line),
      });
    } else {
      const assignment = structure.indexOf("=");
      if (arrayDepth === 0 && assignment < 0) {
        if (structure.includes("[") || structure.includes("]")) {
          throw new Error("Refusing to rewrite malformed TOML array syntax.");
        }
      } else {
        const expression = arrayDepth > 0 ? structure : structure.slice(assignment + 1);
        arrayDepth = updateTomlArrayDepth(expression, arrayDepth);
      }
    }
    offset += line.length;
  }

  if (state.quote) throw new Error("Refusing to rewrite TOML containing an unterminated multiline string.");
  if (arrayDepth !== 0) {
    throw new Error("Refusing to rewrite TOML containing an unterminated array.");
  }
  return { headers, rootDesktopKey };
}

function desktopSection(content) {
  const { headers, rootDesktopKey } = tomlTableHeaders(content);
  const desktopHeaders = headers.filter((header) => header.desktop);
  if (desktopHeaders.length > 1) throw new Error("Refusing to rewrite multiple [desktop] tables.");
  const header = desktopHeaders[0];
  if (!header) return null;
  const position = headers.indexOf(header);
  const bodyEnd = headers[position + 1]?.index ?? content.length;
  return { bodyStart: header.bodyStart, bodyEnd, body: content.slice(header.bodyStart, bodyEnd), rootDesktopKey };
}

function addDesktopTable(content) {
  const updated = `${content.trimEnd()}\n\n[desktop]\n`;
  return { content: updated, section: desktopSection(updated) };
}

function assertCanAddDesktopTable(section) {
  if (section.rootDesktopKey) {
    throw new Error("Refusing to rewrite a desktop table defined by dotted keys or an inline table.");
  }
}

function settingLines(body, key) {
  const token = key.replace(/[.*+?^${}()|[\\]\\]/g, "\\$&");
  const assignmentPattern = new RegExp(`^${token}[\\t ]*=`);
  // Indented or quoted spellings are the same TOML key.
  const variantPattern = new RegExp(`^[\\t ]*(?:${token}|"${token}"|'${token}')[\\t ]*=`);
  const matches = [];
  const positions = [];
  let variants = 0;
  const state = { quote: null, multiline: false };
  let arrayDepth = 0;
  let offset = 0;
  for (const line of body.match(/[^\n]*\n|[^\n]+$/g) ?? []) {
    const continuedString = state.quote !== null;
    const structure = tomlStructureForLine(line, state);
    const assignment = structure.indexOf("=");
    const managed = !continuedString && arrayDepth === 0
      && assignmentPattern.test(structure);
    if (!managed && !continuedString && arrayDepth === 0 && variantPattern.test(line)) variants += 1;
    if (arrayDepth > 0 || assignment >= 0) {
      arrayDepth = updateTomlArrayDepth(arrayDepth > 0 ? structure : structure.slice(assignment + 1), arrayDepth);
    }
    if (managed) {
      if (state.quote || arrayDepth !== 0) throw new Error(`Refusing to rewrite multiline ${key} settings.`);
      matches.push(line.replace(/\r?\n$/, ""));
      positions.push({ index: offset, length: line.length });
    }
    offset += line.length;
  }
  if (matches.length > 1) throw new Error(`Refusing to rewrite duplicate ${key} settings.`);
  return { matches, positions, variants };
}

function validateBackup(backup) {
  if (
    backup?.schemaVersion !== 1
    || backup.platform !== "darwin"
    || backup.configPath !== configPath
    || !backup.values
    || typeof backup.values !== "object"
    || Array.isArray(backup.values)
  ) {
    throw new Error("Theme backup identity or schema does not match this config; nothing was restored.");
  }
  const expectedKeys = [...settings.keys()];
  const actualKeys = Object.keys(backup.values);
  if (
    actualKeys.length !== expectedKeys.length
    || actualKeys.some((key) => !settings.has(key))
    || expectedKeys.some((key) => !Object.hasOwn(backup.values, key))
  ) {
    throw new Error("Theme backup contains unexpected or missing settings; nothing was restored.");
  }
  for (const key of expectedKeys) {
    const line = backup.values[key];
    if (line === null) continue;
    const token = key.replace(/[.*+?^${}()|[\\]\\]/g, "\\$&");
    const assignment = new RegExp(`^${token}[\\t ]*=[\\t ]*[^\\r\\n\\u2028\\u2029]*$`, "u");
    if (
      typeof line !== "string"
      || /[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u2028\u2029]/u.test(line)
      || !assignment.test(line)
    ) {
      throw new Error(`Theme backup contains an invalid ${key} assignment; nothing was restored.`);
    }
  }
}

function replaceSetting(body, key, line) {
  const { positions, variants } = settingLines(body, key);
  if (variants && line !== null) {
    throw new Error(`Refusing to rewrite non-canonical ${key} settings.`);
  }
  const newline = body.includes("\r\n") ? "\r\n" : "\n";
  const match = positions[0];
  if (match) {
    return body.slice(0, match.index) + (line === null ? "" : `${line}${newline}`)
      + body.slice(match.index + match.length);
  }
  if (line === null) return body;
  const separator = body.length && !body.endsWith("\n") ? newline : "";
  return `${body}${separator}${line}${newline}`;
}

function desiredAppearanceLine(values) {
  return appearance === "auto" ? values.appearanceTheme ?? null : `appearanceTheme = "${appearance}"`;
}

function pinnedDesktopBody(section, line) {
  const body = replaceSetting(section.body, "appearanceTheme", line);
  if (body !== section.body) assertCanAddDesktopTable(section);
  return body;
}

async function atomicWrite(file, value, modeBits, expectedBytes = null, expectedStat = null) {
  const temporary = `${file}.${process.pid}.${randomUUID()}.tmp`;
  try {
    await fs.writeFile(temporary, value, { mode: modeBits, flag: "wx" });
    if (expectedBytes) await assertConfigUnchanged(expectedBytes, expectedStat);
    await fs.rename(temporary, file);
    await fs.chmod(file, modeBits);
  } finally {
    await fs.rm(temporary, { force: true }).catch(() => {});
  }
}

function decodeStrictUtf8(bytes, label) {
  const content = bytes.toString("utf8");
  if (!Buffer.from(content, "utf8").equals(bytes)) {
    throw new Error(`${label} is not valid UTF-8; nothing was changed.`);
  }
  if (content.includes("\0")) {
    throw new Error(`${label} contains NUL characters; nothing was changed.`);
  }
  return content;
}

async function acquireConfigLock() {
  const lockPath = `${configPath}.dream-skin.lock`;
  const deadline = Date.now() + 5000;
  while (true) {
    let created = false;
    try {
      await fs.mkdir(lockPath, { mode: 0o700 });
      created = true;
      await fs.writeFile(
        path.join(lockPath, "owner.json"),
        `${JSON.stringify({ pid: process.pid, createdAt: new Date().toISOString() })}\n`,
        { mode: 0o600, flag: "wx" },
      );
      return async () => fs.rm(lockPath, { recursive: true, force: true });
    } catch (error) {
      if (created) {
        await fs.rm(lockPath, { recursive: true, force: true }).catch(() => {});
        throw error;
      }
      if (error.code !== "EEXIST") {
        throw error;
      }
      const lockStat = await fs.lstat(lockPath).catch(() => null);
      if (lockStat?.isSymbolicLink() || (lockStat && !lockStat.isDirectory())) {
        throw new Error(`Unsafe config lock path: ${lockPath}`);
      }
      if (lockStat && Date.now() - lockStat.mtimeMs > 30000) {
        let ownerAlive = false;
        try {
          const owner = JSON.parse(await fs.readFile(path.join(lockPath, "owner.json"), "utf8"));
          if (Number.isSafeInteger(owner.pid) && owner.pid > 0) {
            try {
              process.kill(owner.pid, 0);
              ownerAlive = true;
            } catch (probeError) {
              ownerAlive = probeError.code === "EPERM";
            }
          }
        } catch {}
        if (!ownerAlive) {
          await fs.rm(lockPath, { recursive: true, force: true });
          continue;
        }
      }
      if (Date.now() >= deadline) {
        throw new Error("Another Dream Skin config operation is still running; try again shortly.");
      }
      await new Promise((resolve) => setTimeout(resolve, 100));
    }
  }
}

async function assertConfigUnchanged(expectedBytes, expectedStat = null) {
  const currentStat = await fs.lstat(configPath);
  if (
    currentStat.isSymbolicLink()
    || !currentStat.isFile()
    || (expectedStat && (currentStat.dev !== expectedStat.dev || currentStat.ino !== expectedStat.ino))
  ) {
    throw new Error("Codex config file identity changed during this operation; nothing was overwritten.");
  }
  const currentBytes = await fs.readFile(configPath);
  if (!currentBytes.equals(expectedBytes)) {
    throw new Error("Codex config changed during this operation; nothing was overwritten.");
  }
}

async function main() {
  let originalBytes;
  let content;
  try {
    originalBytes = await fs.readFile(configPath);
    content = decodeStrictUtf8(originalBytes, "Codex config");
  } catch (error) {
    if (error.code === "ENOENT") throw new Error(`Codex config not found: ${configPath}`);
    throw error;
  }

  const originalStat = await fs.lstat(configPath);
  if (originalStat.isSymbolicLink() || !originalStat.isFile()) {
    throw new Error("Codex config must be a regular file, not a symbolic link.");
  }
  let section = desktopSection(content);

  if (mode === "install") {
    if (!section) ({ content, section } = addDesktopTable(content));
    try {
      await fs.access(backupPath);
    } catch {
      const values = {};
      for (const key of settings.keys()) {
        const { matches } = settingLines(section.body, key);
        values[key] = matches[0] ?? null;
      }
      // Fail before saving a backup when the config cannot be rewritten.
      pinnedDesktopBody(section, desiredAppearanceLine(values));
      const backup = {
        schemaVersion: 1,
        platform: "darwin",
        createdAt: new Date().toISOString(),
        configPath,
        values,
      };
      await fs.mkdir(path.dirname(backupPath), { recursive: true, mode: 0o700 });
      await assertConfigUnchanged(originalBytes, originalStat);
      await atomicWrite(backupPath, `${JSON.stringify(backup, null, 2)}\n`, 0o600);
    }

    // Pin appearanceTheme while a fixed-appearance theme is active; "auto"
    // writes the pre-install line back so the user's own choice returns.
    const backup = JSON.parse(decodeStrictUtf8(await fs.readFile(backupPath), "Theme backup"));
    validateBackup(backup);
    const body = pinnedDesktopBody(section, desiredAppearanceLine(backup.values));
    if (body !== section.body) {
      const updated = content.slice(0, section.bodyStart) + body + content.slice(section.bodyEnd);
      await assertConfigUnchanged(originalBytes, originalStat);
      await atomicWrite(configPath, updated, originalStat.mode & 0o777, originalBytes, originalStat);
    }
    console.log(appearance === "auto"
      ? "Saved base-theme backup; left Codex appearanceTheme at the user's own value (auto theme adapts to either shell)."
      : `Saved base-theme backup; pinned Codex appearanceTheme = "${appearance}" to match the theme (Restore puts the original back).`);
    return;
  }

  let backup;
  try {
    const backupBytes = await fs.readFile(backupPath);
    backup = JSON.parse(decodeStrictUtf8(backupBytes, "Theme backup"));
  } catch (error) {
    if (error.code === "ENOENT") throw new Error("No selective pre-install theme backup is available.");
    throw new Error(`Could not read the theme backup: ${error.message}`);
  }
  validateBackup(backup);
  if (!section) {
    const hasSavedSetting = [...settings.keys()].some((key) => backup.values[key]);
    if (!hasSavedSetting) {
      await assertConfigUnchanged(originalBytes, originalStat);
      await fs.unlink(backupPath);
      console.log("Restored the saved base-theme keys.");
      return;
    }
    ({ content, section } = addDesktopTable(content));
    assertCanAddDesktopTable(section);
  }
  let body = section.body;
  for (const key of settings.keys()) body = replaceSetting(body, key, backup.values[key] ?? null);
  const restored = content.slice(0, section.bodyStart) + body + content.slice(section.bodyEnd);
  await assertConfigUnchanged(originalBytes, originalStat);
  await atomicWrite(configPath, restored, originalStat.mode & 0o777, originalBytes, originalStat);
  await fs.unlink(backupPath);
  console.log("Restored the saved base-theme keys.");
}

const releaseLock = await acquireConfigLock();
try {
  await main();
} finally {
  await releaseLock();
}
