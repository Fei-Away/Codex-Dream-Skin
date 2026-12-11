import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import vm from "node:vm";
import { fileURLToPath } from "node:url";
import { loadPayload } from "../scripts/injector.mjs";
import { cssPredicateManifest } from "../../tools/css-predicate-cache.mjs";
import { runRendererRuntimeTest } from "../../tools/renderer-runtime.test.mjs";

const root = fileURLToPath(new URL("../../", import.meta.url));
const temporary = await fs.mkdtemp(path.join(os.tmpdir(), "dream-skin-editor-"));
const read = (relative) => fs.readFile(path.join(root, relative), "utf8");
const template = await read("runtime/renderer-inject.js");
const selectors = JSON.parse(await read("tools/selectors.json"));
const presets = JSON.parse(await read("runtime/appearance-presets.json"));
const preferencesPath = path.join(temporary, "preferences.json");
await fs.copyFile(path.join(root, "macos/assets/portal-hero.png"), path.join(temporary, "background.png"));
await fs.writeFile(path.join(temporary, "theme.json"), JSON.stringify({
  schemaVersion: 1, id: "fixture", image: "background.png", colorMode: "explicit",
  colors: { panel: "#20304080", background: "#18283844", text: "#ebf0ff" },
}));
await fs.writeFile(path.join(temporary, "theme.css"), '[data-ds-part="sidebar"] { background-color: #20406080; }');
const loaded = await loadPayload(temporary, { preferencesPath });
const marker = "((cssText, artDataUrl, themeConfig) => {";
const captured = vm.runInNewContext(loaded.payload.replace(marker,
  `${marker}\nreturn { cssText, artDataUrl, themeConfig };`));
const compiled = template
  .replace("__DREAM_SKIN_SELECTORS_JSON__", () => JSON.stringify({
    schema: selectors.schema, selectors: selectors.selectors.map(({ key, selector, tier, scope, required }) =>
      ({ key, selector, tier, scope, required: Boolean(required) })), stableTestids: selectors.stableTestids,
  }))
  .replace("__DREAM_SKIN_CSS_PREDICATES_JSON__", () => JSON.stringify(cssPredicateManifest(captured.cssText)))
  .replace("__DREAM_SKIN_APPEARANCE_PRESETS_JSON__", () => JSON.stringify(presets));
const payload = (entry = {}) => {
  const theme = { ...captured.themeConfig };
  for (const [key, destination] of Object.entries({ transparency: "userTransparency", surfaceTransparency: "userSurfaceTransparency",
    appearanceOverrides: "userAppearanceOverrides", appearancePreset: "userAppearancePreset", appearancePresetEditable: "userAppearancePresetEditable",
    transparencyEnabled: "transparencyEnabled", followTheme: "followTheme" })) theme[destination] = entry[key];
  const values = {
    CSS: captured.cssText, ART: captured.artDataUrl, THEME: theme, VERSION: "test", STYLE_REVISION: "css-test", PAYLOAD_REVISION: "editor-revision",
  };
  return compiled.replace(/__DREAM_SKIN_([A-Z_]+)_JSON__/g, (token, key) => {
    assert.ok(Object.hasOwn(values, key), token);
    return JSON.stringify(values[key]);
  });
};

test("canonical editor renderer preserves the production runtime fixture matrix", async () => {
  const assets = path.join(temporary, "assets");
  await fs.mkdir(assets);
  await fs.writeFile(path.join(assets, "renderer-inject.js"), compiled);
  for (const file of ["appearance-presets.json", "dream-skin.css"]) {
    await fs.copyFile(path.join(root, "macos/assets", file), path.join(assets, file));
  }
  await runRendererRuntimeTest(assets);
});

