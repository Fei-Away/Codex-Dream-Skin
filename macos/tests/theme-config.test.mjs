import assert from "node:assert/strict";
import fs from "node:fs/promises";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const script = path.resolve(here, "../scripts/theme-config.mjs");
const tempRoot = await fs.mkdtemp(path.join("/tmp", "codex-dream-skin-config-"));

function runThemeConfig(mode, config, backup, appearance = "auto") {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [script, mode, config, backup, appearance], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => { stdout += chunk; });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.once("error", reject);
    child.once("close", (code) => {
      if (code === 0) resolve(stdout);
      else reject(new Error(stderr || `theme-config exited with ${code}`));
    });
  });
}

async function assertRejectedWithoutWrites(label, content, expectedError = /TOML|array|multiline/i) {
  const config = path.join(tempRoot, `${label}.toml`);
  const backup = path.join(tempRoot, `${label}-backup.json`);
  await fs.writeFile(config, content);
  await assert.rejects(runThemeConfig("install", config, backup, "dark"), expectedError);
  assert.equal(await fs.readFile(config, "utf8"), content);
  await assert.rejects(fs.access(backup), { code: "ENOENT" });
  await assert.rejects(fs.access(`${config}.dream-skin.lock`), { code: "ENOENT" });
}

async function assertRoundTrip(label, original, appearance = "dark", appearanceLine = 'appearanceTheme = "system"') {
  const config = path.join(tempRoot, `${label}.toml`);
  const backup = path.join(tempRoot, `${label}-backup.json`);
  await fs.writeFile(config, original);
  await runThemeConfig("install", config, backup, appearance);
  const expected = appearance === "auto" ? original
    : original.replace(appearanceLine, `appearanceTheme = "${appearance}"`);
  assert.equal(await fs.readFile(config, "utf8"), expected, label);
  await runThemeConfig("restore", config, backup);
  assert.deepEqual(await fs.readFile(config), Buffer.from(original), label);
  await assert.rejects(fs.access(backup), { code: "ENOENT" });
  await assert.rejects(fs.access(`${config}.dream-skin.lock`), { code: "ENOENT" });
}

