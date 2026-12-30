import assert from "node:assert/strict";
import fs from "node:fs/promises";
import path from "node:path";
import vm from "node:vm";
import { cssPredicateManifest } from "./css-predicate-cache.mjs";

function styleDeclaration() {
  const values = new Map();
  const priorities = new Map();
  return {
    priorities, values,
    getPropertyValue(name) { return values.get(name) || ""; },
    getPropertyPriority(name) { return priorities.get(name) || ""; },
    setProperty(name, value, priority = "") {
      values.set(name, String(value));
      if (priority) priorities.set(name, String(priority));
      else priorities.delete(name);
    },
    removeProperty(name) { values.delete(name); priorities.delete(name); },
    [Symbol.iterator]() { return values.keys(); },
  };
}

function classList(initial) {
  const values = new Set(initial);
  const writes = [];
  return {
    values,
    writes,
    contains(value) { return values.has(value); },
    add(...names) { writes.push(["add", ...names]); names.forEach((name) => values.add(name)); },
    remove(...names) { writes.push(["remove", ...names]); names.forEach((name) => values.delete(name)); },
    toggle(name, enabled) { writes.push(["toggle", name, enabled]); if (enabled) values.add(name); else values.delete(name); },
  };
}

function makeFixture({
  nativeAppearance = "dark", settings = false, settingsPanel = false, adopted = true,
  generic = false, genericComposer = true, genericHome = false, genericSearch = false,
  modernMessages = false, modernComposerLayout = false, cachedPages = false,
  pathname = "/index.html", initialRoute = "",
} = {}) {
  const attrs = new Map();
  const rootStyle = styleDeclaration();
  const rootClasses = classList([nativeAppearance === "dark" ? "electron-dark" : "electron-light"]);
  const nodes = new Map();
  const domNodes = new Set();
  const selectorNodes = new Map();
  const observers = [];
  const timers = new Map();
  const intervals = new Map();
  const listeners = new Map();
  const revoked = [];
  let nextId = 0;
  let nextBlob = 0;
  const attributesFor = (values) => [...values].map(([name, value]) => ({ name, value }));
  const makeDomNode = (name, parentElement = null, values = new Map(), matchedSelectors = []) => {
    const selectorMatches = new Set(matchedSelectors);
    const node = {
      name,
      parentElement,
      style: styleDeclaration(),
      get attributes() { return attributesFor(values); },
      getAttribute(attribute) { return values.get(attribute) ?? null; },
      hasAttribute(attribute) { return values.has(attribute); },
      setAttribute(attribute, value) { values.set(attribute, String(value)); },
      removeAttribute(attribute) { values.delete(attribute); },
      appendChild(child) { child.parentElement = node; return child; },
      matches(selector) {
        if (selector === '[data-app-shell-active-page="false"]') {
          return values.get("data-app-shell-active-page") === "false";
        }
        return selectorMatches.has(selector);
      },
      closest(selector) {
        let current = node;
        while (current) {
          if (current.matches?.(selector)) return current;
          current = current.parentElement;
        }
        return null;
      },
      contains(candidate) {
        let current = candidate;
        while (current) {
          if (current === node) return true;
          current = current.parentElement;
        }
        return false;
      },
      querySelector(selector) {
        return [...domNodes].find((candidate) =>
          candidate !== node && node.contains(candidate) && candidate.matches?.(selector),
        ) || null;
      },
    };
    domNodes.add(node);
    return node;
  };
  const root = makeDomNode("root", null, attrs);
  root.classList = rootClasses;
  root.style = rootStyle;
  root.appendChild = (node) => {
    node.parentElement = root;
    if (node.id) nodes.set(node.id, node);
    return node;
  };
  const body = makeDomNode("body", root);
  body.appendChild = (node) => {
    node.parentElement = body;
    if (node.id) nodes.set(node.id, node);
    return node;
  };
  const register = (selector, node) => {
    const current = selectorNodes.get(selector) || [];
    current.push(node);
    selectorNodes.set(selector, current);
  };
  const partFixtures = {};
  if (!settings && !settingsPanel && generic) {
    const mainSelector = 'main, [role="main"]';
    const inputSelector = 'textarea, [contenteditable="true"], [role="textbox"]';
    const sidebarSelector = 'aside, nav[aria-label]';
    const composerSelector = '[data-testid*="composer" i], [data-testid*="prompt" i], ' +
      '[class*="composer" i], [class*="prompt" i]';
    const composerLayoutRootSelector = '[class*="_ComposerLayoutRoot_"]';
    const overlaySelector = '[role="dialog"], [aria-modal="true"]';
    partFixtures.shell = makeDomNode("generic-shell", body);
    partFixtures.sidebar = makeDomNode("generic-sidebar", partFixtures.shell, new Map(), [sidebarSelector]);
    partFixtures.main = makeDomNode("generic-main", partFixtures.shell, new Map(), [mainSelector]);
    if (genericComposer) {
      partFixtures.composer = makeDomNode(
        "generic-composer", partFixtures.main, new Map(),
        [modernComposerLayout ? composerLayoutRootSelector : composerSelector],
      );
      const inputParent = modernComposerLayout
        ? (partFixtures.composerFooter = makeDomNode(
          "generic-composer-footer", partFixtures.composer, new Map(), [composerSelector],
        ))
        : partFixtures.composer;
      partFixtures.input = makeDomNode("generic-input", inputParent, new Map(), [inputSelector]);
    }
    partFixtures.unrelatedAside = makeDomNode(
      "generic-content-aside", partFixtures.main, new Map(), [sidebarSelector],
    );
    partFixtures.dialog = makeDomNode("generic-dialog", partFixtures.main, new Map(), [overlaySelector]);
    partFixtures.dialogInput = makeDomNode(
      "generic-dialog-input", partFixtures.dialog, new Map(), [inputSelector],
    );
    if (genericSearch) {
      partFixtures.searchForm = makeDomNode("generic-search-form", partFixtures.main, new Map(), ["form"]);
      partFixtures.searchInput = makeDomNode(
        "generic-search-input", partFixtures.searchForm, new Map(), [inputSelector],
      );
    }
    register(mainSelector, partFixtures.main);
    if (genericSearch) register(inputSelector, partFixtures.searchInput);
    if (genericComposer) register(inputSelector, partFixtures.input);
    register(inputSelector, partFixtures.dialogInput);
    register(sidebarSelector, partFixtures.sidebar);
    register(sidebarSelector, partFixtures.unrelatedAside);
    if (genericHome) {
      partFixtures.homeIcon = makeDomNode("generic-home-icon", partFixtures.main);
      register('[data-testid="home-icon"]', partFixtures.homeIcon);
      register('[role="main"]:has([data-testid="home-icon"])', partFixtures.main);
      register('[role="main"]', partFixtures.main);
    }
  } else if (!settings && !settingsPanel) {
    partFixtures.sidebar = makeDomNode("sidebar", body);
    partFixtures.main = makeDomNode("main", body);
    partFixtures.header = makeDomNode("header", body);
    partFixtures.home = makeDomNode("home", partFixtures.main);
    partFixtures.homeHero = makeDomNode("home-hero", partFixtures.home);
    partFixtures.homeIcon = makeDomNode("home-icon", partFixtures.homeHero);
    partFixtures.projectList = makeDomNode("project-list", partFixtures.home);
    partFixtures.thread = makeDomNode("thread", partFixtures.main);
    partFixtures.legacyMessage = makeDomNode("legacy-message", partFixtures.thread);
    partFixtures.userMessage = makeDomNode(
      "user-message", partFixtures.thread,
      new Map([["data-local-conversation-user-anchor", "true"]]),
    );
    partFixtures.userMessageBubble = makeDomNode(
      "user-message-bubble", partFixtures.userMessage, new Map(),
      ['[class*="max-w-"][class*="rounded-2xl"][class*="text-start"]'],
    );
    if (modernMessages) {
      const annotationTrigger =
        'button[data-composer-attachment-pill][data-slot="popover-trigger"][aria-haspopup="dialog"]';
      partFixtures.annotationOnly = makeDomNode(
        "annotation-only", partFixtures.thread,
        new Map([["data-local-conversation-user-anchor", "true"]]),
      );
      partFixtures.legacyUserAnchor = makeDomNode(
        "legacy-user-anchor", partFixtures.thread,
        new Map([["data-local-conversation-user-anchor", "true"]]),
      );
      partFixtures.explicitUserAnchor = makeDomNode(
        "explicit-user-anchor", partFixtures.thread,
        new Map([["data-local-conversation-user-anchor", "true"]]),
      );
      makeDomNode("annotation-only-trigger", partFixtures.annotationOnly, new Map(), [annotationTrigger]);
      makeDomNode("annotation-with-text-trigger", partFixtures.userMessage, new Map(), [annotationTrigger]);
      makeDomNode("explicit-user-trigger", partFixtures.explicitUserAnchor, new Map(), [annotationTrigger]);
      makeDomNode("explicit-user-bubble", partFixtures.explicitUserAnchor, new Map(), ['[data-user-message-bubble]']);
    }
    partFixtures.assistantMessage = makeDomNode(
      "assistant-message", partFixtures.thread,
      new Map([["data-local-conversation-final-assistant", "true"]]),
    );
    partFixtures.composer = makeDomNode("composer", partFixtures.main);
    partFixtures.composerToolbar = makeDomNode("composer-toolbar", partFixtures.composer);
    register("aside.app-shell-left-panel", partFixtures.sidebar);
    register("main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"])", partFixtures.main);
    register("header:is(.app-header-tint, [data-app-shell-header-edge-scroll], [data-app-shell-titlebar], [class*=\"_Header_\"])", partFixtures.header);
    register('[data-testid="home-icon"]', partFixtures.homeIcon);
    register('[data-feature="game-source"]', partFixtures.homeHero);
    register('[role="main"]:has([data-testid="home-icon"])', partFixtures.home);
    register('[role="main"]', partFixtures.home);
    register(".group\\/project-selector", partFixtures.projectList);
    register(".thread-scroll-container", partFixtures.thread);
    const messageSelector =
      ':is([data-message-author-role], [data-local-conversation-user-anchor], [data-local-conversation-final-assistant])';
    register(messageSelector, partFixtures.legacyMessage);
    if (modernMessages) {
      register(messageSelector, partFixtures.userMessage);
      register(messageSelector, partFixtures.annotationOnly);
      register(messageSelector, partFixtures.legacyUserAnchor);
      register(messageSelector, partFixtures.explicitUserAnchor);
      register(messageSelector, partFixtures.assistantMessage);
    }
    register(':is(.composer-surface-chrome, [class*="_ComposerLayoutRoot_"], [data-composer-surface-variant][data-composer-radius-variant])', partFixtures.composer);
    register(':is(.composer-surface-chrome [class*="_footer_"], [class*="_ComposerLayoutRoot_"] [class*="_ComposerLayoutFooter_"], [data-composer-surface-variant][data-composer-radius-variant] :is([data-composer-footer-responsive], [class*="_ComposerLayoutFooter_"], [class*="_footer_"]))', partFixtures.composerToolbar);
  }
  if (cachedPages) {
    const page = (name, active) => makeDomNode(name, body,
      new Map([["data-app-shell-active-page", String(active)]]));
    partFixtures.homePage = page("cached-home-page", false);
    partFixtures.threadPage = page("active-thread-page", true);
    partFixtures.settingsPage = page("cached-settings-page", false);
    partFixtures.main.parentElement = partFixtures.homePage;
    partFixtures.header.parentElement = partFixtures.main;
    for (const key of ["main", "header", "composer", "composerToolbar"]) {
      const original = partFixtures[key];
      const parent = key === "main" ? partFixtures.threadPage
        : key === "composerToolbar" ? partFixtures.activeComposer : partFixtures.activeMain;
      const active = makeDomNode(`active-${key}`, parent);
      partFixtures[`active${key[0].toUpperCase()}${key.slice(1)}`] = active;
      for (const [selector, candidates] of selectorNodes) {
        if (candidates.includes(original)) register(selector, active);
      }
    }
    partFixtures.thread.parentElement = partFixtures.activeMain;
    partFixtures.themePreview = makeDomNode("cached-theme-preview", partFixtures.settingsPage);
    register('[data-testid="theme-preview"]', partFixtures.themePreview);
    // The skin intentionally hides this icon; its semantic presence still
    // identifies an active Home and must not require a visible icon box.
    partFixtures.homeIcon.style.setProperty("display", "none");
    partFixtures.homeIcon.checkVisibility = () => false;
    partFixtures.homeIcon.getBoundingClientRect = () => ({ width: 0, height: 0 });
  }
  if (settingsPanel) register('[data-settings-panel-slug="general-settings"]',
    makeDomNode("settings:general-settings", body));
  if (settings) {
    for (const selector of ['input[name="appearance-theme"]', '[data-testid="theme-preview"]']) {
      register(selector, makeDomNode(`settings:${selector}`, body));
    }
  }
  const makeStyleNode = () => {
    const node = {
      id: "",
      textContent: "",
      parentElement: null,
      dataset: {},
      remove() { if (node.id) nodes.delete(node.id); node.parentElement = null; },
    };
    return node;
  };
  const document = {
    documentElement: root,
    head: root,
    body,
    adoptedStyleSheets: adopted ? [] : undefined,
    createElement(tag) { return tag === "style" ? makeStyleNode() : { tagName: tag }; },
    getElementById(id) { return nodes.get(id) || null; },
    querySelector(selector) {
      return (selectorNodes.get(selector) || [])[0] || null;
    },
    querySelectorAll(selector) {
      if (selector === "[data-ds-part]") {
        return [...domNodes].filter((node) => node.getAttribute?.("data-ds-part") !== null);
      }
      return [...(selectorNodes.get(selector) || [])];
    },
  };
  const navigation = {
    addEventListener(type, callback) { listeners.set(`navigation:${type}`, callback); },
    removeEventListener(type) { listeners.delete(`navigation:${type}`); },
  };
  class MockMutationObserver {
    constructor(callback) { this.callback = callback; this.options = null; this.observations = []; observers.push(this); }
    observe(target, options) { this.target = target; this.options = options; this.observations.push({ target, options }); }
    disconnect() { this.disconnected = true; }
  }
  class MockSheet {
    replaceSync(text) { this.text = text; }
  }
  const window = {
    navigation,
    matchMedia() {
      return {
        matches: nativeAppearance === "dark",
        addEventListener(type, callback) { listeners.set(`media:${type}`, callback); },
        removeEventListener(type) { listeners.delete(`media:${type}`); },
      };
    },
    addEventListener() {},
    removeEventListener() {},
  };
  const context = {
    window,
    document,
    location: {
      protocol: "app:",
      pathname,
      search: initialRoute ? `?initialRoute=${encodeURIComponent(initialRoute)}` : "",
    },
    MutationObserver: MockMutationObserver,
    CSSStyleSheet: adopted ? MockSheet : undefined,
    Blob,
    Uint8Array,
    atob,
    URL: {
      createObjectURL() { nextBlob += 1; return `blob:fixture-${nextBlob}`; },
      revokeObjectURL(value) { revoked.push(value); },
    },
    URLSearchParams,
    performance: { now: () => 1 },
    setTimeout(callback, delay) { const id = ++nextId; timers.set(id, { callback, delay }); return id; },
    clearTimeout(id) { timers.delete(id); },
    setInterval(callback, delay) { const id = ++nextId; intervals.set(id, { callback, delay }); return id; },
    clearInterval(id) { intervals.delete(id); },
    console,
  };
  const payloadFor = (theme = {}, cssText = ".fixture { color: red; }") => {
    const template = fixture.template;
    return template
      .replace("__DREAM_SKIN_CSS_JSON__", JSON.stringify(cssText))
      .replace("__DREAM_SKIN_ART_JSON__", JSON.stringify("data:image/png;base64,AA=="))
      .replace("__DREAM_SKIN_THEME_JSON__", JSON.stringify({
        id: "fixture", appearance: "auto",
        ...(cssText.startsWith("@layer dreamskin-community {\n") ? { communityCssOffset: 0 } : {}),
        ...theme,
      }))
      .replace("__DREAM_SKIN_VERSION_JSON__", JSON.stringify("test"))
      .replace("__DREAM_SKIN_STYLE_REVISION_JSON__", JSON.stringify("css-rev"))
      .replace("__DREAM_SKIN_APPEARANCE_PRESETS_JSON__", () => JSON.stringify(fixture.appearancePresets))
      .replace("__DREAM_SKIN_PAYLOAD_REVISION_JSON__", JSON.stringify("payload-rev"));
  };
  const flushTimers = (maximumDelay = Infinity) => {
    for (const [id, timer] of [...timers]) {
      if (timer.delay <= maximumDelay) { timers.delete(id); timer.callback(); }
    }
  };
  const addDynamicMessage = () => {
    const messageSelector = [...selectorNodes.keys()].find((selector) =>
      selector.includes("data-message-author-role"),
    ) || '[data-message-author-role]';
    const node = makeDomNode(`message-${(selectorNodes.get(messageSelector) || []).length + 1}`, partFixtures.thread || body);
    register(messageSelector, node);
    return node;
  };
  return {
    addDynamicMessage, attrs, context, document, domNodes, flushTimers, intervals, listeners,
    nodes, observers, partFixtures, payloadFor, revoked, root, rootClasses, rootStyle, timers, window,
  };
}

function unscopedCssRules(css) {
  const rules = [];
  let start = 0;
  let quote = null;
  let index = 0;
  while (index < css.length) {
    if (!quote && css.startsWith("/*", index)) {
      const end = css.indexOf("*/", index + 2);
      index = end < 0 ? css.length : end + 2;
      continue;
    }
    const character = css[index];
    if (quote) {
      if (character === "\\") index += 2;
      else { if (character === quote) quote = null; index += 1; }
      continue;
    }
    if (character === "\"" || character === "'") { quote = character; index += 1; continue; }
    if (character === "{") {
      const prelude = css.slice(start, index).trim();
      if (prelude && !prelude.startsWith("@") &&
        !prelude.includes('html[data-dream-skin="active"]') &&
        !prelude.includes(':root[data-dream-skin="active"]')) {
        rules.push(prelude);
      }
      start = index + 1;
    } else if (character === "}") {
      start = index + 1;
    }
    index += 1;
  }
  return rules;
}