function browserCases() {
  const results = [];
  const equal = (actual, expected, reason = "") => {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw Error(`${reason}: ${JSON.stringify(actual)} != ${JSON.stringify(expected)}`);
  };
  const suite = (name, callback) => {
    try { callback(); results.push({ name, error: null }); }
    catch (error) { results.push({ name, error: error.stack }); }
  };
  const state = () => window.__CODEX_DREAM_SKIN_STATE__;
  const ui = () => document.querySelector("[data-dream-appearance-editor]")?.shadowRoot;
  const click = (label) => {
    const control = [...ui().querySelectorAll("button")].find((node) => node.textContent === label && !node.closest(".confirmation"));
    if (!control) throw Error(`Missing button ${label}`);
    control.click();
  };
  const set = (identifier, value) => {
    const input = ui().getElementById(identifier);
    if (!input) throw Error(`Missing input ${identifier}`);
    input.value = value;
    input.dispatchEvent(new Event(input.tagName === "SELECT" ? "change" : "input", { bubbles: true }));
  };
  const snapshot = () => ({ style: Object.fromEntries([...document.documentElement.style].filter((key) => key !== "--dream-skin-art")
    .sort().map((key) => [key, document.documentElement.style.getPropertyValue(key)])),
    appearance: document.documentElement.getAttribute("data-dream-appearance"),
    shell: document.documentElement.getAttribute("data-dream-shell") });
  const initialize = (entry = {}) => {
    state()?.cleanup();
    document.body.innerHTML = `<aside class="app-shell-left-panel"><button id="navigation">Fixture navigation</button></aside>
      <main class="main-surface"><div data-message-author-role="user"><button id="message-action">Fixture action</button></div>
      <div class="composer-surface-chrome"><textarea id="composer-input"></textarea><button id="send">Send fixture</button></div>
      <button id="outside">Outside registered parts</button></main>`;
    window.fixtureActions = [];
    for (const button of document.querySelectorAll("button")) button.addEventListener("click", () => window.fixtureActions.push(button.id));
    window.eval(window.fixturePayloads(entry));
    return snapshot();
  };
  let sequence = 0;
  const open = (entry = {}, overrides = {}) => state().openAppearanceEditor({
    token: `fixture_${++sequence}`, themeID: "fixture", revision: "editor-revision", language: "en", entry, ...overrides,
  });
  const value = (property) => document.documentElement.style.getPropertyValue(property);

  suite("opens only on explicit bound requests and rejects malformed entries", () => {
    initialize();
    equal(ui(), undefined);
    for (const options of [{ themeID: "wrong" }, { revision: "old" }, { token: "" }, { token: "x".repeat(129) },
      { language: "fr" }, { entry: { path: "/tmp/bad" } }, { entry: { appearanceOverrides: { sidebarBlur: 2 } } },
      { entry: { surfaceTransparency: { message: 101 } } }, { entry: { transparency: null } },
      { entry: { appearanceOverrides: { composerBlur: 61 } } }]) equal(open({}, options), false);
    document.querySelector("#outside").focus();
    equal(open(), true);
    equal(document.activeElement.id, "outside", "opening does not steal focus");
    equal(open({}, { token: state().appearanceEditor.token }), false);
    state().appearanceEditor.close();
  });
  suite("registered picking prevents native app actions; interaction restores click and real focus", () => {
    initialize();
    for (const node of [document.querySelector("[data-message-author-role]"), document.querySelector("#composer-input")]) {
      for (const property of ["textContent", "innerText"]) Object.defineProperty(node, property,
        { configurable: true, get() { throw Error("Editor must not read conversation content"); } });
    }
    open();
    const composer = document.querySelector("#composer-input");
    for (const identifier of ["navigation", "message-action", "send"]) {
      const target = document.getElementById(identifier);
      for (const type of ["pointerdown", "mousedown", "click", "dblclick"]) {
        const event = new MouseEvent(type, { bubbles: true, composed: true, cancelable: true });
        equal(target.dispatchEvent(event), false, type);
      }
    }
    equal(window.fixtureActions, []);
    equal(ui().getElementById("editor-area").value, "composer");
    equal(ui().querySelectorAll('[id*="Blur"]').length, 1);
    document.getElementById("outside").click();
    equal(window.fixtureActions, ["outside"]);
    click("Try the app");
    equal(document.querySelector("[data-dream-editor-picked]"), null);
    composer.focus();
    equal(document.activeElement, composer);
    document.getElementById("send").click();
    equal(window.fixtureActions, ["outside", "send"]);
    const escape = new KeyboardEvent("keydown", { key: "Escape", bubbles: true, composed: true, cancelable: true });
    equal(composer.dispatchEvent(escape), true);
    equal(Boolean(ui()), true, "Escape in real composer is untouched in interaction mode");
    state().appearanceEditor.close();
    document.getElementById("navigation").click();
    equal(window.fixtureActions, ["outside", "send", "navigation"]);
  });
  suite("preview uses exactly persisted computations, retains inherited values and never persists", () => {
    const entry = { transparency: 46, surfaceTransparency: { sidebar: 62, message: 68, messageFocused: 72, composer: 38, composerFocused: 52 },
      transparencyEnabled: true, followTheme: false, appearancePresetEditable: true,
      appearanceOverrides: { overlayOpacity: 21, textColor: "#edf2ff", mutedColor: "#aabbee", menuBlur: 17, composerBlur: 9, shell: "dark" } };
    const baseline = initialize(entry);
    const storage = JSON.stringify({ ...localStorage });
    const original = JSON.stringify(entry);
    open(entry);
    set("editor-area", "composer");
    set("editor-composer", "73"); set("editor-composerFocused", "91"); set("editor-composerBlur", "23");
    state().ensure();
    equal(value("--ds-composer-alpha"), "0.27"); equal(value("--ds-composer-focused-alpha"), "0.09");
    equal(value("--ds-composer-override-blur"), "blur(23px)"); equal(value("--ds-menu-override-blur"), "blur(17px)");
    equal(JSON.stringify(entry), original);
    equal(JSON.stringify({ ...localStorage }), storage);
    click("Save");
    const savedEntry = state().appearanceEditor.takeMessage().entry;
    const preview = snapshot();
    state().appearanceEditor.resolveSave({ saved: true });
    initialize(savedEntry);
    equal(snapshot(), preview, "native-shaped entry renders identically after reinjection");
    open(savedEntry); set("editor-overlayOpacity", "92"); set("editor-textColor", "#abcdef");
    state().appearanceEditor.close(); equal(snapshot(), preview);
    initialize(); const authored = snapshot(); open();
    equal(ui().querySelector(".value").textContent, "Inherited");
    set("editor-transparency", "100"); state().appearanceEditor.close(); equal(snapshot(), authored);
    equal(baseline.shell, "dark");
  });
  suite("one bounded full save waits for native acknowledgement; failures retain draft and success keeps preview", () => {
    initialize(); open(); click("Save");
    equal(state().appearanceEditor.takeMessage(), { kind: "save", entry: {} }, "untouched inheritance must remain empty");
    state().appearanceEditor.resolveSave({ saved: true });
    open(); set("editor-accentColor", "#abcdef");
    [...ui().querySelectorAll("button")].find((node) => node.getAttribute("aria-label") === "Accent color: inherit").click();
    click("Save");
    equal(state().appearanceEditor.takeMessage(), { kind: "save", entry: {} }, "clearing the last override must not leave an invalid preset flag");
    state().appearanceEditor.resolveSave({ saved: true });
    initialize(); open(); const editor = state().appearanceEditor;
    set("editor-transparency", "64"); click("Save"); ui().querySelector(".panel footer .primary").click();
    const save = editor.takeMessage(); equal(save.kind, "save"); equal(save.entry.transparency, 64);
    equal(Object.keys(save).sort(), ["entry", "kind"]); equal(editor.takeMessage(), null);
    equal(JSON.stringify(save).length < 4096, true);
    equal([...ui().querySelectorAll("button, input, select")].every((node) => node.disabled), true);
    const preview = snapshot(); set("editor-transparency", "10"); equal(snapshot(), preview);
    editor.resolveSave({ saved: false, message: "Settings changed externally. Retry Save." });
    equal(ui().querySelector('[role="status"]').textContent, "Settings changed externally. Retry Save.");
    equal(ui().getElementById("editor-transparency").value, "64");
    click("Save"); equal(editor.takeMessage().entry.transparency, 64);
    editor.resolveSave({ saved: true }); equal(ui(), undefined); equal(snapshot(), preview);
    editor.close(); editor.resolveSave({ saved: false }); equal(editor.takeMessage(), null);
  });
  suite("dirty close offers accessible save/discard/continue; cancellation restores baseline", () => {
    const baseline = initialize(); open(); const editor = state().appearanceEditor;
    set("editor-transparency", "81"); click("Close");
    const confirmation = ui().querySelector(".confirmation");
    equal(confirmation.matches(":modal"), true);
    equal(Boolean(confirmation.getAttribute("aria-labelledby")), true);
    equal(ui().activeElement.textContent, "Continue editing");
    [...confirmation.querySelectorAll("button")].find((node) => node.textContent === "Continue editing").click();
    equal(confirmation.open, false); equal(value("--ds-user-surface-alpha"), "0.19");
    click("Close"); [...confirmation.querySelectorAll("button")].find((node) => node.textContent === "Discard").click();
    equal(ui(), undefined); equal(snapshot(), baseline); equal(editor.takeMessage(), { kind: "cancel" }); equal(editor.takeMessage(), null);
    open(); set("editor-transparency", "37"); click("Cancel");
    [...ui().querySelector(".confirmation").querySelectorAll("button")].find((node) => node.textContent === "Save").click();
    equal(state().appearanceEditor.takeMessage().kind, "save"); state().appearanceEditor.resolveSave({ saved: true });
  });
  suite("expanded profile fields survive edits; reset removes optional overrides without stale styles", () => {
    const entry = { ...window.fixturePresets["heavy-frost"], appearancePreset: "heavy-frost", appearancePresetEditable: true };
    initialize(entry); open(entry); set("editor-area", "composer"); set("editor-composerBlur", "19");
    click("Save"); const editor = state().appearanceEditor; const proposed = editor.takeMessage().entry;
    equal(proposed.appearancePreset, undefined); equal(proposed.appearancePresetEditable, undefined);
    equal(proposed.appearanceOverrides.menuBlur, 36); equal(proposed.surfaceTransparency.sidebar, 100);
    equal(proposed.transparency, 100); equal(proposed.appearanceOverrides.composerBlur, 19);
    editor.resolveSave({ saved: false });
    [...ui().querySelectorAll("button")].find((node) => node.getAttribute("aria-label") === "Blur: inherit").click();
    equal(value("--ds-composer-override-blur"), ""); editor.close(); equal(value("--ds-composer-override-blur"), "blur(36px)");
  });
  suite("stale tokens, theme/revision changes, renderer cleanup and reinjection cannot save", () => {
    for (const property of ["themeId", "revision"]) {
      initialize(); open(); const editor = state().appearanceEditor; set("editor-transparency", "75");
      state()[property] = "changed"; editor.resolveSave({ saved: true });
      equal(ui(), undefined); equal(editor.takeMessage(), { kind: "cancel" });
      editor.close(); equal(editor.takeMessage(), null);
    }
    initialize(); open(); const first = state().appearanceEditor; set("editor-transparency", "57");
    open(); const second = state().appearanceEditor;
    equal(first.takeMessage(), { kind: "cancel" }); first.resolveSave({ saved: true }); first.close();
    equal(state().appearanceEditor, second); equal(Boolean(ui()), true);
    state().cleanup(); equal(ui(), undefined); equal(second.takeMessage(), { kind: "cancel" });
    equal(document.querySelector("[data-dream-editor-picked]"), null);
    equal([...document.querySelectorAll("style")].some((node) => node.textContent.includes("data-dream-editor-picked")), false);
    initialize(); open(); const old = state().appearanceEditor;
    window.eval(window.fixturePayloads({})); equal(ui(), undefined); equal(old.takeMessage(), { kind: "cancel" });
    equal(old.takeMessage(), null); equal(state().appearanceEditor, undefined);
    equal(document.querySelector("#navigation").dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true })), true);
    initialize(); open(); const mutated = state().appearanceEditor;
    mutated.token = "stale"; equal(mutated.takeMessage(), { kind: "cancel" }); equal(ui(), undefined);
  });
  suite("host polling renews the editor lease and losing the host restores the baseline", () => {
    const originalNow = Date.now;
    try {
      let clock = originalNow(); Date.now = () => clock;
      const baseline = initialize(); open(); const editor = state().appearanceEditor;
      set("editor-transparency", "76"); clock += 29000; equal(editor.takeMessage(), null);
      clock += 29000; equal(editor.takeMessage(), null); equal(Boolean(ui()), true);
      clock += 31000; state().ensure(); equal(ui(), undefined);
      equal(editor.takeMessage(), { kind: "cancel" }); equal(snapshot(), baseline);
      editor.resolveSave({ saved: true }); equal(ui(), undefined);
    } finally { Date.now = originalNow; }
  });
  suite("native controls preview without a panel, cancel restores, commit keeps persisted computations", () => {
    const baseline = initialize();
    equal(open({}, { controlMode: "native" }), true);
    equal(ui(), undefined);
    const editor = state().appearanceEditor;
    equal(editor.preview({ transparency: 71, appearanceOverrides: { composerBlur: 14 } }), true);
    const preview = snapshot();
    equal(editor.preview({ transparency: 101 }), false);
    equal(snapshot(), preview);
    document.getElementById("navigation").click();
    equal(window.fixtureActions, ["navigation"]);
    editor.close(); equal(snapshot(), baseline);
    open({}, { controlMode: "native" });
    state().appearanceEditor.preview({ transparency: 71, appearanceOverrides: { composerBlur: 14 } });
    state().appearanceEditor.resolveSave({ saved: false });
    equal(state().appearanceEditor.check(), true);
    state().appearanceEditor.resolveSave({ saved: true });
    state().appearanceEditor.close();
    equal(snapshot(), preview);
    equal(initialize({ transparency: 71, appearanceOverrides: { composerBlur: 14 } }), preview);
    for (const property of ["themeId", "revision"]) {
      const baseline = initialize(); open({}, { controlMode: "native" });
      const editor = state().appearanceEditor;
      editor.preview({ transparency: 12 }); state()[property] = "changed";
      equal(editor.preview({ transparency: 13 }), false);
      equal(snapshot(), baseline);
    }
  });
  suite("wallpaper composition previews, rolls back and persists without changing native layout", () => {
    const baseline = initialize();
    const main = document.querySelector("main");
    const bounds = () => [main.offsetWidth, main.offsetHeight, getComputedStyle(main).transform];
    const initialBounds = bounds();
    open({}, { controlMode: "native" });
    let editor = state().appearanceEditor;
    const entry = { appearanceOverrides: { imageFocusX: 0, imageFocusY: 100, imageZoom: 150 } };
    equal(editor.preview(entry), true);
    equal(value("--dream-art-position"), "0.00% 100.00%");
    equal(value("--ds-theme-image-zoom"), "1.5");
    equal(value("--ds-art-size").includes("150vw"), true);
    const wallpaperSize = getComputedStyle(main, "::before").backgroundSize;
    const imageSize = wallpaperSize.split(",").at(-1).trim().split(/\s+/).map(parseFloat);
    equal(imageSize[0] >= window.innerWidth * 1.5 && imageSize[1] >= window.innerHeight * 1.5, true,
      `computed wallpaper layer uses zoomed cover size: ${wallpaperSize}`);
    equal(bounds(), initialBounds, "zoom leaves native layout intact");
    const preview = snapshot();
    for (const bad of [{imageZoom:99}, {imageZoom:201}, {imageZoom:Infinity}, {imageFocusX:-1}, {imageFocusY:101}, {imageZoom:"150"}]) {
      equal(editor.preview({ appearanceOverrides: bad }), false); equal(snapshot(), preview);
    }
    equal(editor.preview({}), true); equal(snapshot(), baseline);
    editor.preview(entry); editor.close(); equal(snapshot(), baseline);
    open({}, { controlMode: "native" }); editor = state().appearanceEditor;
    editor.preview(entry); editor.resolveSave({ saved: true }); editor.close(); equal(snapshot(), preview);
    equal(initialize(entry), preview, "reinjection matches saved live composition");
    open(entry, { controlMode: "native" });
    equal(state().appearanceEditor.preview({ appearanceOverrides: { imageFocusX: 100, imageFocusY: 0, imageZoom: 200 } }), true);
    equal(value("--dream-art-position"), "100.00% 0.00%");
    equal(value("--ds-theme-image-zoom"), "2");
    state().appearanceEditor.close();
  });
  suite("exposes all schema parameters across global and menus views and serializes clean entries", () => {
    initialize(); open();
    const host = () => document.querySelector("[data-dream-appearance-editor]");
    const toggle = (identifier, checked) => {
      const input = ui().getElementById(identifier);
      if (!input) throw Error(`Missing checkbox ${identifier}`);
      input.checked = checked;
      input.dispatchEvent(new Event("change", { bubbles: true }));
    };
    set("editor-shell", "light");
    equal(document.documentElement.getAttribute("data-dream-shell"), "light");
    equal(host().getAttribute("data-studio-theme"), "light");
    set("editor-borderOpacity", "55");
    set("editor-overlayColor", "#102030");
    set("editor-mutedColor", "#99aabb");
    set("editor-caretColor", "#ff8844");
    toggle("editor-transparencyEnabled", false);
    equal(value("--ds-user-surface-alpha"), "1");
    toggle("editor-transparencyEnabled", true);
    toggle("editor-followTheme", true);
    toggle("editor-followTheme", false);
    set("editor-transparency", "44");

    ui().querySelector('[data-area="composer"]').click();
    equal(ui().getElementById("editor-area").value, "composer");
    set("editor-composerColor", "#223344");
    set("editor-composerBlur", "16");

    ui().querySelector('[data-area="menu"]').click();
    equal(ui().getElementById("editor-area").value, "menu");
    set("editor-menuColor", "#f0f2f8");
    set("editor-menuTransparency", "35");
    set("editor-menuBlur", "24");

    const preview = snapshot();
    click("Save");
    const savedEntry = state().appearanceEditor.takeMessage().entry;
    equal(savedEntry.transparency, 44);
    equal(savedEntry.transparencyEnabled, true);
    equal(savedEntry.followTheme, false);
    equal(savedEntry.appearanceOverrides.shell, "light");
    equal(savedEntry.appearanceOverrides.borderOpacity, 55);
    equal(savedEntry.appearanceOverrides.overlayColor, "#102030");
    equal(savedEntry.appearanceOverrides.mutedColor, "#99aabb");
    equal(savedEntry.appearanceOverrides.caretColor, "#ff8844");
    equal(savedEntry.appearanceOverrides.composerColor, "#223344");
    equal(savedEntry.appearanceOverrides.composerBlur, 16);
    equal(savedEntry.appearanceOverrides.menuColor, "#f0f2f8");
    equal(savedEntry.appearanceOverrides.menuTransparency, 35);
    equal(savedEntry.appearanceOverrides.menuBlur, 24);
    state().appearanceEditor.resolveSave({ saved: true });
    initialize(savedEntry);
    equal(snapshot(), preview, "all expanded Studio fields render identically after reinjection");
  });
  suite("built-in presets apply live values, edits clear preset metadata, and reset-all restores theme defaults", () => {
    const baseline = initialize(); open();
    equal(ui().getElementById("editor-reset-all").disabled, true);
    set("editor-preset", "heavy-frost");
    equal(value("--ds-menu-override-blur"), "blur(36px)");
    equal(ui().getElementById("editor-reset-all").disabled, false);
    click("Save");
    const presetSave = state().appearanceEditor.takeMessage().entry;
    equal(presetSave.appearancePreset, "heavy-frost");
    equal(presetSave.appearancePresetEditable, true);
    state().appearanceEditor.resolveSave({ saved: true });

    open(presetSave);
    equal(ui().getElementById("editor-preset").value, "heavy-frost");
    set("editor-transparency", "58");
    equal(ui().getElementById("editor-preset").value, "");
    ui().getElementById("editor-reset-all").click();
    equal(snapshot(), baseline);
    click("Save");
    equal(state().appearanceEditor.takeMessage().entry, {});
    state().appearanceEditor.resolveSave({ saved: true });
  });
  suite("docking, collapse mini-bar, accordion groups, keyboard shortcuts, Chinese locale, and hover cleanup", () => {
    initialize(); open({}, { language: "zh" });
    equal(ui().getElementById("editor-title").textContent, "外观工作室");
    equal(ui().getElementById("editor-part-chip").textContent, "全局");
    const panel = ui().querySelector(".panel");
    equal(panel.getAttribute("data-dock"), "right");
    ui().getElementById("editor-dock").click();
    equal(panel.getAttribute("data-dock"), "left");

    const sidebar = document.querySelector("aside.app-shell-left-panel");
    sidebar.dispatchEvent(new MouseEvent("pointermove", { bubbles: true, composed: true }));
    equal(sidebar.hasAttribute("data-dream-editor-hover"), true);

    const surfaceGroup = ui().querySelector('details[data-group="surface"]');
    equal(surfaceGroup.open, true);
    surfaceGroup.open = false;
    surfaceGroup.dispatchEvent(new Event("toggle"));
    ui().querySelector('[data-area="sidebar"]').click();
    equal(ui().querySelector('details[data-group="surface"]').open, false, "accordion remembers collapsed group state");

    ui().getElementById("editor-collapse").click();
    equal(panel.getAttribute("data-collapsed"), "true");
    equal(ui().getElementById("editor-collapse").getAttribute("aria-expanded"), "false");
    equal(sidebar.hasAttribute("data-dream-editor-hover"), false, "collapsing clears part hover highlight");

    ui().getElementById("editor-mini-mode").click();
    equal(ui().getElementById("editor-mini-mode").textContent, "选择部件");

    panel.dispatchEvent(new KeyboardEvent("keydown", { key: "p", altKey: true, bubbles: true, composed: true, cancelable: true }));
    equal(ui().getElementById("editor-mini-mode").textContent, "体验应用");

    panel.dispatchEvent(new KeyboardEvent("keydown", { key: "s", metaKey: true, bubbles: true, composed: true, cancelable: true }));
    const savedViaShortcut = state().appearanceEditor.takeMessage();
    equal(savedViaShortcut.kind, "save");
    state().appearanceEditor.resolveSave({ saved: true });
    equal(ui(), undefined);
    equal(document.querySelector("[data-dream-editor-hover]"), null);
    equal(document.querySelector("[data-dream-editor-picked]"), null);
  });
  state()?.cleanup();
  document.body.setAttribute("data-editor-results", btoa(unescape(encodeURIComponent(JSON.stringify(results)))));
}