try {
  const config = path.join(tempRoot, "multiline-arrays.toml");
  const backup = path.join(tempRoot, "multiline-arrays-backup.json");
  const original = `model = "gpt-5"
features = [
  "hash # stays inside the string",
  "brackets [stay] inside the string", # ignored comment brackets []
  ["nested", "array"],
]

[desktop]
rows = [
  ["one", "two"], # an unrelated desktop array
  ["three", "[desktop]"],
]
appearanceTheme = "system"
appearanceDarkCodeThemeId = "vscode-dark"
keepMe = true

[mcp_servers.example]
args = [
  "--flag",
  "value#with-hash",
]
`;
  await fs.writeFile(config, original);

  await runThemeConfig("install", config, backup, "dark");
  const installed = await fs.readFile(config, "utf8");
  assert.equal(
    installed,
    original.replace('appearanceTheme = "system"', 'appearanceTheme = "dark"'),
  );
  const saved = JSON.parse(await fs.readFile(backup, "utf8"));
  assert.deepEqual(saved.values, {
    appearanceTheme: 'appearanceTheme = "system"',
    appearanceDarkCodeThemeId: 'appearanceDarkCodeThemeId = "vscode-dark"',
  });

  await runThemeConfig("restore", config, backup);
  assert.equal(await fs.readFile(config, "utf8"), original);
  await assert.rejects(fs.access(backup), { code: "ENOENT" });

  for (const header of ["[desktop]", "[desktop] # preferences"]) {
    await fs.writeFile(config, header);
    await runThemeConfig("install", config, backup, "dark");
    assert.equal(await fs.readFile(config, "utf8"), `${header}\nappearanceTheme = "dark"`);
    await runThemeConfig("restore", config, backup);
    assert.equal(await fs.readFile(config, "utf8"), header);
  }
  await assertRoundTrip("no-final-newline", '[desktop]\r\nappearanceTheme = "system"');

  await assertRejectedWithoutWrites(
    "unterminated-array",
    'features = [\n  "one",\n\n[desktop]\nappearanceTheme = "system"\n',
  );
  await assertRejectedWithoutWrites(
    "unmatched-array-bracket",
    'features = ]\n\n[desktop]\nappearanceTheme = "system"\n',
  );
  await assertRejectedWithoutWrites(
    "multiline-managed-setting",
    '[desktop]\nappearanceTheme = [\n  "dark",\n]\n',
  );

  const desktop = '[desktop]\nappearanceTheme = "system"\nappearanceDarkCodeThemeId = "vscode-dark"\n';
  const strings = [
    ["basic", '"""line one\nline two"""'],
    ["literal", "'''line one\nline two'''"],
    ["single-line-basic", '"""one line"""'],
    ["single-line-literal", "'''one line'''"],
    ["empty-basic", '""""""'],
    ["empty-literal", "''''''"],
    ["four-basic-quotes", '"""one " and two "" and last """"'],
    ["five-basic-quotes", '"""one " and two "" and last """""'],
    ["four-literal-quotes", "'''one ' and two '' and last ''''"],
    ["five-literal-quotes", "'''one ' and two '' and last '''''"],
    ["escaped-quote", '"""escaped \\"""\n[desktop]\nappearanceTheme = "fake"\nend"""'],
    ["even-backslashes", '"""ends with \\\\\"""'],
    ["continuation", '"""one \\  \n   two"""'],
    ["fake-structure", '"""\n[desktop]\nappearanceTheme = "fake"\n# "" in text\n[ ] ] ]\nend"""'],
    ["opposite-quotes", '"""text \'\'\' [desktop] # comment-like text"""'],
    ["literal-backslash", "'''text \\'''"],
  ];
  for (const [label, value] of strings) {
    await assertRoundTrip(`root-${label}`, `notes = ${value}\n${desktop}`);
    await assertRoundTrip(`root-array-${label}`, `args = [\n${value},\n]\n${desktop}`);
    await assertRoundTrip(`mcp-${label}`, `${desktop}\n[mcp_servers.example]\nargs = ["--flag", ${value}]\n`);
    await assertRoundTrip(`desktop-${label}`, `${desktop}notes = ${value}\nkeep = true\n`);
  }
  await assertRoundTrip("triple-quotes-in-comment", `# """ and '''\n${desktop}# """\n`, "light");
  await assertRoundTrip("triple-quotes-in-ordinary-string", `notes = '\"\"\"'\n${desktop}`, "auto");
  await assertRoundTrip("multiline-auto", `notes = """one\ntwo"""\n${desktop}`, "auto");
  await assertRoundTrip("multiline-crlf", `notes = """one\ntwo"""\n${desktop}`.replaceAll("\n", "\r\n"));
  await assertRoundTrip("multiline-bom", `\uFEFFnotes = '''one\ntwo'''\n${desktop}`);
  await assertRoundTrip("fake-managed-before-real", `[desktop]\nnotes = """\nappearanceTheme = "fake"\nend"""\nappearanceTheme = "system"\n`);
  await assertRoundTrip("managed-one-line-triple", '[desktop]\nappearanceTheme = """system"""\n', "auto");
  await assertRoundTrip("managed-one-line-triple-dark", '[desktop]\nappearanceTheme = """system"""\n', "dark", 'appearanceTheme = """system"""');
  await assertRoundTrip("no-desktop-auto", 'notes = """one\n[desktop]\nend"""\n', "auto");

  const addedConfig = path.join(tempRoot, "added-after-install.toml");
  const addedBackup = path.join(tempRoot, "added-after-install-backup.json");
  await fs.writeFile(addedConfig, desktop);
  await runThemeConfig("install", addedConfig, addedBackup, "dark");
  const addition = '\n[mcp_servers.example]\nargs = ["""one\ntwo"""]\n';
  await fs.appendFile(addedConfig, addition);
  await runThemeConfig("restore", addedConfig, addedBackup);
  assert.equal(await fs.readFile(addedConfig, "utf8"), desktop + addition);

  await fs.writeFile(addedConfig, desktop + addition);
  await runThemeConfig("install", addedConfig, addedBackup, "dark");
  await runThemeConfig("install", addedConfig, addedBackup, "light");
  assert.equal(await fs.readFile(addedConfig, "utf8"), (desktop + addition).replace('appearanceTheme = "system"', 'appearanceTheme = "light"'));
  await runThemeConfig("install", addedConfig, addedBackup, "auto");
  assert.equal(await fs.readFile(addedConfig, "utf8"), desktop + addition);
  await runThemeConfig("restore", addedConfig, addedBackup);
  assert.equal(await fs.readFile(addedConfig, "utf8"), desktop + addition);

  const noDesktop = path.join(tempRoot, "no-desktop.toml");
  const noDesktopBackup = path.join(tempRoot, "no-desktop-backup.json");
  const noDesktopOriginal = 'notes = """one\n[desktop]\nappearanceTheme = "fake"\nend"""\n';
  await fs.writeFile(noDesktop, noDesktopOriginal);
  await runThemeConfig("install", noDesktop, noDesktopBackup, "dark");
  assert.equal(await fs.readFile(noDesktop, "utf8"), `${noDesktopOriginal}\n[desktop]\nappearanceTheme = "dark"\n`);
  await runThemeConfig("restore", noDesktop, noDesktopBackup);
  assert.equal(await fs.readFile(noDesktop, "utf8"), `${noDesktopOriginal}\n[desktop]\n`);

  for (const [label, value] of [
    ["unterminated-basic", '"""one\ntwo'],
    ["unterminated-literal", "'''one\ntwo"],
    ["escaped-delimiter", '"""one \\"""'],
    ["too-many-closing-quotes", '"""one""""""'],
    ["unterminated-ordinary", '"one\ntwo"'],
  ]) {
    await assertRejectedWithoutWrites(label, `notes = ${value}\n${desktop}`);
  }
  await assertRejectedWithoutWrites("managed-multiline-basic", '[desktop]\nappearanceTheme = """one\ntwo"""\n');
  await assertRejectedWithoutWrites("managed-multiline-literal", "[desktop]\nappearanceDarkCodeThemeId = '''one\ntwo'''\n");
  await assertRejectedWithoutWrites("duplicate-desktop-after-string", `notes = """one\ntwo"""\n${desktop}\n[desktop]\n`, /multiple \[desktop\] tables/);
  await assertRejectedWithoutWrites("duplicate-setting-after-string", `${desktop}notes = """one\ntwo"""\nappearanceTheme = "light"\n`, /duplicate appearanceTheme/);

  await fs.writeFile(addedConfig, desktop);
  await runThemeConfig("install", addedConfig, addedBackup, "dark");
  await fs.appendFile(addedConfig, '\nnotes = """unfinished\n');
  const failedConfig = await fs.readFile(addedConfig);
  const failedBackup = await fs.readFile(addedBackup);
  await assert.rejects(runThemeConfig("restore", addedConfig, addedBackup), /unterminated multiline string/);
  assert.deepEqual(await fs.readFile(addedConfig), failedConfig);
  assert.deepEqual(await fs.readFile(addedBackup), failedBackup);
  await assert.rejects(fs.access(`${addedConfig}.dream-skin.lock`), { code: "ENOENT" });

  console.log("PASS: theme config preserves multiline strings, comments and arrays, restores exact bytes, and rejects unsafe structures without writes.");
} finally {
  await fs.rm(tempRoot, { recursive: true, force: true });
}