export async function runRendererRuntimeTest(assetRoot) {
  const template = await fs.readFile(path.join(assetRoot, "renderer-inject.js"), "utf8");
  const css = await fs.readFile(path.join(assetRoot, "dream-skin.css"), "utf8");
  fixture.template = template;
  fixture.appearancePresets = JSON.parse(await fs.readFile(path.join(assetRoot, "appearance-presets.json"), "utf8"));

  assert.match(template, /adoptedStyleSheets/);
  assert.match(template, /CSSStyleSheet/);
  assert.match(template, /window\.navigation/);
  assert.match(template, /electron-dark/);
  assert.doesNotMatch(template, /electron-opaque|home-suggestion-list-item/,
    "Runtime payload must not carry retired selector documentation/fossils.");
  assert.doesNotMatch(template, /classList\.(add|remove|toggle)/);
  assert.doesNotMatch(template, /getBoundingClientRect|ResizeObserver/);
  assert.match(template, /childList:\s*true/);
  assert.match(template, /subtree:\s*true/);
  // The new contract intentionally keeps the `data-dream-*` attribute names
  // and `--dream-*` custom properties.  Only the retired DOM marker classes
  // and the measured fossil selector must be absent from the canonical CSS.
  assert.doesNotMatch(css, /(?:^|[.#\s])(?:codex-dream-skin|dream-skin-home|dream-home|dream-task)(?:[\s.#:{>]|$)|home-suggestion-list-item/);
  assert.match(css, /html\[data-dream-skin="active"\]/);

  const backdropRule = css.match(/html\[data-dream-skin="active"\] \.macos-window-backdrop,\s*html\[data-dream-skin="active"\] \[data-app-shell-surface-backing\]\s*\{([^}]+)\}/);
  assert.ok(backdropRule, "The native macOS backdrop must expose the decoded body wallpaper (#472).");
  assert.match(backdropRule[1], /background:\s*transparent !important/);
  assert.doesNotMatch(backdropRule[1], /(?:position|z-index|display|pointer-events|opacity)\s*:/,
    "Fix backdrop paint without changing native layout, stacking or hit testing.");

  // Codex 26.924 gave Projects, Pull Requests and Customize their own
  // full-window opaque surfaces, and each one hides a different layer than
  // the other two. Every anchor below was counted on the live 26.924
  // renderer; each rule stays route-scoped on purpose, because an unscoped
  // `.bg-surface` reset would also strip dialogs, menus and form cards.
  assert.match(
    css,
    /html\[data-dream-skin="active"\] \[data-app-shell-focus-area\] > \.bg-surface \{\s*background: transparent !important;\s*\}/,
    "Projects route focus area must drop its opaque surface.",
  );
  assert.match(
    css,
    /html\[data-dream-skin="active"\] \[data-app-shell-pane-frame\],\s*html\[data-dream-skin="active"\] \[data-app-shell-pane-frame\] \.bg-surface \{\s*background: transparent !important;\s*\}/,
    "Pull Requests detail pane stacks frame, section and container; clearing the frame alone leaves two nested opaque layers.",
  );
  assert.match(
    css,
    /html\[data-dream-skin="active"\] \[data-app-shell-focus-area\] \[data-sticky\]:not\(:has\(\[data-codex-composer-root\]\)\)::before \{\s*background: transparent !important;\s*backdrop-filter: none !important;\s*\}/,
    "The sticky utility header must clear both paint and backdrop filtering to avoid a dark blurred wallpaper band.",
  );
  assert.doesNotMatch(
    css,
    /html\[data-dream-skin="active"\] \.bg-surface\s*\{/,
    "Utility route surfaces must stay route-scoped; an unscoped .bg-surface reset would also strip dialogs, menus and form cards.",
  );
  const sidebar = "(?:__DREAM_SELECTOR_LEFT_PANEL__|aside\\.app-shell-left-panel)";
  const noInlineColor = "svg:not\\(\\[style\\^=[\"']color:[\"']\\]\\):not\\(\\[style\\*=[\"'];color:[\"']\\]\\):not\\(\\[style\\*=[\"']; color:[\"']\\]\\)";
  assert.match(
    css,
    new RegExp(`${sidebar} ${noInlineColor}\\s*\\{\\s*color:\\s*rgb\\(var\\(--ds-muted-rgb\\) / \\.96\\) !important;`),
    "Sidebar base icon tint must exempt only an inline color declaration.",
  );
  assert.match(
    css,
    new RegExp(`${sidebar} button:hover ${noInlineColor},\\s*[\\s\\S]{0,160}${sidebar} a:hover ${noInlineColor}\\s*\\{\\s*color:\\s*var\\(--ds-accent\\) !important;`),
    "Sidebar hover tint must exempt only an inline color declaration.",
  );
  assert.match(
    css,
    new RegExp(`${sidebar} \\[aria-current=\\\"page\\\"\\] ${noInlineColor}\\s*\\{\\s*color:\\s*var\\(--ds-accent\\) !important;`),
    "Sidebar current-page tint must exempt only an inline color declaration.",
  );
  assert.doesNotMatch(
    css,
    /(?:__DREAM_SELECTOR_LEFT_PANEL__|aside\.app-shell-left-panel) svg\s*\{\s*color:\s*rgb\(var\(--ds-muted-rgb\) \/ \.96\) !important;/,
    "Sidebar base tint must not override every SVG.",
  );
  assert.doesNotMatch(
    css,
    /(?:__DREAM_SELECTOR_LEFT_PANEL__|aside\.app-shell-left-panel) button:hover svg\s*,\s*[\s\S]{0,160}(?:__DREAM_SELECTOR_LEFT_PANEL__|aside\.app-shell-left-panel) a:hover svg\s*\{\s*color:\s*var\(--ds-accent\) !important;/,
    "Sidebar hover tint must not override every SVG.",
  );
  assert.doesNotMatch(
    css,
    /(?:__DREAM_SELECTOR_LEFT_PANEL__|aside\.app-shell-left-panel) \[aria-current="page"\] svg\s*\{\s*color:\s*var\(--ds-accent\) !important;/,
    "Sidebar current-page tint must not override every SVG.",
  );
  // Home gating must stay single-level: CSS forbids :has() inside :has(),
  // and Chromium drops any rule that nests it (the v1.3.1 regression).  The
  // canonical CSS therefore gates on the :has()-free home-route-css alias.
  assert.match(css, /main:is\(\.main-surface, \[data-app-shell-main-surface\], \[class\*=\"_MainContentSurface_\"\]\):has\(\[role="main"\]\)/);
  assert.match(css, /main:is\(\.main-surface, \[data-app-shell-main-surface\], \[class\*=\"_MainContentSurface_\"\]\):not\(:has\(\[role="main"\]\)\)/);
  assert.match(css, /header:is\(\.app-header-tint, \[data-app-shell-header-edge-scroll\], \[data-app-shell-titlebar\], \[class\*=\"_Header_\"\]\)/);
  // Codex 26.924 tags the route wrapper with the same attribute, so the bare
  // form would hide the thread and composer with the fade (#415).
  assert.match(css, /:is\(\.app-shell-main-content-top-fade, \[data-app-shell-main-content-top-fade\]:not\(:has\(\*\)\), \[class\*=\"_MainContentTopFade_\"\]\)/);
  assert.doesNotMatch(css, /:has\([^()]*:has\(/);
  assert.doesNotMatch(
    css,
    /content:\s*var\(--dream-skin-(?:brand-subtitle|status|quote)/,
    "Core CSS must not inject fixed branding or status labels over native content.",
  );
  assert.match(
    css,
    /:is\(\[class~="group\/application-menu-top-bar"\], \[class\*="_ApplicationMenuTopBar_"\]\)[\s\S]{0,140}background:\s*rgb\(var\(--ds-panel-rgb\) \/ var\(--ds-upload-panel-alpha, \.38\)\)/,
    "The current Windows application menu bar must use the themed acrylic surface.",
  );
  const sharedWallpapers = [...css.matchAll(/([^{}]+)\{([^{}]*background-image: var\(--ds-window-scrim\), var\(--dream-skin-art\)[^{}]*)\}/g)];
  assert.equal(sharedWallpapers.length, 3, "Home, full and ambient/banner must share the viewport wallpaper");
  for (const [, selector, declarations] of sharedWallpapers) {
    assert.match(selector, /data-dream-art-wide="true"/);
    assert.match(selector, /data-app-shell-active-page="false"/,
      "Retained inactive home routes must not select the home scrim");
    assert.match(declarations, /background-size: 100% 100%, var\(--ds-art-size, cover\)/);
    assert.match(declarations, /background-attachment: fixed/);
    assert.match(declarations, /background-position: center, var\(--ds-art-position\)/);
  }
  const titlebarRules = [...css.matchAll(/([^{}]*\[data-app-shell-titlebar="true"\]::after)\s*\{([^}]*)\}/g)];
  assert.equal(titlebarRules.length, 3);
  for (const [, , declarations] of titlebarRules) {
    assert.match(declarations, /content: none/,
      "The titlebar must not double the full-bleed main's scrim");
    assert.doesNotMatch(declarations, /position|background|pointer-events/,
      "Removing decoration must not introduce positioning or input interception");
  }
  assert.doesNotMatch(css, /--ds-titlebar-|position-anchor: --ds-titlebar-main/);
  assert.doesNotMatch(css, /-webkit-app-region:\s*(?:no-drag|drag)\s*[;!]/,
    "Theme CSS must preserve native window dragging and native button hit regions");

  // Matching appearances retain the host palette. Only mismatch scopes may
  // supply native syntax colors; a generic ds-text mix washes code nearly white.
  const syntaxRules = [...css.replace(/\/\*[\s\S]*?\*\//g, "").matchAll(/([^{}]+)\{([^{}]*--color-codex-syntax-[^{}]*)\}/g)];
  assert.equal(syntaxRules.length, 2, "Syntax palette overrides must be limited to the two appearance mismatches");
  const syntaxKinds = ["keyword", "literal", "string", "variable", "name", "attribute", "comment"];
  for (const [shell, native, palette] of [
    ["dark", "light", ["#f8a6c8", "#f1a275", "#83d197", "#b897f4", "#63a8f8", "#f9dc78", "#b9b9b9"]],
    ["light", "dark", ["#ab4f7a", "#ac4f23", "#3a843f", "#643cae", "#1f4e94", "#b8802b", "#4f4f4f"]],
  ]) {
    const selector = `html[data-dream-skin="active"][data-dream-shell="${shell}"][data-theme="${native}"] [data-markdown-copy="code-block"]`;
    const rule = syntaxRules.find((match) => match[1].trim() === selector);
    assert.ok(rule, `${shell} code palette must only bridge the opposite native appearance`);
    const colors = Object.fromEntries([...rule[2].matchAll(/--color-codex-syntax-([a-z]+):\s*([^;]+);/g)].map((match) => [match[1], match[2].trim()]));
    assert.deepEqual(colors, Object.fromEntries(syntaxKinds.map((kind, index) => [kind, palette[index]])),
      "Native syntax categories must retain their distinct colors, including readable comments");
  }
  assert.match(css,
    /\[data-app-shell-titlebar="true"\] \[data-app-shell-header-slot="start"\]\s*\{\s*background:\s*transparent\s*!important;/,
    "The native sidebar titlebar slot must reveal the shared window scrim");
  assert.doesNotMatch(css,
    /(?:^|[;{])\s*(?:color|opacity|--ds-on-accent|--ds-text|--ds-muted|--ds-theme-color-text|--ds-theme-color-muted)\s*:[^;{}]*--ds-upload-/m,
    "Uploaded background alpha must not change foreground colors or element opacity");
  // Room's 33% panels can overlap existing conversation glyphs in attachment
  // suggestions and cmdk search. Blur the painted popup, not its outer portal,
  // without replacing the author's alpha or changing legacy opaque themes.
  const popupRules = [...css.replace(/\/\*[\s\S]*?\*\//g, "").matchAll(/([^{}]+)\{([^{}]*)\}/g)];
  const tablePreviewRules = popupRules.filter((rule) => rule[1].includes('[data-testid="image-preview-dismiss-area"]'));
  assert.equal(tablePreviewRules.length, 5, "Table expansion needs scoped scrim, alpha-only backdrop blur, fullscreen shell, panel and nested-background rules");
  for (const rule of tablePreviewRules) {
    assert.ok(rule[1].trim().startsWith('html[data-dream-skin="active"]') && /\btable\b/.test(rule[1]),
      "Every table-preview override must require an actual table so unrelated media previews and dialogs retain native styling");
  }
  const tableScrim = tablePreviewRules.find((rule) => rule[1].includes('.codex-dialog-overlay:has(~ [role="dialog"]'));
  assert.ok(tableScrim && /background:\s*rgb\(var\(--ds-bg-rgb\) \/ var\(--ds-upload-bg-alpha, \.9\)\)\s*!important/.test(tableScrim[2]),
    "Only the table preview's associated overlay should honor uploaded background alpha with the legacy 90% fallback");
  const tableBackdropBlur = tablePreviewRules.filter((rule) => /backdrop-filter:\s*blur\(/.test(rule[2]));
  assert.equal(tableBackdropBlur.length, 1, "Only the table overlay should blur underlying conversation text");
  assert.ok(tableBackdropBlur[0][1].trim().startsWith('html[data-dream-skin="active"][data-dream-upload-alpha="true"] .codex-dialog-overlay:has(')
    && /backdrop-filter:\s*blur\(12px\)\s*!important/.test(tableBackdropBlur[0][2]),
    "Table backdrop blur must require uploaded alpha and target the overlay, not the isolated preview panel");
  assert.match(css,
    /@layer\s+utilities\s*\{\s*html\[data-dream-skin="active"\]\s+\.codex-dialog-overlay:has\(~ \[role="dialog"\] \[data-testid="image-preview-dismiss-area"\] table\)\s*\{[^{}]*background:[^{}]*!important;/,
    "Table scrim must override native layered !bg-black/90 inside the same utilities layer");
  const tableShell = tablePreviewRules.find((rule) => rule[1].trim().endsWith('[role="dialog"][aria-modal="true"]:has([data-testid="image-preview-dismiss-area"] table)'));
  assert.ok(tableShell && /background:\s*transparent\s*!important/.test(tableShell[2])
    && /backdrop-filter:\s*none\s*!important/.test(tableShell[2]),
    "Fullscreen table dialog must not add a second painted or blurred card behind the preview panel");
  const tablePanel = tablePreviewRules.find((rule) => rule[1].includes('> :has(table)'));
  assert.ok(tablePanel && /background:\s*rgb\(var\(--ds-panel-2-rgb\) \/ var\(--ds-upload-panel-alt-alpha, 1\)\)\s*!important/.test(tablePanel[2]),
    "Actual table panel must paint the uploaded panelAlt alpha once, remaining opaque when alpha is absent");
  const nestedTableBackground = tablePreviewRules.find((rule) => rule[1].includes('[class~="bg-inherit"]'));
  assert.ok(nestedTableBackground && /background:\s*transparent\s*!important/.test(nestedTableBackground[2]),
    "Nested inherited table backgrounds must not accumulate the panel alpha");
  // A fixed light skin over native dark must not combine dark syntax/labels
  // with native dark backgrounds, even when no uploaded alpha is present.
  const mismatchScope = 'html[data-dream-skin="active"]:is([data-dream-shell="light"][data-theme="dark"], [data-dream-shell="dark"][data-theme="light"])';
  const mismatchSurface = popupRules.find((rule) => rule[1].trim() === mismatchScope);
  assert.ok(mismatchSurface, "Surface bridging must cover both mismatches while excluding matching appearances");
  for (const token of ["surface", "surface-secondary", "surface-tertiary", "surface-elevated", "token-dropdown-background"]) {
    assert.ok(mismatchSurface[2].includes(`--color-${token}: rgb(var(--ds-panel-rgb) / var(--ds-upload-panel-alpha, 1));`),
      `${token} must use the skin panel with an opaque fallback for legacy themes`);
  }
  for (const [target, property, panel, alpha] of [
    [':is([role="menu"], [data-ds-part="dialog"])', "background-color", "panel", "panel"],
  ]) {
    const rule = popupRules.find((entry) => entry[1].replace(/\s+/g, " ").trim() === `${mismatchScope} ${target}`);
    assert.ok(rule, `${target} needs a local mismatch-only background bridge`);
    assert.ok(rule[2].includes(`${property}: rgb(var(--ds-${panel}-rgb) / var(--ds-upload-${alpha}-alpha, 1)) !important;`),
      `${target} must preserve declared alpha and otherwise remain opaque`);
  }
  const codeBackgrounds = popupRules.filter((rule) => rule[1].trim().endsWith('[data-markdown-copy="code-block"]')
    && /(?:^|;)\s*background:\s*rgb\(/.test(rule[2]));
  assert.equal(codeBackgrounds.length, 1);
  assert.equal(codeBackgrounds[0][1].trim(), 'html[data-dream-skin="active"] [data-markdown-copy="code-block"]');
  assert.ok(codeBackgrounds[0][2].includes('background: rgb(var(--ds-panel-2-rgb) / var(--ds-upload-panel-alt-alpha, 1)) !important;'),
    "Code blocks must preserve panelAlt alpha, defaulting to opaque when absent");
  const tableActions = popupRules.filter((rule) => rule[1].trim().endsWith('[data-markdown-table="true"] [data-block-actions="true"]'));
  assert.equal(tableActions.length, 1);
  assert.match(tableActions[0][2], /background:\s*transparent\s*!important/, "Hidden table buttons must leave no painted rectangle");
  assert.match(tableActions[0][2], /box-shadow:\s*none\s*!important/, "The wrapper must not outline the fading buttons");
  assert.match(tableActions[0][2], /--color-text-tertiary:\s*var\(--ds-text\)/);
  const popupNeutral = popupRules.find((rule) => rule[1].includes('[role="menu"]')
    && rule[1].includes('[data-markdown-copy="code-block"]')
    && /--color-text-primary:\s*var\(--ds-text\)/.test(rule[2]));
  assert.ok(popupNeutral && /color:\s*var\(--ds-text\)/.test(popupNeutral[2]),
    "Themed menu/code backgrounds must be paired with skin foreground tokens");
  const attachmentPopup = '[data-composer-overlay-floating-ui="true"] > :has(> [data-mention-list-scroll-area])';
  const popupBlur = popupRules.find((rule) => rule[1].includes(attachmentPopup)
    && /backdrop-filter:\s*blur\(24px\)\s*!important/.test(rule[2]));
  assert.ok(popupBlur, "Attachment suggestions must blur the backdrop on their painted list container");
  assert.ok(popupBlur[1].includes('[role="menu"]') && popupBlur[1].includes('[data-ds-part="dialog"]'),
    "Menus and cmdk search dialogs must also obscure underlying conversation glyphs");
  assert.ok(popupBlur[1].trim().startsWith('html[data-dream-skin="active"][data-dream-upload-alpha="true"]'),
    "Popup overlap blur must require uploaded alpha so legacy themes retain their rendering");
  assert.doesNotMatch(popupBlur[2], /(?:background(?:-color)?|opacity|--ds-upload-[\w-]+)\s*:/,
    "Popup readability must not replace uploaded alpha with an opaque background");
  const selectionToolbar = '[role="presentation"].pointer-events-auto.w-fit.max-w-full.overflow-hidden.rounded-lg.bg-surface-elevated-secondary';
  assert.ok(popupBlur[1].includes(selectionToolbar),
    "The painted selection toolbar must obscure conversation glyphs while retaining uploaded alpha");
  const annotationSurface = popupRules.find((rule) => rule[1].replace(/\s+/g, " ").trim()
    === 'html[data-dream-skin="active"][data-dream-upload-alpha="true"] [data-selected-text-annotation-editor] [data-browser-comment-editor-surface] > .pointer-events-auto.isolate.bg-surface-elevated-secondary');
  assert.ok(annotationSurface,
    "Only the selected-text annotation editor's isolated painted card needs an opaque readability surface");
  assert.equal(annotationSurface[2].trim(), 'background-color: rgb(var(--ds-panel-2-rgb)) !important;',
    "The annotation card must use the theme palette without altering layout, focus, opacity or anchored-dialog ownership");
  const menuBlur = popupRules.find((rule) => /backdrop-filter:\s*var\(--ds-menu-override-blur\)/.test(rule[2]));
  assert.ok(menuBlur && menuBlur[1].replace(/\s+/g, " ").trim().startsWith('html[data-dream-skin="active"][data-dream-appearance~="menu-blur"] :where('),
    "Regional menu blur must not borrow popup specificity and override the anchored/search host resets");
  assert.ok(menuBlur[1].includes('[data-ds-part="dialog"][popover] > [data-anchor-positioning]'),
    "Regional blur must still reach the painted anchored card without moving the public dialog part");
  assert.match(css, /\[data-dream-appearance~="menu-blur"\] \[data-ds-part="dialog"\]\[popover\]:has\(> \[data-anchor-positioning\]\),\s*html\[data-dream-skin="active"\]\[data-dream-appearance~="menu-blur"\] \[role="dialog"\]\.unified-search-dialog\s*\{\s*backdrop-filter: none !important;/,
    "Regional blur must leave both positioning hosts unfiltered while their painted children retain blur");
  const popupText = popupRules.find((rule) => rule[1].includes('[data-composer-overlay-floating-ui="true"]')
    && rule[1].includes('[data-dream-upload-alpha="true"]')
    && /--color-codex-description:\s*var\(--ds-text\)/.test(rule[2]));
  assert.ok(popupText && popupText[1].includes('[role="menu"]') && popupText[1].includes('[data-ds-part="dialog"]'),
    "Uploaded-alpha attachment, menu and search descriptions must retain readable foreground tokens");
  assert.match(css, /--ds-task-full-veil/);
  assert.match(css, /data-dream-task-mode="full"/);
  assert.match(css, /background-image:\s*var\(--ds-task-full-veil\),\s*var\(--dream-skin-art\)/);
  assert.match(
    css,
    /(?:__DREAM_SELECTOR_COMPOSER_CHROME__|:is\(\.composer-surface-chrome,[^)]*\)|\.composer-surface-chrome)\s*\{[^}]*background:\s*rgb\(var\(--ds-panel-rgb\) \/ var\(--ds-upload-panel-alpha, \.94\)\)/,
    "Composer background must honor uploaded alpha with the historical 94% fallback",
  );
  assert.match(
    css,
    /data-composer-utility-bar-variant="home"\][\s\S]{0,180}> \[class\*="_ComposerLayoutBody_"\][\s\S]{0,220}background:\s*transparent\s*!important;[\s\S]{0,180}backdrop-filter:\s*none\s*!important;/,
    "The Home-only native Composer body must stay transparent behind the public root.",
  );
  assert.match(
    css,
    /data-composer-placement="thread"\][\s\S]{0,260}> \[class\*="_ComposerLayoutBody_"\][\s\S]{0,220}background:\s*transparent\s*!important;[\s\S]{0,180}backdrop-filter:\s*none\s*!important;/,
    "The thread Composer body must stay transparent behind the public ComposerLayoutRoot.",
  );
  assert.match(
    css,
    /(?:__DREAM_SELECTOR_HOME_UTILITY__|:is\(\[class\*="_homeUtilityBar_"\], \[class\*="_ComposerHomeUtilityBar_"\]\))[\s\S]{0,100}position:\s*relative;[\s\S]{0,60}z-index:\s*3;/,
    "The Home project utility must remain above the composer surface.",
  );
  assert.match(
    css,
    /\[role="main"\]:has\(\[data-testid="home-icon"\]\):has\(:is\(\[class\*="_homeUtilityBar_"\], \[class\*="_ComposerHomeUtilityBar_"\]\)\)\s*:is\(\.composer-surface-chrome,[^)]*\)\s*\{[^}]*border-radius:\s*22px\s*!important;/,
    "The Home Composer must keep rounded corners below the utility bar.",
  );
  assert.match(
    css,
    /\[class~="h-full"\]\[class~="bg-gradient-to-t"\]\[class~="from-surface"\]\[class~="via-surface"\]/,
    "The current 148px sticky composer fade must be removed by its full utility signature.",
  );
  assert.match(
    css,
    /\[class~="h-7"\]\[class~="bg-gradient-to-t"\]\[class~="from-surface"\]\[class~="to-transparent"\]/,
    "The current 28px composer-top fade must be removed by its full utility signature.",
  );
  assert.match(
    css,
    /html\[data-dream-skin="active"\]\[data-dream-art-wide="true"\]:not\(\[data-dream-task-mode="off"\]\)\s+\.thread-scroll-container \.pointer-events-none\.sticky\.bottom-0 > \[class\*="_fade_"\]\.pointer-events-none\.absolute\.from-surface:empty\s*\{\s*background:\s*transparent\s*!important;\s*\}/,
    "The CSS Module composer fade must clear only an empty, inert bottom decoration while preserving layout and controls.",
  );
  const parseRuleDeclarations = (ruleBody) => new Set(
    ruleBody
      .split(";")
      .map((entry) => entry.replace(/\s+/g, " ").trim())
      .filter(Boolean),
  );
  const tableContainerSelector = 'html[data-dream-skin="active"] [data-markdown-text-style] [data-markdown-table="true"]';
  const tableContainerRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === tableContainerSelector);
  assert.equal(tableContainerRules.length, 1, "Markdown table container must have one scoped width and inline-bleed reset rule");
  const tableContainerDeclarations = parseRuleDeclarations(tableContainerRules[0][2]);
  for (const declaration of [
    "box-sizing: border-box !important",
    "width: 100% !important",
    "max-width: 100% !important",
    "min-width: 0 !important",
    "margin-inline: 0 !important",
    "padding-inline: 0 !important",
  ]) {
    assert.ok(
      tableContainerDeclarations.has(declaration),
      `Markdown table container must declare ${declaration};`,
    );
  }
  const tableScrollerSelector = `${tableContainerSelector} > :is([data-horizontal-scroll="true"], [class~="horizontal-scroll-fade-mask"])`;
  const tableScrollerRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === tableScrollerSelector);
  assert.equal(
    tableScrollerRules.length,
    1,
    "Markdown table horizontal scroller must cover both scrollable and non-scrollable states",
  );
  assert.equal(
    popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === `${tableContainerSelector} > [class~="horizontal-scroll-fade-mask"]`).length,
    0,
    "Markdown table scroller must not regress to a fade-mask-only child selector that misses non-scrollable tables",
  );
  const tableScrollerDeclarations = parseRuleDeclarations(tableScrollerRules[0][2]);
  for (const declaration of [
    "box-sizing: border-box !important",
    "width: 100% !important",
    "max-width: 100% !important",
    "min-width: 0 !important",
    "margin-inline: 0 !important",
    "padding-inline: 0 !important",
    "overflow-x: auto !important",
    "overflow-y: hidden !important",
    "mask: none !important",
    "-webkit-mask: none !important",
    "animation-name: none !important",
  ]) {
    assert.ok(
      tableScrollerDeclarations.has(declaration),
      `Markdown table scroller must declare ${declaration};`,
    );
  }
  const backingPseudoSelector = 'html[data-dream-skin="active"] [data-app-shell-surface-backing]::before, html[data-dream-skin="active"] [data-app-shell-surface-backing]::after';
  const backingPseudoRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === backingPseudoSelector);
  assert.equal(backingPseudoRules.length, 1, "Codex 26.1218 surface-backing pseudo-elements must have one active-only paint reset rule");
  assert.equal(
    popupRules.filter((rule) => /\[data-app-shell-surface-backing\]::(?:before|after)/.test(rule[1])).length,
    1,
    "No conflicting rule may re-paint [data-app-shell-surface-backing]::before/::after",
  );
  const backingPseudoDecls = parseRuleDeclarations(backingPseudoRules[0][2]);
  for (const decl of [
    "background: transparent !important",
    "background-image: none !important",
    "border: 0 !important",
    "box-shadow: none !important",
    "outline: none !important",
  ]) {
    assert.ok(backingPseudoDecls.has(decl), `Surface-backing pseudo rule must declare ${decl};`);
  }
  assert.doesNotMatch(backingPseudoRules[0][2], /(?:position|z-index|display|pointer-events|opacity)\s*:/,
    "Clearing surface-backing pseudo paint must not change native layout, stacking or hit testing.");

  const sidePanelSelector = 'html[data-dream-skin="active"] [data-app-shell-workspace] [class~="bg-[var(--app-shell-panel-background,var(--color-surface))]"], html[data-dream-skin="active"] [data-new-tab-scroll-root="true"]';
  const sidePanelRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === sidePanelSelector);
  assert.equal(sidePanelRules.length, 1, "Codex 26.1218 side panel and new-tab scroll root must clear duplicate surface backgrounds");
  assert.ok(parseRuleDeclarations(sidePanelRules[0][2]).has("background: transparent !important"));

  const newTabCapsuleSelector = 'html[data-dream-skin="active"] [data-new-tab-scroll-root="true"] [class*="capsule-"][data-menu-overlay-surface="true"]';
  const newTabCapsuleRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === newTabCapsuleSelector);
  assert.equal(newTabCapsuleRules.length, 1, "New-tab URL capsule must map to the active theme palette");
  const newTabCapsuleDecls = parseRuleDeclarations(newTabCapsuleRules[0][2]);
  assert.ok(newTabCapsuleDecls.has("background: rgb(var(--ds-panel-2-rgb) / var(--ds-upload-panel-alt-alpha, .78)) !important"));
  assert.ok(newTabCapsuleDecls.has("background-image: none !important"));
  assert.ok(newTabCapsuleDecls.has("border: 1px solid var(--ds-immersive-line) !important"));

  const appMenuBar261218Strip = '[data-app-shell-frame="true"][data-app-shell-application-menu-bar="true"] > div[class~="h-(--app-shell-application-menu-height)"]:not([class~="group/application-menu-top-bar"]):not([class*="_ApplicationMenuTopBar_"])';
  const appMenuBar261218Selector = `html[data-dream-skin="active"] ${appMenuBar261218Strip}`;
  const appMenuBar261218Rules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === appMenuBar261218Selector);
  assert.equal(appMenuBar261218Rules.length, 1, "Codex 26.1218 application menu strip must stay seamless over the viewport wallpaper and stay mutually exclusive with legacy menu bars");
  for (const decl of [
    "background: transparent !important",
    "border-bottom: 0 !important",
    "box-shadow: none !important",
    "backdrop-filter: none !important",
  ]) {
    assert.ok(parseRuleDeclarations(appMenuBar261218Rules[0][2]).has(decl), `26.1218 menu bar rule must declare ${decl};`);
  }
  const appMenuBar261218BtnTarget = ':is(button:not(:disabled):not([aria-disabled="true"]):not([data-variant="solid"]), button:not(:disabled):not([aria-disabled="true"]):not([data-variant="solid"]) svg)';
  const appMenuBar261218BtnSelector = `${appMenuBar261218Selector} ${appMenuBar261218BtnTarget}`;
  const appMenuBar261218BtnRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === appMenuBar261218BtnSelector);
  assert.equal(appMenuBar261218BtnRules.length, 1, "Codex 26.1218 menu bar enabled non-solid controls must bind foreground color");
  assert.ok(parseRuleDeclarations(appMenuBar261218BtnRules[0][2]).has("color: var(--ds-text) !important"));
  const appMenuBar261218DarkShadowSelector = `html[data-dream-skin="active"][data-dream-shell="dark"] ${appMenuBar261218Strip} ${appMenuBar261218BtnTarget}`;
  const appMenuBar261218DarkShadowRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === appMenuBar261218DarkShadowSelector);
  assert.equal(appMenuBar261218DarkShadowRules.length, 1, "Codex 26.1218 dark-shell menu bar controls must preserve legibility text-shadow");
  assert.ok(parseRuleDeclarations(appMenuBar261218DarkShadowRules[0][2]).has("text-shadow: 0 1px 2px rgb(var(--ds-bg-rgb) / .82) !important"));

  const expandedShellMain = 'main:is(.main-surface, [data-app-shell-main-surface], [class*="_MainContentSurface_"])';
  const threadFooterPseudoSelector = [
    `html[data-dream-skin="active"][data-dream-art-wide="true"]:not([data-dream-task-mode="off"]) ${expandedShellMain} [class*="shiftWithTranscript"].pointer-events-none.bottom-0::before`,
    `html[data-dream-skin="active"][data-dream-art-wide="true"]:not([data-dream-task-mode="off"]) ${expandedShellMain} [class*="shiftWithTranscript"].pointer-events-none.bottom-0::after`,
  ].join(", ");
  const threadFooterPseudoRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === threadFooterPseudoSelector);
  assert.equal(threadFooterPseudoRules.length, 1, "Codex 26.1218 thread footer ::before/::after fades must be cleared only in active wide non-off task modes");
  assert.ok(parseRuleDeclarations(threadFooterPseudoRules[0][2]).has("background: transparent !important"));
  assert.ok(parseRuleDeclarations(threadFooterPseudoRules[0][2]).has("background-image: none !important"));

  const threadScrollbarSelector = `html[data-dream-skin="active"] ${expandedShellMain} .thread-scroll-container, html[data-dream-skin="active"] [data-new-tab-scroll-root="true"]`;
  const threadScrollbarRules = popupRules.filter((rule) => rule[1].replace(/\s+/g, " ").trim() === threadScrollbarSelector);
  assert.equal(threadScrollbarRules.length, 1, "Thread and new-tab scroll containers must theme scrollbar-color independently");
  assert.ok(parseRuleDeclarations(threadScrollbarRules[0][2]).has("scrollbar-color: rgb(var(--ds-accent-rgb) / .38) transparent"));

  const splitTopLevelComma = (input) => {
    const parts = [];
    let depth = 0;
    let start = 0;
    for (let i = 0; i < input.length; i += 1) {
      const ch = input[i];
      if (ch === "(" || ch === "[") depth += 1;
      else if (ch === ")" || ch === "]") depth -= 1;
      else if (ch === "," && depth === 0) {
        parts.push(input.slice(start, i).trim());
        start = i + 1;
      }
    }
    parts.push(input.slice(start).trim());
    return parts;
  };
  const normalizeSelectorSpacing = (selector) =>
    selector
      .replace(/\s+/g, " ")
      .replace(/\(\s+/g, "(")
      .replace(/\s+\)/g, ")")
      .replace(/\s*,\s*/g, ", ")
      .trim();
  const extractMatchingGroup = (text, openIndex) => {
    let depth = 0;
    for (let i = openIndex; i < text.length; i += 1) {
      if (text[i] === "(") depth += 1;
      else if (text[i] === ")") {
        depth -= 1;
        if (depth === 0) return text.slice(openIndex + 1, i);
      }
    }
    throw new Error(`Unclosed group in selector: ${text}`);
  };
  const dotRules = [
    ...css
      .replace(/\/\*[\s\S]*?\*\//g, "")
      .matchAll(/([^{}]+)\{([^{}]*)\}/g),
  ]
    .map((rule) => ({
      selector: normalizeSelectorSpacing(rule[1]),
      declarations: parseRuleDeclarations(rule[2]),
    }))
    .filter((rule) => rule.selector.includes(".messaging-root.messaging-embedded"));
  assert.equal(
    dotRules.length,
    11,
    "Dot embedded conversation & reply-chain support must keep all 11 scoped rules",
  );
  const dotExclusion =
    ':not(:is([data-app-shell-active-page="false"], [role="dialog"]:not(.reply-chain-focus-panel), [aria-modal="true"]), :is([data-app-shell-active-page="false"], [role="dialog"]:not(.reply-chain-focus-panel), [aria-modal="true"]) *)';
  const dotTranscriptGroup =
    ":is(.messaging-root.messaging-embedded > .thread-pane, .reply-chain-focus-panel .reply-chain-transcript)";
  for (const rule of dotRules) {
    assert.equal(
      splitTopLevelComma(rule.selector).length,
      1,
      `Dot rules must not contain unscoped top-level selector lists: ${rule.selector}`,
    );
    assert.ok(
      rule.selector.startsWith('html[data-dream-skin="active"]'),
      `Every Dot rule must be gated by active Dream Skin: ${rule.selector}`,
    );
    assert.ok(
      rule.selector.includes('main:is([data-ds-part="main"], [data-app-shell-main-surface])'),
      `Every Dot rule must target the main shell surface: ${rule.selector}`,
    );
    assert.ok(
      rule.selector.endsWith(dotExclusion) || rule.selector.endsWith(`${dotExclusion}::before`),
      `Every Dot rule must terminate with inactive-page and modal-dialog exclusions: ${rule.selector}`,
    );
  }
  const uniqueDotRule = (predicate, label) => {
    const matches = dotRules.filter(predicate);
    assert.equal(matches.length, 1, `Expected exactly 1 Dot rule for ${label}, found ${matches.length}`);
    return matches[0];
  };
  const dotPaneRule = uniqueDotRule(
    (rule) =>
      rule.selector.startsWith(
        'html[data-dream-skin="active"] main:is([data-ds-part="main"], [data-app-shell-main-surface]) :is(',
      ),
    "embedded pane transparency",
  );
  const paneIsOpen = dotPaneRule.selector.indexOf(" :is(") + 4;
  const paneBranches = splitTopLevelComma(extractMatchingGroup(dotPaneRule.selector, paneIsOpen))
    .map(normalizeSelectorSpacing)
    .sort();
  assert.deepEqual(
    paneBranches,
    [
      ".messaging-root.messaging-embedded:has(> .workspace > main.thread-pane)",
      ".messaging-root.messaging-embedded > .workspace > main.thread-pane",
      ".messaging-root.messaging-embedded > .workspace > main.thread-pane > .messaging-root.messaging-embedded",
      ".messaging-root.messaging-embedded > .workspace > main.thread-pane > .messaging-root.messaging-embedded > .thread-pane",
    ].sort(),
    "Dot pane transparency rule must enumerate all 4 exact nested pane branches",
  );
  assert.ok(dotPaneRule.declarations.has("background-color: transparent !important"));
  const dotReplyPanelRule = uniqueDotRule(
    (rule) => rule.selector.endsWith(`main.thread-pane .reply-chain-focus-panel${dotExclusion}`),
    "reply-chain focus panel host reset",
  );
  for (const decl of [
    "background: transparent !important",
    "border: 0 !important",
    "border-radius: 0 !important",
    "box-shadow: none !important",
    "backdrop-filter: none !important",
  ]) {
    assert.ok(dotReplyPanelRule.declarations.has(decl), `Dot reply panel host rule must declare ${decl}`);
  }
  const dotReplyBackdropRule = uniqueDotRule(
    (rule) =>
      rule.selector.endsWith(
        `.reply-chain-focus-panel:not([data-focus-exiting]):not([data-focus-backdrop-exiting]) > .reply-chain-backdrop${dotExclusion}`,
      ),
    "reply-chain focus backdrop tint",
  );
  assert.ok(
    dotReplyBackdropRule.declarations.has("background-color: rgb(var(--ds-bg-rgb) / var(--ds-upload-bg-alpha, .42)) !important"),
    "Dot reply-chain backdrop must tint gently from active theme background without blocking exit fade",
  );
  const dotReplyBackdropBeforeRule = uniqueDotRule(
    (rule) => rule.selector.endsWith(`.reply-chain-focus-panel > .reply-chain-backdrop${dotExclusion}::before`),
    "reply-chain focus backdrop toolbar strip clear",
  );
  assert.ok(
    dotReplyBackdropBeforeRule.declarations.has("background-color: transparent !important"),
    "Dot reply-chain backdrop ::before toolbar strip must be transparent",
  );
  const dotRowRule = uniqueDotRule(
    (rule) => rule.selector.endsWith(`${dotTranscriptGroup} .message-list > article.message-row${dotExclusion}`),
    "message row reset",
  );
  for (const declaration of [
    "background-color: transparent !important",
    "border-color: transparent !important",
    "box-shadow: none !important",
    "backdrop-filter: none !important",
  ]) {
    assert.ok(dotRowRule.declarations.has(declaration), `Dot row rule must declare ${declaration}`);
  }
  const dotIncomingBaseRule = uniqueDotRule(
    (rule) =>
      !rule.selector.includes("messageFocused") &&
      rule.selector.endsWith(
        `${dotTranscriptGroup} .message-list > article.message-row:not(.self) > .message-bubble-wrap .message-surface${dotExclusion}`,
      ),
    "incoming bubble base alpha",
  );
  for (const token of ["--codex-row-hover", "--dot-activity-bubble-background"]) {
    assert.ok(
      dotIncomingBaseRule.declarations.has(
        `${token}: rgb(var(--ds-panel-rgb) / var(--ds-message-alpha, var(--ds-upload-panel-alpha, .58)))`,
      ),
      `Incoming Dot bubble surfaces must bind ${token}`,
    );
  }
  const dotIncomingFocusedRule = uniqueDotRule(
    (rule) =>
      rule.selector.includes('[data-dream-appearance~="messageFocused"]') &&
      rule.selector.endsWith(
        `${dotTranscriptGroup} .message-list > article.message-row:not(.self):is(:hover, :focus-within) > .message-bubble-wrap .message-surface${dotExclusion}`,
      ),
    "incoming bubble focused alpha",
  );
  for (const token of ["--codex-row-hover", "--dot-activity-bubble-background"]) {
    assert.ok(
      dotIncomingFocusedRule.declarations.has(
        `${token}: rgb(var(--ds-panel-rgb) / var(--ds-message-focused-alpha))`,
      ),
      `Incoming Dot bubble surfaces must honor messageFocused alpha for ${token}`,
    );
  }
  const interactiveBlocks = [...css.matchAll(/\/\* DREAM_SKIN_APPEARANCE_INTERACTIVE_START \*\/([\s\S]*?)\/\* DREAM_SKIN_APPEARANCE_INTERACTIVE_END \*\//g)]
    .map((m) => m[1])
    .join("\n");
  assert.ok(
    interactiveBlocks.includes('[data-dream-appearance~="messageFocused"]') &&
      interactiveBlocks.includes(".reply-chain-focus-panel .reply-chain-transcript"),
    "Dot messageFocused rule must reside inside DREAM_SKIN_APPEARANCE_INTERACTIVE markers so idle threads skip it",
  );
  const dotMultipartRule = uniqueDotRule(
    (rule) =>
      rule.selector.endsWith(
        `${dotTranscriptGroup} .message-list > article.message-row:not(.self) > .message-bubble-wrap .message-surface > .message-bubble:has(.message-bubble)${dotExclusion}`,
      ),
    "multipart wrapper transparency",
  );
  assert.ok(
    dotMultipartRule.declarations.has("background-color: transparent !important"),
    "Multipart Dot outer wrapper bubble must clear its background",
  );
  const dotOutgoingRule = uniqueDotRule(
    (rule) =>
      rule.selector.endsWith(
        `${dotTranscriptGroup} .message-list > article.message-row.self:not(.assistant) > .message-bubble-wrap .message-surface > .message-bubble [data-markdown-text-style="assistant-message"][data-markdown-text-tone="inherit"]${dotExclusion}`,
      ),
    "outgoing bubble contrast",
  );
  assert.ok(
    dotOutgoingRule.declarations.has("color: inherit !important") &&
      dotOutgoingRule.declarations.has("text-shadow: none !important"),
    "Outgoing Dot bubbles must preserve inherited foreground contrast without text-shadow",
  );
  const dotComposerRule = uniqueDotRule(
    (rule) =>
      rule.selector.endsWith(
        `.messaging-root.messaging-embedded > .workspace > main.thread-pane .composer-wrap${dotExclusion}`,
      ),
    "composer safe-area bottom border",
  );
  assert.ok(
    dotComposerRule.declarations.has("border-bottom-color: transparent !important"),
    "Dot composer safe-area bottom border must remain transparent without collapsing layout spacing",
  );
  const dotFadeRule = uniqueDotRule(
    (rule) =>
      rule.selector.startsWith(
        'html[data-dream-skin="active"]:is([data-dream-task-mode="full"], [data-dream-art-task-mode="full"])',
      ),
    "full-mode decorative fades",
  );
  const fadePrefix = "main.thread-pane :is(";
  const fadeIsOpen = dotFadeRule.selector.indexOf(fadePrefix) + fadePrefix.length - 1;
  assert.ok(fadeIsOpen >= fadePrefix.length - 1, "Dot fade rule must scope its :is(...) targets under main.thread-pane");
  const fadeBranches = splitTopLevelComma(extractMatchingGroup(dotFadeRule.selector, fadeIsOpen))
    .map(normalizeSelectorSpacing)
    .sort();
  assert.deepEqual(
    fadeBranches,
    [
      '[class*="_floatingHeader_"]',
      ".reply-chain-focus-panel > .reply-chain-header",
      '.composer-wrap [class*="_composer_"] .bg-gradient-to-t.from-surface',
      ".composer-wrap [data-dot-composer] > .pointer-events-none > .pointer-events-none.from-surface",
    ].sort(),
    "Dot fade rule must cover floating headers, reply-chain headers, and both 26.1007 and 26.1218 composer fade structures",
  );
  assert.ok(
    dotFadeRule.declarations.has("background-image: none !important"),
    "Dot decorative header/composer fade removal must be restricted to full task mode",
  );
  assert.match(
    css,
    /\[data-response-annotation-conversation\]\[data-response-annotation-target\][\s\S]{0,900}backdrop-filter:\s*blur\(20px\)/,
    "Streaming reasoning needs a readable single themed surface.",
  );
  assert.match(
    css,
    /\[data-local-conversation-final-assistant\][\s\S]{0,160}\[data-response-annotation-conversation\]\[data-response-annotation-target\][\s\S]{0,260}background:\s*transparent\s*!important/,
    "Final assistant messages must not retain a nested reasoning surface.",
  );
  assert.match(
    css,
    /\[data-local-conversation-item-target-ids\][\s\S]{0,900}backdrop-filter:\s*blur\(18px\)/,
    "Expanded command details need a readable themed surface.",
  );
  assert.match(
    css,
    /button\[class~="bg-primary-solid"\][\s\S]{0,520}color:\s*var\(--ds-on-accent\)\s*!important/,
    "Current composer actions must retain computed accent foreground contrast.",
  );
  assert.match(
    css,
    /(?:__DREAM_SELECTOR_SHELL_MAIN__|main:is\(\.main-surface, \[data-app-shell-main-surface\], \[class\*="_MainContentSurface_"\]\))[\s\S]{0,180}\[data-vscode-context\]\[tabindex="0"\]:focus-visible[\s\S]{0,120}outline:\s*none\s*!important;/,
    "The non-interactive Codex route wrapper must not draw a window-sized focus outline.",
  );
  assert.match(
    css,
    /:not\(:has\(main:is\(\.main-surface, \[data-app-shell-main-surface\], \[class\*=\"_MainContentSurface_\"\]\)\)\)[\s\S]{0,120}\[data-ds-part="sidebar"\]/,
    "Core CSS must style the validated generic sidebar when the exact shell selector is absent.",
  );
  assert.match(
    css,
    /:not\(:has\(main:is\(\.main-surface, \[data-app-shell-main-surface\], \[class\*=\"_MainContentSurface_\"\]\)\)\)[\s\S]{0,180}\[data-ds-part="main"\]/,
    "Core CSS must paint a validated generic main surface.",
  );
  assert.match(
    css,
    /:not\(:has\(main:is\(\.main-surface, \[data-app-shell-main-surface\], \[class\*=\"_MainContentSurface_\"\]\)\)\)[\s\S]{0,120}\[data-ds-part="composer"\]/,
    "Core CSS must style the validated generic composer.",
  );
  // Every home/project selector must stay behind the root skin gate.  A
  // marker-class-to-:has() conversion must never leave native layout rules
  // active after pause/restore.
  const unscoped = unscopedCssRules(css).join("\n");
  assert.doesNotMatch(unscoped, /\[role="main"\]:has\(\[data-testid="home-icon"\]\)/);
  assert.doesNotMatch(unscoped, /\.group\\\/project-selector/);

  const home = makeFixture({ nativeAppearance: "dark" });
  vm.runInNewContext(home.payloadFor({ art: { safeArea: "left", taskMode: "banner" } }), home.context);
  const state = home.window.__CODEX_DREAM_SKIN_STATE__;
  assert.equal(home.attrs.get("data-dream-skin"), "active");
  assert.equal(home.attrs.get("data-dream-shell"), "dark");
  assert.equal(home.attrs.get("data-ds-part"), "root");

  // Dot's fullscreen reply-chain focus pane carries role="dialog" without aria-modal.
  // Confirm refreshParts skips tagging it as data-ds-part="dialog" so generic and
  // community dialog card rules never paint an opaque overlay over replies, while
  // real modal dialogs still receive data-ds-part="dialog".
  {
    const dotDlg = makeFixture({ nativeAppearance: "dark" });
    const makeNode = (name, parent, attrList = [], matchList = []) => {
      const vals = new Map(attrList);
      const matches = new Set(matchList);
      const node = {
        name,
        parentElement: parent,
        getAttribute: (k) => (vals.has(k) ? vals.get(k) : null),
        setAttribute: (k, v) => vals.set(k, String(v)),
        removeAttribute: (k) => vals.delete(k),
        hasAttribute: (k) => vals.has(k),
        matches: (s) => matches.has(s),
        closest(s) {
          let cur = node;
          while (cur) {
            if (cur.matches?.(s)) return cur;
            cur = cur.parentElement;
          }
          return null;
        },
        contains(c) {
          let cur = c;
          while (cur) {
            if (cur === node) return true;
            cur = cur.parentElement;
          }
          return false;
        },
        querySelector: () => null,
      };
      dotDlg.domNodes.add(node);
      return node;
    };
    const dotThreadPane = makeNode("dot-thread-pane", dotDlg.partFixtures.main, [], [
      ".messaging-root.messaging-embedded > .workspace > main.thread-pane",
    ]);
    const replyFocusPanel = makeNode("reply-focus-panel", dotThreadPane, [["role", "dialog"]], [
      ".reply-chain-focus-panel",
      '[role="dialog"]',
    ]);
    const modalReplyDialog = makeNode("modal-in-dot", dotThreadPane, [["role", "dialog"], ["aria-modal", "true"]], [
      ".reply-chain-focus-panel",
      '[role="dialog"]',
      '[aria-modal="true"]',
    ]);
    const regularDialog = makeNode("regular-dialog", dotDlg.partFixtures.main, [["role", "dialog"]], [
      '[role="dialog"]',
    ]);
    const origQsa = dotDlg.document.querySelectorAll;
    dotDlg.document.querySelectorAll = (sel) => {
      if (sel === '[role="dialog"]') return [replyFocusPanel, modalReplyDialog, regularDialog];
      return origQsa(sel);
    };
    vm.runInNewContext(dotDlg.payloadFor({ art: { safeArea: "left", taskMode: "full" } }, css), dotDlg.context);
    assert.equal(replyFocusPanel.getAttribute("data-ds-part"), null,
      "Dot reply-chain focus pane must not be tagged as data-ds-part=dialog");
    assert.equal(modalReplyDialog.getAttribute("data-ds-part"), "dialog",
      "Real aria-modal dialogs must retain data-ds-part=dialog");
    assert.equal(regularDialog.getAttribute("data-ds-part"), "dialog",
      "Standard [role=dialog] overlays must retain data-ds-part=dialog");
    // Verify Dot's two :has() predicates are compiled into scoped markers (zero raw :has() per #527)
    // and only mark their exact hosts without scanning unrelated nodes.
    const dotOuterRoot = makeNode("dot-outer-root", dotDlg.partFixtures.main, [["class", "messaging-root messaging-embedded"]], [
      ".messaging-root.messaging-embedded",
    ]);
    dotOuterRoot.querySelector = (sel) => (sel === ":scope > .workspace > main.thread-pane" ? dotThreadPane : null);
    const dotInnerRoot = makeNode("dot-inner-root", dotThreadPane, [["class", "messaging-root messaging-embedded"]], [
      ".messaging-root.messaging-embedded",
    ]);
    const multipartBubble = makeNode("multipart-bubble", dotThreadPane, [["class", "message-bubble"]], [
      ".message-bubble",
    ]);
    const innerPartBubble = makeNode("inner-part-bubble", multipartBubble, [["class", "message-bubble"]], [
      ".message-bubble",
    ]);
    multipartBubble.querySelector = (sel) => (sel === ".message-bubble" ? innerPartBubble : null);
    const leafBubble = makeNode("leaf-bubble", dotThreadPane, [["class", "message-bubble"]], [
      ".message-bubble",
    ]);
    const prevQsa = dotDlg.document.querySelectorAll;
    dotDlg.document.querySelectorAll = (sel) => {
      if (sel === ".messaging-root.messaging-embedded") return [dotOuterRoot, dotInnerRoot];
      if (sel === ".message-bubble") return [multipartBubble, innerPartBubble, leafBubble];
      return prevQsa(sel);
    };
    const dotState = dotDlg.window.__CODEX_DREAM_SKIN_STATE__;
    const dotObserver = dotDlg.observers.find((observer) => observer.options?.childList);
    dotObserver.callback([{
      type: "childList",
      target: dotThreadPane,
      addedNodes: [{ nodeType: 1, tagName: "DIV", firstElementChild: null, matches: (s) => s.includes(".message-bubble") }],
      removedNodes: [],
    }]);
    dotDlg.flushTimers(100);
    const activeSheetText = dotDlg.document.adoptedStyleSheets[0]?.text || "";
    assert.ok(!activeSheetText.includes(":has("),
      "Default theme stylesheet with Dot rules must still contain zero raw :has() selectors (#527)");
    assert.ok(!activeSheetText.includes('[data-dream-appearance~="messageFocused"]'),
      "Idle Dot messageFocused rule must be omitted when interactive appearance flags are inactive");
    const dotRootAttr = activeSheetText.match(/\.messaging-root\.messaging-embedded:is\(:where\(\[(data-dream-has-\d+)\]\)/)?.[1];
    const dotBubbleAttr = activeSheetText.match(/\.message-bubble:is\(:where\(\[(data-dream-has-\d+)\]\)/)?.[1];
    assert.ok(dotRootAttr, "Dot root predicate must compile to a cached data-dream-has marker");
    assert.ok(dotBubbleAttr, "Dot nested-bubble predicate must compile to a cached data-dream-has marker");
    assert.equal(dotOuterRoot.getAttribute(dotRootAttr), "true",
      "Outer Dot .messaging-root.messaging-embedded must receive its scoped predicate marker");
    assert.equal(dotInnerRoot.getAttribute(dotRootAttr), null,
      "Inner Dot .messaging-root.messaging-embedded without > .workspace > main.thread-pane must not be marked");
    assert.equal(multipartBubble.getAttribute(dotBubbleAttr), "true",
      "Multipart outer .message-bubble must receive its scoped predicate marker");
    assert.equal(innerPartBubble.getAttribute(dotBubbleAttr), null,
      "Inner leaf .message-bubble must not receive the nested-bubble marker");
    assert.equal(leafBubble.getAttribute(dotBubbleAttr), null,
      "Single-part .message-bubble must not receive the nested-bubble marker");

    // Unrelated substring class churn (e.g. workspace-pill) must stay zero-cost;
    // exact Dot class toggles must schedule predicate/part refreshes.
    const beforeChurn = { parts: dotState.metrics.partPasses, preds: dotState.metrics.predicatePasses };
    const unrelatedClassNode = makeNode("unrelated", dotDlg.partFixtures.main, [["class", "workspace-pill"]], []);
    dotObserver.callback([{ type: "attributes", target: unrelatedClassNode, attributeName: "class", oldValue: "pill" }]);
    dotDlg.flushTimers(100);
    assert.deepEqual(
      { parts: dotState.metrics.partPasses, preds: dotState.metrics.predicatePasses },
      beforeChurn,
      "Unrelated class tokens containing 'workspace' must not trigger Dot predicate/part refreshes",
    );
    replyFocusPanel.setAttribute("class", "reply-chain-panel");
    replyFocusPanel.matches = (s) => s === '[role="dialog"]';
    dotObserver.callback([{
      type: "attributes",
      target: replyFocusPanel,
      attributeName: "class",
      oldValue: "reply-chain-panel reply-chain-focus-panel",
    }]);
    dotDlg.flushTimers(100);
    assert.ok(dotState.metrics.partPasses > beforeChurn.parts,
      "Toggling reply-chain-focus-panel class must schedule a part refresh");
    assert.equal(replyFocusPanel.getAttribute("data-ds-part"), "dialog",
      "Removing reply-chain-focus-panel class from a dialog must restore data-ds-part=dialog");
    dotState.cleanup();
  }
  assert.equal(state.styleMode, "adopted");
  assert.equal(home.document.adoptedStyleSheets.length, 1);
  assert.equal(state.scope.baseState, "home");
  assert.equal(state.scope.level, "L1");
  assert.equal(home.rootStyle.values.get("--dream-skin-brand-subtitle"), '"CODEX DREAM SKIN"');
  assert.equal(home.rootStyle.values.get("--dream-skin-status"), '"DREAM SKIN ONLINE"');
  assert.equal(home.rootStyle.values.get("--ds-theme-surface-radius"), "12px");
  assert.equal(home.rootStyle.values.get("--ds-theme-surface-opacity"), "1");
  assert.equal(home.rootStyle.values.get("--ds-theme-surface-blur"), "0px");
  const publicDefaults = {
    "--ds-theme-font-family": "system",
    "--ds-theme-font-scale": "1",
    "--ds-theme-surface-border-alpha": "0.14",
    "--ds-theme-surface-shadow": "soft",
    "--ds-theme-image-zoom": "1",
    "--ds-theme-image-dim": "0",
    "--ds-theme-image-task-intensity": "0.35",
    "--ds-theme-density-scale": "standard",
    "--ds-theme-motion-level": "standard",
  };
  for (const [variable, expected] of Object.entries(publicDefaults)) {
    assert.equal(home.rootStyle.values.get(variable), expected);
  }
  assert.equal(home.rootStyle.values.get("--ds-theme-image-focus-x"), "0.72");
  assert.equal(home.rootStyle.values.get("--ds-theme-image-focus-y"), "0.5");
  const composition = makeFixture();
  vm.runInNewContext(composition.payloadFor({ art: { focusX: 0.3, focusY: 0.4, zoom: 1.5 },
    artMetadata: { width: 1600, height: 1000 } }), composition.context);
  assert.equal(composition.rootStyle.values.get("--ds-theme-image-zoom"), "1.5");
  assert.equal(composition.rootStyle.values.get("--dream-art-position"), "30.00% 40.00%");
  assert.equal(composition.rootStyle.values.get("--ds-art-size"), "max(150vw, 240vh) max(93.75vw, 150vh)");
  vm.runInNewContext(composition.payloadFor({ art: { focusX: 0.3, focusY: 0.4, zoom: 1.5 },
    artMetadata: { width: 1600, height: 1000 },
    userAppearanceOverrides: { imageFocusX: 0, imageFocusY: 100, imageZoom: 200 } }), composition.context);
  assert.equal(composition.rootStyle.values.get("--ds-theme-image-zoom"), "2");
  assert.equal(composition.rootStyle.values.get("--dream-art-position"), "0.00% 100.00%");
  assert.equal(state.metrics.routePasses, 1);
  assert.equal(state.metrics.partPasses, 1);
  assert.equal(state.metrics.layoutReads, 0, "Runtime must not perform layout reads");
  assert.equal(home.rootClasses.writes.length, 0, "Runtime must not write classes");
  const partObserver = home.observers.find((observer) => observer.options?.childList);
  const rootObserver = home.observers.find((observer) => observer.options?.attributes);
  assert.ok(partObserver?.options?.subtree, "Dynamic parts require one subtree child-list observer");
  assert.ok(rootObserver && !rootObserver.options?.childList && !rootObserver.options?.subtree);
  const expectedParts = {
    sidebar: "sidebar",
    main: "main",
    header: "header",
    home: "home",
    homeHero: "home-hero",
    projectList: "project-list",
    thread: "thread",
    legacyMessage: "message",
    composer: "composer",
    composerToolbar: "composer-toolbar",
  };
  for (const [fixtureKey, part] of Object.entries(expectedParts)) {
    assert.equal(home.partFixtures[fixtureKey].getAttribute("data-ds-part"), part,
      `${part} must be exposed through the public Safe CSS bridge`);
  }
  assert.equal(home.partFixtures.main.closest('[data-app-shell-active-page="false"]'), null,
    "The original Home fixture retains legacy DOM without active-page markers.");

  const workHome = makeFixture();
  const workRouteSelector = '[data-rail-home-surface="home"] main[data-app-shell-main-surface] [role="main"]';
  const workQuery = workHome.document.querySelectorAll;
  workHome.document.body.setAttribute("data-rail-home-surface", "home");
  workHome.document.querySelectorAll = (selector) => {
    if (selector === '[data-testid="home-icon"]'
      || selector === '[role="main"]:has([data-testid="home-icon"])') return [];
    if (selector === workRouteSelector) return workHome.document.body.getAttribute("data-rail-home-surface") === "home"
      ? [workHome.partFixtures.home] : [];
    return workQuery(selector);
  };
  vm.runInNewContext(workHome.payloadFor(), workHome.context);
  const workState = workHome.window.__CODEX_DREAM_SKIN_STATE__;
  assert.equal(workState.scope.baseState, "home");
  assert.equal(workState.scope.level, "L1");
  assert.equal(workHome.partFixtures.home.getAttribute("data-ds-part"), "home");
  const switchWorkRouteAttribute = (value) => {
    const target = workHome.document.body;
    const attributeName = "data-rail-home-surface";
    const oldValue = target.getAttribute(attributeName);
    if (value === null) target.removeAttribute(attributeName);
    else target.setAttribute(attributeName, value);
    // Deliver only mutations the real observer subscribed to. Direct ensure()
    // would hide a missing attributeFilter entry during DOM-reusing navigation.
    for (const observer of workHome.observers) {
      if (observer.observations.some(({ target: observed, options }) =>
        options.attributes && (observed === target || options.subtree && observed.contains(target))
        && (!options.attributeFilter || options.attributeFilter.includes(attributeName)))) {
        observer.callback([{ type: "attributes", attributeName, oldValue, target }]);
      }
    }
    workHome.flushTimers(80);
  };
  switchWorkRouteAttribute(null);
  assert.equal(workState.scope.baseState, "thread",
    "Removing the modern home anchor must restore thread scope");
  assert.equal(workHome.partFixtures.home.getAttribute("data-ds-part"), null);

  switchWorkRouteAttribute("home");
  assert.equal(workState.scope.baseState, "home",
    "Attribute-only Work navigation must restore home scope without rebuilding the DOM");
  assert.equal(workHome.partFixtures.home.getAttribute("data-ds-part"), "home");
  assert.equal(workState.metrics.routePasses, 3);
  workHome.document.querySelectorAll = (selector) => {
    if (selector.startsWith("header:is(")) return [];
    if (selector === '[data-testid="home-icon"]'
      || selector === '[role="main"]:has([data-testid="home-icon"])') return [];
    if (selector === workRouteSelector) return [workHome.partFixtures.home];
    return workQuery(selector);
  };
  workState.ensure({ scope: true, parts: true });
  assert.equal(workState.scope.level, "L0",
    "Modern Home must still fail readiness when a required header is absent");
  assert.ok(workState.scope.missingL1.includes("header-tint"));

  const cachedWork = makeFixture({ cachedPages: true });
  const cachedWorkQuery = cachedWork.document.querySelectorAll;
  cachedWork.document.querySelectorAll = (selector) => {
    if (selector === '[data-testid="home-icon"]'
      || selector === '[role="main"]:has([data-testid="home-icon"])') return [];
    if (selector === workRouteSelector) return [cachedWork.partFixtures.home];
    return cachedWorkQuery(selector);
  };
  vm.runInNewContext(cachedWork.payloadFor(), cachedWork.context);
  assert.equal(cachedWork.window.__CODEX_DREAM_SKIN_STATE__.scope.baseState, "thread",
    "Retained inactive Work Home must not override the active conversation");
  assert.equal(cachedWork.partFixtures.home.getAttribute("data-ds-part"), null);

  const cached = makeFixture({ cachedPages: true });
  vm.runInNewContext(cached.payloadFor(), cached.context);
  const cachedState = cached.window.__CODEX_DREAM_SKIN_STATE__;
  const cachedParts = cached.partFixtures;
  assert.equal(cachedState.scope.baseState, "thread",
    "Cached Home and Settings preceding the active thread must not choose its scope.");
  assert.equal(cachedState.scope.level, "L1");
  for (const key of ["main", "header", "home", "homeHero", "composer", "composerToolbar"]) {
    assert.equal(cachedParts[key].getAttribute("data-ds-part"), null,
      `Inactive Home ${key} must not receive a public theme part.`);
  }
  assert.equal(cachedParts.activeMain.getAttribute("data-ds-part"), "main");
  assert.equal(cachedParts.activeComposer.getAttribute("data-ds-part"), "composer");
  assert.equal(cachedParts.thread.getAttribute("data-ds-part"), "thread");
  const cachedObserver = cached.observers.find((observer) => observer.options?.childList);
  assert.equal(cachedObserver.options.attributes, true,
    "Attribute-only route activation must be observed.");
  assert.ok(cachedObserver.options.attributeFilter.includes("data-app-shell-active-page"));
  assert.ok(!cachedObserver.options.attributeFilter.includes("data-ds-part")
    && !cachedObserver.options.attributeFilter.some((name) => name.startsWith("data-dream-has-"))
    && !cachedObserver.options.attributeFilter.includes("style"),
    "The part observer must ignore its own writes and native scroll positioning styles.");
  const switchCachedPage = (activeHome) => {
    cachedParts.homePage.setAttribute("data-app-shell-active-page", String(activeHome));
    cachedParts.threadPage.setAttribute("data-app-shell-active-page", String(!activeHome));
    cachedObserver.callback([cachedParts.homePage, cachedParts.threadPage].map((target) => ({
      type: "attributes", attributeName: "data-app-shell-active-page", target,
    })));
    cached.flushTimers(80);
  };
  switchCachedPage(true);
  assert.equal(cachedState.scope.baseState, "home",
    "Activating cached Home must refresh scope even though its icon is intentionally hidden.");
  assert.equal(cachedState.scope.level, "L1");
  assert.equal(cachedParts.home.getAttribute("data-ds-part"), "home");
  assert.equal(cachedParts.composer.getAttribute("data-ds-part"), "composer");
  assert.equal(cachedParts.activeMain.getAttribute("data-ds-part"), null);
  assert.equal(cachedParts.activeComposer.getAttribute("data-ds-part"), null);
  assert.equal(cachedParts.thread.getAttribute("data-ds-part"), null);
  switchCachedPage(false);
  assert.equal(cachedState.scope.baseState, "thread");
  assert.equal(cachedParts.home.getAttribute("data-ds-part"), null);
  assert.equal(cachedParts.composer.getAttribute("data-ds-part"), null);
  assert.equal(cachedParts.activeComposer.getAttribute("data-ds-part"), "composer");
  assert.equal(cachedState.metrics.routePasses, 3,
    "Both attribute-only route changes must refresh scope once.");
  assert.equal(cachedState.metrics.layoutReads, 0);
  // A stale marker from an older injection is absent from the current part set.
  // Cleanup must still remove it from an inactive page through the full DOM.
  cachedParts.homeIcon.setAttribute("data-ds-part", "home-hero");
  assert.equal(cachedState.cleanup(), true);
  assert.ok([...cached.domNodes].every((node) => node.getAttribute("data-ds-part") === null),
    "Cleanup must remove active parts and stale markers inside inactive pages.");

  const composerBridgeCss = `@layer dreamskin-community {
    [data-ds-part="composer"] {
      --ds-community-composer-border-color: rgba(255, 255, 255, 0.28) !important;
      --ds-community-composer-border-width: 1px !important;
      --ds-community-composer-border-style: solid !important;
    }
  }`;
  const bridgedComposer = makeFixture({ nativeAppearance: "dark" });
  bridgedComposer.partFixtures.composer.style.setProperty("border-color", "red");
  bridgedComposer.partFixtures.composer.style.setProperty("border-width", "2px", "important");
  bridgedComposer.partFixtures.composer.style.setProperty("border-style", "dashed");
  vm.runInNewContext(bridgedComposer.payloadFor({}, composerBridgeCss), bridgedComposer.context);
  for (const property of ["border-color", "border-width", "border-style"]) {
    assert.equal(
      bridgedComposer.partFixtures.composer.style.getPropertyValue(property),
      `var(--ds-community-composer-${property})`,
      `${property} must be bridged to the validated community cascade`,
    );
    assert.equal(bridgedComposer.partFixtures.composer.style.getPropertyPriority(property), "important");
  }
  assert.equal(bridgedComposer.window.__CODEX_DREAM_SKIN_STATE__.cleanup(), true);
  assert.equal(bridgedComposer.partFixtures.composer.style.getPropertyValue("border-color"), "red");
  assert.equal(bridgedComposer.partFixtures.composer.style.getPropertyPriority("border-width"), "important");
  vm.runInNewContext(bridgedComposer.payloadFor({ userAppearanceOverrides: { borderOpacity: 0 } }, composerBridgeCss), bridgedComposer.context);
  assert.equal(bridgedComposer.partFixtures.composer.style.getPropertyValue("border-color"), "var(--ds-line)");
  assert.equal(bridgedComposer.partFixtures.composer.style.getPropertyValue("border-width"), "var(--ds-community-composer-border-width)");
  bridgedComposer.window.__CODEX_DREAM_SKIN_STATE__.cleanup();
  assert.equal(bridgedComposer.partFixtures.composer.style.getPropertyValue("border-color"), "red");

  const petOverlay = makeFixture({ nativeAppearance: "dark", initialRoute: "/avatar-overlay" });
  vm.runInNewContext(petOverlay.payloadFor(), petOverlay.context);
  assert.equal(petOverlay.window.__CODEX_DREAM_SKIN_STATE__, undefined,
    "The avatar overlay must reject Dream Skin before installing renderer state.");
  assert.equal(petOverlay.window.__CODEX_DREAM_SKIN_DISABLED__, true);
  assert.equal(petOverlay.document.adoptedStyleSheets.length, 0);
  assert.equal(petOverlay.attrs.get("data-dream-skin"), undefined);

  const petComposition = makeFixture({
    nativeAppearance: "dark", pathname: "/avatar-overlay-composition-surface.html",
  });
  vm.runInNewContext(petComposition.payloadFor(), petComposition.context);
  assert.equal(petComposition.window.__CODEX_DREAM_SKIN_STATE__, undefined,
    "Pet composition surfaces must remain transparent and unthemed.");
  assert.equal(petComposition.document.adoptedStyleSheets.length, 0);

  const navigatedPet = makeFixture({ nativeAppearance: "dark" });
  vm.runInNewContext(navigatedPet.payloadFor(), navigatedPet.context);
  navigatedPet.context.location.pathname = "/avatar-overlay-composition-surface.html";
  vm.runInNewContext(navigatedPet.payloadFor(), navigatedPet.context);
  assert.equal(navigatedPet.window.__CODEX_DREAM_SKIN_STATE__, undefined,
    "Reapplying on a Pet route must clean an older renderer injection.");
  assert.equal(navigatedPet.document.adoptedStyleSheets.length, 0);
  assert.equal(navigatedPet.attrs.get("data-dream-skin"), undefined);
  assert.equal(navigatedPet.revoked.length, 1,
    "Pet cleanup must revoke the previous wallpaper blob URL.");
  const dynamicMessage = home.addDynamicMessage();
  partObserver.callback([{ type: "childList" }]);
  home.flushTimers(80);
  assert.equal(dynamicMessage.getAttribute("data-ds-part"), "message");
  assert.equal(state.metrics.routePasses, 2,
    "DOM mutations must refresh SPA route scope alongside public parts");

  const modernMessages = makeFixture({ nativeAppearance: "dark", modernMessages: true });
  vm.runInNewContext(modernMessages.payloadFor(), modernMessages.context);
  assert.equal(modernMessages.partFixtures.legacyMessage.getAttribute("data-ds-part"), "message",
    "The legacy message role attribute must remain supported.");
  assert.equal(modernMessages.partFixtures.userMessage.getAttribute("data-ds-part"), null,
    "Codex 26.818 full-width user anchors must not receive the public message part.");
  assert.equal(modernMessages.partFixtures.userMessageBubble.getAttribute("data-ds-part"), "message",
    "Codex 26.818 user bubbles must expose the public message part at their adaptive boundary.");
  assert.equal(modernMessages.partFixtures.annotationOnly.getAttribute("data-ds-part"), null,
    "Annotation-only rows must not receive a full-width message bubble.");
  assert.equal(modernMessages.partFixtures.legacyUserAnchor.getAttribute("data-ds-part"), "message",
    "Legacy user messages must retain their existing fallback.");
  assert.equal(modernMessages.partFixtures.explicitUserAnchor.getAttribute("data-ds-part"), "message",
    "An explicit text bubble must retain the fallback when its layout classes differ.");
  assert.equal(modernMessages.partFixtures.assistantMessage.getAttribute("data-ds-part"), "message",
    "Codex 26.727 assistant message containers must expose the public message part.");

  const generic = makeFixture({ nativeAppearance: "dark", generic: true });
  vm.runInNewContext(generic.payloadFor(), generic.context);
  assert.equal(generic.partFixtures.sidebar.getAttribute("data-ds-part"), "sidebar");
  assert.equal(generic.partFixtures.main.getAttribute("data-ds-part"), "main");
  assert.equal(generic.partFixtures.composer.getAttribute("data-ds-part"), "composer");
  assert.equal(generic.partFixtures.input.getAttribute("data-ds-part"), null,
    "The composer wrapper, not its input, should receive the public part when available.");
  assert.equal(generic.partFixtures.unrelatedAside.getAttribute("data-ds-part"), null,
    "An aside inside the main content must not be exposed as the app sidebar.");
  assert.equal(generic.partFixtures.dialogInput.getAttribute("data-ds-part"), null,
    "Dialog inputs must not be mistaken for the app composer.");

  const modernComposer = makeFixture({
    nativeAppearance: "dark", generic: true, modernComposerLayout: true,
  });
  vm.runInNewContext(modernComposer.payloadFor(), modernComposer.context);
  assert.equal(modernComposer.partFixtures.composer.getAttribute("data-ds-part"), "composer",
    "The ComposerLayoutRoot wrapper must receive the public composer part.");
  assert.equal(modernComposer.partFixtures.composerFooter.getAttribute("data-ds-part"), null,
    "The broad composer fallback must not stop at ComposerLayoutFooter.");

  const genericSearch = makeFixture({
    nativeAppearance: "dark", generic: true, genericComposer: false, genericSearch: true,
  });
  vm.runInNewContext(genericSearch.payloadFor(), genericSearch.context);
  assert.equal(genericSearch.partFixtures.searchForm.getAttribute("data-ds-part"), null,
    "A generic search form must not be exposed as the app composer.");
  assert.equal(genericSearch.partFixtures.searchInput.getAttribute("data-ds-part"), null,
    "A generic search textbox must not be exposed as the app composer.");

  const genericSearchBeforeComposer = makeFixture({
    nativeAppearance: "dark", generic: true, genericComposer: true, genericSearch: true,
  });
  vm.runInNewContext(
    genericSearchBeforeComposer.payloadFor(), genericSearchBeforeComposer.context,
  );
  assert.equal(
    genericSearchBeforeComposer.partFixtures.searchInput.getAttribute("data-ds-part"), null,
    "A preceding search textbox must remain unmarked.",
  );
  assert.equal(
    genericSearchBeforeComposer.partFixtures.composer.getAttribute("data-ds-part"), "composer",
    "A preceding search textbox must not hide the real semantic composer.",
  );

  const genericHome = makeFixture({ nativeAppearance: "dark", generic: true, genericHome: true });
  vm.runInNewContext(genericHome.payloadFor(), genericHome.context);
  assert.equal(genericHome.partFixtures.main.getAttribute("data-ds-part"), "home",
    "The specific home part must win when generic home and main are one node.");
  assert.equal(genericHome.window.__CODEX_DREAM_SKIN_STATE__.scope.baseState, "home");

  const full = makeFixture({ nativeAppearance: "dark" });
  vm.runInNewContext(full.payloadFor({ art: { taskMode: "full" } }), full.context);
  assert.equal(full.attrs.get("data-dream-task-mode"), "full");
  assert.equal(full.attrs.get("data-dream-art-task-mode"), "full");

  const landscape = makeFixture({ nativeAppearance: "dark" });
  vm.runInNewContext(landscape.payloadFor({
    artMetadata: { wide: false, aspect: "wide", focusX: 0.5, focusY: 0.5, taskMode: "ambient" },
  }), landscape.context);
  assert.equal(landscape.attrs.get("data-dream-art-wide"), "true",
    "Landscape artwork classified as wide must use the immersive layout without requiring 16:9.");

  const explicitColors = {
    background: "#abc",
    panel: "#abcd",
    panelAlt: "#11223344",
    accent: "#010203",
    accentAlt: "rgba(4, 5, 6, .5)",
    secondary: "rgb(999, 2, 3)",
    highlight: "#abcdef",
    text: "#000",
    muted: "#fff8",
    line: "rgba(7, 8, 9, .25)",
  };
  const explicitLight = makeFixture({ nativeAppearance: "light" });
  vm.runInNewContext(explicitLight.payloadFor({
    appearance: "auto",
    colorMode: "explicit",
    explicitColorKeys: Object.keys(explicitColors),
    colors: explicitColors,
  }), explicitLight.context);
  const renderedColors = {
    background: "--ds-bg",
    panel: "--ds-panel",
    panelAlt: "--ds-panel-2",
    accent: "--ds-green",
    accentAlt: "--ds-lime",
    secondary: "--ds-cyan",
    highlight: "--ds-purple",
    text: "--ds-text",
    muted: "--ds-muted",
    line: "--ds-line",
  };
  for (const [key, variable] of Object.entries(renderedColors)) {
    assert.equal(explicitLight.rootStyle.values.get(variable), explicitColors[key],
      `Light auto appearance must preserve explicit ${key}`);
  }
  const publicColorVariables = {
    "--ds-theme-color-background": "background",
    "--ds-theme-color-panel": "panel",
    "--ds-theme-color-panel-alt": "panelAlt",
    "--ds-theme-color-accent": "accent",
    "--ds-theme-color-accent-alt": "accentAlt",
    "--ds-theme-color-secondary": "secondary",
    "--ds-theme-color-highlight": "highlight",
    "--ds-theme-color-text": "text",
    "--ds-theme-color-muted": "muted",
    "--ds-theme-color-line": "line",
  };
  for (const [variable, colorKey] of Object.entries(publicColorVariables)) {
    const backgroundValues = {
      background: `rgb(170 187 204 / ${221 / 255})`,
      panel: `rgb(170 187 204 / ${221 / 255})`,
      panelAlt: `rgb(17 34 51 / ${68 / 255})`,
    };
    assert.equal(explicitLight.rootStyle.values.get(variable), backgroundValues[colorKey] ?? explicitColors[colorKey],
      `${variable} must expose resolved background alpha and unchanged foreground colors`);
  }
  const renderedRgb = {
    "--ds-bg-rgb": "170 187 204",
    "--ds-panel-rgb": "170 187 204",
    "--ds-panel-2-rgb": "17 34 51",
    "--ds-accent-rgb": "1 2 3",
    "--ds-accent-alt-rgb": "4 5 6",
    "--ds-secondary-rgb": "255 2 3",
    "--ds-highlight-rgb": "171 205 239",
    "--ds-text-rgb": "0 0 0",
    "--ds-muted-rgb": "255 255 255",
    "--ds-line-rgb": "7 8 9",
  };
  for (const [variable, expected] of Object.entries(renderedRgb)) {
    assert.equal(explicitLight.rootStyle.values.get(variable), expected,
      `${variable} must support official hex forms and clamp RGB channels`);
  }

  const contrastCases = [
    { accent: "#ffffff", lightInk: "rgb(0 0 0)", darkInk: "rgb(0 0 0)" },
    { accent: "#000000", lightInk: "rgb(255 255 255)", darkInk: "rgb(255 255 255)" },
    { accent: "#fff0", lightInk: "rgb(0 0 0)", darkInk: "rgb(255 255 255)" },
    { accent: "#00000000", lightInk: "rgb(0 0 0)", darkInk: "rgb(255 255 255)" },
    { accent: "rgba(255, 255, 255, 0.05)", lightInk: "rgb(0 0 0)", darkInk: "rgb(255 255 255)" },
    { accent: "rgba(999, 999, 999, 0.1)", lightInk: "rgb(0 0 0)", darkInk: "rgb(255 255 255)" },
  ];
  for (const nativeAppearance of ["light", "dark"]) {
    for (const { accent, lightInk, darkInk } of contrastCases) {
      const contrast = makeFixture({ nativeAppearance });
      vm.runInNewContext(contrast.payloadFor({
        appearance: "auto",
        colorMode: "explicit",
        explicitColorKeys: ["accent"],
        colors: { accent },
      }), contrast.context);
      assert.equal(contrast.rootStyle.values.get("--ds-green"), accent);
      assert.equal(
        contrast.rootStyle.values.get("--ds-on-accent"),
        nativeAppearance === "light" ? lightInk : darkInk,
        `Explicit ${accent} must keep readable button text in the ${nativeAppearance} shell`,
      );
    }
  }

  for (const { nativeAppearance, panel, expectedInk } of [
    { nativeAppearance: "light", panel: "#0000", expectedInk: "rgb(255 255 255)" },
    { nativeAppearance: "dark", panel: "#fff0", expectedInk: "rgb(255 255 255)" },
  ]) {
    const transparentSurfaces = makeFixture({ nativeAppearance });
    vm.runInNewContext(transparentSurfaces.payloadFor({
      appearance: "auto",
      colorMode: "explicit",
      explicitColorKeys: ["panel", "accent"],
      colors: {
        panel,
        accent: "rgba(0, 0, 0, 0)",
      },
    }), transparentSurfaces.context);
    assert.equal(
      transparentSurfaces.rootStyle.values.get("--ds-on-accent"),
      expectedInk,
      `Transparent accent ink must model the ${panel} composer background alpha`,
    );
  }

  const adaptiveAccent = makeFixture({ nativeAppearance: "dark" });
  vm.runInNewContext(adaptiveAccent.payloadFor({
    colorMode: "explicit",
    explicitColorKeys: ["accent"],
    colors: { accent: "#ffffff" },
  }), adaptiveAccent.context);
  assert.equal(adaptiveAccent.rootStyle.values.get("--ds-on-accent"), "rgb(0 0 0)");
  vm.runInNewContext(adaptiveAccent.payloadFor(), adaptiveAccent.context);
  assert.equal(adaptiveAccent.rootStyle.values.has("--ds-on-accent"), false,
    "Reapplying an adaptive accent must restore the shell-specific CSS foreground default");

  rootObserver.callback([]);
  home.flushTimers(64);
  assert.equal(state.metrics.routePasses, 2, "Attribute safety pass must not be a route pass");
  const navigationHandler = home.listeners.get("navigation:navigate");
  assert.equal(typeof navigationHandler, "function");
  navigationHandler();
  home.flushTimers(180);
  assert.equal(state.metrics.navigationEvents, 1);
  assert.equal(state.metrics.routePasses, 3);

  const settings = makeFixture({ nativeAppearance: "light", settings: true });
  vm.runInNewContext(settings.payloadFor(), settings.context);
  assert.equal(settings.window.__CODEX_DREAM_SKIN_STATE__.scope.baseState, "settings");
  assert.equal(settings.window.__CODEX_DREAM_SKIN_STATE__.scope.level, "L0");
  assert.equal(settings.attrs.get("data-dream-skin"), "active");
  assert.equal(settings.document.adoptedStyleSheets.length, 1);

  const currentSettings = makeFixture({ nativeAppearance: "light", settingsPanel: true });
  vm.runInNewContext(currentSettings.payloadFor(), currentSettings.context);
  const currentSettingsScope = currentSettings.window.__CODEX_DREAM_SKIN_STATE__.scope;
  assert.equal(currentSettingsScope.baseState, "settings",
    "Codex 26.727 general-settings must classify as Settings without legacy appearance controls.");
  assert.equal(currentSettingsScope.level, "L0");
  assert.equal(currentSettingsScope.missingL1.length, 0);
  assert.equal(currentSettings.attrs.get("data-dream-skin"), "active");
  assert.equal(currentSettings.document.adoptedStyleSheets.length, 1);

  const alphaNames = ["--ds-upload-panel-alpha", "--ds-upload-bg-alpha", "--ds-upload-panel-alt-alpha"];
  for (const [panel, expected] of [["#1e1e1e55", 85 / 255], ["#1230", 0], ["#123f", 1],
    ["rgba(30, 30, 30, 0)", 0], ["rgba(30, 30, 30, 1)", 1], ["rgba(30, 30, 30, .4)", 0.4]]) {
    const uploaded = makeFixture();
    vm.runInNewContext(uploaded.payloadFor({ colorMode: "explicit", colors: { panel } }), uploaded.context);
    assert.equal(uploaded.attrs.get("data-dream-upload-alpha"), "true");
    for (const name of alphaNames) assert.equal(Number(uploaded.rootStyle.values.get(name)), expected, name);
    assert.equal(uploaded.rootStyle.values.get("--ds-theme-surface-opacity"), "1",
      "Background alpha must not change public element opacity");
    vm.runInNewContext(uploaded.payloadFor({ colors: { panel: "#1e1e1e" } }), uploaded.context);
    assert.equal(uploaded.attrs.get("data-dream-upload-alpha"), "true");
    for (const name of alphaNames) assert.equal(uploaded.rootStyle.values.get(name), "0.7",
      "Switching back to legacy colors must restore default30% transparency");
  }
  for (const theme of [{}, { colors: { panel: "#123" } }, { colors: { panel: "rgb(30, 30, 30)" } },
    { colors: { panel: "#1e1e1e55" }, explicitColorKeys: [] }]) {
    const legacyAlpha = makeFixture();
    vm.runInNewContext(legacyAlpha.payloadFor(theme), legacyAlpha.context);
    assert.equal(legacyAlpha.attrs.get("data-dream-upload-alpha"), "true");
    for (const name of alphaNames) assert.equal(legacyAlpha.rootStyle.values.get(name), "0.7");
    for (const name of ["--ds-art-bg-alpha", "--ds-art-panel-alpha"]) {
      assert.equal(legacyAlpha.rootStyle.values.has(name), false,
        "Implicit surface defaults must not flatten authored wallpaper gradients");
    }
  }
  const specificAlpha = makeFixture();
  vm.runInNewContext(specificAlpha.payloadFor({ colorMode: "explicit", colors: {
    panel: "#1e1e1e55", background: "#0000", panelAlt: "rgba(40, 40, 40, 1)",
  } }), specificAlpha.context);
  assert.equal(specificAlpha.rootStyle.values.get("--ds-upload-bg-alpha"), "0");
  assert.equal(specificAlpha.rootStyle.values.get("--ds-art-bg-alpha"), "0");
  assert.equal(Number(specificAlpha.rootStyle.values.get("--ds-art-panel-alpha")), 85 / 255);
  assert.equal(specificAlpha.rootStyle.values.get("--ds-upload-panel-alt-alpha"), "1");
  specificAlpha.window.__CODEX_DREAM_SKIN_STATE__.cleanup();
  assert.equal(specificAlpha.attrs.has("data-dream-upload-alpha"), false);
  for (const name of alphaNames) assert.equal(specificAlpha.rootStyle.values.has(name), false);
  const backgroundOnly = makeFixture();
  vm.runInNewContext(backgroundOnly.payloadFor({ colors: { background: "#0008" } }), backgroundOnly.context);
  assert.equal(backgroundOnly.attrs.get("data-dream-upload-alpha"), "true");
  assert.equal(backgroundOnly.rootStyle.values.get("--ds-upload-panel-alpha"), "0.7");
  assert.equal(backgroundOnly.rootStyle.values.get("--ds-upload-panel-alt-alpha"), "0.7");
  assert.equal(Number(backgroundOnly.rootStyle.values.get("--ds-upload-bg-alpha")), 136 / 255);

  const predicates = makeFixture();
  const nativeQueryAll = predicates.document.querySelectorAll;
  const editorOwned = predicates.partFixtures.composer;
  const originalClosest = editorOwned.closest.bind(editorOwned);
  editorOwned.closest = (selector) => selector === '[contenteditable="true"], .ProseMirror'
    ? editorOwned : originalClosest(selector);
  let predicateMatches = [predicates.partFixtures.main, editorOwned];
  const mainMatches = predicates.partFixtures.main.matches.bind(predicates.partFixtures.main);
  predicates.partFixtures.main.matches = (selector) => selector === ':has([role="main"])'
    ? predicateMatches.includes(predicates.partFixtures.main) : mainMatches(selector);
  editorOwned.matches = (selector) => selector === ':has([role="main"])';
  predicates.document.querySelectorAll = (selector) => selector === '[role="main"]'
    ? [...(predicateMatches.includes(predicates.partFixtures.main) ? [predicates.partFixtures.home] : []),
        { parentElement: editorOwned }]
    : nativeQueryAll(selector);
  vm.runInNewContext(predicates.payloadFor({}, '.fixture:has([role="main"]) { color: red; }'), predicates.context);
  const predicateState = predicates.window.__CODEX_DREAM_SKIN_STATE__;
  const predicateObserver = predicates.observers.find((observer) => observer.options?.childList);
  const predicateCss = predicates.document.adoptedStyleSheets[0].text;
  assert.ok(!predicateCss.includes(':has('), "Stylesheet must not retain structural :has invalidation");
  const marker = predicateCss.match(/\[(data-dream-has-\d+)\]/)[1];
  assert.equal(predicates.partFixtures.main.getAttribute(marker), "true");
  assert.equal(editorOwned.getAttribute(marker), null,
    "Never decorate native editor DOM: ProseMirror normalizes unexpected attributes");
  const beforePredicates = predicateState.metrics.predicatePasses;
  predicateObserver.callback([{ type: "attributes", attributeName: "class", oldValue: "scrolling", target: predicates.partFixtures.main }]);
  predicates.flushTimers(100);
  assert.equal(predicateState.metrics.predicatePasses, beforePredicates,
    "Unrelated native scroll classes must not rescan structural selectors");
  predicates.partFixtures.main.setAttribute("class", "_MainContentSurface_a scrolled");
  predicateObserver.callback([{ type: "attributes", attributeName: "class", oldValue: "_MainContentSurface_a", target: predicates.partFixtures.main }]);
  predicateObserver.callback([{ type: "attributes", attributeName: "role", oldValue: null, target: predicates.partFixtures.home }]);
  predicates.flushTimers(100);
  assert.equal(predicateState.metrics.predicatePasses, beforePredicates,
    "Existing shell classes and unchanged attributes must not turn scrolling into rescans");
  predicateMatches = [];
  predicateObserver.callback([{ type: "attributes", attributeName: "role", target: predicates.partFixtures.home }]);
  predicates.flushTimers(100);
  assert.equal(predicates.partFixtures.main.getAttribute(marker), null,
    "Structural attribute changes must invalidate cached matches");
  predicateMatches = [predicates.partFixtures.main];
  for (let i = 0; i < 5; i++) predicateObserver.callback([{ type: "childList" }]);
  predicates.flushTimers(100);
  assert.equal(predicateState.metrics.predicatePasses, beforePredicates + 2,
    "Streaming DOM bursts must coalesce into one predicate pass");
  predicates.partFixtures.main.parentElement = null;
  predicateState.cleanup();
  assert.equal(predicates.partFixtures.main.getAttribute(marker), null,
    "Cleanup must remove private markers from detached routes too");

  // Issue #527 regressions: comment/text/editor/leaf DOM churn must produce
  // zero part, predicate or route rescans, while host-scoped :has(*) and
  // :has(table) must never stamp unrelated conversation nodes.
  const churn = makeFixture();
  const churnNativeQueryAll = churn.document.querySelectorAll;
  const topFadeEmpty = {
    nodeType: 1, tagName: "DIV", parentElement: churn.partFixtures.main, firstElementChild: null,
    _attrs: new Map([["data-app-shell-main-content-top-fade", "true"]]),
    getAttribute(k) { return this._attrs.get(k) ?? null; },
    hasAttribute(k) { return this._attrs.has(k); },
    setAttribute(k, v) { this._attrs.set(k, String(v)); },
    removeAttribute(k) { this._attrs.delete(k); },
    matches(s) { return s === "[data-app-shell-main-content-top-fade]"; },
    closest() { return null; },
  };
  const topFadeWrapped = {
    nodeType: 1, tagName: "DIV", parentElement: churn.partFixtures.main, firstElementChild: churn.partFixtures.thread,
    _attrs: new Map([["data-app-shell-main-content-top-fade", "true"]]),
    getAttribute(k) { return this._attrs.get(k) ?? null; },
    hasAttribute(k) { return this._attrs.has(k); },
    setAttribute(k, v) { this._attrs.set(k, String(v)); },
    removeAttribute(k) { this._attrs.delete(k); },
    matches(s) { return s === "[data-app-shell-main-content-top-fade]"; },
    closest() { return null; },
  };
  const conversationTable = {
    nodeType: 1, tagName: "TABLE", parentElement: churn.partFixtures.legacyMessage,
    firstElementChild: null,
    _attrs: new Map(),
    getAttribute(k) { return this._attrs.get(k) ?? null; },
    hasAttribute(k) { return this._attrs.has(k); },
    setAttribute(k, v) { this._attrs.set(k, String(v)); },
    removeAttribute(k) { this._attrs.delete(k); },
    matches(s) { return s === "table"; },
    closest() { return null; },
  };
  const previewPanel = {
    nodeType: 1, tagName: "DIV", parentElement: churn.document.body,
    firstElementChild: null,
    _attrs: new Map(),
    _hasTable: false,
    getAttribute(k) { return this._attrs.get(k) ?? null; },
    hasAttribute(k) { return this._attrs.has(k); },
    setAttribute(k, v) { this._attrs.set(k, String(v)); },
    removeAttribute(k) { this._attrs.delete(k); },
    querySelector(s) { return s === "table" && this._hasTable ? {} : null; },
    matches() { return false; },
    closest() { return null; },
  };
  let starQueryCount = 0;
  let tableQueryCount = 0;
  churn.document.querySelectorAll = (selector) => {
    if (selector === "*") { starQueryCount += 1; return [churn.partFixtures.main, churn.partFixtures.thread]; }
    if (selector === "table") { tableQueryCount += 1; return [conversationTable]; }
    if (selector === "[data-app-shell-main-content-top-fade]") return [topFadeEmpty, topFadeWrapped];
    if (selector === '[role="dialog"] [data-testid="image-preview-dismiss-area"] > *') return [previewPanel];
    return churnNativeQueryAll(selector);
  };
  const scopedCss = [
    'html[data-dream-skin="active"] [data-app-shell-main-content-top-fade]:not(:has(*)) { display: none; }',
    'html[data-dream-skin="active"] [role="dialog"] [data-testid="image-preview-dismiss-area"] > :has(table) { color: red; }',
  ].join("\n");
  vm.runInNewContext(churn.payloadFor({}, scopedCss), churn.context);
  const churnState = churn.window.__CODEX_DREAM_SKIN_STATE__;
  const churnObserver = churn.observers.find((observer) => observer.options?.childList);
  const churnSheet = churn.document.adoptedStyleSheets[0].text;
  const starAttr = churnSheet.match(/\[data-app-shell-main-content-top-fade\]:not\(:is\(:where\(\[(data-dream-has-\d+)\]\)/)[1];
  const tableAttr = churnSheet.match(/\[data-testid="image-preview-dismiss-area"\] > :is\(:where\(\[(data-dream-has-\d+)\]\)/)[1];
  assert.equal(starQueryCount, 0, "Scoped :has(*) must never invoke document.querySelectorAll('*')");
  assert.equal(tableQueryCount, 0, "Scoped :has(table) must never scan conversation tables globally");
  assert.equal(topFadeEmpty.getAttribute(starAttr), null, "Childless top-fade overlay must not receive :has(*) marker (#415)");
  assert.equal(topFadeWrapped.getAttribute(starAttr), "true", "Route-wrapping top-fade host must receive :has(*) marker (#415)");
  assert.equal(churn.partFixtures.main.getAttribute(starAttr), null, "Unrelated non-leaf elements must never be stamped by :has(*)");
  assert.equal(churn.partFixtures.legacyMessage.getAttribute(tableAttr), null, "Conversation messages must never be stamped by preview :has(table)");
  assert.equal(previewPanel.getAttribute(tableAttr), null, "Empty preview panel must not match :has(table)");

  const snapChurn = () => ({
    partPasses: churnState.metrics.partPasses,
    predicatePasses: churnState.metrics.predicatePasses,
    routePasses: churnState.metrics.routePasses,
  });
  const baselineCounts = snapChurn();
  // 20 comment-node add/remove cycles (#527 repro) + text-node mutations
  for (let i = 0; i < 20; i += 1) {
    churnObserver.callback([{
      type: "childList",
      target: churn.document.body,
      addedNodes: [{ nodeType: 8 }],
      removedNodes: [{ nodeType: 8 }],
    }, {
      type: "childList",
      target: churn.partFixtures.thread,
      addedNodes: [{ nodeType: 3 }],
      removedNodes: [],
    }]);
    churn.flushTimers(100);
  }
  assert.deepEqual(snapChurn(), baselineCounts,
    "Comment-node and text-node childList mutations must trigger zero part/predicate/route passes (#527)");

  // Editor subtree typing/decoration churn inside .ProseMirror
  const editorNode = {
    nodeType: 1, tagName: "DIV", parentElement: churn.partFixtures.composer,
    closest(s) { return s === '[contenteditable="true"], .ProseMirror' ? editorNode : null; },
  };
  const editorParagraph = {
    nodeType: 1, tagName: "P", parentElement: editorNode,
    closest(s) { return s === '[contenteditable="true"], .ProseMirror' ? editorNode : null; },
    getAttribute() { return "typing-class"; },
  };
  churnObserver.callback([
    {
      type: "childList", target: editorParagraph,
      addedNodes: [{ nodeType: 1, tagName: "SPAN", firstElementChild: null, matches: () => false }],
      removedNodes: [],
    },
    { type: "attributes", target: editorParagraph, attributeName: "class", oldValue: "idle-class" },
  ]);
  churn.flushTimers(100);
  assert.deepEqual(snapChurn(), baselineCounts,
    "ProseMirror internal childList and attribute churn must trigger zero rescans");

  // Irrelevant leaf span/td elements and unrelated role/type/testid attributes
  const inertSpan = { nodeType: 1, tagName: "SPAN", firstElementChild: null, matches: () => false, hasAttribute: () => false, closest: () => null };
  churnObserver.callback([
    { type: "childList", target: churn.partFixtures.legacyMessage, addedNodes: [inertSpan], removedNodes: [] },
    { type: "attributes", target: { getAttribute: () => "status", closest: () => null }, attributeName: "role", oldValue: "note" },
    { type: "attributes", target: { tagName: "BUTTON", getAttribute: () => "submit", closest: () => null }, attributeName: "type", oldValue: "button" },
    { type: "attributes", target: { getAttribute: () => "unrelated-id", closest: () => null }, attributeName: "data-testid", oldValue: null },
  ]);
  churn.flushTimers(100);
  assert.deepEqual(snapChurn(), baselineCounts,
    "Non-structural leaf elements and unrelated attribute changes must trigger zero rescans");

  // Opening a [role="menu"] updates parts and scope without running refreshPredicates
  const dynamicMenu = {
    nodeType: 1, tagName: "DIV", firstElementChild: null,
    matches: (s) => s.includes('[role="menu"]'),
    hasAttribute: () => false,
    closest: () => null,
  };
  churnObserver.callback([{ type: "childList", target: churn.document.body, addedNodes: [dynamicMenu], removedNodes: [] }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.partPasses, baselineCounts.partPasses + 1);
  assert.equal(churnState.metrics.routePasses, baselineCounts.routePasses + 1);
  assert.equal(churnState.metrics.predicatePasses, baselineCounts.predicatePasses,
    "Menu-only childList insertion must not re-run predicate scans");

  // Top-fade host gaining its first child element updates :has(*) without a full parts/scope pass (#415)
  topFadeEmpty.firstElementChild = inertSpan;
  churnObserver.callback([{ type: "childList", target: topFadeEmpty, addedNodes: [inertSpan], removedNodes: [] }]);
  churn.flushTimers(100);
  assert.equal(topFadeEmpty.getAttribute(starAttr), "true",
    "Top-fade gaining a child element must immediately acquire the :has(*) marker");
  assert.equal(churnState.metrics.predicatePasses, baselineCounts.predicatePasses + 1);
  assert.equal(churnState.metrics.partPasses, baselineCounts.partPasses + 1);

  // Table inserted and then removed inside preview dialog toggles :has(table) without route pass
  const routesBeforeTable = churnState.metrics.routePasses;
  previewPanel._hasTable = true;
  const previewHost = {
    closest: (s) => (s.includes('image-preview-dismiss-area') ? previewPanel : null),
    hasAttribute: () => false,
  };
  churnObserver.callback([{ type: "childList", target: previewHost, addedNodes: [conversationTable], removedNodes: [] }]);
  churn.flushTimers(100);
  assert.equal(previewPanel.getAttribute(tableAttr), "true",
    "Table mounted inside preview modal must immediately acquire the scoped :has(table) marker");
  assert.equal(churnState.metrics.routePasses, routesBeforeTable);
  previewPanel._hasTable = false;
  churnObserver.callback([{ type: "childList", target: previewHost, addedNodes: [], removedNodes: [conversationTable] }]);
  churn.flushTimers(100);
  assert.equal(previewPanel.getAttribute(tableAttr), null,
    "Removing the preview table must clear the scoped :has(table) marker");

  // Dynamic data-app-shell-main-content-top-fade attribute acquisition on a non-empty wrapper (#415 P1)
  assert.ok(churnObserver.options.attributeFilter.includes("data-app-shell-main-content-top-fade"),
    "partObserver must observe dynamic top-fade attribute additions");
  const lateTopFade = {
    nodeType: 1, tagName: "DIV", parentElement: churn.partFixtures.main, firstElementChild: churn.partFixtures.thread,
    _attrs: new Map([["data-app-shell-main-content-top-fade", "true"]]),
    getAttribute(k) { return this._attrs.get(k) ?? null; },
    hasAttribute(k) { return this._attrs.has(k); },
    setAttribute(k, v) { this._attrs.set(k, String(v)); },
    removeAttribute(k) { this._attrs.delete(k); },
    matches(s) { return s === "[data-app-shell-main-content-top-fade]"; },
    closest() { return null; },
  };
  const prevChurnQueryAll = churn.document.querySelectorAll;
  churn.document.querySelectorAll = (s) => s === "[data-app-shell-main-content-top-fade]"
    ? [topFadeEmpty, topFadeWrapped, lateTopFade] : prevChurnQueryAll(s);
  churnObserver.callback([{
    type: "attributes", attributeName: "data-app-shell-main-content-top-fade", oldValue: null, target: lateTopFade,
  }]);
  churn.flushTimers(100);
  assert.equal(lateTopFade.getAttribute(starAttr), "true",
    "A non-empty wrapper gaining data-app-shell-main-content-top-fade must receive :has(*) marker");

  // Already-open child inserted into existing [data-radix-popper-content-wrapper] triggers parts
  const partsBeforePopper = churnState.metrics.partPasses;
  const popperHost = { hasAttribute: (k) => k === "data-radix-popper-content-wrapper", closest: () => null };
  const openPopperChild = {
    nodeType: 1, tagName: "DIV", firstElementChild: null,
    getAttribute: (k) => (k === "data-state" ? "open" : null),
    matches: () => false, hasAttribute: () => false, closest: () => null,
  };
  churnObserver.callback([{ type: "childList", target: popperHost, addedNodes: [openPopperChild], removedNodes: [] }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.partPasses, partsBeforePopper + 1,
    "Mounting an already-open child inside [data-radix-popper-content-wrapper] must trigger parts refresh");

  // Same-batch top-fade childList with _homeUtilityBar_ must trigger BOTH predicates and parts
  const partsBeforeBatch = churnState.metrics.partPasses;
  const predsBeforeBatch = churnState.metrics.predicatePasses;
  const utilityChild = {
    nodeType: 1, tagName: "DIV", firstElementChild: null,
    matches: (s) => s.includes("_homeUtilityBar_"),
    hasAttribute: () => false, closest: () => null,
  };
  churnObserver.callback([{ type: "childList", target: topFadeWrapped, addedNodes: [utilityChild], removedNodes: [] }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.predicatePasses, predsBeforeBatch + 1);
  assert.equal(churnState.metrics.partPasses, partsBeforeBatch + 1,
    "Predicate dirty flag must not suppress parts dirty detection in the same childList batch");

  // Case-insensitive input[type="TEXT"] -> "search" must trigger predicate refresh
  const predsBeforeType = churnState.metrics.predicatePasses;
  churnObserver.callback([{
    type: "attributes", attributeName: "type", oldValue: "TEXT",
    target: { tagName: "INPUT", getAttribute: () => "search", closest: () => null },
  }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.predicatePasses, predsBeforeType + 1,
    "HTML input type matching must be case-insensitive");

  // Overlay mounted inside a contenteditable wrapper must not be dropped
  const partsBeforeEscape = churnState.metrics.partPasses;
  const escapedMenu = {
    nodeType: 1, tagName: "DIV", firstElementChild: null,
    matches: (s) => s.includes('[role="menu"]'),
    hasAttribute: () => false, closest: () => null,
  };
  churnObserver.callback([{ type: "childList", target: editorParagraph, addedNodes: [escapedMenu], removedNodes: [] }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.partPasses, partsBeforeEscape + 1,
    "Structural overlays mounted inside an editable wrapper must still trigger refresh");

  // Already-open popover mounted into an existing Radix popper wrapper inside contenteditable
  const partsBeforeEditorPopper = churnState.metrics.partPasses;
  const editorPopperWrapper = {
    nodeType: 1, tagName: "DIV", parentElement: editorNode,
    hasAttribute: (k) => k === "data-radix-popper-content-wrapper",
    closest: (s) => (s === '[contenteditable="true"], .ProseMirror' ? editorNode : null),
  };
  const editorOpenPopperChild = {
    nodeType: 1, tagName: "DIV", parentElement: editorPopperWrapper, firstElementChild: null,
    getAttribute: (k) => (k === "data-state" ? "open" : null),
    matches: () => false, hasAttribute: () => false,
    closest: (s) => (s === '[contenteditable="true"], .ProseMirror' ? editorNode : null),
  };
  churnObserver.callback([{
    type: "childList", target: editorPopperWrapper, addedNodes: [editorOpenPopperChild], removedNodes: [],
  }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.partPasses, partsBeforeEditorPopper + 1,
    "Already-open child mounted into an existing Radix wrapper inside contenteditable must trigger parts refresh");
  churnObserver.callback([{
    type: "attributes", target: editorOpenPopperChild, attributeName: "data-state", oldValue: "closed",
  }]);
  churn.flushTimers(100);
  assert.equal(churnState.metrics.partPasses, partsBeforeEditorPopper + 2,
    "data-state flipping open inside an editable Radix wrapper must trigger parts refresh");

  // Unrelated class changes on a composer-named element must do zero DOM queries
  let composerClassQueryCount = 0;
  const origChurnQsa = churn.document.querySelectorAll;
  churn.document.querySelectorAll = (selector) => {
    composerClassQueryCount += 1;
    return origChurnQsa(selector);
  };
  const partsBeforeComposerNoise = churnState.metrics.partPasses;
  const noisyComposerNode = {
    getAttribute: (k) => (k === "class" ? "composer-input active" : null),
    closest: () => null,
  };
  churnObserver.callback(Array.from({ length: 10 }, () => ({
    type: "attributes", target: noisyComposerNode, attributeName: "class", oldValue: "composer-input idle",
  })));
  churn.flushTimers(100);
  churn.document.querySelectorAll = origChurnQsa;
  assert.equal(composerClassQueryCount, 0,
    "Unrelated class token changes on composer-named elements must perform zero synchronous DOM queries");
  assert.equal(churnState.metrics.partPasses, partsBeforeComposerNoise);

  // Real Element fast-path (allDirectProof) skips node.matches() while mixed child+descendant walks above shared parent
  class MockElement {
    constructor(name, parentElement = null) {
      this.name = name;
      this.parentElement = parentElement;
      this._attrs = new Map();
      this.matchesCalls = 0;
    }
    getAttribute(k) { return this._attrs.get(k) ?? null; }
    hasAttribute(k) { return this._attrs.has(k); }
    setAttribute(k, v) { this._attrs.set(k, String(v)); }
    removeAttribute(k) { this._attrs.delete(k); }
    closest() { return null; }
    matches() { this.matchesCalls += 1; return true; }
  }
  const fastPath = makeFixture();
  fastPath.context.Element = MockElement;
  const fpRoot = new MockElement("fp-html", null);
  const fpBody = new MockElement("fp-body", fpRoot);
  const fpMain = new MockElement("fp-main", fpBody);
  const fpChild = new MockElement("fp-home", fpMain);
  const fpNativeQueryAll = fastPath.document.querySelectorAll;
  fastPath.document.querySelectorAll = (selector) => {
    if (selector === ".child-leaf" || selector === ".desc-leaf") return [fpChild];
    return fpNativeQueryAll(selector);
  };
  const mixedCss = 'html[data-dream-skin="active"] main:has(> .child-leaf, .desc-leaf) { color: red; }';
  const mixedManifest = cssPredicateManifest(mixedCss);
  const mixedPayload = fastPath.payloadFor({}, mixedCss)
    .replace(/const CSS_PREDICATES = \[[^\n]+\]/, `const CSS_PREDICATES = ${JSON.stringify(mixedManifest)}`);
  vm.runInNewContext(mixedPayload, fastPath.context);
  const fpMarker = fastPath.document.adoptedStyleSheets[0].text.match(/\[(data-dream-has-\d+)\]/)[1];
  assert.equal(fpMain.getAttribute(fpMarker), "true",
    "Direct child branch must mark shared parent");
  assert.equal(fpBody.getAttribute(fpMarker), "true",
    "Descendant branch must still walk above a parent already visited by a child branch");
  assert.equal(fpRoot.getAttribute(fpMarker), "true",
    "Descendant branch must walk all the way to the root");
  assert.equal(fpMain.matchesCalls + fpBody.matchesCalls + fpRoot.matchesCalls, 0,
    "allDirectProof must skip redundant Element.prototype.matches() subtree walks");

  // Native appearance editor previewCss & cancel must keep structural :has() cached
  const editorCssFixture = makeFixture();
  vm.runInNewContext(editorCssFixture.payloadFor({}, 'html[data-dream-skin="active"] main:has([role="main"]) { color: red; }'), editorCssFixture.context);
  const edState = editorCssFixture.window.__CODEX_DREAM_SKIN_STATE__;
  assert.equal(edState.openAppearanceEditor({
    token: "perf_check_token", themeID: "fixture", revision: "payload-rev",
    language: "en", controlMode: "native", entry: {},
  }), true);
  assert.equal(edState.appearanceEditor.previewCss('[data-ds-part="sidebar"] { color: blue; }'), true);
  assert.ok(!editorCssFixture.document.adoptedStyleSheets[0].text.includes(':has([role="main"])'),
    "Native previewCss must preserve compiled predicate caching instead of restoring raw :has()");
  edState.appearanceEditor.close();
  assert.ok(!editorCssFixture.document.adoptedStyleSheets[0].text.includes(':has([role="main"])'),
    "Cancelling the native appearance editor must restore optimized CSS rather than raw :has()");

  // Unfocused composer home utility bar rule must beat base specificity (0,4,1) even when composerFocused is omitted
  assert.match(
    css,
    /html\[data-dream-skin="active"\]:is\(\[data-dream-appearance~="composer"\], \[data-dream-appearance~="composer-color"\]\)\s+:is\(\[data-codex-composer-root\]\[data-composer-placement="home"\] \[data-composer-home-utility-bar-position="above"\],/,
    "Composer appearance rule for home utility bar must out-specify the base home utility bar rule",
  );
  assert.ok(!css.includes(':has([data-ds-part="composer"]:focus-within)'),
    "Production CSS must not register a raw :has(:focus-within) rule on [role=main] (#527)");
  assert.ok(css.includes('[data-dream-appearance~="composerFocused"][data-dream-composer-focused="true"]'),
    "Legacy home utility bar focused rule must use the O(1) data-dream-composer-focused root attribute (#527)");

  // Conditional appearance stylesheet projection & O(1) composer focus tracking (#527)
  const projectedDefault = makeFixture();
  let defaultReplaceSyncCalls = 0;
  const OrigMockSheet = projectedDefault.context.CSSStyleSheet;
  projectedDefault.context.CSSStyleSheet = class extends OrigMockSheet {
    replaceSync(text) { defaultReplaceSyncCalls += 1; super.replaceSync(text); }
  };
  vm.runInNewContext(projectedDefault.payloadFor({}, css), projectedDefault.context);
  assert.equal(defaultReplaceSyncCalls, 1,
    "Cold startup must parse the projected stylesheet once instead of parsing interactive CSS first (#527)");
  const defaultSheetText = projectedDefault.document.adoptedStyleSheets[0].text;
  assert.ok(!defaultSheetText.includes(":has("),
    "Default theme stylesheet without appearance overrides must contain zero raw :has() selectors (#527)");
  assert.ok(!defaultSheetText.includes("data-dream-appearance"),
    "Default theme stylesheet must omit inactive [data-dream-appearance] blocks (#527)");
  assert.ok(!defaultSheetText.includes(":focus-within"),
    "Default theme stylesheet must omit idle :focus-within appearance rules (#527)");

  const projectedStatic = makeFixture();
  vm.runInNewContext(projectedStatic.payloadFor({ userSurfaceTransparency: { sidebar: 40 } }, css), projectedStatic.context);
  const staticSheetText = projectedStatic.document.adoptedStyleSheets[0].text;
  assert.ok(staticSheetText.includes('[data-dream-appearance~="sidebar"]'),
    "Static appearance overrides must mount the base appearance block");
  assert.ok(!staticSheetText.includes(":focus-within"),
    "Static-only appearance overrides must still omit interactive :focus-within/:hover blocks (#527)");
  assert.ok(!staticSheetText.includes(':has([data-ds-part="home"])'),
    "Cached structural :has([data-ds-part=\"home\"]) must not remain raw in appearance CSS (#527)");

  const projectedInteractive = makeFixture();
  const docFocusListeners = new Map();
  const winFocusListeners = new Map();
  let docFocused = true;
  projectedInteractive.document.hasFocus = () => docFocused;
  projectedInteractive.document.addEventListener = (type, fn) => docFocusListeners.set(type, fn);
  projectedInteractive.document.removeEventListener = (type, fn) => {
    if (docFocusListeners.get(type) === fn) docFocusListeners.delete(type);
  };
  projectedInteractive.window.addEventListener = (type, fn) => winFocusListeners.set(type, fn);
  projectedInteractive.window.removeEventListener = (type, fn) => {
    if (winFocusListeners.get(type) === fn) winFocusListeners.delete(type);
  };
  const composerChild = {
    closest: (s) => (s === '[data-ds-part="composer"]' ? projectedInteractive.partFixtures.composer : null),
  };
  projectedInteractive.document.activeElement = null;
  vm.runInNewContext(projectedInteractive.payloadFor({
    userSurfaceTransparency: { composerFocused: 0 },
  }, css), projectedInteractive.context);
  const interactiveSheetText = projectedInteractive.document.adoptedStyleSheets[0].text;
  assert.ok(interactiveSheetText.includes('[data-dream-appearance~="composerFocused"]'),
    "Explicit focused overrides must mount interactive appearance rules");
  assert.equal(projectedInteractive.attrs.has("data-dream-composer-focused"), false);
  projectedInteractive.document.activeElement = composerChild;
  docFocusListeners.get("focusin")({ target: composerChild });
  assert.equal(projectedInteractive.attrs.get("data-dream-composer-focused"), "true",
    "focusin inside composer must set data-dream-composer-focused");
  // Window blur retains activeElement in Chromium; subsequent root/parts refreshes must NOT restore stale focus marker
  docFocused = false;
  winFocusListeners.get("blur")();
  assert.equal(projectedInteractive.attrs.has("data-dream-composer-focused"), false,
    "window blur must clear data-dream-composer-focused");
  projectedInteractive.window.__CODEX_DREAM_SKIN_STATE__.ensure({ root: true, parts: true });
  assert.equal(projectedInteractive.attrs.has("data-dream-composer-focused"), false,
    "Root and parts refresh while window is unfocused must not restore stale composer focus marker");
  docFocused = true;
  winFocusListeners.get("focus")();
  assert.equal(projectedInteractive.attrs.get("data-dream-composer-focused"), "true",
    "window focus must restore data-dream-composer-focused when activeElement is inside composer");
  docFocusListeners.get("focusout")({ relatedTarget: null });
  assert.equal(projectedInteractive.attrs.has("data-dream-composer-focused"), false,
    "focusout leaving composer must clear data-dream-composer-focused");
  docFocusListeners.get("focusin")({ target: composerChild });
  projectedInteractive.window.__CODEX_DREAM_SKIN_STATE__.cleanup();
  assert.equal(projectedInteractive.attrs.has("data-dream-composer-focused"), false,
    "cleanup must clear data-dream-composer-focused");
  assert.equal(docFocusListeners.has("focusin") || docFocusListeners.has("focusout"), false,
    "cleanup must detach document focusin/focusout listeners");
  assert.equal(winFocusListeners.has("blur") || winFocusListeners.has("focus"), false,
    "cleanup must detach window blur/focus listeners");

  // Native appearance editor preview dynamically mounts & unmounts appearance blocks without losing optimization
  const projectedEditor = makeFixture();
  vm.runInNewContext(projectedEditor.payloadFor({}, css), projectedEditor.context);
  assert.ok(!projectedEditor.document.adoptedStyleSheets[0].text.includes("data-dream-appearance"));
  const peState = projectedEditor.window.__CODEX_DREAM_SKIN_STATE__;
  assert.equal(peState.openAppearanceEditor({
    token: "proj_tok", themeID: "fixture", revision: "payload-rev",
    language: "en", controlMode: "native", entry: {},
  }), true);
  assert.equal(peState.appearanceEditor.preview({ surfaceTransparency: { composerFocused: 0 } }), true);
  assert.ok(projectedEditor.document.adoptedStyleSheets[0].text.includes('[data-dream-appearance~="composerFocused"]'),
    "Live appearance editor preview must mount interactive appearance CSS immediately");
  peState.appearanceEditor.close();
  assert.ok(!projectedEditor.document.adoptedStyleSheets[0].text.includes("data-dream-appearance"),
    "Cancelling appearance editor preview must re-omit inactive appearance CSS");

  const localBackgrounds = makeFixture();
  const communityCss = `@layer dreamskin-community {
  html[data-dream-skin="active"] [data-ds-part="sidebar"] {
    background-color: #123456 !important;
    color: #abcdef !important;
    opacity: .8 !important;
  }
  html[data-dream-skin="active"] [data-ds-part="composer"] {
    background-color: rgba(12%, 24%, 36%, 45%) !important;
  }
  html[data-dream-skin="active"] [data-ds-part="main"] {
    background-color: transparent !important;
  }
}`;
  vm.runInNewContext(localBackgrounds.payloadFor({}, communityCss), localBackgrounds.context);
  const adaptedCss = localBackgrounds.document.adoptedStyleSheets[0].text;
  assert.ok(adaptedCss.includes("rgb(from #123456 r g b / var(--ds-user-surface-alpha, 0.70))"));
  assert.ok(adaptedCss.includes("rgb(from rgba(12%, 24%, 36%, 45%) r g b / var(--ds-user-surface-alpha, alpha))"));
  assert.ok(adaptedCss.includes("background-color: transparent !important;"));
  assert.ok(adaptedCss.includes("color: #abcdef !important;"));
  assert.ok(adaptedCss.includes("opacity: .8 !important;"));

  for (const transparency of [0, 30, 75, 100]) {
    const custom = makeFixture();
    vm.runInNewContext(custom.payloadFor({ userTransparency: transparency, colors: {
      panel: "#1e1e1e55", background: "#0000", panelAlt: "rgba(40, 40, 40, 1)",
      text: "#fafafa",
    } }), custom.context);
    for (const name of [...alphaNames, "--ds-art-bg-alpha", "--ds-art-panel-alpha"]) assert.equal(Number(custom.rootStyle.values.get(name)), (100 - transparency) / 100);
    assert.equal(custom.rootStyle.values.get("--ds-user-surface-alpha"), String((100 - transparency) / 100));
    assert.equal(custom.rootStyle.values.get("--ds-theme-surface-opacity"), "1");
    assert.equal(custom.rootStyle.values.get("--ds-theme-color-text"), "#fafafa");
    vm.runInNewContext(custom.payloadFor({ colors: { panel: "#1e1e1e55" } }), custom.context);
    assert.equal(Number(custom.rootStyle.values.get("--ds-upload-panel-alpha")), 85 / 255);
    assert.equal(custom.rootStyle.values.has("--ds-user-surface-alpha"), false,
      "Reset/switch must remove a previous user override");
  }
  for (const invalid of [-1, 101, "30", null]) {
    const custom = makeFixture();
    vm.runInNewContext(custom.payloadFor({ userTransparency: invalid }), custom.context);
    assert.equal(custom.rootStyle.values.get("--ds-upload-panel-alpha"), "0.7");
  }

  const trailingCss = makeFixture();
  vm.runInNewContext(trailingCss.payloadFor({}, `${communityCss}
html[data-dream-skin="active"] .builtin {
  background-color: #fedcba !important;
}`), trailingCss.context);
  assert.ok(trailingCss.document.adoptedStyleSheets[0].text.includes("background-color: #fedcba !important;"));
  const builtinPrefix = '@layer dreamskin-community {\n  .builtin {\n    background-color: #fedcba !important;\n  }\n}\n';
  const isolatedCommunity = makeFixture();
  vm.runInNewContext(isolatedCommunity.payloadFor({ communityCssOffset: builtinPrefix.length }, builtinPrefix + communityCss), isolatedCommunity.context);
  assert.ok(isolatedCommunity.document.adoptedStyleSheets[0].text.includes("background-color: #fedcba !important;"));
  assert.ok(isolatedCommunity.document.adoptedStyleSheets[0].text.includes("rgb(from #123456"));

  const untouched = makeFixture();
  vm.runInNewContext(untouched.payloadFor({ userTransparency: 60 }), untouched.context);
  assert.equal(untouched.attrs.has("data-dream-appearance"), false);
  assert.equal(untouched.rootStyle.values.has("--ds-sidebar-alpha"), false);
  assert.equal(untouched.rootStyle.values.get("--ds-upload-panel-alpha"), "0.4");
  const focusPredicate = makeFixture();
  vm.runInNewContext(focusPredicate.payloadFor({}, 'html[data-dream-skin="active"][data-dream-appearance~="composerFocused"]:has([data-ds-part="composer"]:focus-within) { color: red; }'), focusPredicate.context);
  assert.ok(focusPredicate.document.adoptedStyleSheets[0].text.includes(':has([data-ds-part="composer"]:focus-within)'));
  assert.equal(focusPredicate.window.__CODEX_DREAM_SKIN_STATE__.metrics.predicatePasses, 0);
  for (const amount of [0, 30, 60, 100]) {
    const regional = makeFixture();
    vm.runInNewContext(regional.payloadFor({
      userTransparency: 60,
      userSurfaceTransparency: { sidebar: amount, message: amount, composer: amount },
    }), regional.context);
    for (const region of ["sidebar", "message", "composer", "message-focused", "composer-focused"]) {
      assert.equal(Number(regional.rootStyle.values.get(`--ds-${region}-alpha`)), (100 - amount) / 100);
    }
    const regionalFlags = (regional.attrs.get("data-dream-appearance") || "").split(/\s+/);
    assert.ok(!regionalFlags.includes("messageFocused") && !regionalFlags.includes("composerFocused"),
      "Equal fallback focused alphas must not enable redundant hover/focus-within custom-property overrides");
    assert.equal(regional.rootStyle.values.get("--ds-upload-bg-alpha"), "0.4");
    assert.equal(regional.rootStyle.values.get("--ds-upload-panel-alt-alpha"), "0.4");
    vm.runInNewContext(regional.payloadFor({}), regional.context);
    assert.equal(regional.attrs.has("data-dream-appearance"), false);
    for (const region of ["sidebar", "message", "composer", "message-focused", "composer-focused"]) {
      assert.equal(regional.rootStyle.values.has(`--ds-${region}-alpha`), false);
    }
  }
  const focusedOnly = makeFixture();
  vm.runInNewContext(focusedOnly.payloadFor({
    userSurfaceTransparency: { messageFocused: 100, composerFocused: 0 },
  }), focusedOnly.context);
  assert.equal(focusedOnly.rootStyle.values.has("--ds-message-alpha"), false);
  assert.equal(focusedOnly.rootStyle.values.has("--ds-composer-alpha"), false);
  assert.equal(focusedOnly.rootStyle.values.get("--ds-message-focused-alpha"), "0");
  assert.equal(focusedOnly.rootStyle.values.get("--ds-composer-focused-alpha"), "1");
  const focusedOnlyFlags = (focusedOnly.attrs.get("data-dream-appearance") || "").split(/\s+/);
  assert.ok(focusedOnlyFlags.includes("messageFocused") && focusedOnlyFlags.includes("composerFocused"),
    "Explicit focused-only settings must still enable hover/focus-within appearance flags");
  const inherited = makeFixture();
  vm.runInNewContext(inherited.payloadFor({
    followTheme: true, userTransparency: 90, userSurfaceTransparency: { sidebar: 100 },
    colors: { panel: "rgba(30,30,30,.4)", background: "rgba(40,40,40,.2)" },
  }), inherited.context);
  assert.equal(inherited.rootStyle.values.get("--ds-upload-panel-alpha"), "0.4");
  assert.equal(inherited.rootStyle.values.get("--ds-upload-bg-alpha"), "0.2");
  assert.equal(inherited.rootStyle.values.has("--ds-sidebar-alpha"), false);
  const disabled = makeFixture();
  vm.runInNewContext(disabled.payloadFor({
    transparencyEnabled: false, followTheme: true, userTransparency: 100,
    userSurfaceTransparency: { composer: 100 },
    userAppearanceOverrides: { menuTransparency: 100, menuBlur: 0 },
  }), disabled.context);
  for (const name of [...alphaNames, "--ds-sidebar-alpha", "--ds-message-alpha", "--ds-composer-alpha", "--ds-menu-override-alpha"]) {
    assert.equal(disabled.rootStyle.values.get(name), "1");
  }
  assert.equal(disabled.rootStyle.values.get("--ds-menu-override-blur"), "none");
  for (const [id, preset] of Object.entries(fixture.appearancePresets)) {
    const selected = makeFixture();
    vm.runInNewContext(selected.payloadFor({ userAppearancePreset: id }), selected.context);
    assert.equal(Number(selected.rootStyle.values.get("--ds-upload-panel-alpha")), (100 - preset.transparency) / 100);
    assert.equal(selected.attrs.get("data-dream-shell"), preset.appearanceOverrides.shell);
    assert.equal(selected.rootStyle.values.get("--ds-text"), preset.appearanceOverrides.textColor);
    assert.equal(Number(selected.rootStyle.values.get("--ds-composer-alpha")), (100 - preset.surfaceTransparency.composer) / 100);
    vm.runInNewContext(selected.payloadFor({
      userAppearancePreset: id, userAppearancePresetEditable: true,
      userAppearanceOverrides: { composerBlur: 0, menuBlur: 0, overlayOpacity: 0, shell: "light" },
    }), selected.context);
    assert.equal(selected.rootStyle.values.has("--ds-composer-alpha"), false);
    assert.equal(selected.rootStyle.values.get("--ds-upload-panel-alpha"), "0.7");
    assert.equal(selected.rootStyle.values.get("--ds-composer-override-blur"), "none");
    assert.equal(selected.rootStyle.values.get("--ds-menu-override-blur"), "none");
    assert.equal(selected.rootStyle.values.get("--ds-wallpaper-overlay"), "rgb(0 0 0 / 0)");
    assert.equal(selected.attrs.get("data-dream-shell"), "light");
    selected.window.__CODEX_DREAM_SKIN_STATE__.cleanup();
    assert.equal(selected.attrs.has("data-dream-appearance"), false);
    assert.equal([...selected.rootStyle.values.keys()].filter((name) => name.startsWith("--ds-")).length, 0);
  }

  for (const nativeTheme of ["dark", "light"]) {
    const opposite = nativeTheme === "dark" ? "light" : "dark";
    const modernAppearance = makeFixture({ nativeAppearance: opposite });
    modernAppearance.attrs.set("data-theme", nativeTheme);
    const modernResult = vm.runInNewContext(modernAppearance.payloadFor(), modernAppearance.context);
    assert.equal(modernResult.shell, nativeTheme,
      "Native data-theme must beat legacy classes and OS preference for auto themes");
    assert.equal(modernAppearance.attrs.get("data-dream-shell"), nativeTheme);

    modernAppearance.rootClasses.remove("electron-dark", "electron-light");
    modernAppearance.attrs.set("data-theme", opposite);
    modernAppearance.observers.find((observer) => observer.options?.attributes).callback([]);
    modernAppearance.flushTimers();
    assert.equal(modernAppearance.attrs.get("data-dream-shell"), opposite,
      "An existing auto theme must follow native data-theme changes without reinjection");

    const fixedAppearance = makeFixture({ nativeAppearance: nativeTheme });
    fixedAppearance.attrs.set("data-theme", nativeTheme);
    vm.runInNewContext(fixedAppearance.payloadFor({ appearance: opposite }), fixedAppearance.context);
    assert.equal(fixedAppearance.attrs.get("data-dream-shell"), opposite,
      "Fixed theme appearance must retain precedence over native data-theme");
  }
  for (const nativeAppearance of ["dark", "light"]) {
    const unknownAppearance = makeFixture({ nativeAppearance });
    unknownAppearance.attrs.set("data-theme", "system");
    const legacyResult = vm.runInNewContext(unknownAppearance.payloadFor(), unknownAppearance.context);
    assert.equal(legacyResult.shell, nativeAppearance,
      "Unresolved native data-theme must retain the legacy class fallback");
    unknownAppearance.rootClasses.remove("electron-dark", "electron-light");
    unknownAppearance.observers.find((observer) => observer.options?.attributes).callback([]);
    unknownAppearance.flushTimers();
    assert.equal(unknownAppearance.attrs.get("data-dream-shell"), nativeAppearance,
      "Without explicit native appearance, auto themes must retain the OS fallback");
  }

  const explicit = makeFixture({ nativeAppearance: "light" });
  const result = vm.runInNewContext(explicit.payloadFor({ appearance: "dark", quote: "TEST QUOTE" }), explicit.context);
  assert.equal(result.shell, "dark", "Explicit appearance must beat native appearance");
  assert.equal(explicit.attrs.get("data-dream-shell"), "dark");
  const oldState = explicit.window.__CODEX_DREAM_SKIN_STATE__;
  vm.runInNewContext(explicit.payloadFor({ appearance: "dark" }), explicit.context);
  assert.equal(oldState.cleanup(), false, "A stale cleanup must not remove the replacement");
  const replacement = explicit.window.__CODEX_DREAM_SKIN_STATE__;
  assert.equal(explicit.document.adoptedStyleSheets.length, 1);
  assert.equal(replacement.cleanup(), true);
  assert.equal(explicit.document.adoptedStyleSheets.length, 0);
  assert.equal(explicit.attrs.size, 0);
  assert.equal(explicit.rootStyle.values.size, 0);
  assert.equal(explicit.window.__CODEX_DREAM_SKIN_STATE__, undefined);
  assert.ok([...explicit.domNodes].every((node) => node.getAttribute?.("data-ds-part") === null));
  assert.deepEqual(explicit.revoked, ["blob:fixture-1", "blob:fixture-2"]);

  const fallback = makeFixture({ nativeAppearance: "dark", adopted: false });
  vm.runInNewContext(fallback.payloadFor(), fallback.context);
  const fallbackState = fallback.window.__CODEX_DREAM_SKIN_STATE__;
  assert.equal(fallbackState.styleMode, "style");
  assert.ok(fallback.nodes.has("codex-dream-skin-style"));
  assert.equal(fallbackState.cleanup(), true);
  assert.equal(fallback.nodes.has("codex-dream-skin-style"), false);

  console.log(`PASS: unified renderer runtime (${path.basename(assetRoot)})`);
}

const fixture = { template: "" };