const browser = process.env.DREAM_SKIN_BROWSER || (process.platform === "darwin"
  ? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" : "/usr/bin/google-chrome");
let available = true;
try { await fs.access(browser); } catch { available = false; }
if (!available) {
  test("appearance editor browser fixtures (set DREAM_SKIN_BROWSER to Chromium)", { skip: "Chromium executable unavailable" }, () => {});
} else {
  const script = `window.fixturePresets=${JSON.stringify(presets)};
    const fixtureTemplate=${JSON.stringify(compiled)};
    const fixtureValues=${JSON.stringify({ CSS: captured.cssText, ART: captured.artDataUrl, THEME: captured.themeConfig,
    VERSION: "test", STYLE_REVISION: "css-test", PAYLOAD_REVISION: "editor-revision" })};
    window.fixturePayloads=(entry)=>{
      const values=structuredClone(fixtureValues);
      for(const [key,destination] of Object.entries(${JSON.stringify({ transparency: "userTransparency", surfaceTransparency: "userSurfaceTransparency",
    appearanceOverrides: "userAppearanceOverrides", appearancePreset: "userAppearancePreset", appearancePresetEditable: "userAppearancePresetEditable",
    transparencyEnabled: "transparencyEnabled", followTheme: "followTheme" })})) values.THEME[destination]=entry[key];
      return fixtureTemplate.replace(/__DREAM_SKIN_([A-Z_]+)_JSON__/g,(_token,key)=>JSON.stringify(values[key]));
    }; (${browserCases.toString()})();`;
  const html = path.join(temporary, "fixture.html");
  await fs.writeFile(html, `<!doctype html><html lang="en"><meta charset="utf-8"><title>Appearance editor fixture</title>
    <body><script>${script.replaceAll("</script", "<\\/script")}</script></body></html>`);
  const { stdout, stderr } = await promisify(execFile)(browser, ["--headless", "--no-first-run", "--disable-gpu",
    `--user-data-dir=${path.join(temporary, "browser-profile")}`, "--dump-dom", "--virtual-time-budget=3000", `file://${html}`],
  { timeout: 30000, maxBuffer: 8 * 1024 * 1024 });
  const encoded = /data-editor-results="([A-Za-z0-9+/=]+)"/.exec(stdout)?.[1];
  assert.ok(encoded, `Browser did not complete fixtures: ${stdout.slice(-2000)} ${stderr.slice(-1500)}`);
  const results = JSON.parse(Buffer.from(encoded, "base64").toString("utf8"));
  assert.equal(results.length, 13);
  for (const result of results) test(result.name, () => assert.equal(result.error, null));
  await assert.rejects(fs.access(preferencesPath), { code: "ENOENT" });
}

test("editor payload is parsable and proposes appearance data only", () => {
  assert.doesNotThrow(() => new vm.Script(payload()));
  assert.doesNotMatch(template, /localStorage|sessionStorage|indexedDB|fetch\(|XMLHttpRequest|showSaveFilePicker|writeFile|require\(/);
});

test.after(async () => { await fs.rm(temporary, { recursive: true, force: true }); });
