import assert from "node:assert/strict";
import fs from "node:fs/promises";
import path from "node:path";
import vm from "node:vm";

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
  modernMessages = false, semanticMessageBubble = false, modernComposerLayout = false,
  unifiedTitlebar = false, cachedPages = false,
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
    const headerAttrs = unifiedTitlebar ? [["data-app-shell-titlebar", "true"]] : [["class", "app-header-tint"]];
    partFixtures.header = makeDomNode("header", body, new Map(headerAttrs));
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
    if (semanticMessageBubble) {
      partFixtures.semanticMessageBubble = makeDomNode(
        "semantic-message-bubble", partFixtures.userMessage,
        new Map([["data-user-message-bubble", "true"]]), ["[data-user-message-bubble]"],
      );
    }
    partFixtures.assistantMessage = makeDomNode(
      "assistant-message", partFixtures.thread,
      new Map([["data-local-conversation-final-assistant", "true"]]),
    );
    partFixtures.composer = makeDomNode("composer", partFixtures.main);
    partFixtures.composerToolbar = makeDomNode("composer-toolbar", partFixtures.composer);
    register("aside.app-shell-left-panel", partFixtures.sidebar);
    register("main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"])", partFixtures.main);
    const headerSelector = 'header:is(.app-header-tint, [data-app-shell-header-edge-scroll], [class*="_Header_"], [data-app-shell-titlebar="true"])';
    register(headerSelector, partFixtures.header);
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
      .replace("__DREAM_SKIN_THEME_JSON__", JSON.stringify({ id: "fixture", appearance: "auto", ...theme }))
      .replace("__DREAM_SKIN_VERSION_JSON__", JSON.stringify("test"))
      .replace("__DREAM_SKIN_STYLE_REVISION_JSON__", JSON.stringify("css-rev"))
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
  assert.match(css, /header:is\(\.app-header-tint, \[data-app-shell-header-edge-scroll\], \[class\*=\"_Header_\"\], \[data-app-shell-titlebar="true"\]\)/);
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
  const titlebarDecoration = css.match(/\[data-app-shell-titlebar="true"\]::after\s*\{([^}]*)\}/)?.[1];
  assert.ok(titlebarDecoration, "The native titlebar decoration must exist");
  assert.match(titlebarDecoration, /position:\s*fixed;/);
  assert.match(titlebarDecoration, /position-anchor:\s*--ds-titlebar-main;/);
  assert.match(titlebarDecoration,
    /background: linear-gradient\(90deg, var\(--ds-titlebar-edge\), var\(--ds-titlebar-mid\) 64%, var\(--ds-titlebar-far\)\)/,
    "The native main titlebar must paint its scrim at the window top, including full-bleed routes");
  assert.match(titlebarDecoration, /-webkit-app-region:\s*initial;/,
    "Electron decoration must not inherit drag: pointer-events alone cannot prevent native mouse interception");
  assert.match(titlebarDecoration, /pointer-events:\s*none;/);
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
    /\[data-app-shell-titlebar="true"\] \[data-app-shell-header-slot="start"\]\s*\{\s*background: linear-gradient\(90deg, var\(--ds-titlebar-sidebar\), var\(--ds-titlebar-edge\)\)/,
    "The native sidebar titlebar slot must bridge into the main scrim");
  assert.doesNotMatch(css,
    /(?:^|[;{])\s*(?:color|opacity|--ds-on-accent|--ds-text|--ds-muted|--ds-theme-color-text|--ds-theme-color-muted)\s*:[^;{}]*--ds-upload-/m,
    "Uploaded background alpha must not change foreground colors or element opacity");
  // Room's 33% panels can overlap existing conversation glyphs in attachment
  // suggestions and cmdk search. Blur the painted popup, not its outer portal,
  // without replacing the author's alpha or changing legacy opaque themes.
  const popupRules = [...css.replace(/\/\*[\s\S]*?\*\//g, "").matchAll(/([^{}]+)\{([^{}]*)\}/g)];
  const toastSurface = popupRules.find(([, selector]) =>
    selector.includes('[data-sonner-toast][data-styled="true"]') && selector.includes('redesignedSurface-'));
  assert.match(toastSurface?.[2] ?? "", /background: var\(--ds-menu-glass-fill\) !important;/);
  assert.match(toastSurface?.[2] ?? "", /backdrop-filter: var\(--ds-menu-glass-blur\) !important;/);
  assert.ok(toastSurface[1].includes('> .alert-root'), "Legacy toasts paint their inner card");
  const toastWrapper = popupRules.find(([, selector]) =>
    selector.includes('[data-sonner-toast]') && selector.trimEnd().endsWith(':has(> .alert-root)'));
  assert.match(toastWrapper?.[2] ?? "", /background: transparent !important;\s*backdrop-filter: none !important;/);
  const popupActions = popupRules.find(([, selector]) =>
    selector.includes('[data-sonner-toast] button') && selector.includes('[data-codex-approval-surface] > form'));
  assert.match(popupActions?.[2] ?? "", /background-color: var\(--ds-menu-glass-fill\) !important;/);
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
  for (const target of ['[data-markdown-copy="code-block"]', '[data-markdown-table="true"] [data-block-actions="true"]']) {
    const themedBackgrounds = popupRules.filter((rule) => rule[1].trim().endsWith(target)
      && /(?:^|;)\s*background:\s*rgb\(/.test(rule[2]));
    assert.equal(themedBackgrounds.length, 1, `${target} must use one unified theme background rule`);
    assert.equal(themedBackgrounds[0][1].replace(/\s+/g, " ").trim(), `html[data-dream-skin="active"] ${target}`,
      "Markdown surfaces must follow the skin palette in matching and mismatched native appearances, with or without uploaded alpha");
    assert.ok(themedBackgrounds[0][2].includes('background: rgb(var(--ds-panel-2-rgb) / var(--ds-upload-panel-alt-alpha, 1)) !important;'),
      "Code blocks and table toolbars must preserve panelAlt alpha, defaulting to opaque when absent");
  }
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
    /(?:__DREAM_SELECTOR_COMPOSER_CHROME__|:is\(\.composer-surface-chrome,[^)]*\)|\.composer-surface-chrome)\s*\{[^}]*background:\s*var\(--ds-composer-surface\)/,
    "Composer background must use its independent surface transparency",
  );
  assert.match(css, /\[data-ds-part="composer"\]:focus-within\s*\{[^}]*--ds-composer-alpha:\s*var\(--ds-composer-focused-alpha/,
    "Focused composer must use its selected-state transparency");
  assert.match(css, /\[data-ds-part="message"\]\s*\{[^}]*background:\s*var\(--ds-message-surface\)\s*!important/,
    "Message cards must use their own background transparency");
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
    /\[data-markdown-table="true"\][\s\S]{0,220}margin-inline:\s*0\s*!important/,
    "Markdown wide tables must remain aligned with the themed message body.",
  );
  assert.match(
    css,
    /\[data-response-annotation-conversation\]\[data-response-annotation-target\]\s*\{[^}]*background:\s*\n?\s*linear-gradient/,
    "Annotatable responses must keep their readable surface without a structural backdrop filter.",
  );
  assert.match(
    css,
    /\[data-local-conversation-final-assistant\][\s\S]{0,160}\[data-response-annotation-conversation\]\[data-response-annotation-target\][\s\S]{0,260}background:\s*transparent\s*!important/,
    "Final assistant messages must not retain a nested reasoning surface.",
  );
  assert.match(
    css,
    /\[data-local-conversation-item-target-ids\]\s*\{[^}]*padding:\s*10px 12px\s*!important;[^}]*background:/,
    "Target-addressable entries must keep their original padding and readable surface.",
  );
  const threadFilterGuard = css.match(/@layer dreamskin-thread-filters\s*\{([\s\S]*?)\n\}/)?.[1];
  assert.ok(threadFilterGuard, "Conversation filters need an explicit cascade guard");
  const guardSelectors = threadFilterGuard.slice(0, threadFilterGuard.indexOf("{")).split(",");
  assert.equal(guardSelectors.length, 6, "Guard only the two tested owners and their pseudo-elements");
  const expectedGuardSelectors = [
    "[data-response-annotation-conversation][data-response-annotation-target]",
    "[data-local-conversation-item-target-ids]",
  ].flatMap((owner) => ["", "::before", "::after"].map((suffix) =>
    `html[data-dream-skin="active"] .thread-scroll-container ${owner}${suffix}`));
  assert.deepEqual(guardSelectors.map((selector) => selector.replace(/\s+/g, " ").trim()).sort(),
    expectedGuardSelectors.sort(), "Every tested owner and pseudo-element must appear exactly once");
  for (const selector of guardSelectors) {
    assert.match(selector, /html\[data-dream-skin="active"\]\s+\.thread-scroll-container\s+\[(?:data-local-conversation-item-target-ids|data-response-annotation-conversation)/);
    assert.match(selector.trim(), /\](?:::(?:before|after))?$/,
      "The guard must not disable arbitrary descendants or other regions");
  }
  const guardedDeclarations = threadFilterGuard.slice(threadFilterGuard.indexOf("{") + 1, threadFilterGuard.lastIndexOf("}"));
  assert.match(guardedDeclarations, /backdrop-filter:\s*none\s*!important;/);
  assert.match(guardedDeclarations, /-webkit-backdrop-filter:\s*none\s*!important;/);
  assert.equal(guardedDeclarations.split(";").filter((part) => part.trim()).length, 2,
    "The structural guard must not change layout, opacity, backgrounds or text");
  assert.match(css, /@layer dreamskin-thread-filters, dreamskin-accessibility, dreamskin-community;/,
    "Important owner-filter overrides must precede the community theme layer");
  for (const owner of [
    "[data-response-annotation-conversation][data-response-annotation-target]",
    "[data-local-conversation-item-target-ids]",
  ]) {
    const escapedOwner = owner.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const rules = [...css.matchAll(new RegExp(`${escapedOwner}\\s*\\{([^}]+)\\}`, "g"))];
    assert.ok(rules.length, "Structural owner styles must remain present");
    for (const rule of rules) {
      for (const declaration of rule[1].matchAll(/(?:-webkit-)?backdrop-filter:\s*([^;]+);/g)) {
        assert.match(declaration[1], /^none(?:\s*!important)?$/,
          "Structural owners must not regain even a zero-radius filter");
      }
    }
  }
  assert.match(css, /backdrop-filter:\s*blur\(24px\)\s*!important;/,
    "Unrelated overlay filters must remain available");
  assert.match(css, /\[data-dream-appearance~="composer-blur"\][^{]*\{\s*backdrop-filter:\s*none\s*!important;/,
    "An explicit composer setting must disable the filter on the element and utility cap");
  assert.match(css, /\[data-dream-appearance~="composer-frost"\]\s+\[data-ds-part="composer"\]::before\s*\{[^}]*pointer-events:\s*none;[^}]*backdrop-filter:\s*var\(--ds-composer-override-blur\) saturate\(1\.30\) brightness\(1\.04\) contrast\(1\.01\)\s*!important;/,
    "Positive composer frost belongs on one decoration so fixed controls retain their native anchors");
  const threadFrost = [...css.matchAll(/\[data-dream-appearance~="wallpaper"\]\[data-dream-appearance~="composer-frost"\]:not\(\[data-dream-task-mode="off"\]\)\s+\[data-codex-composer-root\]\[data-composer-placement="thread"\] \[data-ds-part="composer"\](::before)?\s*\{([^}]+)\}/g)];
  assert.equal(threadFrost.length, 2);
  assert.match(threadFrost.find((rule) => !rule[1])[2], /var\(--ds-composer-alpha, 1\)[\s\S]+var\(--dream-skin-art\)[\s\S]+background-attachment: fixed/,
    "The positive thread composer must use the same fixed wallpaper and keep its independent tint");
  assert.match(threadFrost.find((rule) => rule[1])[2], /clip-path: border-box;\s*filter: var\(--ds-composer-override-blur\)[^;]+;\s*backdrop-filter: none !important;/,
    "Only the clipped wallpaper decoration should be filtered when transcript text can scroll behind the composer");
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
  const nativeBackdropRules = [...css.matchAll(/([^{}]*\.macos-window-backdrop[^{}]*)\{([^{}]*)\}/g)];
  assert.equal(nativeBackdropRules.length, 1);
  assert.equal(nativeBackdropRules[0][1].trim().split("\n").at(-1),
    'html[data-dream-skin="active"][data-codex-os="darwin"] body > .macos-window-backdrop[inert]');
  assert.equal(nativeBackdropRules[0][2].trim(),
    "background-color: var(--ds-native-window-backdrop-color, var(--app-color-background-surface-under)) !important;");
  const wallpaperRules = [...css.matchAll(/([^{}]+)\{([^{}]*background-attachment: fixed !important;[^{}]*)\}/g)];
  assert.equal(wallpaperRules.length, 4);
  for (const [, selector, declarations] of wallpaperRules) {
    assert.match(selector.trim(), /\bbody(?::has\(.+\))?$/);
    assert.match(declarations, /background-image: var\(--dream-skin-art\) !important;/);
    assert.match(declarations, /--ds-native-window-backdrop-color: transparent;/);
  }
  const overlayWallpaper = [...css.matchAll(/([^{}]+)\{([^{}]*background-attachment: fixed, fixed !important;[^{}]*)\}/g)];
  assert.equal(overlayWallpaper.length, 1);
  assert.match(overlayWallpaper[0][1], /data-dream-appearance~="wallpaper".*data-dream-task-mode="off"/);
  assert.match(overlayWallpaper[0][2],
    /background-image: linear-gradient\(var\(--ds-wallpaper-overlay\), var\(--ds-wallpaper-overlay\)\), var\(--dream-skin-art\) !important;/);
  assert.match(overlayWallpaper[0][2], /--ds-native-window-backdrop-color: transparent;/);
  assert.equal((css.match(/--ds-native-window-backdrop-color: transparent;/g) ?? []).length,
    wallpaperRules.length + overlayWallpaper.length, "Only full-window wallpaper routes may clear the native backdrop");

  const nativeFrameRule = [...css.matchAll(/([^{}]*\[data-app-shell-frame="true"\][^{}]*)\{([^{}]*)\}/g)]
    .find(([, selector]) => selector.includes('[data-codex-window-type="electron"]'));
  assert.match(nativeFrameRule?.[1] ?? "",
    /html\[data-dream-skin="active"\]\[data-codex-window-type="electron"\] \[data-app-shell-frame="true"\],/,
    "The Electron frame can paint independently of the page-surface flag");
  assert.equal(nativeFrameRule[2].trim(), "background: transparent !important;",
    "Frame cleanup must preserve layout and leave backdrop filters to their own surfaces");
  assert.match(css,
    /html\[data-dream-skin="active"\]\[data-codex-window-type="electron"\]\s+\[data-app-shell-frame="true"\]\[data-app-shell-page-surface="true"\] > \[data-app-shell-workspace-row\]\s*\{\s*background-color: transparent !important;\s*\}/,
    "The native workspace row paints a separate background across both panels");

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
  assert.equal(state.styleMode, "adopted");
  assert.equal(home.document.adoptedStyleSheets.length, 1);
  assert.equal(state.scope.baseState, "home");
  assert.equal(state.scope.level, "L1");

  const unifiedTitlebar = makeFixture({ unifiedTitlebar: true });
  vm.runInNewContext(unifiedTitlebar.payloadFor(), unifiedTitlebar.context);
  const unifiedScope = unifiedTitlebar.window.__CODEX_DREAM_SKIN_STATE__.scope;
  assert.equal(unifiedScope.level, "L1");
  assert.equal(unifiedScope.missingL1.length, 0);
  assert.equal(unifiedTitlebar.partFixtures.header.getAttribute("data-ds-part"), "header");
  assert.equal(home.rootStyle.values.get("--dream-skin-brand-subtitle"), '"CODEX DREAM SKIN"');
  assert.equal(home.rootStyle.values.get("--dream-skin-status"), '"DREAM SKIN ONLINE"');
  assert.equal(home.rootStyle.values.get("--ds-theme-surface-radius"), "12px");
  assert.equal(home.rootStyle.values.get("--ds-theme-surface-opacity"), "1");
  assert.equal(home.rootStyle.values.get("--ds-theme-surface-blur"), "0px");
  assert.equal(home.rootStyle.values.get("--ds-composer-alpha"), "0.63");
  assert.equal(home.rootStyle.values.get("--ds-composer-focused-alpha"), "0.63");
  assert.equal(home.rootStyle.values.get("--ds-sidebar-alpha"), "0.63");
  assert.equal(home.rootStyle.values.get("--ds-message-alpha"), "0.63");
  assert.equal(home.rootStyle.values.get("--ds-message-focused-alpha"), "0.63");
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
  assert.equal(modernMessages.partFixtures.assistantMessage.getAttribute("data-ds-part"), "message",
    "Codex 26.727 assistant message containers must expose the public message part.");

  const semanticMessages = makeFixture({ modernMessages: true, semanticMessageBubble: true });
  vm.runInNewContext(semanticMessages.payloadFor(), semanticMessages.context);
  assert.equal(semanticMessages.partFixtures.semanticMessageBubble.getAttribute("data-ds-part"), "message");
  assert.equal(semanticMessages.partFixtures.userMessageBubble.getAttribute("data-ds-part"), null,
    "The semantic bubble boundary must win even when an earlier node matches the legacy classes");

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
      background: "rgb(170 187 204 / 0.63)",
      panel: "rgb(170 187 204 / 0.63)",
      panelAlt: "rgb(17 34 51 / 0.63)",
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
    { nativeAppearance: "dark", panel: "#fff0", expectedInk: "rgb(0 0 0)" },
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
  const surfaceAlpha = makeFixture();
  vm.runInNewContext(surfaceAlpha.payloadFor({
    userTransparency: 80,
    surfaceTransparency: { composer: 55, sidebar: 25, message: 40 },
  }), surfaceAlpha.context);
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-upload-panel-alpha"), "0.2");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-alpha"), "0.45");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-sidebar-alpha"), "0.75");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-alpha"), "0.6");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-focused-alpha"), "0.45");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-focused-alpha"), "0.6");
  assert.equal(surfaceAlpha.attrs.has("data-dream-appearance"), false);

  const customAppearance = makeFixture({ nativeAppearance: "light" });
  const customTheme = {
    appearance: "light",
    colors: { text: "#242424", muted: "#646464" },
    userSurfaceTransparency: { composer: 80, composerFocused: 50 },
    userAppearanceOverrides: {
      overlayColor: "#101820", textColor: "#eeeeee", mutedColor: "#b8b8b8",
      composerColor: "#222244", menuColor: "#442222", composerBlur: 0, menuBlur: 8, caretColor: "#96ff00",
    },
  };
  vm.runInNewContext(customAppearance.payloadFor(customTheme), customAppearance.context);
  assert.match(customAppearance.attrs.get("data-dream-appearance"), /wallpaper.*composer-color.*composer-blur.*menu-color.*menu-blur.*text.*muted/);
  const customStyles = customAppearance.rootStyle.values;
  assert.equal(customStyles.get("--ds-wallpaper-overlay"), "rgb(16 24 32 / 0.35)");
  assert.equal(customStyles.get("--ds-wallpaper-sidebar-alpha"), undefined,
    "Default sidebar paint must not stack a second tint over the wallpaper");
  assert.equal(customStyles.get("--ds-text"), "#eeeeee");
  assert.equal(customStyles.get("--ds-muted"), "#b8b8b8");
  assert.equal(customStyles.get("--ds-caret-color"), "#96ff00");
  assert.match(customAppearance.attrs.get("data-dream-appearance"), /\bcaret\b/);
  assert.equal(customStyles.get("--ds-base-text"), "#242424");
  assert.equal(customStyles.get("--ds-base-muted"), "#646464");
  assert.equal(customStyles.get("--ds-composer-override-color"), "34 34 68");
  assert.equal(customStyles.get("--ds-menu-override-color"), "68 34 34");
  assert.equal(customStyles.get("--ds-composer-override-blur"), "none");
  assert.doesNotMatch(customAppearance.attrs.get("data-dream-appearance"), /\bcomposer-frost\b/,
    "An explicit zero disables glass without creating a blur decoration");
  assert.equal(customStyles.get("--ds-menu-override-blur"), "blur(8px)");
  assert.equal(customStyles.get("--ds-composer-alpha"), "0.2");
  assert.equal(customStyles.get("--ds-composer-focused-alpha"), "0.5");
  vm.runInNewContext(customAppearance.payloadFor({
    ...customTheme,
    userAppearanceOverrides: { overlayColor: "#101820", overlayOpacity: 0, textColor: "red", composerBlur: 61 },
  }), customAppearance.context);
  assert.equal(customAppearance.attrs.has("data-dream-appearance"), false,
    "Zero opacity and invalid overrides must restore the theme palette and structural paint");
  assert.equal(customStyles.get("--ds-wallpaper-overlay"), undefined);
  assert.equal(customStyles.get("--ds-composer-override-blur"), undefined);
  assert.equal(customStyles.get("--ds-caret-color"), undefined);
  assert.equal(customStyles.get("--ds-text"), "#242424");

  const presetAppearance = makeFixture({ nativeAppearance: "light" });
  const presetStyles = presetAppearance.rootStyle.values;
  const presetTheme = {
    ...customTheme,
    transparencyEnabled: false,
    userSurfaceTransparency: { sidebar: 15, composer: 90, message: 25 },
  };
  const catalog = JSON.parse(await fs.readFile(new URL("../runtime/appearance-presets.json", import.meta.url), "utf8"));
  const rgbChannels = (color) => color.slice(1).match(/../g).map((channel) => Number.parseInt(channel, 16));
  const appearanceStyleEntries = () => [...presetStyles].filter(([name]) => name !== "--dream-skin-art");
  for (const [id, entry] of Object.entries(catalog)) {
    const { appearanceOverrides: values, surfaceTransparency: surfaces, transparency } = entry;
    vm.runInNewContext(presetAppearance.payloadFor({ ...presetTheme, userAppearancePreset: id }), presetAppearance.context);
    assert.equal(presetAppearance.attrs.get("data-dream-shell"), values.shell);
    assert.match(presetAppearance.attrs.get("data-dream-appearance"), /\bmessage-clear\b.*\bmessage-focused-clear\b/);
    assert.match(presetAppearance.attrs.get("data-dream-appearance"), /\bcomposer-frost\b/);
    assert.equal(presetStyles.get("--ds-wallpaper-overlay"), `rgb(${rgbChannels(values.overlayColor).join(" ")} / ${values.overlayOpacity / 100})`);
    assert.equal(presetStyles.get("--ds-green"), values.accentColor);
    assert.equal(presetStyles.get("--ds-text"), values.textColor);
    assert.equal(presetStyles.get("--ds-menu-override-color"), rgbChannels(values.menuColor).join(" "));
    assert.equal(presetStyles.get("--ds-composer-override-color"), rgbChannels(values.composerColor).join(" "));
    assert.equal(presetStyles.get("--ds-composer-override-blur"), `blur(${values.composerBlur}px)`);
    assert.equal(presetStyles.get("--ds-menu-override-blur"), `blur(${values.menuBlur}px)`);
    assert.equal(presetStyles.get("--ds-line"), `rgba(180, 180, 180, ${values.borderOpacity / 100})`);
    const legacyStyles = appearanceStyleEntries();
    vm.runInNewContext(presetAppearance.payloadFor({
      ...customTheme,
      userAppearancePreset: id,
      userAppearancePresetEditable: true,
      userAppearanceOverrides: values,
      userTransparency: transparency,
      userSurfaceTransparency: surfaces,
    }), presetAppearance.context);
    assert.deepEqual(appearanceStyleEntries(), legacyStyles, `${id} must paint identically after materialization`);
  }
  vm.runInNewContext(presetAppearance.payloadFor({
    ...customTheme,
    userAppearancePreset: "heavy-frost",
    userAppearancePresetEditable: true,
    userAppearanceOverrides: { accentColor: "#b388ff", menuTransparency: 100, menuBlur: 60, borderOpacity: 0 },
    userSurfaceTransparency: { composer: 84, message: 100, messageFocused: 21 },
  }), presetAppearance.context);
  assert.equal(presetAppearance.attrs.get("data-dream-shell"), "light");
  assert.match(presetAppearance.attrs.get("data-dream-appearance"), /\bmessage-clear\b/);
  assert.doesNotMatch(presetAppearance.attrs.get("data-dream-appearance"), /\bmessage-focused-clear\b/);
  assert.equal(presetStyles.has("--ds-wallpaper-overlay"), false, "A reset field must not fall back to the selected preset");
  assert.equal(presetStyles.has("--ds-menu-override-color"), false, "Menu alpha can be changed without a color override");
  assert.equal(presetStyles.get("--ds-composer-alpha"), "0.16");
  assert.equal(presetStyles.get("--ds-message-focused-alpha"), "0.79");
  assert.equal(presetStyles.get("--ds-menu-override-alpha"), "0");
  assert.equal(presetStyles.get("--ds-menu-override-blur"), "blur(60px)");
  assert.equal(presetStyles.get("--ds-line"), "rgba(180, 180, 180, 0)");
  vm.runInNewContext(presetAppearance.payloadFor({ ...customTheme, userAppearancePreset: "constructor" }), presetAppearance.context);
  assert.equal(presetAppearance.attrs.get("data-dream-shell"), "light");
  assert.equal(presetStyles.has("--ds-menu-override-alpha"), false);
  assert.equal(presetStyles.get("--ds-wallpaper-overlay"), "rgb(16 24 32 / 0.35)");
  assert.equal(presetStyles.get("--ds-composer-alpha"), "0.2");
  assert.equal(presetStyles.get("--ds-text"), "#eeeeee");

  vm.runInNewContext(surfaceAlpha.payloadFor({
    surfaceTransparency: { composer: 55, composerFocused: 20, message: 40, messageFocused: 75 },
    followTheme: true,
  }), surfaceAlpha.context);
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-upload-panel-alpha"), "0.63");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-focused-alpha"), "0.8");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-focused-alpha"), "0.25");
  vm.runInNewContext(surfaceAlpha.payloadFor({
    surfaceTransparency: { composer: 55, message: 40 },
    userSurfaceTransparency: { composer: 90, message: 95 },
  }), surfaceAlpha.context);
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-alpha"), "0.1");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-alpha"), "0.05");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-focused-alpha"), "0.45",
    "Selected input follows theme independently of the unselected override");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-focused-alpha"), "0.6",
    "Selected message follows theme independently of the unselected override");
  vm.runInNewContext(surfaceAlpha.payloadFor({
    userTransparency: 80,
    surfaceTransparency: { composer: 55, sidebar: 25, message: 40 },
    userSurfaceTransparency: { sidebar: 5, message: 100, composerFocused: 70, messageFocused: 15 },
  }), surfaceAlpha.context);
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-alpha"), "0.45");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-sidebar-alpha"), "0.95");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-alpha"), "0");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-focused-alpha"), "0.3");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-focused-alpha"), "0.85");
  vm.runInNewContext(surfaceAlpha.payloadFor({
    userTransparency: 80,
    surfaceTransparency: { composer: 55, sidebar: 25, message: 40 },
    userSurfaceTransparency: { sidebar: 5, message: 100 },
    followTheme: true,
  }), surfaceAlpha.context);
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-user-surface-alpha"), "0.63");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-sidebar-alpha"), "0.75");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-alpha"), "0.6");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-composer-focused-alpha"), "0.45");
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-message-focused-alpha"), "0.6");
  vm.runInNewContext(surfaceAlpha.payloadFor({
    userTransparency: 80,
    surfaceTransparency: { composer: 55, sidebar: 25, message: 40 },
    userSurfaceTransparency: { sidebar: 5, message: 100 },
    followTheme: true,
    transparencyEnabled: false,
  }), surfaceAlpha.context);
  for (const name of [...alphaNames, "--ds-composer-alpha", "--ds-sidebar-alpha", "--ds-message-alpha",
    "--ds-composer-focused-alpha", "--ds-message-focused-alpha"]) {
    assert.equal(surfaceAlpha.rootStyle.values.get(name), "1", `${name} must be opaque when disabled`);
  }
  vm.runInNewContext(surfaceAlpha.payloadFor({
    userTransparency: 80,
    surfaceTransparency: { composer: 55, sidebar: 25, message: 40 },
    userSurfaceTransparency: { sidebar: 5, message: 100 },
  }), surfaceAlpha.context);
  assert.equal(surfaceAlpha.rootStyle.values.get("--ds-sidebar-alpha"), "0.95",
    "Disabling and re-enabling must preserve the user override");
  vm.runInNewContext(surfaceAlpha.payloadFor({ userTransparency: 80 }), surfaceAlpha.context);
  for (const name of ["--ds-composer-alpha", "--ds-sidebar-alpha", "--ds-message-alpha",
    "--ds-composer-focused-alpha", "--ds-message-focused-alpha"]) {
    assert.equal(surfaceAlpha.rootStyle.values.get(name), "0.63", `${name} defaults to 37% transparency`);
  }
  for (const panel of ["#1e1e1e55", "#1230", "#123f",
    "rgba(30, 30, 30, 0)", "rgba(30, 30, 30, 1)", "rgba(30, 30, 30, .4)"]) {
    const uploaded = makeFixture();
    vm.runInNewContext(uploaded.payloadFor({ colorMode: "explicit", colors: { panel } }), uploaded.context);
    assert.equal(uploaded.attrs.get("data-dream-upload-alpha"), "true");
    for (const name of alphaNames) assert.equal(uploaded.rootStyle.values.get(name), "0.63", name);
    assert.equal(uploaded.rootStyle.values.get("--ds-theme-surface-opacity"), "1",
      "Background alpha must not change public element opacity");
    vm.runInNewContext(uploaded.payloadFor({ colors: { panel: "#1e1e1e" } }), uploaded.context);
    assert.equal(uploaded.attrs.get("data-dream-upload-alpha"), "true");
    for (const name of alphaNames) assert.equal(uploaded.rootStyle.values.get(name), "0.63",
      "Changing colors must preserve the 37% default transparency");
  }
  for (const theme of [{}, { colors: { panel: "#123" } }, { colors: { panel: "rgb(30, 30, 30)" } },
    { colors: { panel: "#1e1e1e55" }, explicitColorKeys: [] }]) {
    const legacyAlpha = makeFixture();
    vm.runInNewContext(legacyAlpha.payloadFor(theme), legacyAlpha.context);
    assert.equal(legacyAlpha.attrs.get("data-dream-upload-alpha"), "true");
    for (const name of alphaNames) assert.equal(legacyAlpha.rootStyle.values.get(name), "0.63");
  }
  const specificAlpha = makeFixture();
  vm.runInNewContext(specificAlpha.payloadFor({ colorMode: "explicit", colors: {
    panel: "#1e1e1e55", background: "#0000", panelAlt: "rgba(40, 40, 40, 1)",
  } }), specificAlpha.context);
  assert.equal(specificAlpha.rootStyle.values.get("--ds-upload-bg-alpha"), "0.63");
  assert.equal(specificAlpha.rootStyle.values.get("--ds-upload-panel-alt-alpha"), "0.63");
  specificAlpha.window.__CODEX_DREAM_SKIN_STATE__.cleanup();
  assert.equal(specificAlpha.attrs.has("data-dream-upload-alpha"), false);
  for (const name of alphaNames) assert.equal(specificAlpha.rootStyle.values.has(name), false);
  const backgroundOnly = makeFixture();
  vm.runInNewContext(backgroundOnly.payloadFor({ colors: { background: "#0008" } }), backgroundOnly.context);
  assert.equal(backgroundOnly.attrs.get("data-dream-upload-alpha"), "true");
  assert.equal(backgroundOnly.rootStyle.values.get("--ds-upload-panel-alpha"), "0.63");
  assert.equal(backgroundOnly.rootStyle.values.get("--ds-upload-panel-alt-alpha"), "0.63");
  assert.equal(backgroundOnly.rootStyle.values.get("--ds-upload-bg-alpha"), "0.63");
  vm.runInNewContext(backgroundOnly.payloadFor({
    surfaceTransparency: { general: 22 }, followTheme: true,
  }), backgroundOnly.context);
  for (const name of alphaNames) assert.equal(backgroundOnly.rootStyle.values.get(name), "0.78");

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
  const corePaint = "background-color: rgb(var(--ds-menu-override-color) / var(--ds-menu-override-alpha)) !important;";
  const combinedCss = communityCss + "\n@layer properties {\n  [role=menu] {\n    " + corePaint + "\n  }\n}";
  vm.runInNewContext(localBackgrounds.payloadFor({}, combinedCss), localBackgrounds.context);
  const adaptedCss = localBackgrounds.document.adoptedStyleSheets[0].text;
  assert.ok(adaptedCss.includes("rgb(from #123456 r g b / var(--ds-user-surface-alpha, 0.70))"));
  assert.ok(adaptedCss.includes("rgb(from rgba(12%, 24%, 36%, 45%) r g b / var(--ds-user-surface-alpha, alpha))"));
  assert.ok(adaptedCss.includes("background-color: transparent !important;"));
  assert.ok(adaptedCss.includes("color: #abcdef !important;"));
  assert.ok(adaptedCss.includes("opacity: .8 !important;"));
  assert.ok(adaptedCss.includes(corePaint),
    "The community alpha adapter must leave subsequent built-in appearance declarations intact");

  for (const transparency of [0, 30, 75, 100]) {
    const custom = makeFixture();
    vm.runInNewContext(custom.payloadFor({ userTransparency: transparency, colors: {
      panel: "#1e1e1e55", background: "#0000", panelAlt: "rgba(40, 40, 40, 1)",
      text: "#fafafa",
    } }), custom.context);
    for (const name of alphaNames) assert.equal(Number(custom.rootStyle.values.get(name)), (100 - transparency) / 100);
    assert.equal(custom.rootStyle.values.get("--ds-user-surface-alpha"), String((100 - transparency) / 100));
    assert.equal(custom.rootStyle.values.get("--ds-theme-surface-opacity"), "1");
    assert.equal(custom.rootStyle.values.get("--ds-theme-color-text"), "#fafafa");
    vm.runInNewContext(custom.payloadFor({ colors: { panel: "#1e1e1e55" } }), custom.context);
    assert.equal(custom.rootStyle.values.get("--ds-upload-panel-alpha"), "0.63");
    assert.equal(custom.rootStyle.values.get("--ds-user-surface-alpha"), "0.63",
      "Reset/switch must restore the 37% default");
  }
  for (const invalid of [-1, 101, "30", null]) {
    const custom = makeFixture();
    vm.runInNewContext(custom.payloadFor({ userTransparency: invalid }), custom.context);
    assert.equal(custom.rootStyle.values.get("--ds-upload-panel-alpha"), "0.63");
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
