// Canonical cross-platform renderer. Run tools/sync-runtime-assets.mjs after editing.
((cssText, artDataUrl, themeConfig) => {
  const SELECTOR_CONTRACT = {"schema":"codex-dream-skin-selectors/1","selectors":[{"key":"native-window-backdrop","selector":".macos-window-backdrop","tier":"L2","scope":"all","required":false},{"key":"native-surface-backing","selector":"[data-app-shell-surface-backing]","tier":"L2","scope":"all","required":false},{"key":"shell-main","selector":"main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"])","tier":"L1","scope":"all","required":true},{"key":"left-panel","selector":"aside.app-shell-left-panel","tier":"L1","scope":"all","required":true},{"key":"header-tint","selector":"header:is(.app-header-tint, [data-app-shell-header-edge-scroll], [data-app-shell-titlebar], [class*=\"_Header_\"])","tier":"L1","scope":"all","required":true},{"key":"main-content-top-fade","selector":":is(.app-shell-main-content-top-fade, [data-app-shell-main-content-top-fade]:not(:has(*)), [class*=\"_MainContentTopFade_\"])","tier":"L2","scope":"all","required":false},{"key":"home-icon","selector":"[data-testid=\"home-icon\"]","tier":"L1","scope":"home","required":true},{"key":"home-route","selector":"[role=\"main\"]:has([data-testid=\"home-icon\"])","tier":"L1","scope":"home","required":true},{"key":"home-route-css","selector":"[role=\"main\"]","tier":"L1","scope":"home","required":true},{"key":"work-home-route","selector":"[data-rail-home-surface=\"home\"] main[data-app-shell-main-surface] [role=\"main\"]","tier":"L2","scope":"home","required":false},{"key":"home-banners","selector":".home-banners","tier":"L2","scope":"home","required":false},{"key":"composer-chrome","selector":":is(.composer-surface-chrome, [class*=\"_ComposerLayoutRoot_\"], [data-composer-surface-variant][data-composer-radius-variant])","tier":"L2","scope":"home+thread","required":false},{"key":"composer-toolbar","selector":":is(.composer-surface-chrome [class*=\"_footer_\"], [class*=\"_ComposerLayoutRoot_\"] [class*=\"_ComposerLayoutFooter_\"], [data-composer-surface-variant][data-composer-radius-variant] :is([data-composer-footer-responsive], [class*=\"_ComposerLayoutFooter_\"], [class*=\"_footer_\"]))","tier":"L2","scope":"home+thread","required":false},{"key":"home-utility","selector":":is([class*=\"_homeUtilityBar_\"], [class*=\"_ComposerHomeUtilityBar_\"])","tier":"L2","scope":"home","required":false},{"key":"game-source","selector":"[data-feature=\"game-source\"]","tier":"L2","scope":"home","required":false},{"key":"home-suggestions","selector":".group\\/home-suggestions","tier":"L2","scope":"home","required":false},{"key":"project-selector","selector":".group\\/project-selector","tier":"L2","scope":"home config","required":false},{"key":"markdown","selector":":is([class*=\"_markdown\"], [data-markdown-text-style=\"assistant-message\"])","tier":"L2","scope":"thread","required":false},{"key":"thread-surface","selector":".thread-scroll-container","tier":"L2","scope":"thread","required":false},{"key":"message","selector":":is([data-message-author-role], [data-local-conversation-user-anchor], [data-local-conversation-final-assistant])","tier":"L2","scope":"thread","required":false},{"key":"settings-panel","selector":"[data-settings-panel-slug=\"general-settings\"]","tier":"L2","scope":"settings","required":false},{"key":"appearance-radio","selector":"input[name=\"appearance-theme\"]","tier":"L2","scope":"settings","required":false},{"key":"overlay-menu","selector":"[role=\"menu\"]","tier":"L2","scope":"overlay","required":false},{"key":"overlay-dialog","selector":"[role=\"dialog\"]","tier":"L2","scope":"overlay","required":false},{"key":"overlay-popper","selector":"[data-radix-popper-content-wrapper]","tier":"L2","scope":"overlay","required":false}],"stableTestids":["app-shell-header-context-menu-surface","home-icon","theme-preview"]};
  const STATE_KEY = "__CODEX_DREAM_SKIN_STATE__";
  const DISABLED_KEY = "__CODEX_DREAM_SKIN_DISABLED__";
  const STYLE_REGISTRY_KEY = "__CODEX_DREAM_SKIN_STYLE_SHEETS__";
  const STYLE_ID = "codex-dream-skin-style";
  const SHELL_ATTR = "data-dream-shell";
  const PART_ATTR = "data-ds-part";
  const COMPOSER_BORDER_BRIDGES = [
    "border-color", "border-top-color", "border-right-color", "border-bottom-color",
    "border-left-color", "border-width", "border-top-width", "border-right-width",
    "border-bottom-width", "border-left-width", "border-style", "border-top-style",
    "border-right-style", "border-bottom-style", "border-left-style",
  ].map((property) => ({
    property,
    variable: `--ds-community-composer-${property}`,
  })).filter(({ variable }) => cssText.includes(`${variable}:`));
  const ROOT_ATTRS = [
    "data-dream-skin", SHELL_ATTR, "data-dream-upload-alpha",
    "data-dream-art-wide", "data-dream-art-safe", "data-dream-task-mode",
    "data-dream-art-safe-area", "data-dream-art-task-mode", "data-dream-art-aspect",
    "data-dream-art-ready", "data-dream-appearance", "data-dream-composer-focused",
  ];
  const initialRoute = new URLSearchParams(String(location.search || ""))
    .get("initialRoute") || "";
  const pathname = String(location.pathname || "");
  const excludedPetSurface = location.protocol === "app:" && (
    pathname.endsWith("/avatar-overlay-composition-surface.html") ||
    initialRoute === "/avatar-overlay" || initialRoute.startsWith("/avatar-overlay/")
  );
  if (excludedPetSurface) {
    const previous = window[STATE_KEY];
    if (typeof previous?.cleanup === "function") previous.cleanup();
    window[DISABLED_KEY] = true;
    return;
  }
  const VERSION = __DREAM_SKIN_VERSION_JSON__;
  const STYLE_REVISION = __DREAM_SKIN_STYLE_REVISION_JSON__;
  const PAYLOAD_REVISION = __DREAM_SKIN_PAYLOAD_REVISION_JSON__;
  const THEME = themeConfig && typeof themeConfig === "object" ? themeConfig : {};
  // Only adapt declarations in the already validated community layer. Keep
  // foregrounds, borders and element opacity intact. Relative colors preserve
  // authored RGB/alpha (including percentages); local preferences replace alpha
  // rather than multiplying it. Opaque legacy literals use the same 30% default
  // as public background tokens. Explicit `transparent` remains an empty layer.
  const communityOffset = THEME.communityCssOffset;
  const hasCommunityCss = Number.isSafeInteger(communityOffset) && communityOffset >= 0 && communityOffset < cssText.length;
  const baseCssText = hasCommunityCss ? cssText.slice(0, communityOffset) : cssText;
  const adaptCommunityCss = (source) => source.replace(/^@layer dreamskin-community \{\r?\n[\s\S]*?^\}/gm, (block) =>
    block.replace(
      /(^[ \t]*background-color:\s*)([^;]+?)(\s*!important;)/gm,
      (declaration, prefix, color, suffix) => {
        const value = color.trim();
        if (value.toLowerCase() === "transparent") return declaration;
        const hasAlpha = /^#(?:[0-9a-f]{4}|[0-9a-f]{8})$/i.test(value)
          || /^rgba\(/i.test(value) || /^var\(/i.test(value);
        return `${prefix}rgb(from ${value} r g b / var(--ds-user-surface-alpha, ${hasAlpha ? "alpha" : "0.70"}))${suffix}`;
      },
    ),
  );
  const adaptedCommunityCss = hasCommunityCss ? adaptCommunityCss(cssText.slice(communityOffset)) : "";
  if (hasCommunityCss) {
    cssText = baseCssText + adaptedCommunityCss;
  }
  // Cache structural :has() predicates as element markers. Chromium otherwise
  // re-evaluates these stylesheet conditions during every native hover update.
  const liveAppearancePredicates = new Set([
    ':has(> .w-90.rounded-xl > .h-toolbar)', ':has([role="tooltip"][id])',
    ':has([data-ds-part="composer"]:focus-within)',
  ]);
  const CSS_PREDICATES = [{"selector":":has([role=\"main\"])","attribute":"data-dream-has-0","branches":[{"selector":"[role=\"main\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-0]), :is(* [role=\"main\"]):not(*))"},{"selector":":has(main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"]))","attribute":"data-dream-has-1","branches":[{"selector":"main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"])","relation":"descendant"}],"replacement":":is(:where([data-dream-has-1]), :is(* main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"])):not(*))"},{"selector":":has(main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"]):not([data-app-shell-active-page=\"false\"], [data-app-shell-active-page=\"false\"] *) [role=\"main\"])","attribute":"data-dream-has-2","branches":[{"selector":"main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"]):not([data-app-shell-active-page=\"false\"], [data-app-shell-active-page=\"false\"] *) [role=\"main\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-2]), :is(* main:is(.main-surface, [data-app-shell-main-surface], [class*=\"_MainContentSurface_\"]):not([data-app-shell-active-page=\"false\"], [data-app-shell-active-page=\"false\"] *) [role=\"main\"]):not(*))"},{"selector":":has([data-testid=\"home-icon\"])","attribute":"data-dream-has-3","branches":[{"selector":"[data-testid=\"home-icon\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-3]), :is(* [data-testid=\"home-icon\"]):not(*))"},{"selector":":has(> .home-banners)","attribute":"data-dream-has-4","branches":[{"selector":".home-banners","relation":"child"}],"replacement":":is(:where([data-dream-has-4]), :is(* > .home-banners):not(*))"},{"selector":":has([data-ds-part=\"main\"])","attribute":"data-dream-has-5","branches":[{"selector":"[data-ds-part=\"main\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-5]), :is(* [data-ds-part=\"main\"]):not(*))"},{"selector":":has([data-ds-part=\"main\"], [data-ds-part=\"home\"])","attribute":"data-dream-has-6","branches":[{"selector":"[data-ds-part=\"main\"]","relation":"descendant"},{"selector":"[data-ds-part=\"home\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-6]), :is(* [data-ds-part=\"main\"], * [data-ds-part=\"home\"]):not(*))"},{"selector":":has(:is([class*=\"_homeUtilityBar_\"], [class*=\"_ComposerHomeUtilityBar_\"]))","attribute":"data-dream-has-7","branches":[{"selector":":is([class*=\"_homeUtilityBar_\"], [class*=\"_ComposerHomeUtilityBar_\"])","relation":"descendant"}],"replacement":":is(:where([data-dream-has-7]), :is(* :is([class*=\"_homeUtilityBar_\"], [class*=\"_ComposerHomeUtilityBar_\"])):not(*))"},{"selector":":has(input[type=\"text\"])","attribute":"data-dream-has-8","branches":[{"selector":"input[type=\"text\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-8]), :is(* input[type=\"text\"]):not(*))"},{"selector":":has(> input[type=\"text\"])","attribute":"data-dream-has-9","branches":[{"selector":"input[type=\"text\"]","relation":"child"}],"replacement":":is(:where([data-dream-has-9]), :is(* > input[type=\"text\"]):not(*))"},{"selector":":has([data-codex-composer-root])","attribute":"data-dream-has-10","branches":[{"selector":"[data-codex-composer-root]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-10]), :is(* [data-codex-composer-root]):not(*))"},{"selector":":has(*)","attribute":"data-dream-has-11","branches":[{"selector":"*","relation":"descendant"}],"replacement":":is(:where([data-dream-has-11]), :is(* *):not(*))"},{"selector":":has(> .horizontal-scroll-fade-mask .group\\/project-selector)","attribute":"data-dream-has-12","branches":[{"selector":".horizontal-scroll-fade-mask .group\\/project-selector","relation":"child"}],"replacement":":is(:where([data-dream-has-12]), :is(* > .horizontal-scroll-fade-mask .group\\/project-selector):not(*))"},{"selector":":has(> [data-mention-list-scroll-area])","attribute":"data-dream-has-13","branches":[{"selector":"[data-mention-list-scroll-area]","relation":"child"}],"replacement":":is(:where([data-dream-has-13]), :is(* > [data-mention-list-scroll-area]):not(*))"},{"selector":":has(> [data-anchor-positioning])","attribute":"data-dream-has-14","branches":[{"selector":"[data-anchor-positioning]","relation":"child"}],"replacement":":is(:where([data-dream-has-14]), :is(* > [data-anchor-positioning]):not(*))"},{"selector":":has(~ [role=\"dialog\"] [data-testid=\"image-preview-dismiss-area\"] table)","attribute":"data-dream-has-15","branches":[{"selector":"[role=\"dialog\"] [data-testid=\"image-preview-dismiss-area\"] table","relation":"sibling"}],"replacement":":is(:where([data-dream-has-15]), :is(* ~ [role=\"dialog\"] [data-testid=\"image-preview-dismiss-area\"] table):not(*))"},{"selector":":has([data-testid=\"image-preview-dismiss-area\"] table)","attribute":"data-dream-has-16","branches":[{"selector":"[data-testid=\"image-preview-dismiss-area\"] table","relation":"descendant"}],"replacement":":is(:where([data-dream-has-16]), :is(* [data-testid=\"image-preview-dismiss-area\"] table):not(*))"},{"selector":":has(table)","attribute":"data-dream-has-17","branches":[{"selector":"table","relation":"descendant"}],"replacement":":is(:where([data-dream-has-17]), :is(* table):not(*))"},{"selector":":has(> .workspace > main.thread-pane)","attribute":"data-dream-has-18","branches":[{"selector":".workspace > main.thread-pane","relation":"child"}],"replacement":":is(:where([data-dream-has-18]), :is(* > .workspace > main.thread-pane):not(*))"},{"selector":":has(.message-bubble)","attribute":"data-dream-has-19","branches":[{"selector":".message-bubble","relation":"descendant"}],"replacement":":is(:where([data-dream-has-19]), :is(* .message-bubble):not(*))"},{"selector":":has(> .w-90.rounded-xl > .h-toolbar)","attribute":"data-dream-has-20","branches":[{"selector":".w-90.rounded-xl > .h-toolbar","relation":"child"}],"replacement":":is(:where([data-dream-has-20]), :is(* > .w-90.rounded-xl > .h-toolbar):not(*))"},{"selector":":has([role=\"tooltip\"][id])","attribute":"data-dream-has-21","branches":[{"selector":"[role=\"tooltip\"][id]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-21]), :is(* [role=\"tooltip\"][id]):not(*))"},{"selector":":has([data-ds-part=\"home\"])","attribute":"data-dream-has-22","branches":[{"selector":"[data-ds-part=\"home\"]","relation":"descendant"}],"replacement":":is(:where([data-dream-has-22]), :is(* [data-ds-part=\"home\"]):not(*))"}]
    .filter((item) => cssText.includes(item.selector) && !liveAppearancePredicates.has(item.selector));
  const applyPredicateOptimizations = (source) => {
    let optimized = source;
    for (const { selector, replacement } of CSS_PREDICATES) {
      optimized = optimized.replaceAll(selector, replacement);
    }
    return optimized;
  };
  const optimizedBaseCssText = applyPredicateOptimizations(baseCssText);
  const initialCommunityCssText = adaptedCommunityCss ? applyPredicateOptimizations(adaptedCommunityCss) : "";
  let currentCommunityCssText = initialCommunityCssText;
  // Omit inactive [data-dream-appearance] blocks from the active stylesheet so
  // Blink does not register idle :focus-within/:hover or appearance rule-set
  // invalidation work when the user has not enabled those overrides (#527).
  const APPEARANCE_START = "/* DREAM_SKIN_APPEARANCE_START */";
  const APPEARANCE_END = "/* DREAM_SKIN_APPEARANCE_END */";
  const INTERACTIVE_APPEARANCE_START = "/* DREAM_SKIN_APPEARANCE_INTERACTIVE_START */";
  const INTERACTIVE_APPEARANCE_END = "/* DREAM_SKIN_APPEARANCE_INTERACTIVE_END */";
  const INTERACTIVE_APPEARANCE_FLAGS = new Set([
    "messageFocused", "composerFocused", "message-clear", "message-focused-clear",
  ]);
  const stripMarkedBlocks = (source, startMarker, endMarker) => {
    let cursor = 0;
    let out = "";
    while (cursor < source.length) {
      const start = source.indexOf(startMarker, cursor);
      if (start === -1) return cursor === 0 ? source : out + source.slice(cursor);
      const end = source.indexOf(endMarker, start + startMarker.length);
      if (end === -1) return source;
      out += source.slice(cursor, start);
      cursor = end + endMarker.length;
    }
    return out;
  };
  const projectBaseCss = (mode) => {
    if (mode === "none") return stripMarkedBlocks(optimizedBaseCssText, APPEARANCE_START, APPEARANCE_END);
    if (mode === "static") {
      return stripMarkedBlocks(optimizedBaseCssText, INTERACTIVE_APPEARANCE_START, INTERACTIVE_APPEARANCE_END);
    }
    return optimizedBaseCssText;
  };
  let activeAppearanceMode = null;
  let composerFocusedEnabled = false;
  cssText = "";
  const ART = THEME.art && typeof THEME.art === "object" ? THEME.art : {};
  const ART_METADATA = THEME.artMetadata && typeof THEME.artMetadata === "object"
    ? THEME.artMetadata : null;
  const ANALYSIS_CACHE_KEY = "__CODEX_DREAM_SKIN_ANALYSIS_CACHE__";
  const THEME_VARIABLES = [
    "--ds-sidebar-alpha", "--ds-message-alpha", "--ds-message-focused-alpha",
    "--ds-composer-alpha", "--ds-composer-focused-alpha", "--ds-base-text", "--ds-base-muted",
    "--ds-wallpaper-overlay", "--ds-caret-color", "--ds-composer-override-color",
    "--ds-menu-override-color", "--ds-composer-override-blur", "--ds-menu-override-blur",
    "--ds-menu-override-alpha",
    "--ds-upload-panel-alpha", "--ds-upload-bg-alpha", "--ds-upload-panel-alt-alpha",
    "--ds-user-surface-alpha", "--ds-art-bg-alpha", "--ds-art-panel-alpha",
    "--ds-bg", "--ds-panel", "--ds-panel-2", "--ds-green", "--ds-lime", "--ds-on-accent",
    "--ds-cyan", "--ds-purple", "--ds-text", "--ds-muted", "--ds-line",
    "--ds-bg-rgb", "--ds-panel-rgb", "--ds-panel-2-rgb", "--ds-accent-rgb",
    "--ds-accent-alt-rgb", "--ds-secondary-rgb", "--ds-highlight-rgb",
    "--ds-text-rgb", "--ds-muted-rgb", "--ds-line-rgb",
    "--dream-art-focus-x", "--dream-art-focus-y", "--dream-art-position",
    "--dream-skin-focus-x", "--dream-skin-focus-y", "--dream-skin-art-position",
    "--dream-skin-name", "--dream-skin-tagline", "--dream-skin-project-prefix",
    "--dream-skin-project-label", "--dream-skin-brand-subtitle", "--dream-skin-status",
    "--dream-skin-quote", "--dream-skin-art",
    "--ds-theme-color-background", "--ds-theme-color-panel",
    "--ds-theme-color-panel-alt", "--ds-theme-color-accent",
    "--ds-theme-color-accent-alt", "--ds-theme-color-secondary",
    "--ds-theme-color-highlight", "--ds-theme-color-text",
    "--ds-theme-color-muted", "--ds-theme-color-line",
    "--ds-theme-font-family", "--ds-theme-font-scale",
    "--ds-theme-surface-radius", "--ds-theme-surface-opacity",
    "--ds-theme-surface-blur", "--ds-theme-surface-border-alpha",
    "--ds-theme-surface-shadow", "--ds-theme-image-focus-x",
    "--ds-theme-image-focus-y", "--ds-theme-image-zoom", "--ds-art-size",
    "--ds-theme-image-dim", "--ds-theme-image-task-intensity",
    "--ds-theme-density-scale", "--ds-theme-motion-level",
  ];
  const appearancePresets = __DREAM_SKIN_APPEARANCE_PRESETS_JSON__;
  const legacyPreset = THEME.userAppearancePresetEditable !== true
    && typeof THEME.userAppearancePreset === "string"
    && Object.hasOwn(appearancePresets, THEME.userAppearancePreset)
    ? appearancePresets[THEME.userAppearancePreset] : null;
  let appearanceEntry = {
    transparency: legacyPreset?.transparency ?? THEME.userTransparency,
    surfaceTransparency: legacyPreset?.surfaceTransparency ?? THEME.userSurfaceTransparency ?? {},
    transparencyEnabled: Boolean(legacyPreset) || THEME.transparencyEnabled !== false,
    followTheme: !legacyPreset && THEME.followTheme === true,
    appearanceOverrides: legacyPreset?.appearanceOverrides ?? THEME.userAppearanceOverrides ?? {},
  };
  let appearanceOverrides = appearanceEntry.appearanceOverrides;
  let activeAppearanceEditor = null;
  const overrideColor = (value) => typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value) ? value : null;
  const overrideNumber = (value, maximum = 100, minimum = 0) => typeof value === "number"
    && Number.isFinite(value) && value >= minimum && value <= maximum ? value : null;
  const selectorByKey = new Map(SELECTOR_CONTRACT.selectors.map((entry) => [entry.key, entry]));
  const stableTestidSelector = (testid) => SELECTOR_CONTRACT.stableTestids?.includes(testid)
    ? `[data-testid="${testid}"]` : null;
  const installToken = {};
  const existingAnalysisCache = window[ANALYSIS_CACHE_KEY];
  const analysisCache = existingAnalysisCache && typeof existingAnalysisCache.get === "function" &&
    typeof existingAnalysisCache.set === "function" ? existingAnalysisCache : new Map();
  window[ANALYSIS_CACHE_KEY] = analysisCache;
  let artAnalysis = typeof THEME.artKey === "string" ? analysisCache.get(THEME.artKey) ?? null : null;
  let analysisTimer = null;
  let rootObserver = null;
  let partObserver = null;
  let bodyReadyHandler = null;
  let styleMode = null;
  let styleNode = null;
  let styleSheet = null;
  const now = () => typeof performance === "object" && typeof performance.now === "function"
    ? performance.now() : Date.now();
  const metrics = {
    ensureCalls: 0,
    rootPasses: 0,
    routePasses: 0,
    layoutReads: 0,
    attributeWrites: 0,
    styleWrites: 0,
    styleRepairs: 0,
    partPasses: 0,
    partWrites: 0,
    predicatePasses: 0,
    predicateWrites: 0,
    predicateMs: 0,
    navigationEvents: 0,
    safetyPasses: 0,
    analysisRuns: 0,
    analysisCacheHits: artAnalysis ? 1 : 0,
    firstEnsureMs: null,
    analysisMs: null,
  };

  const previous = window[STATE_KEY];
  if (typeof previous?.cleanup === "function") previous.cleanup();
  window[DISABLED_KEY] = false;

  const existingStyleRegistry = window[STYLE_REGISTRY_KEY];
  const styleRegistry = existingStyleRegistry instanceof Set ? existingStyleRegistry : new Set();
  window[STYLE_REGISTRY_KEY] = styleRegistry;
  const artUrl = (() => {
    const comma = artDataUrl.indexOf(",");
    const mime = /^data:([^;,]+)/.exec(artDataUrl)?.[1] || "image/png";
    const binary = atob(artDataUrl.slice(comma + 1));
    const bytes = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index += 1) bytes[index] = binary.charCodeAt(index);
    return URL.createObjectURL(new Blob([bytes], { type: mime }));
  })();

  const cssString = (value) => JSON.stringify(String(value ?? ""));

  const setStyleProperty = (root, name, value) => {
    if (root.style.getPropertyValue(name) !== value) {
      root.style.setProperty(name, value);
      metrics.styleWrites += 1;
    }
  };

  const setAttribute = (root, name, value) => {
    const normalized = String(value);
    if (root.getAttribute(name) !== normalized) {
      root.setAttribute(name, normalized);
      metrics.attributeWrites += 1;
    }
  };

  const parseRgb = (value) => {
    if (!value || value === "transparent") return null;
    const hex = String(value).trim().match(/^#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$/i);
    if (hex) {
      const digits = hex[1];
      const rgbHex = digits.length <= 4
        ? digits.slice(0, 3).split("").map((digit) => `${digit}${digit}`).join("")
        : digits.slice(0, 6);
      const alphaHex = digits.length === 4
        ? `${digits[3]}${digits[3]}`
        : digits.length === 8 ? digits.slice(6, 8) : "ff";
      const number = Number.parseInt(rgbHex, 16);
      return {
        r: number >> 16,
        g: (number >> 8) & 255,
        b: number & 255,
        alpha: Number.parseInt(alphaHex, 16) / 255,
      };
    }
    const m = String(value).trim().match(
      /^rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)$/i,
    );
    if (!m) return null;
    return {
      r: Number(m[1]),
      g: Number(m[2]),
      b: Number(m[3]),
      alpha: m[4] === undefined ? 1 : Math.min(1, Math.max(0, Number(m[4]))),
    };
  };

  const clamp = (value, min, max) => Math.min(max, Math.max(min, value));

  const rgbString = (value) => {
    const rgb = parseRgb(value);
    return rgb ? [rgb.r, rgb.g, rgb.b]
      .map((channel) => Math.round(clamp(channel, 0, 255)))
      .join(" ") : null;
  };

  const rgbToHex = ({ r, g, b }) => `#${[r, g, b]
    .map((value) => clamp(Math.round(value), 0, 255).toString(16).padStart(2, "0"))
    .join("")}`;

  const relativeLuminance = ({ r, g, b }) => {
    const channels = [r, g, b].map((value) => {
      const normalized = clamp(value, 0, 255) / 255;
      return normalized <= 0.04045
        ? normalized / 12.92
        : ((normalized + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
  };

  const compositeColor = (value, background, alphaOverride = null) => {
    const foreground = parseRgb(value);
    if (!foreground) return background;
    const alpha = clamp(alphaOverride ?? foreground.alpha ?? 1, 0, 1);
    return {
      r: clamp(foreground.r, 0, 255) * alpha + background.r * (1 - alpha),
      g: clamp(foreground.g, 0, 255) * alpha + background.g * (1 - alpha),
      b: clamp(foreground.b, 0, 255) * alpha + background.b * (1 - alpha),
    };
  };

  const readableAccentInk = (accent, panel, panelAlpha = 0.94) => {
    // Match the composer background alpha and compare both possible backdrop
    // extremes so artwork cannot flip the decision.
    const luminances = [0, 255].map((backdrop) => {
      const surface = compositeColor(
        panel,
        { r: backdrop, g: backdrop, b: backdrop },
        panelAlpha,
      );
      return relativeLuminance(compositeColor(accent, surface));
    });
    const whiteContrast = Math.min(...luminances.map((value) => 1.05 / (value + 0.05)));
    const blackContrast = Math.min(...luminances.map((value) => (value + 0.05) / 0.05));
    return whiteContrast >= blackContrast ? "rgb(255 255 255)" : "rgb(0 0 0)";
  };

  const rgbToHsl = ({ r, g, b }) => {
    const values = [r, g, b].map((value) => value / 255);
    const max = Math.max(...values);
    const min = Math.min(...values);
    const lightness = (max + min) / 2;
    if (max === min) return { h: 0, s: 0, l: lightness };
    const delta = max - min;
    const saturation = lightness > 0.5 ? delta / (2 - max - min) : delta / (max + min);
    let hue;
    if (max === values[0]) hue = (values[1] - values[2]) / delta + (values[1] < values[2] ? 6 : 0);
    else if (max === values[1]) hue = (values[2] - values[0]) / delta + 2;
    else hue = (values[0] - values[1]) / delta + 4;
    return { h: hue * 60, s: saturation, l: lightness };
  };

  const hslToRgb = ({ h, s, l }) => {
    const hue = ((h % 360) + 360) % 360 / 360;
    if (s === 0) {
      const neutral = Math.round(l * 255);
      return { r: neutral, g: neutral, b: neutral };
    }
    const q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    const p = 2 * l - q;
    const channel = (offset) => {
      let t = hue + offset;
      if (t < 0) t += 1;
      if (t > 1) t -= 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    };
    return { r: channel(1 / 3) * 255, g: channel(0) * 255, b: channel(-1 / 3) * 255 };
  };

  const detectShellAppearance = () => {
    const root = document.documentElement;
    const nativeTheme = root?.getAttribute("data-theme");
    if (nativeTheme === "dark" || nativeTheme === "light") return nativeTheme;
    if (root?.classList?.contains("electron-dark")) return "dark";
    if (root?.classList?.contains("electron-light")) return "light";
    try { return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"; } catch {}
    return "light";
  };

  const makeAdaptivePalette = (sample, shell) => {
    const source = sample || { r: 108, g: 126, b: 136 };
    const hsl = rgbToHsl(source);
    const hue = hsl.s < 0.12 ? 214 : hsl.h;
    const saturation = clamp(hsl.s, 0.38, 0.72);
    const accent = hslToRgb({ h: hue, s: saturation, l: shell === "light" ? 0.42 : 0.66 });
    const accentAlt = hslToRgb({ h: hue + 12, s: saturation * 0.82, l: shell === "light" ? 0.52 : 0.73 });
    const secondary = hslToRgb({ h: hue - 24, s: saturation * 0.64, l: shell === "light" ? 0.56 : 0.62 });
    const highlight = hslToRgb({ h: hue + 24, s: saturation * 0.76, l: shell === "light" ? 0.36 : 0.58 });
    const neutral = (lightness, chroma = 0.08) => rgbToHex(hslToRgb({ h: hue, s: chroma, l: lightness }));
    return shell === "light" ? {
      background: neutral(0.965, 0.07),
      panel: neutral(0.987, 0.035),
      panelAlt: neutral(0.945, 0.09),
      accent: rgbToHex(accent),
      accentAlt: rgbToHex(accentAlt),
      secondary: rgbToHex(secondary),
      highlight: rgbToHex(highlight),
      text: neutral(0.13, 0.10),
      muted: neutral(0.42, 0.08),
      line: `rgba(${Math.round(accent.r)}, ${Math.round(accent.g)}, ${Math.round(accent.b)}, .24)`,
    } : {
      background: neutral(0.055, 0.045),
      panel: neutral(0.085, 0.04),
      panelAlt: neutral(0.125, 0.05),
      accent: rgbToHex(accent),
      accentAlt: rgbToHex(accentAlt),
      secondary: rgbToHex(secondary),
      highlight: rgbToHex(highlight),
      text: neutral(0.93, 0.025),
      muted: neutral(0.69, 0.03),
      line: `rgba(${Math.round(accent.r)}, ${Math.round(accent.g)}, ${Math.round(accent.b)}, .28)`,
    };
  };

  const resolvedShell = () => {
    if (appearanceOverrides.shell === "light" || appearanceOverrides.shell === "dark") return appearanceOverrides.shell;
    if (appearanceOverrides.shell === "auto") return detectShellAppearance();
    if (THEME.appearance === "light" || THEME.appearance === "dark") return THEME.appearance;
    // Image luminance may tune accents and scrims, but auto appearance follows
    // Codex/ChatGPT (or the OS fallback) so a bright wallpaper cannot flip a
    // native dark session back to a light shell after analysis.
    return detectShellAppearance();
  };

  const applyTheme = (root, shell) => {
    const declaredColors = THEME.colors && typeof THEME.colors === "object" ? THEME.colors : {};
    const legacyPalette = THEME.palette && typeof THEME.palette === "object" ? THEME.palette : {};
    // macOS themes use the full `colors` contract; older Windows themes used
    // `palette.accent`. Accept both while keeping one renderer source.
    const colors = Object.keys(declaredColors).length ? declaredColors : legacyPalette;
    const hasExplicitKeyList = Array.isArray(THEME.explicitColorKeys);
    const explicit = new Set(hasExplicitKeyList ? THEME.explicitColorKeys : []);
    if (!hasExplicitKeyList && (THEME.colorMode === "explicit" || !Object.hasOwn(THEME, "colorMode"))) {
      for (const key of Object.keys(declaredColors)) explicit.add(key);
    }
    if (typeof legacyPalette.accent === "string") explicit.add("accent");
    const explicitAlpha = (name) => {
      const value = declaredColors[name];
      if (!explicit.has(name) || typeof value !== "string") return null;
      const source = value.trim();
      const supplied = /^#(?:[0-9a-f]{4}|[0-9a-f]{8})$/i.test(source)
        || /^rgba?\(\s*[\d.]+\s*,\s*[\d.]+\s*,\s*[\d.]+\s*,\s*[\d.]+\s*\)$/i.test(source);
      return supplied ? parseRgb(source)?.alpha ?? null : null;
    };
    // Preferences are supplied by the local injector, never by the theme ZIP.
    // Transparency is the visible wallpaper percentage (30 => alpha .70).
    const transparencyEnabled = appearanceEntry.transparencyEnabled !== false;
    const followTheme = appearanceEntry.followTheme === true;
    const configuredGeneral = appearanceEntry.transparency;
    const general = overrideNumber(configuredGeneral);
    const userAlpha = !transparencyEnabled ? 1 : followTheme || general === null ? null : (100 - general) / 100;
    const panelAlpha = userAlpha ?? explicitAlpha("panel") ?? 0.70;
    const backgroundAlpha = userAlpha ?? explicitAlpha("background") ?? panelAlpha;
    const panelAltAlpha = userAlpha ?? explicitAlpha("panelAlt") ?? panelAlpha;
    const surfaces = appearanceEntry.surfaceTransparency ?? {};
    const surfaceAlphas = {};
    const enabled = [];
    for (const key of ["sidebar", "message", "composer", "messageFocused", "composerFocused"]) {
      const ordinary = key.replace("Focused", "");
      const isFocusedKey = ordinary !== key;
      const configured = followTheme ? null : overrideNumber(surfaces[key]) ?? overrideNumber(surfaces[ordinary]);
      const alpha = !transparencyEnabled ? 1 : configured === null ? null : (100 - configured) / 100;
      surfaceAlphas[key] = alpha;
      const focusedDiffers = !isFocusedKey || surfaceAlphas[ordinary] === null || alpha !== surfaceAlphas[ordinary];
      if (key === "message" && alpha === 0) enabled.push("message-clear");
      if (key === "messageFocused" && alpha === 0 && focusedDiffers) enabled.push("message-focused-clear");
      const variable = `--ds-${key.replace("Focused", "-focused")}-alpha`;
      if (alpha !== null) {
        setStyleProperty(root, variable, String(alpha));
        if (focusedDiffers) enabled.push(key);
      } else root.style.removeProperty(variable);
    }
    for (const surface of ["composer", "menu"]) {
      const color = overrideColor(appearanceOverrides[`${surface}Color`]);
      const blur = overrideNumber(appearanceOverrides[`${surface}Blur`], 60);
      if (color) {
        enabled.push(`${surface}-color`);
        setStyleProperty(root, `--ds-${surface}-override-color`, rgbString(color));
      } else root.style.removeProperty(`--ds-${surface}-override-color`);
      if (blur !== null) {
        enabled.push(`${surface}-blur`);
        if (surface === "composer" && blur > 0) enabled.push("composer-frost");
        setStyleProperty(root, `--ds-${surface}-override-blur`, blur === 0 ? "none" : `blur(${blur}px)`);
      } else root.style.removeProperty(`--ds-${surface}-override-blur`);
    }
    const menuTransparency = overrideNumber(appearanceOverrides.menuTransparency);
    if (menuTransparency !== null || !transparencyEnabled) {
      enabled.push("menu-alpha");
      setStyleProperty(root, "--ds-menu-override-alpha", String(!transparencyEnabled ? 1 : (100 - menuTransparency) / 100));
    } else root.style.removeProperty("--ds-menu-override-alpha");
    const overlay = overrideColor(appearanceOverrides.overlayColor);
    const overlayOpacity = overrideNumber(appearanceOverrides.overlayOpacity);
    if (overlay || overlayOpacity !== null) {
      enabled.push("wallpaper");
      setStyleProperty(root, "--ds-wallpaper-overlay", `rgb(${rgbString(overlay ?? "#000000")} / ${(overlayOpacity ?? 35) / 100})`);
    } else root.style.removeProperty("--ds-wallpaper-overlay");
    const caret = overrideColor(appearanceOverrides.caretColor);
    if (caret) {
      enabled.push("caret");
      setStyleProperty(root, "--ds-caret-color", caret);
    } else root.style.removeProperty("--ds-caret-color");
    if (overrideColor(appearanceOverrides.textColor)) enabled.push("text");
    if (overrideColor(appearanceOverrides.mutedColor)) enabled.push("muted");
    const borderOpacity = overrideNumber(appearanceOverrides.borderOpacity);
    if (borderOpacity !== null) enabled.push("border");
    if (enabled.length) setAttribute(root, "data-dream-appearance", enabled.join(" "));
    else root.removeAttribute("data-dream-appearance");
    const nextAppearanceMode = !enabled.length ? "none"
      : enabled.some((flag) => INTERACTIVE_APPEARANCE_FLAGS.has(flag)) ? "interactive" : "static";
    if (nextAppearanceMode !== activeAppearanceMode) {
      activeAppearanceMode = nextAppearanceMode;
      applyProjectedStyle();
    }
    composerFocusedEnabled = enabled.includes("composerFocused");
    syncComposerFocus(document.activeElement);
    if (userAlpha !== null) setStyleProperty(root, "--ds-user-surface-alpha", String(userAlpha));
    else root.style.removeProperty("--ds-user-surface-alpha");
    // Preserve authored spatial scrims when no opacity was explicitly requested.
    // Public surfaces still use the default 30% transparency above.
    const artPanelAlpha = userAlpha ?? explicitAlpha("panel");
    const artBackgroundAlpha = userAlpha ?? explicitAlpha("background") ?? artPanelAlpha;
    const uploadAlphas = {
      "--ds-art-panel-alpha": artPanelAlpha,
      "--ds-art-bg-alpha": artBackgroundAlpha,
      "--ds-upload-panel-alpha": panelAlpha,
      "--ds-upload-bg-alpha": backgroundAlpha,
      "--ds-upload-panel-alt-alpha": panelAltAlpha,
    };
    for (const [name, alpha] of Object.entries(uploadAlphas)) {
      if (alpha !== null) setStyleProperty(root, name, String(alpha));
      else root.style.removeProperty(name);
    }
    if (Object.values(uploadAlphas).some((alpha) => alpha !== null)) {
      setAttribute(root, "data-dream-upload-alpha", "true");
    } else root.removeAttribute("data-dream-upload-alpha");

    const adaptive = makeAdaptivePalette(artAnalysis?.accentRgb, shell);
    const legacyLight = (THEME.appearance === undefined || THEME.appearance === "auto")
      && THEME.colorMode !== "explicit" && shell === "light";
    const structural = new Set(["background", "panel", "panelAlt", "text", "muted"]);
    const pick = (name) => {
      const allowExplicit = explicit.has(name) && !(legacyLight && structural.has(name));
      return allowExplicit && typeof colors[name] === "string" ? colors[name] : adaptive[name];
    };
    const accentOverride = overrideColor(appearanceOverrides.accentColor);
    const accent = accentOverride ?? pick("accent");
    const accentAlt = accentOverride ?? (explicit.has("accentAlt") ? pick("accentAlt") : (explicit.has("accent") ? accent : adaptive.accentAlt));
    const themeLine = explicit.has("line") && typeof colors.line === "string" ? colors.line : adaptive.line;
    const variables = {
      "--ds-bg": pick("background"),
      "--ds-panel": pick("panel"),
      "--ds-panel-2": pick("panelAlt"),
      "--ds-green": accent,
      "--ds-lime": accentAlt,
      "--ds-cyan": pick("secondary"),
      "--ds-purple": pick("highlight"),
      "--ds-text": overrideColor(appearanceOverrides.textColor) ?? pick("text"),
      "--ds-muted": overrideColor(appearanceOverrides.mutedColor) ?? pick("muted"),
      "--ds-line": borderOpacity === null ? themeLine : `rgb(${rgbString(themeLine)} / ${borderOpacity / 100})`,
    };

    for (const [name, value] of Object.entries(variables)) {
      if (typeof value === "string" && value) setStyleProperty(root, name, value);
    }
    if (overrideColor(appearanceOverrides.textColor)) setStyleProperty(root, "--ds-base-text", pick("text"));
    else root.style.removeProperty("--ds-base-text");
    if (overrideColor(appearanceOverrides.mutedColor)) setStyleProperty(root, "--ds-base-muted", pick("muted"));
    else root.style.removeProperty("--ds-base-muted");
    if (accentOverride || explicit.has("accent")) {
      const accentInk = readableAccentInk(
        accent,
        overrideColor(appearanceOverrides.composerColor) ?? variables["--ds-panel"],
        surfaceAlphas.composer ?? panelAlpha,
      );
      if (accentInk) setStyleProperty(root, "--ds-on-accent", accentInk);
      else root.style.removeProperty("--ds-on-accent");
    } else root.style.removeProperty("--ds-on-accent");
    const publicColors = {
      "--ds-theme-color-background": `rgb(${rgbString(variables["--ds-bg"])} / ${backgroundAlpha})`,
      "--ds-theme-color-panel": `rgb(${rgbString(variables["--ds-panel"])} / ${panelAlpha})`,
      "--ds-theme-color-panel-alt": `rgb(${rgbString(variables["--ds-panel-2"])} / ${panelAltAlpha})`,
      "--ds-theme-color-accent": variables["--ds-green"],
      "--ds-theme-color-accent-alt": variables["--ds-lime"],
      "--ds-theme-color-secondary": variables["--ds-cyan"],
      "--ds-theme-color-highlight": variables["--ds-purple"],
      "--ds-theme-color-text": variables["--ds-text"],
      "--ds-theme-color-muted": variables["--ds-muted"],
      "--ds-theme-color-line": variables["--ds-line"],
    };
    for (const [name, value] of Object.entries(publicColors)) {
      if (typeof value === "string" && value) setStyleProperty(root, name, value);
    }
    setStyleProperty(root, "--ds-theme-surface-radius", "12px");
    setStyleProperty(root, "--ds-theme-surface-opacity", "1");
    setStyleProperty(root, "--ds-theme-surface-blur", "0px");
    setStyleProperty(root, "--ds-theme-font-family", "system");
    setStyleProperty(root, "--ds-theme-font-scale", "1");
    setStyleProperty(root, "--ds-theme-surface-border-alpha", String(borderOpacity === null ? 0.14 : borderOpacity / 100));
    setStyleProperty(root, "--ds-theme-surface-shadow", "soft");
    const imageZoom = (overrideNumber(appearanceOverrides.imageZoom, 200, 100) ??
      (overrideNumber(ART.zoom, 2, 1) ?? 1) * 100) / 100;
    setStyleProperty(root, "--ds-theme-image-zoom", String(imageZoom));
    // Scale the viewport-cover artwork only; gradients and native surfaces retain their size.
    const artProfile = artAnalysis || ART_METADATA;
    const imageRatio = artProfile?.width / artProfile?.height;
    if (imageZoom !== 1 && Number.isFinite(imageRatio) && imageRatio > 0) {
      const zoomPercent = imageZoom * 100;
      setStyleProperty(root, "--ds-art-size", `max(${zoomPercent}vw, ${zoomPercent * imageRatio}vh) max(${zoomPercent / imageRatio}vw, ${zoomPercent}vh)`);
    } else root.style.removeProperty("--ds-art-size");
    setStyleProperty(root, "--ds-theme-image-dim", "0");
    setStyleProperty(root, "--ds-theme-image-task-intensity", "0.35");
    setStyleProperty(root, "--ds-theme-density-scale", "standard");
    setStyleProperty(root, "--ds-theme-motion-level", "standard");
    const rgbVariables = {
      "--ds-bg-rgb": variables["--ds-bg"],
      "--ds-panel-rgb": variables["--ds-panel"],
      "--ds-panel-2-rgb": variables["--ds-panel-2"],
      "--ds-accent-rgb": variables["--ds-green"],
      "--ds-accent-alt-rgb": variables["--ds-lime"],
      "--ds-secondary-rgb": variables["--ds-cyan"],
      "--ds-highlight-rgb": variables["--ds-purple"],
      "--ds-text-rgb": variables["--ds-text"],
      "--ds-muted-rgb": variables["--ds-muted"],
      "--ds-line-rgb": variables["--ds-line"],
    };
    for (const [name, value] of Object.entries(rgbVariables)) {
      const rgb = rgbString(value);
      if (rgb) setStyleProperty(root, name, rgb);
      else root.style.removeProperty(name);
    }
    setStyleProperty(root, "--dream-skin-name", cssString(THEME.name || "Codex Dream Skin"));
    setStyleProperty(root, "--dream-skin-tagline", cssString(THEME.tagline || "Make something wonderful."));
    setStyleProperty(root, "--dream-skin-quote", cssString(THEME.quote || "MAKE SOMETHING WONDERFUL"));
    setStyleProperty(root, "--dream-skin-brand-subtitle", cssString(
      THEME.brandSubtitle || "CODEX DREAM SKIN",
    ));
    setStyleProperty(root, "--dream-skin-status", cssString(THEME.statusText || "DREAM SKIN ONLINE"));
    setStyleProperty(root, "--dream-skin-project-prefix", cssString(THEME.projectPrefix || "选择项目 · "));
    setStyleProperty(root, "--dream-skin-project-label", cssString(THEME.projectLabel || "◉  选择项目"));
  };

  const applyArtMetadata = (root) => {
    const profile = artAnalysis || ART_METADATA;
    const inferredSafe = profile?.safeArea || "center";
    const safeArea = ART.safeArea && ART.safeArea !== "auto" ? ART.safeArea : inferredSafe;
    const canonicalSafe = ["left", "right", "center", "none"].includes(safeArea)
      ? safeArea : "center";
    const focusX = overrideNumber(appearanceOverrides.imageFocusX) !== null ? appearanceOverrides.imageFocusX / 100
      : typeof ART.focusX === "number" ? ART.focusX
      : profile?.focusX ?? (safeArea === "left" ? 0.72 : safeArea === "right" ? 0.28 : 0.5);
    const focusY = overrideNumber(appearanceOverrides.imageFocusY) !== null ? appearanceOverrides.imageFocusY / 100
      : typeof ART.focusY === "number" ? ART.focusY : profile?.focusY ?? 0.5;
    const taskMode = ART.taskMode && ART.taskMode !== "auto"
      ? ART.taskMode : profile?.taskMode || "ambient";
    const wide = profile?.wide || profile?.aspect === "wide" || profile?.aspect === "ultrawide";
    const aspect = profile?.aspect || "unknown";
    const focusXValue = `${(clamp(focusX, 0, 1) * 100).toFixed(2)}%`;
    const focusYValue = `${(clamp(focusY, 0, 1) * 100).toFixed(2)}%`;

    setAttribute(root, "data-dream-art-wide", wide ? "true" : "false");
    setAttribute(root, "data-dream-art-safe", canonicalSafe);
    setAttribute(root, "data-dream-task-mode", taskMode);
    setAttribute(root, "data-dream-art-safe-area", safeArea);
    setAttribute(root, "data-dream-art-task-mode", taskMode);
    setAttribute(root, "data-dream-art-aspect", aspect);
    setAttribute(root, "data-dream-art-ready", artAnalysis ? "true" : "false");
    setStyleProperty(root, "--dream-art-focus-x", focusXValue);
    setStyleProperty(root, "--dream-art-focus-y", focusYValue);
    setStyleProperty(root, "--dream-art-position", `${focusXValue} ${focusYValue}`);
    setStyleProperty(root, "--dream-skin-focus-x", focusXValue);
    setStyleProperty(root, "--dream-skin-focus-y", focusYValue);
    setStyleProperty(root, "--dream-skin-art-position", `${focusXValue} ${focusYValue}`);
    setStyleProperty(root, "--ds-theme-image-focus-x", String(Number(focusX.toFixed(4))));
    setStyleProperty(root, "--ds-theme-image-focus-y", String(Number(focusY.toFixed(4))));
  };

  const analyzeArt = () => new Promise((resolve) => {
    const startedAt = now();
    metrics.analysisRuns += 1;
    if (typeof window.Image !== "function" || !document?.createElement) {
      metrics.analysisMs = Number((now() - startedAt).toFixed(3));
      resolve(null);
      return;
    }
    const image = new window.Image();
    let settled = false;
    const finish = (value) => {
      if (settled) return;
      settled = true;
      if (analysisTimer) clearTimeout(analysisTimer);
      analysisTimer = null;
      metrics.analysisMs = Number((now() - startedAt).toFixed(3));
      resolve(value);
    };
    analysisTimer = setTimeout(() => finish(null), 6000);
    image.onerror = () => finish(null);
    image.onload = () => {
      try {
        const ratio = image.naturalWidth / image.naturalHeight;
        if (!Number.isFinite(ratio) || ratio <= 0) throw new Error("Invalid image dimensions");
        const maxDimension = 96;
        const width = Math.max(16, Math.round(ratio >= 1 ? maxDimension : maxDimension * ratio));
        const height = Math.max(16, Math.round(ratio >= 1 ? maxDimension / ratio : maxDimension));
        const canvas = document.createElement("canvas");
        canvas.width = width;
        canvas.height = height;
        const context = canvas.getContext?.("2d", { willReadFrequently: true });
        if (!context) throw new Error("Canvas is unavailable");
        context.drawImage(image, 0, 0, width, height);
        const data = context.getImageData(0, 0, width, height).data;
        const samples = new Array(width * height);
        const bins = Array.from({ length: 24 }, () => ({ weight: 0, r: 0, g: 0, b: 0 }));
        let lightTotal = 0;
        let count = 0;

        for (let y = 0; y < height; y += 1) {
          for (let x = 0; x < width; x += 1) {
            const offset = (y * width + x) * 4;
            if (data[offset + 3] < 32) continue;
            const rgb = { r: data[offset], g: data[offset + 1], b: data[offset + 2] };
            const light = (0.2126 * rgb.r + 0.7152 * rgb.g + 0.0722 * rgb.b) / 255;
            const hsl = rgbToHsl(rgb);
            samples[y * width + x] = { light, saturation: hsl.s };
            lightTotal += light;
            count += 1;
            if (hsl.s >= 0.16 && hsl.l >= 0.16 && hsl.l <= 0.86) {
              const bin = bins[Math.min(23, Math.floor(hsl.h / 15))];
              const weight = hsl.s * (1 - Math.abs(hsl.l - 0.52) * 0.85);
              bin.weight += weight;
              bin.r += rgb.r * weight;
              bin.g += rgb.g * weight;
              bin.b += rgb.b * weight;
            }
          }
        }
        if (!count) throw new Error("Image has no visible pixels");
        const brightness = lightTotal / count;
        const information = (start, end) => {
          let total = 0;
          let totalSquared = 0;
          let edges = 0;
          let edgeCount = 0;
          let pixels = 0;
          for (let y = 0; y < height; y += 1) {
            for (let x = start; x < end; x += 1) {
              const sample = samples[y * width + x];
              if (!sample) continue;
              total += sample.light;
              totalSquared += sample.light * sample.light;
              pixels += 1;
              const previous = x > start ? samples[y * width + x - 1] : null;
              const above = y > 0 ? samples[(y - 1) * width + x] : null;
              if (previous) { edges += Math.abs(sample.light - previous.light); edgeCount += 1; }
              if (above) { edges += Math.abs(sample.light - above.light); edgeCount += 1; }
            }
          }
          const mean = pixels ? total / pixels : 0;
          const variance = pixels ? Math.max(0, totalSquared / pixels - mean * mean) : 1;
          return Math.sqrt(variance) * 0.58 + (edgeCount ? edges / edgeCount : 1) * 0.42;
        };
        const zoneWidth = Math.max(1, Math.floor(width * 0.38));
        const leftInformation = information(0, zoneWidth);
        const rightInformation = information(width - zoneWidth, width);
        let safeArea = "center";
        if (leftInformation < rightInformation * 0.86) safeArea = "left";
        else if (rightInformation < leftInformation * 0.86) safeArea = "right";

        let saliencyTotal = 0;
        let saliencyX = 0;
        let saliencyY = 0;
        for (let y = 0; y < height; y += 1) {
          for (let x = 0; x < width; x += 1) {
            const sample = samples[y * width + x];
            if (!sample) continue;
            const previous = x > 0 ? samples[y * width + x - 1] : null;
            const above = y > 0 ? samples[(y - 1) * width + x] : null;
            const edge = (previous ? Math.abs(sample.light - previous.light) : 0) +
              (above ? Math.abs(sample.light - above.light) : 0);
            const weight = 0.01 + Math.abs(sample.light - brightness) * 0.48 +
              sample.saturation * 0.34 + edge * 0.28;
            saliencyTotal += weight;
            saliencyX += (x + 0.5) / width * weight;
            saliencyY += (y + 0.5) / height * weight;
          }
        }
        let focusX = saliencyTotal ? saliencyX / saliencyTotal : 0.5;
        let focusY = saliencyTotal ? saliencyY / saliencyTotal : 0.5;
        if (safeArea === "left") focusX = Math.max(0.64, focusX);
        if (safeArea === "right") focusX = Math.min(0.36, focusX);
        focusX = clamp(focusX, 0.12, 0.88);
        focusY = clamp(focusY, 0.18, 0.82);

        const accentBin = bins.reduce((best, candidate) => candidate.weight > best.weight ? candidate : best, bins[0]);
        const accentRgb = accentBin.weight > 0 ? {
          r: accentBin.r / accentBin.weight,
          g: accentBin.g / accentBin.weight,
          b: accentBin.b / accentBin.weight,
        } : null;
        const aspect = ratio >= 2.25 ? "ultrawide" : ratio >= 1.45 ? "wide"
          : ratio >= 1.08 ? "landscape" : ratio >= 0.9 ? "square" : "portrait";
        finish({
          width: image.naturalWidth,
          height: image.naturalHeight,
          ratio,
          wide: ratio >= 1.75,
          aspect,
          brightness,
          shell: brightness >= 0.58 ? "light" : "dark",
          safeArea,
          focusX,
          focusY,
          taskMode: ratio >= 2.25 ? "banner" : "ambient",
          accentRgb,
        });
      } catch {
        finish(null);
      }
    };
    image.src = artUrl;
  });

  const installStyle = () => {
    try {
      if (!("adoptedStyleSheets" in document) || typeof CSSStyleSheet !== "function") {
        throw new Error("Constructable stylesheets are unavailable");
      }
      const sheet = new CSSStyleSheet();
      if (typeof sheet.replaceSync !== "function") throw new Error("replaceSync is unavailable");
      const retained = [...document.adoptedStyleSheets]
        .filter((candidate) => !styleRegistry.has(candidate));
      document.adoptedStyleSheets = [...retained, sheet];
      styleRegistry.clear();
      styleRegistry.add(sheet);
      document.getElementById(STYLE_ID)?.remove();
      styleSheet = sheet;
      styleMode = "adopted";
      return;
    } catch {
      styleSheet = null;
    }

    styleNode = document.getElementById(STYLE_ID) || document.createElement("style");
    styleNode.id = STYLE_ID;
    if (!styleNode.parentElement) (document.head || document.documentElement).appendChild(styleNode);
    styleMode = "style";
  };

  const syncComposerFocus = (focusTarget = document.activeElement) => {
    const root = document.documentElement;
    if (!root) return;
    const hasDocFocus = typeof document.hasFocus === "function" ? document.hasFocus() : true;
    const focused = composerFocusedEnabled
      && hasDocFocus
      && Boolean(focusTarget?.closest?.('[data-ds-part="composer"]'));
    if (focused) setAttribute(root, "data-dream-composer-focused", "true");
    else root.removeAttribute("data-dream-composer-focused");
  };
  const onDocumentFocusIn = (event) => {
    if (!composerFocusedEnabled) return;
    syncComposerFocus(event?.target || document.activeElement);
  };
  const onDocumentFocusOut = (event) => {
    if (!composerFocusedEnabled) return;
    syncComposerFocus(event?.relatedTarget || null);
  };
  const onWindowBlur = () => {
    if (!composerFocusedEnabled) return;
    document.documentElement?.removeAttribute("data-dream-composer-focused");
  };
  const onWindowFocus = () => {
    if (!composerFocusedEnabled) return;
    syncComposerFocus(document.activeElement);
  };

  const applyProjectedStyle = () => {
    const nextCss = projectBaseCss(activeAppearanceMode) + currentCommunityCssText;
    if (nextCss === cssText) {
      ensureStyle();
      return;
    }
    cssText = nextCss;
    if (styleMode === "adopted" && styleSheet) {
      try { styleSheet.replaceSync(nextCss); } catch {}
    } else if (styleNode) {
      styleNode.textContent = nextCss;
    }
    ensureStyle();
  };

  const ensureStyle = () => {
    if (styleMode === "adopted" && styleSheet) {
      const current = [...document.adoptedStyleSheets];
      if (!current.includes(styleSheet)) {
        document.adoptedStyleSheets = [...current, styleSheet];
        metrics.styleRepairs += 1;
      }
      return;
    }
    if (styleNode && document.getElementById(STYLE_ID) !== styleNode) {
      document.getElementById(STYLE_ID)?.remove();
      (document.head || document.documentElement).appendChild(styleNode);
      metrics.styleRepairs += 1;
    }
  };

  installStyle();

  const applyRootState = (root) => {
    metrics.rootPasses += 1;
    ensureStyle();
    const shell = resolvedShell();
    setAttribute(root, "data-dream-skin", "active");
    setAttribute(root, SHELL_ATTR, shell);
    setStyleProperty(root, "--dream-skin-art", `url("${artUrl}")`);
    applyTheme(root, shell);
    applyArtMetadata(root);
    return shell;
  };

  // Codex 26.930 retains previous routes in the DOM. Their anchors must not
  // select the active scope or receive public theme-part markers.
  let activeQueryCache = null;
  let activeInactiveCache = null;
  const isInactivePageNode = (node) => {
    if (!node) return false;
    if (!activeInactiveCache) {
      return Boolean(node.closest?.('[data-app-shell-active-page="false"]'));
    }
    const visited = [];
    let current = node;
    let inactive = false;
    while (current) {
      if (activeInactiveCache.has(current)) {
        inactive = activeInactiveCache.get(current);
        break;
      }
      visited.push(current);
      if (current.getAttribute?.("data-app-shell-active-page") === "false"
        || current.matches?.('[data-app-shell-active-page="false"]')) {
        inactive = true;
        break;
      }
      current = current.parentElement;
    }
    for (let index = 0; index < visited.length; index += 1) {
      activeInactiveCache.set(visited[index], inactive);
    }
    return inactive;
  };
  const queryAll = (selector) => {
    if (!selector) return [];
    if (activeQueryCache?.has(selector)) return activeQueryCache.get(selector);
    let result;
    try {
      const matched = document.querySelectorAll(selector);
      result = [];
      for (let index = 0; index < matched.length; index += 1) {
        const node = matched[index];
        if (!isInactivePageNode(node)) result.push(node);
      }
    } catch {
      result = [];
    }
    activeQueryCache?.set(selector, result);
    return result;
  };
  const hasActiveMatch = (selector) => {
    if (!selector) return false;
    if (activeQueryCache?.has(selector)) return activeQueryCache.get(selector).length > 0;
    try {
      const matched = document.querySelectorAll(selector);
      for (let index = 0; index < matched.length; index += 1) {
        if (!isInactivePageNode(matched[index])) return true;
      }
    } catch {}
    return false;
  };
  const selectorHit = (key) => hasActiveMatch(selectorByKey.get(key)?.selector);
  const stableTestidHit = (testid) => hasActiveMatch(stableTestidSelector(testid));

  const partNodes = new Set();
  const composerBorderRestores = new Map();
  const selectorNodes = (key) => queryAll(selectorByKey.get(key)?.selector);
  const genericNodes = (selector) => queryAll(selector)
    .filter((node) => node && typeof node.setAttribute === "function");
  const genericInputNodes = () => genericNodes(
    'textarea, [contenteditable="true"], [role="textbox"]',
  ).filter((node) => !node.closest?.('[role="dialog"], [aria-modal="true"]'));
  const resolvedMainNode = () => {
    const exact = selectorNodes("shell-main")[0];
    if (exact) return exact;
    for (const input of genericInputNodes()) {
      const main = input.closest?.('main, [role="main"]');
      if (main && typeof main.setAttribute === "function") return main;
    }
    return genericNodes('main, [role="main"]')
      .find((node) => !node.closest?.('[role="dialog"], [aria-modal="true"]')) ?? null;
  };
  const fallbackMainNodes = () => selectorNodes("shell-main").length
    ? [] : [resolvedMainNode()].filter(Boolean);
  const fallbackSidebarNodes = () => {
    if (selectorNodes("left-panel").length) return [];
    const main = resolvedMainNode();
    const mainParent = main?.parentElement;
    if (!main || !mainParent) return [];
    const candidate = genericNodes('aside, nav[aria-label]')
      .filter((node) => !main.contains?.(node))
      .filter((node) => !node.closest?.('[role="dialog"], [aria-modal="true"]'))
      .find((node) => node.parentElement === mainParent
        || node.parentElement?.parentElement === mainParent
        || node.parentElement === mainParent.parentElement);
    return candidate ? [candidate] : [];
  };
  const fallbackComposerNodes = () => selectorNodes("composer-chrome").length
    ? [] : (() => {
      const main = resolvedMainNode();
      for (const input of genericInputNodes()) {
        if (main && !main.contains?.(input)) continue;
        const layoutRoot = input.closest?.('[class*="_ComposerLayoutRoot_"]');
        if (layoutRoot && (!main || main.contains?.(layoutRoot))) return [layoutRoot];
        const semanticOwner = input.closest?.(
          '.composer-surface-chrome, [data-composer-surface-variant][data-composer-radius-variant], ' +
          '[class*="_ComposerLayoutRoot_"]',
        );
        if (semanticOwner && (!main || main.contains?.(semanticOwner))) return [semanticOwner];
        const ownerSelector =
          '[data-testid*="composer" i], [data-testid*="prompt" i], ' +
          '[class*="composer" i], [class*="prompt" i]';
        const nearest = input.closest?.(ownerSelector);
        if (!nearest || (main && !main.contains?.(nearest))) continue;
        let owner = nearest;
        for (let parent = nearest.parentElement; parent && parent !== main;
          parent = parent.parentElement) {
          if (parent.matches?.(ownerSelector)) owner = parent;
        }
        return [owner];
      }
      return [];
    })();
  const fallbackComposerToolbarNodes = (composerNodes) => {
    if (selectorNodes("composer-toolbar").length || !composerNodes.length) return [];
    return genericNodes(
      '[data-composer-footer-responsive], [class*="_ComposerLayoutFooter_"], [class*="_footer_"]',
    ).filter((node) => composerNodes.some((composer) =>
      composer !== node && composer.contains?.(node)));
  };
  const addPart = (desired, part, nodes) => {
    for (const node of nodes) {
      if (node && typeof node.setAttribute === "function" && !desired.has(node)) {
        desired.set(node, part);
      }
    }
  };
  const restoreComposerBorders = (node) => {
    const saved = composerBorderRestores.get(node);
    if (!saved) return;
    for (const [property, { value, priority }] of saved) {
      if (value) node.style.setProperty(property, value, priority);
      else node.style.removeProperty(property);
      metrics.styleWrites += 1;
    }
    composerBorderRestores.delete(node);
  };
  const refreshComposerBorders = (composerNodes) => {
    const desired = new Set(COMPOSER_BORDER_BRIDGES.length ? composerNodes : []);
    for (const node of composerBorderRestores.keys()) {
      if (!desired.has(node)) restoreComposerBorders(node);
    }
    for (const node of desired) {
      if (!node?.style || composerBorderRestores.has(node)) continue;
      const saved = new Map();
      for (const { property, variable } of COMPOSER_BORDER_BRIDGES) {
        saved.set(property, {
          value: node.style.getPropertyValue(property),
          priority: node.style.getPropertyPriority(property),
        });
        const localColor = property.endsWith("color") && overrideNumber(appearanceOverrides.borderOpacity) !== null;
        node.style.setProperty(property, localColor ? "var(--ds-line)" : `var(${variable})`, "important");
        metrics.styleWrites += 1;
      }
      composerBorderRestores.set(node, saved);
    }
  };
  const resolvedMessageNodes = () => selectorNodes("message").map((node) => {
    if (!node?.hasAttribute?.("data-local-conversation-user-anchor")) return node;
    const bubble = node.querySelector?.(
      '[class*="max-w-"][class*="rounded-2xl"][class*="text-start"]',
    );
    if (bubble) return bubble;
    if (node.querySelector?.(
      'button[data-composer-attachment-pill][data-slot="popover-trigger"][aria-haspopup="dialog"]',
    ) && !node.querySelector?.("[data-user-message-bubble]")) return null;
    return node;
  });
  const refreshParts = () => {
    metrics.partPasses += 1;
    const desired = new Map();
    addPart(desired, "root", [document.documentElement]);
    addPart(desired, "nav-rail", genericNodes('nav[data-app-navigation-rail="true"]'));
    addPart(desired, "sidebar", [...selectorNodes("left-panel"), ...fallbackSidebarNodes()]);
    addPart(desired, "sidebar-item", genericNodes('aside [role="listitem"]'));
    addPart(desired, "header", selectorNodes("header-tint"));
    // Route-specific parts win when a generic shell collapses home and main
    // onto the same element.
    addPart(desired, "home", [...selectorNodes("home-route"), ...selectorNodes("work-home-route")]);
    addPart(desired, "main", [...selectorNodes("shell-main"), ...fallbackMainNodes()]);
    addPart(desired, "project-list", selectorNodes("project-selector"));
    addPart(desired, "thread", selectorNodes("thread-surface"));
    addPart(desired, "message", resolvedMessageNodes());
    addPart(desired, "code-block", genericNodes('[data-markdown-copy="code-block"], main pre'));
    addPart(desired, "tool-card", genericNodes(
      '[data-local-conversation-item-target-ids], [data-testid*="tool-call"], [data-testid*="tool-result"]',
    ));
    const composerNodes = [...selectorNodes("composer-chrome"), ...fallbackComposerNodes()];
    addPart(desired, "composer", composerNodes);
    addPart(desired, "composer-context", [
      ...genericNodes('[data-composer-utility-bar-scroll-area]'),
      ...selectorNodes("home-utility"),
    ]);
    addPart(desired, "composer-toolbar", [
      ...selectorNodes("composer-toolbar"), ...fallbackComposerToolbarNodes(composerNodes),
    ]);
    addPart(desired, "popover", [
      ...selectorNodes("overlay-menu"),
      ...genericNodes(
        '[data-radix-menu-content], [data-radix-popper-content-wrapper] > [role="listbox"], ' +
        '[data-radix-popper-content-wrapper] > [data-state="open"]:not([role="dialog"]), ' +
        '[data-composer-overlay-floating-ui="true"]',
      ),
    ]);
    const isDotReplyFocusDialog = (node) => Boolean(
      node?.getAttribute?.("aria-modal") !== "true"
      && !node?.matches?.('[aria-modal="true"]')
      && (node?.classList?.contains?.("reply-chain-focus-panel")
        || node?.matches?.(".reply-chain-focus-panel"))
      && node?.closest?.(".messaging-root.messaging-embedded > .workspace > main.thread-pane"),
    );
    addPart(
      desired,
      "dialog",
      selectorNodes("overlay-dialog").filter((node) => !isDotReplyFocusDialog(node)),
    );
    const homeHero = selectorNodes("game-source")[0] ??
      selectorNodes("home-icon")[0]?.parentElement;
    addPart(desired, "home-hero", homeHero ? [homeHero] : []);
    addPart(desired, "button", genericNodes(
      'header button, aside button, main button, [role="menu"] button, [role="dialog"] button, [data-radix-popper-content-wrapper] button',
    ));

    let structuralPartChanged = false;
    for (const node of partNodes) {
      if (!desired.has(node)) {
        const previousPart = node.getAttribute?.(PART_ATTR);
        if (previousPart === "main" || previousPart === "home") structuralPartChanged = true;
        node.removeAttribute?.(PART_ATTR);
        metrics.partWrites += 1;
      }
    }
    partNodes.clear();
    for (const [node, part] of desired) {
      const previousPart = node.getAttribute?.(PART_ATTR);
      if (previousPart !== part) {
        if (previousPart === "main" || previousPart === "home" || part === "main" || part === "home") {
          structuralPartChanged = true;
        }
        node.setAttribute(PART_ATTR, part);
        metrics.partWrites += 1;
      }
      partNodes.add(node);
    }
    refreshComposerBorders(composerNodes);
    return structuralPartChanged;
  };

  const EDITOR_ROOT_SELECTOR = '[contenteditable="true"], .ProseMirror';
  const isSimpleCompoundSelector = (selector) => {
    let quote = null;
    let comment = false;
    let bracketDepth = 0;
    let parenDepth = 0;
    let prevSignificant = "";
    let sawWhitespace = false;
    const isWs = (ch) => ch === " " || ch === "\t" || ch === "\n" || ch === "\r" || ch === "\f";
    for (let index = 0; index < selector.length; index += 1) {
      const ch = selector[index];
      if (comment) {
        if (selector.startsWith("*/", index)) { comment = false; index += 1; sawWhitespace = true; }
        continue;
      }
      if (ch === "\\") {
        if (sawWhitespace && bracketDepth === 0 && prevSignificant !== "" && prevSignificant !== "(" && prevSignificant !== ",") {
          return false;
        }
        sawWhitespace = false;
        prevSignificant = "\\";
        index += 1;
        continue;
      }
      if (quote) { if (ch === quote) quote = null; continue; }
      if (selector.startsWith("/*", index)) { comment = true; index += 1; continue; }
      if (ch === '"' || ch === "'") { quote = ch; continue; }
      if (bracketDepth > 0) {
        if (ch === "]") { bracketDepth -= 1; prevSignificant = "]"; }
        continue;
      }
      if (isWs(ch)) {
        sawWhitespace = true;
        continue;
      }
      if (ch === "[") {
        if (sawWhitespace && prevSignificant !== "" && prevSignificant !== "(" && prevSignificant !== ",") return false;
        sawWhitespace = false;
        bracketDepth += 1;
        continue;
      }
      if (ch === "(") {
        sawWhitespace = false;
        parenDepth += 1;
        prevSignificant = "(";
        continue;
      }
      if (ch === ")") {
        sawWhitespace = false;
        parenDepth = Math.max(0, parenDepth - 1);
        prevSignificant = ")";
        continue;
      }
      if (ch === ">" || ch === "+" || ch === "~") return false;
      if (ch === ",") {
        if (parenDepth === 0) return false;
        sawWhitespace = false;
        prevSignificant = ",";
        continue;
      }
      if (sawWhitespace && prevSignificant !== "" && prevSignificant !== "(" && prevSignificant !== ",") {
        return false;
      }
      if (ch === ":" && /^:scope(?![\w-])/i.test(selector.slice(index))) return false;
      sawWhitespace = false;
      prevSignificant = ch;
    }
    return !quote && !comment && bracketDepth === 0 && parenDepth === 0;
  };
  // Narrowly host-scoped predicates avoid O(DOM) scans and thousands of
  // redundant markers while preserving exact :has() semantics (#415, #527).
  const SCOPED_PREDICATES = new Map([
    [":has(*)", {
      hosts: "[data-app-shell-main-content-top-fade]",
      test: (node) => ("firstElementChild" in node
        ? node.firstElementChild !== null
        : Boolean(node.matches?.(":has(*)"))),
    }],
    [":has(table)", {
      hosts: '[role="dialog"] [data-testid="image-preview-dismiss-area"] > *',
      test: (node) => (typeof node.querySelector === "function"
        ? node.querySelector("table") !== null
        : Boolean(node.matches?.(":has(table)"))),
    }],
    [":has(> .workspace > main.thread-pane)", {
      hosts: ".messaging-root.messaging-embedded",
      test: (node) => (typeof node.querySelector === "function"
        ? node.querySelector(":scope > .workspace > main.thread-pane") !== null
        : Boolean(node.matches?.(":has(> .workspace > main.thread-pane)"))),
    }],
    [":has(.message-bubble)", {
      hosts: ".message-bubble",
      test: (node) => (typeof node.querySelector === "function"
        ? node.querySelector(".message-bubble") !== null
        : Boolean(node.matches?.(":has(.message-bubble)"))),
    }],
  ]);
  const PREDICATE_META = CSS_PREDICATES.map((predicate) => {
    const branches = predicate.branches.map((branch) => {
      const simple = isSimpleCompoundSelector(branch.selector);
      return {
        ...branch,
        directChildOnly: branch.relation === "child" && simple,
        directProof: simple && (branch.relation === "child" || branch.relation === "descendant"),
      };
    });
    return {
      ...predicate,
      scoped: SCOPED_PREDICATES.get(predicate.selector) ?? null,
      branches,
      allDirectProof: branches.length > 0 && branches.every((branch) => branch.directProof),
    };
  });
  const predicateNodes = PREDICATE_META.map(() => new Set());
  const refreshPredicates = () => {
    if (!PREDICATE_META.length) return;
    const startedAt = now();
    metrics.predicatePasses += 1;
    const canSkipNativeMatches = typeof Element === "function";
    PREDICATE_META.forEach(({ selector, attribute, branches, scoped, allDirectProof }, index) => {
      const desired = new Set();
      if (scoped) {
        let hostNodes = [];
        try { hostNodes = document.querySelectorAll(scoped.hosts); } catch {}
        for (let i = 0; i < hostNodes.length; i += 1) {
          const node = hostNodes[i];
          if (!node.closest?.(EDITOR_ROOT_SELECTOR) && scoped.test(node)) desired.add(node);
        }
      } else {
        // Find the rare landmarks first. Running an unanchored :has() query over
        // every element repeats subtree searches, even when the landmark is absent.
        const candidates = new Set();
        const walkedAncestors = new Set();
        for (const branch of branches) {
          let leaves = [];
          try { leaves = document.querySelectorAll(branch.selector); } catch {}
          for (let i = 0; i < leaves.length; i += 1) {
            const leaf = leaves[i];
            if (branch.relation === "sibling" || branch.relation === "adjacent") {
              for (let ancestor = leaf; ancestor; ancestor = ancestor.parentElement) {
                for (let sibling = ancestor.previousElementSibling; sibling; sibling = sibling.previousElementSibling) {
                  candidates.add(sibling);
                }
              }
            } else if (branch.directChildOnly) {
              if (leaf.parentElement) candidates.add(leaf.parentElement);
            } else {
              for (let ancestor = leaf.parentElement; ancestor; ancestor = ancestor.parentElement) {
                if (walkedAncestors.has(ancestor)) break;
                walkedAncestors.add(ancestor);
                candidates.add(ancestor);
              }
            }
          }
        }
        // Native editor contents never own these structural skin surfaces.
        // Their mutation observer normalizes unexpected attribute writes.
        // For simple descendant/child branches in real DOM, walking up from a
        // matched leaf already proves :has(...) without re-scanning subtrees.
        for (const node of candidates) {
          if (node.closest?.(EDITOR_ROOT_SELECTOR)) continue;
          if ((allDirectProof && canSkipNativeMatches && node instanceof Element)
            || node.matches?.(selector)) {
            desired.add(node);
          }
        }
      }
      const previous = predicateNodes[index];
      for (const node of previous) {
        if (!desired.has(node)) {
          node.removeAttribute(attribute);
          metrics.predicateWrites += 1;
        }
      }
      for (const node of desired) {
        if (node.getAttribute(attribute) !== "true") {
          node.setAttribute(attribute, "true");
          metrics.predicateWrites += 1;
        }
      }
      predicateNodes[index] = desired;
    });
    metrics.predicateMs += now() - startedAt;
  };
  const removePredicates = () => {
    CSS_PREDICATES.forEach(({ attribute }, index) => {
      // Sets retain detached owners so cleanup also restores removed routes.
      const nodes = new Set([...predicateNodes[index], ...document.querySelectorAll(`[${attribute}]`)]);
      for (const node of nodes) node.removeAttribute(attribute);
      predicateNodes[index].clear();
    });
  };

  const removeParts = () => {
    for (const node of [...composerBorderRestores.keys()]) restoreComposerBorders(node);
    for (const node of partNodes) node.removeAttribute?.(PART_ATTR);
    partNodes.clear();
    for (const node of document.querySelectorAll(`[${PART_ATTR}]`)) node.removeAttribute?.(PART_ATTR);
  };

  const scopeMatches = (scope, baseState, overlay) => {
    const active = new Set([baseState]);
    if (baseState !== "settings") active.add("all");
    if (overlay) active.add("overlay");
    const tokens = String(scope || "all").toLowerCase().match(/[a-z]+/g) || ["all"];
    return tokens.some((token) => token !== "config" && active.has(token));
  };

  const detectScope = () => {
    const overlay = selectorHit("overlay-menu") || selectorHit("overlay-dialog") ||
      selectorHit("overlay-popper");
    const workHome = selectorHit("work-home-route");
    let baseState = "thread";
    if (selectorHit("settings-panel") || selectorHit("appearance-radio") ||
      stableTestidHit("theme-preview")) baseState = "settings";
    else if (workHome || selectorHit("home-icon") || selectorHit("home-route")) baseState = "home";
    else if (!selectorHit("shell-main") && !queryAll('main, [role="main"]').length) baseState = "settings";
    const missingL1 = SELECTOR_CONTRACT.selectors
      .filter((entry) => entry.tier === "L1" && entry.required &&
        scopeMatches(entry.scope, baseState, overlay) && !selectorHit(entry.key)
        // Work supplies a complete semantic home route instead of the legacy
        // icon + ancestor pair. Other required shell/readiness checks remain.
        && !(workHome && (entry.key === "home-icon" || entry.key === "home-route")))
      .map((entry) => entry.key);
    return {
      state: overlay ? "overlay" : baseState,
      baseState,
      overlay,
      // Settings replaces (or partially replaces) the app shell on macOS and
      // can retain a shell on Windows.  It is therefore always an L0 scope;
      // never treat the absence of the home/thread L1 anchors as a failure.
      level: baseState === "settings" || missingL1.length ? "L0" : "L1",
      missingL1,
    };
  };

  const refreshScope = () => {
    metrics.routePasses += 1;
    const scope = detectScope();
    const state = window[STATE_KEY];
    if (state?.installToken === installToken) state.scope = scope;
    return scope;
  };

  const ensure = ({ root: rootPass = true, scope: scopePass = false, parts: partPass = false, predicates: predicatePass = partPass } = {}) => {
    activeAppearanceEditor?.check();
    if (window[DISABLED_KEY]) return;
    const root = document.documentElement;
    if (!root) return;
    metrics.ensureCalls += 1;
    const ownsBatch = !activeQueryCache;
    if (ownsBatch) {
      activeQueryCache = new Map();
      activeInactiveCache = new Map();
    }
    try {
      if (rootPass) applyRootState(root);
      if (partPass) {
        const mainOrHomeChanged = refreshParts();
        if (composerFocusedEnabled) syncComposerFocus(document.activeElement);
        if (mainOrHomeChanged) predicatePass = true;
      }
      if (predicatePass) refreshPredicates();
      if (scopePass) refreshScope();
    } finally {
      if (ownsBatch) {
        activeQueryCache = null;
        activeInactiveCache = null;
      }
    }
  };

  const cleanup = () => {
    activeAppearanceEditor?.close();
    const state = window[STATE_KEY];
    if (state?.installToken !== installToken) return false;
    window[DISABLED_KEY] = true;
    const root = document.documentElement;
    for (const name of ROOT_ATTRS) root?.removeAttribute(name);
    for (const attribute of [...(root?.attributes || [])]) {
      if (attribute.name.startsWith("data-dream-")) root.removeAttribute(attribute.name);
    }
    for (const name of THEME_VARIABLES) root?.style.removeProperty(name);
    for (const property of [...(root?.style || [])]) {
      if (property.startsWith("--dream-") || property.startsWith("--ds-")) {
        root.style.removeProperty(property);
      }
    }
    removeParts();
    removePredicates();
    state?.rootObserver?.disconnect();
    state?.partObserver?.disconnect();
    if (bodyReadyHandler && typeof document.removeEventListener === "function") {
      document.removeEventListener("DOMContentLoaded", bodyReadyHandler);
    }
    if (typeof document.removeEventListener === "function") {
      document.removeEventListener("focusin", onDocumentFocusIn, true);
      document.removeEventListener("focusout", onDocumentFocusOut, true);
    }
    if (typeof window.removeEventListener === "function") {
      window.removeEventListener("blur", onWindowBlur);
      window.removeEventListener("focus", onWindowFocus);
    }
    if (state?.timer) clearInterval(state.timer);
    if (state?.scheduler?.timeout) clearTimeout(state.scheduler.timeout);
    if (analysisTimer) clearTimeout(analysisTimer);
    if (state?.mediaHandler && state?.mediaQuery) {
      try { state.mediaQuery.removeEventListener("change", state.mediaHandler); } catch {}
    }
    if (state?.navigationHandler && state?.navigation) {
      try { state.navigation.removeEventListener("navigate", state.navigationHandler); } catch {}
    }
    if (styleSheet) {
      try {
        document.adoptedStyleSheets = [...document.adoptedStyleSheets]
          .filter((candidate) => candidate !== styleSheet);
      } catch {}
      styleRegistry.delete(styleSheet);
    }
    styleNode?.remove();
    if (document.getElementById(STYLE_ID) === styleNode) document.getElementById(STYLE_ID)?.remove();
    if (styleRegistry.size === 0) delete window[STYLE_REGISTRY_KEY];
    if (state?.artUrl) URL.revokeObjectURL(state.artUrl);
    delete window[STATE_KEY];
    return true;
  };

  const scheduler = { timeout: null, dueAt: 0, root: false, scope: false, parts: false, predicates: false };
  const flushScheduledEnsure = () => {
    if (scheduler.timeout) clearTimeout(scheduler.timeout);
    scheduler.timeout = null;
    scheduler.dueAt = 0;
    const pending = {
      root: scheduler.root,
      scope: scheduler.scope,
      parts: scheduler.parts,
      predicates: scheduler.predicates,
    };
    scheduler.root = false;
    scheduler.scope = false;
    scheduler.parts = false;
    scheduler.predicates = false;
    ensure(pending);
  };
  const scheduleEnsure = ({ root = false, scope = false, parts = false, predicates = parts } = {}, delay = 64) => {
    scheduler.root ||= root;
    scheduler.scope ||= scope;
    scheduler.parts ||= parts;
    scheduler.predicates ||= predicates;
    const nextDueAt = now() + delay;
    if (scheduler.timeout) {
      if (nextDueAt >= scheduler.dueAt) return;
      clearTimeout(scheduler.timeout);
    }
    scheduler.dueAt = nextDueAt;
    scheduler.timeout = setTimeout(flushScheduledEnsure, delay);
  };
  if (typeof MutationObserver === "function") {
    rootObserver = new MutationObserver(() => scheduleEnsure({ root: true }));
    // SPA route changes are observable as DOM mutations even when Chromium's
    // Navigation API emits no event. Ignore comment/text/editor noise and
    // classify structural element/attribute mutations into dirty flags (#527).
    const SELF_UI_SELECTOR = [
      "[data-dream-appearance-editor]", "[data-dream-native-picker]",
      "[data-dream-native-picker-pill]", "#codex-dream-skin-style", "#chatgpt-dream-skin-operation",
    ].join(", ");
    const SCOPE_ELEMENT_SELECTOR = [
      "main", '[role="main"]', '[role="menu"]', '[role="dialog"]',
      "[data-radix-popper-content-wrapper]", "aside.app-shell-left-panel", "aside",
      "nav[aria-label]", "header", '[data-testid="home-icon"]', '[data-testid="theme-preview"]',
      '[data-settings-panel-slug="general-settings"]', 'input[name="appearance-theme"]',
      "[data-rail-home-surface]", "[data-app-shell-active-page]", '[data-feature="game-source"]',
      ".group\\/home-suggestions", ".thread-scroll-container", ".composer-surface-chrome",
      '[class*="_ComposerLayoutRoot_"]', "[data-composer-surface-variant][data-composer-radius-variant]",
      "textarea", '[contenteditable="true"]', '[role="textbox"]',
    ].join(", ");
    const PREDICATE_ELEMENT_SELECTOR = [
      "main", '[role="main"]', '[data-testid="home-icon"]', ".home-banners",
      '[class*="_homeUtilityBar_"]', '[class*="_ComposerHomeUtilityBar_"]',
      'input[type="text"]', "[data-codex-composer-root]",
      "[data-app-shell-main-content-top-fade]", ".horizontal-scroll-fade-mask",
      ".group\\/project-selector", "[data-mention-list-scroll-area]",
      "[data-anchor-positioning]", '[data-testid="image-preview-dismiss-area"]',
      '[role="dialog"]', ".codex-dialog-overlay",
      ".messaging-root", ".thread-pane", ".message-bubble",
      "[data-app-shell-active-page]", "[data-rail-home-surface]",
    ].join(", ");
    const PART_ONLY_ELEMENT_SELECTOR = [
      'nav[data-app-navigation-rail="true"]', '[role="listitem"]',
      "[data-message-author-role]", "[data-local-conversation-user-anchor]",
      "[data-local-conversation-final-assistant]", "[data-user-message-bubble]",
      "[data-composer-attachment-pill]", '[data-markdown-copy="code-block"]', "pre",
      "[data-local-conversation-item-target-ids]", '[data-testid*="tool-call"]',
      '[data-testid*="tool-result"]', "[data-composer-utility-bar-scroll-area]",
      "[data-composer-footer-responsive]", '[class*="_ComposerLayoutFooter_"]',
      '[class*="_footer_"]', '[class*="_homeUtilityBar_"]', '[class*="_ComposerHomeUtilityBar_"]',
      ".group\\/project-selector", '[data-feature="game-source"]',
      "[data-radix-menu-content]", '[role="listbox"]',
      '[data-radix-popper-content-wrapper] > [data-state="open"]',
      '[data-composer-overlay-floating-ui="true"]', "button", `[${PART_ATTR}]`,
    ].join(", ");
    const EDITOR_ESCAPE_SELECTOR = [
      '[role="menu"]', '[role="dialog"]', "[data-radix-popper-content-wrapper]",
      '[data-radix-popper-content-wrapper] > [data-state="open"]',
      "[data-radix-menu-content]", '[data-composer-overlay-floating-ui="true"]',
      "[data-mention-list-scroll-area]", "[data-anchor-positioning]", `[${PART_ATTR}]`,
    ].join(", ");
    const USER_BUBBLE_SELECTOR = '[class*="max-w-"][class*="rounded-2xl"][class*="text-start"], [data-user-message-bubble], [data-composer-attachment-pill]';
    const predicateClass = /main-surface|_MainContentSurface_|home-banners|_homeUtilityBar_|_ComposerHomeUtilityBar_|horizontal-scroll-fade-mask|group\/project-selector|codex-dialog-overlay|(?:^|\s)(?:messaging-root|messaging-embedded|workspace|thread-pane|message-bubble)(?=\s|$)/;
    const partClass = /app-shell-left-panel|app-header-tint|_Header_|group\/home-suggestions|thread-scroll-container|composer-surface-chrome|_ComposerLayoutRoot_|_ComposerLayoutFooter_|_footer_|ProseMirror|(?:^|\s)reply-chain-focus-panel(?=\s|$)/;
    const structuralClass = new RegExp(`${predicateClass.source}|${partClass.source}`);
    const fallbackComposerClass = /composer|prompt/i;
    const userBubbleClass = /max-w-|rounded-2xl|text-start/;
    const structuralRoles = new Set(["main", "menu", "dialog", "listbox", "listitem", "textbox"]);
    const predicateRoles = new Set(["main", "dialog"]);
    const structuralTestid = /^(?:home-icon|theme-preview|app-shell-header-context-menu-surface|image-preview-dismiss-area)$|tool-call|tool-result|composer|prompt/i;
    const elementMatchesOrContains = (element, selector) => {
      if (element.matches?.(selector)) return true;
      if ("firstElementChild" in element && element.firstElementChild === null) return false;
      return Boolean(element.querySelector?.(selector));
    };
    const tokensMatching = (value, pattern) => String(value || "").split(/\s+/)
      .filter((token) => pattern.test(token)).sort().join(" ");
    partObserver = new MutationObserver((records) => {
      let needParts = false;
      let needPredicates = false;
      let needScope = false;
      let hasExactComposer = null;
      for (let r = 0; r < records.length; r += 1) {
        const record = records[r];
        const target = record.target;
        if (target?.closest?.(SELF_UI_SELECTOR)) continue;
        const editorRoot = target?.closest?.(EDITOR_ROOT_SELECTOR);
        if (editorRoot) {
          if (record.type === "attributes") {
            const attr = record.attributeName;
            const isPopperState = attr === "data-state"
              && Boolean(target?.parentElement?.hasAttribute?.("data-radix-popper-content-wrapper"));
            const isEscapeAttr = isPopperState || attr === "role"
              || attr === "data-anchor-positioning" || attr === "data-composer-overlay-floating-ui"
              || partNodes.has(target);
            if (target !== editorRoot && !isEscapeAttr) continue;
          } else if (record.addedNodes != null || record.removedNodes != null) {
            let escaped = false;
            const insidePopperWrapper = Boolean(target?.hasAttribute?.("data-radix-popper-content-wrapper"));
            for (const list of [record.addedNodes, record.removedNodes]) {
              if (!list) continue;
              for (let index = 0; index < list.length; index += 1) {
                const node = list[index];
                if (!node || node.nodeType !== 1) continue;
                if (partNodes.has(node)
                  || (insidePopperWrapper && node.getAttribute?.("data-state") === "open")
                  || elementMatchesOrContains(node, EDITOR_ESCAPE_SELECTOR)) {
                  escaped = true;
                  break;
                }
              }
              if (escaped) break;
            }
            if (!escaped) continue;
          }
        }
        if (record.type === "attributes") {
          const attr = record.attributeName;
          const current = target?.getAttribute?.(attr) ?? null;
          if (record.oldValue === current) continue;
          if (attr === "class") {
            const oldText = String(record.oldValue || "");
            const curText = String(current || "");
            if (structuralClass.test(oldText) || structuralClass.test(curText)) {
              if (tokensMatching(oldText, predicateClass) !== tokensMatching(curText, predicateClass)) {
                needParts = true;
                needPredicates = true;
                needScope = true;
              } else if (tokensMatching(oldText, partClass) !== tokensMatching(curText, partClass)) {
                needParts = true;
                needScope = true;
              }
            }
            if (!needParts && (fallbackComposerClass.test(oldText) || fallbackComposerClass.test(curText))
              && tokensMatching(oldText, fallbackComposerClass) !== tokensMatching(curText, fallbackComposerClass)) {
              if (hasExactComposer === null) {
                hasExactComposer = hasActiveMatch(selectorByKey.get("composer-chrome")?.selector);
              }
              if (!hasExactComposer) needParts = true;
            }
            if (!needParts && (userBubbleClass.test(oldText) || userBubbleClass.test(curText))
              && target?.closest?.("[data-local-conversation-user-anchor]")) {
              if (tokensMatching(oldText, userBubbleClass) !== tokensMatching(curText, userBubbleClass)) {
                needParts = true;
              }
            }
            continue;
          }
          if (attr === "role") {
            if (record.oldValue !== undefined
              && !structuralRoles.has(record.oldValue) && !structuralRoles.has(current)) continue;
            needParts = true;
            needScope = true;
            if (record.oldValue === undefined
              || predicateRoles.has(record.oldValue) || predicateRoles.has(current)) {
              needPredicates = true;
            }
            continue;
          }
          if (attr === "type") {
            const oldType = String(record.oldValue || "").toLowerCase();
            const curType = String(current || "").toLowerCase();
            if (record.oldValue !== undefined
              && (target?.tagName !== "INPUT" || (oldType !== "text" && curType !== "text"))) continue;
            needPredicates = true;
            continue;
          }
          if (attr === "data-testid") {
            if (record.oldValue !== undefined
              && !structuralTestid.test(String(record.oldValue || ""))
              && !structuralTestid.test(String(current || ""))) continue;
            needParts = true;
            needPredicates = true;
            needScope = true;
            continue;
          }
          if (attr === "data-state") {
            if (target?.parentElement?.hasAttribute?.("data-radix-popper-content-wrapper")
              && (record.oldValue === "open" || current === "open")) {
              needParts = true;
            }
            continue;
          }
          if (attr === "aria-label") {
            if (record.oldValue !== undefined && target?.tagName !== "NAV") continue;
            needParts = true;
            continue;
          }
          if (attr === "name") {
            if (record.oldValue !== undefined
              && (target?.tagName !== "INPUT"
                || (record.oldValue !== "appearance-theme" && current !== "appearance-theme"))) continue;
            needScope = true;
            continue;
          }
          if (attr === "aria-modal" || attr === "contenteditable") {
            if (record.oldValue !== undefined
              && record.oldValue !== "true" && current !== "true") continue;
            needParts = true;
            needScope = true;
            continue;
          }
          if (attr === "data-app-shell-main-content-top-fade") {
            needPredicates = true;
            continue;
          }
          if (attr === "data-local-conversation-final-assistant"
            || attr === "data-message-author-role"
            || attr === "data-local-conversation-user-anchor"
            || attr === "data-composer-footer-responsive") {
            needParts = true;
            continue;
          }
          if (attr === "data-anchor-positioning" || attr === "data-mention-list-scroll-area"
            || attr === "data-codex-composer-root") {
            needParts = true;
            needPredicates = true;
            continue;
          }
          if (attr === "data-settings-panel-slug"
            || attr === "data-app-shell-titlebar"
            || attr === "data-app-shell-header-edge-scroll"
            || attr === "data-composer-surface-variant"
            || attr === "data-composer-radius-variant"
            || attr === "data-radix-popper-content-wrapper") {
            needParts = true;
            needScope = true;
            continue;
          }
          needParts = true;
          needPredicates = true;
          needScope = true;
          continue;
        }

        if (record.addedNodes == null && record.removedNodes == null) {
          needParts = true;
          needPredicates = true;
          needScope = true;
          break;
        }

        const isTopFadeHost = Boolean(target?.hasAttribute?.("data-app-shell-main-content-top-fade"));
        const insidePopperWrapper = Boolean(target?.hasAttribute?.("data-radix-popper-content-wrapper"));
        const insideUserAnchor = Boolean(target?.closest?.("[data-local-conversation-user-anchor]"));
        const insidePreviewDialog = Boolean(target?.closest?.('[data-testid="image-preview-dismiss-area"], [role="dialog"]'));
        for (const list of [record.addedNodes, record.removedNodes]) {
          if (!list) continue;
          for (let index = 0; index < list.length; index += 1) {
            const node = list[index];
            if (!node || node.nodeType !== 1) continue;
            if (isTopFadeHost) needPredicates = true;
            if (!needScope && elementMatchesOrContains(node, SCOPE_ELEMENT_SELECTOR)) {
              needScope = true;
              needParts = true;
            }
            if (!needPredicates && (elementMatchesOrContains(node, PREDICATE_ELEMENT_SELECTOR)
              || (insidePreviewDialog && (node.tagName === "TABLE" || elementMatchesOrContains(node, "table"))))) {
              needPredicates = true;
            }
            if (!needParts && (partNodes.has(node)
              || (insidePopperWrapper && node.getAttribute?.("data-state") === "open")
              || elementMatchesOrContains(node, PART_ONLY_ELEMENT_SELECTOR)
              || (insideUserAnchor && elementMatchesOrContains(node, USER_BUBBLE_SELECTOR)))) {
              needParts = true;
            }
            if (needParts && needPredicates && needScope) break;
          }
          if (needParts && needPredicates && needScope) break;
        }
        if (needParts && needPredicates && needScope) break;
      }
      if (needParts || needPredicates || needScope) {
        scheduleEnsure({ scope: needScope, parts: needParts, predicates: needPredicates }, 80);
      }
    });
  }

  let mediaQuery = null;
  let mediaHandler = null;
  try {
    mediaQuery = window.matchMedia("(prefers-color-scheme: dark)");
    mediaHandler = () => scheduleEnsure({ root: true });
  } catch {}

  const navigationApi = window.navigation && typeof window.navigation.addEventListener === "function"
    ? window.navigation : null;
  const navigationHandler = navigationApi ? () => {
    metrics.navigationEvents += 1;
    scheduleEnsure({ scope: true, parts: true }, 180);
  } : null;

  const copyAppearanceEntry = (entry) => {
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) return null;
    const fields = new Set(["transparency", "surfaceTransparency", "transparencyEnabled", "followTheme",
      "appearanceOverrides", "appearancePreset", "appearancePresetEditable"]);
    if (Object.keys(entry).some((key) => !fields.has(key))) return null;
    const copy = {};
    for (const [key, value] of Object.entries(entry)) {
      if (key === "surfaceTransparency" || key === "appearanceOverrides") {
        if (!value || typeof value !== "object" || Array.isArray(value) || !Object.keys(value).length) return null;
        const nested = {};
        for (const [field, setting] of Object.entries(value)) {
          const valid = key === "surfaceTransparency"
            ? ["sidebar", "message", "messageFocused", "composer", "composerFocused"].includes(field)
              && overrideNumber(setting) !== null
            : ["overlayColor", "textColor", "mutedColor", "composerColor", "menuColor", "accentColor", "caretColor"].includes(field)
              ? overrideColor(setting) !== null
              : field === "shell" ? ["auto", "light", "dark"].includes(setting)
                : ["overlayOpacity", "composerBlur", "menuBlur", "menuTransparency", "borderOpacity", "imageFocusX", "imageFocusY", "imageZoom"].includes(field)
                  && overrideNumber(setting, field === "imageZoom" ? 200 : field.endsWith("Blur") ? 60 : 100, field === "imageZoom" ? 100 : 0) !== null;
          if (!valid) return null;
          nested[field] = setting;
        }
        copy[key] = nested;
      } else if (key === "transparency" ? overrideNumber(value) !== null
        : key === "appearancePreset" ? typeof value === "string" && Object.hasOwn(appearancePresets, value)
          : typeof value === "boolean") copy[key] = value;
      else return null;
    }
    return copy;
  };

  const openAppearanceEditor = (config) => {
    const state = window[STATE_KEY];
    if (state?.installToken !== installToken || window[DISABLED_KEY] || !document.body
      || !config || config.themeID !== state.themeId || config.revision !== state.revision
      || typeof config.token !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(config.token)
      || !["en", "zh"].includes(config.language)) return false;
    const initial = copyAppearanceEntry(config.entry);
    if (!initial || activeAppearanceEditor?.token === config.token) return false;
    if (config.controlMode === "native") {
      activeAppearanceEditor?.close();
      const baseline = appearanceEntry;
      const baselineCommunityCss = currentCommunityCssText;
      const token = config.token;
      const zh = config.language === "zh";
      const PART_LABELS = {
        root: zh ? "根页面" : "Root",
        "nav-rail": zh ? "图标导航栏" : "Navigation rail",
        sidebar: zh ? "左侧栏" : "Sidebar",
        "sidebar-item": zh ? "侧栏会话项" : "Sidebar item",
        header: zh ? "顶栏" : "Header",
        main: zh ? "主内容区" : "Main",
        home: zh ? "首页" : "Home",
        "home-hero": zh ? "首页主视觉" : "Home hero",
        "project-list": zh ? "项目列表" : "Project list",
        thread: zh ? "会话区" : "Thread",
        message: zh ? "消息气泡" : "Message",
        "code-block": zh ? "代码块" : "Code block",
        "tool-card": zh ? "工具卡片" : "Tool card",
        composer: zh ? "输入框" : "Composer",
        "composer-context": zh ? "输入上下文栏" : "Composer context bar",
        "composer-toolbar": zh ? "输入工具栏" : "Composer toolbar",
        button: zh ? "按钮／胶囊" : "Button / Pill",
        popover: zh ? "弹出菜单／浮层" : "Popover / Menu",
        dialog: zh ? "弹窗" : "Dialog",
      };
      let alive = true;
      let lastPoll = Date.now();
      let pendingMessage = null;
      let pickActive = false;
      let hoveredEl = null;
      let hoveredLeaf = null;
      let pickChain = [];
      let pickDepth = 0;
      let lastPointerX = 16;
      let lastPointerY = 16;
      let pickerStyleEl = null;
      let pickerPillEl = null;
      let highlightTimer = null;

      const ensurePickerStyle = () => {
        if (pickerStyleEl && pickerStyleEl.isConnected) return;
        pickerStyleEl = document.createElement("style");
        pickerStyleEl.setAttribute("data-dream-native-picker", "1");
        pickerStyleEl.textContent = [
          'html[data-dream-skin="active"] [data-dream-part-hover] { outline: 2px dashed #4a9eff !important; outline-offset: -2px !important; cursor: crosshair !important; }',
          'html[data-dream-skin="active"] [data-dream-part-highlight] { outline: 2px solid #4a9eff !important; outline-offset: -2px !important; box-shadow: inset 0 0 0 9999px rgba(74, 158, 255, 0.14), 0 0 0 2px rgba(74, 158, 255, 0.30) !important; }',
        ].join("\n");
        (document.head || document.documentElement).appendChild(pickerStyleEl);
      };

      const clearHighlight = () => {
        if (highlightTimer) { clearTimeout(highlightTimer); highlightTimer = null; }
        for (const el of document.querySelectorAll("[data-dream-part-highlight]")) {
          el.removeAttribute("data-dream-part-highlight");
        }
        if (!pickActive && pickerPillEl) pickerPillEl.style.display = "none";
      };

      const clearHover = () => {
        hoveredEl?.removeAttribute("data-dream-part-hover");
        hoveredEl = null;
        hoveredLeaf = null;
        pickChain = [];
        pickDepth = 0;
        if (pickerPillEl) pickerPillEl.style.display = "none";
      };

      const collectPartChain = (node) => {
        const chain = [];
        let cur = node instanceof Element ? node.closest?.(`[${PART_ATTR}]`) : null;
        while (cur) {
          const part = cur.getAttribute(PART_ATTR);
          if (part && Object.hasOwn(PART_LABELS, part)) {
            chain.push({ el: cur, part });
          }
          cur = cur.parentElement?.closest?.(`[${PART_ATTR}]`) || null;
        }
        return chain;
      };

      const showPill = (part, x, y, hasParent) => {
        if (!pickerPillEl) {
          pickerPillEl = document.createElement("div");
          pickerPillEl.setAttribute("data-dream-native-picker-pill", "1");
          pickerPillEl.style.cssText = [
            "position:fixed", "z-index:2147483647", "pointer-events:none",
            "padding:4px 9px", "border-radius:7px", "font:600 12px/1.35 -apple-system,BlinkMacSystemFont,sans-serif",
            "color:#fff", "background:rgba(16,20,28,0.92)", "border:1px solid rgba(74,158,255,0.65)",
            "box-shadow:0 4px 16px rgba(0,0,0,0.35)", "white-space:nowrap", "display:none",
          ].join(";");
          document.body.appendChild(pickerPillEl);
        }
        const hint = hasParent
          ? (zh ? "点击选中 · Tab 选上层 · ⌥点击展开菜单 · Esc 取消" : "Click · Tab parent · ⌥+Click interact · Esc")
          : (zh ? "点击选中 · ⌥点击展开菜单 · Esc 取消" : "Click · ⌥+Click interact · Esc");
        pickerPillEl.textContent = `${PART_LABELS[part]} (${part}) · ${hint}`;
        pickerPillEl.style.transform = "";
        pickerPillEl.style.display = "block";
        const px = Math.min(Math.max(8, x + 12), Math.max(8, window.innerWidth - 360));
        const py = y > 44 ? y - 34 : y + 16;
        pickerPillEl.style.left = `${px}px`;
        pickerPillEl.style.top = `${py}px`;
      };

      const applyHoveredCandidate = (x, y) => {
        const hit = pickChain[pickDepth];
        if (!hit) { clearHover(); return; }
        if (hoveredEl !== hit.el) {
          hoveredEl?.removeAttribute("data-dream-part-hover");
          hoveredEl = hit.el;
          hoveredEl.setAttribute("data-dream-part-hover", "1");
        }
        showPill(hit.part, x, y, pickChain.length > 1);
      };

      const onPickMove = (event) => {
        if (!pickActive) return;
        lastPointerX = event.clientX;
        lastPointerY = event.clientY;
        const targetEl = event.target instanceof Element ? event.target : null;
        if (!targetEl) { clearHover(); return; }
        if (targetEl !== hoveredLeaf || !pickChain.length) {
          hoveredLeaf = targetEl;
          pickChain = collectPartChain(targetEl);
          pickDepth = 0;
        }
        applyHoveredCandidate(lastPointerX, lastPointerY);
      };

      const stopPick = () => {
        if (!pickActive) return;
        pickActive = false;
        clearHover();
        window.removeEventListener("mousemove", onPickMove, true);
        window.removeEventListener("mousedown", onPickBlock, true);
        window.removeEventListener("pointerdown", onPickBlock, true);
        window.removeEventListener("click", onPickClick, true);
        window.removeEventListener("keydown", onPickKey, true);
      };

      const onPickBlock = (event) => {
        if (!pickActive) return;
        if (event.altKey) {
          setTimeout(() => { if (pickActive) refreshParts(); }, 180);
          return;
        }
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation?.();
      };

      const onPickClick = (event) => {
        if (!pickActive) return;
        if (event.altKey) {
          setTimeout(() => { if (pickActive) refreshParts(); }, 180);
          return;
        }
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation?.();
        const hit = (hoveredEl && pickChain[pickDepth]?.el === hoveredEl)
          ? pickChain[pickDepth]
          : collectPartChain(event.target)[0] || null;
        stopPick();
        if (hit) {
          pendingMessage = { kind: "picked", part: hit.part };
          highlightPart(hit.part);
        } else {
          pendingMessage = { kind: "pick-cancelled" };
        }
      };

      const onPickKey = (event) => {
        if (!pickActive) return;
        if (event.key === "Escape") {
          event.preventDefault();
          event.stopPropagation();
          stopPick();
          pendingMessage = { kind: "pick-cancelled" };
          return;
        }
        if (event.key === "Tab" && pickChain.length > 1) {
          event.preventDefault();
          event.stopPropagation();
          pickDepth = event.shiftKey
            ? (pickDepth - 1 + pickChain.length) % pickChain.length
            : (pickDepth + 1) % pickChain.length;
          applyHoveredCandidate(lastPointerX, lastPointerY);
        }
      };

      const highlightPart = (part) => {
        clearHighlight();
        if (!part || !Object.hasOwn(PART_LABELS, part)) return;
        refreshParts();
        ensurePickerStyle();
        let count = 0;
        for (const el of document.querySelectorAll(`[${PART_ATTR}="${part}"]`)) {
          if (el.hidden || el.getAttribute?.("aria-hidden") === "true") continue;
          el.setAttribute("data-dream-part-highlight", "1");
          count += 1;
        }
        if (!pickerPillEl) {
          pickerPillEl = document.createElement("div");
          pickerPillEl.setAttribute("data-dream-native-picker-pill", "1");
          pickerPillEl.style.cssText = [
            "position:fixed", "z-index:2147483647", "pointer-events:none",
            "padding:5px 12px", "border-radius:8px", "font:600 12px/1.35 -apple-system,BlinkMacSystemFont,sans-serif",
            "color:#fff", "background:rgba(16,20,28,0.92)", "border:1px solid rgba(74,158,255,0.75)",
            "box-shadow:0 6px 20px rgba(0,0,0,0.38)", "white-space:nowrap", "display:none",
          ].join(";");
          document.body.appendChild(pickerPillEl);
        }
        const label = PART_LABELS[part];
        pickerPillEl.textContent = count > 0
          ? (zh ? `已高亮：${label} (${part}) · 当前页面 ${count} 处` : `Highlighted: ${label} (${part}) · ${count} matched`)
          : (zh ? `「${label}」当前页面暂无匹配，切换到对应页面后生效` : `“${label}” is not visible on this Codex page`);
        pickerPillEl.style.left = "50%";
        pickerPillEl.style.top = "56px";
        pickerPillEl.style.transform = "translateX(-50%)";
        pickerPillEl.style.display = "block";
        highlightTimer = setTimeout(() => {
          if (pickerPillEl) pickerPillEl.style.transform = "";
          clearHighlight();
        }, 2200);
      };

      const setPickMode = (active) => {
        if (active) {
          if (pickActive) return;
          refreshParts();
          ensurePickerStyle();
          pickActive = true;
          window.addEventListener("mousemove", onPickMove, true);
          window.addEventListener("mousedown", onPickBlock, true);
          window.addEventListener("pointerdown", onPickBlock, true);
          window.addEventListener("click", onPickClick, true);
          window.addEventListener("keydown", onPickKey, true);
        } else {
          stopPick();
        }
      };

      const finish = (saved = false) => {
        if (!alive) return;
        alive = false;
        stopPick();
        clearHighlight();
        pickerStyleEl?.remove();
        pickerStyleEl = null;
        pickerPillEl?.remove();
        pickerPillEl = null;
        if (activeAppearanceEditor === editor) activeAppearanceEditor = null;
        if (!saved && window[STATE_KEY]?.installToken === installToken && !window[DISABLED_KEY]) {
          appearanceEntry = baseline;
          appearanceOverrides = baseline.appearanceOverrides ?? {};
          currentCommunityCssText = baselineCommunityCss;
          applyProjectedStyle();
          applyRootState(document.documentElement);
        }
      };
      const check = () => {
        if (alive && (window[STATE_KEY] !== state || state.themeId !== config.themeID
          || state.revision !== config.revision || state.appearanceEditor !== editor
          || editor.token !== token || window[DISABLED_KEY] || Date.now() - lastPoll > 30000)) finish();
        return alive;
      };
      const editor = {
        token,
        check,
        takeMessage() {
          if (!check()) return null;
          lastPoll = Date.now();
          const msg = pendingMessage;
          pendingMessage = null;
          return msg;
        },
        preview(entry) {
          if (!check()) return false;
          const draft = copyAppearanceEntry(entry);
          if (!draft) return false;
          appearanceEntry = draft;
          appearanceOverrides = draft.appearanceOverrides ?? {};
          applyRootState(document.documentElement);
          return true;
        },
        previewCss(runtimeSource) {
          if (!check() || typeof runtimeSource !== "string") return false;
          currentCommunityCssText = runtimeSource.length > 0
            ? `\n${applyPredicateOptimizations(adaptCommunityCss(runtimeSource))}\n`
            : "";
          applyProjectedStyle();
          refreshParts();
          return true;
        },
        setPickMode(active) {
          if (!check() || typeof active !== "boolean") return false;
          setPickMode(active);
          return true;
        },
        highlightPart(part) {
          if (!check()) return false;
          if (part !== null && (typeof part !== "string" || !Object.hasOwn(PART_LABELS, part))) return false;
          highlightPart(part);
          return true;
        },
        resolveSave(result) { if (check() && result?.saved === true) finish(true); },
        close() { finish(); },
      };
      activeAppearanceEditor = editor;
      state.appearanceEditor = editor;
      return true;
    }
    config = { token: config.token, themeID: config.themeID, revision: config.revision, language: config.language };
    activeAppearanceEditor?.close();
    const baseline = appearanceEntry;
    const initialClone = copyAppearanceEntry(initial);
    let draft = copyAppearanceEntry(initial);
    let alive = true;
    let pending = false;
    let message = null;
    let lastPoll = Date.now();
    let heartbeat = null;
    let mode = "pick";
    let picked = null;
    let hoveredPart = null;
    let collapsed = false;
    let dockSide = "right";
    let draggedPos = null;
    const openGroups = { surface: true, wallpaper: true, colors: true };
    const text = (english, chinese) => config.language === "zh" ? chinese : english;
    const themeDisplayName = String(THEME.name || config.themeID || "Codex Dream Skin").slice(0, 80);
    const stableStringify = (value) => {
      if (!value || typeof value !== "object" || Array.isArray(value)) return JSON.stringify(value);
      const out = {};
      for (const key of Object.keys(value).sort()) {
        if (value[key] !== undefined) out[key] = value[key];
      }
      return JSON.stringify(out, (_k, v) => {
        if (!v || typeof v !== "object" || Array.isArray(v)) return v;
        const sorted = {};
        for (const k of Object.keys(v).sort()) if (v[k] !== undefined) sorted[k] = v[k];
        return sorted;
      });
    };
    const initialSignature = stableStringify(initialClone);
    const isDirty = () => stableStringify(draft) !== initialSignature;
    const hasAnyOverride = () => Object.keys(draft).length > 0;
    const PRESET_NAMES = {
      author: ["Author's preset", "作者自用"],
      "hacker-green": ["Hacker Green", "黑客绿"],
      "heavy-frost": ["Heavy frost", "重磨砂"],
      "night-glaze": ["Night glaze", "暗夜釉色"],
      "readability-first": ["Readability first", "可读优先"],
      "true-color": ["True color", "原色直出"],
      "purple-mood": ["Purple Mood", "紫色心情"],
    };
    const AREAS = [
      ["global", "Global", "全局"],
      ["sidebar", "Sidebar", "侧栏"],
      ["message", "Messages", "消息"],
      ["composer", "Composer", "输入框"],
      ["menu", "Menus", "菜单"],
    ];
    const areaLabel = (key) => {
      const hit = AREAS.find(([id]) => id === key);
      return hit ? text(hit[1], hit[2]) : key;
    };
    const host = document.createElement("div");
    host.setAttribute("data-dream-appearance-editor", "");
    host.lang = config.language;
    const shadow = host.attachShadow({ mode: "open" });
    const make = (tag, parent, content, attributes = {}) => {
      const node = document.createElement(tag);
      for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
      if (content) node.textContent = content;
      parent.appendChild(node);
      return node;
    };
    const svgIcon = (paths, size = 14) => {
      const ns = "http://www.w3.org/2000/svg";
      const svg = document.createElementNS(ns, "svg");
      svg.setAttribute("width", String(size));
      svg.setAttribute("height", String(size));
      svg.setAttribute("viewBox", "0 0 16 16");
      svg.setAttribute("fill", "none");
      svg.setAttribute("stroke", "currentColor");
      svg.setAttribute("stroke-width", "1.45");
      svg.setAttribute("stroke-linecap", "round");
      svg.setAttribute("stroke-linejoin", "round");
      svg.setAttribute("aria-hidden", "true");
      for (const d of paths) {
        const p = document.createElementNS(ns, "path");
        p.setAttribute("d", d);
        svg.appendChild(p);
      }
      return svg;
    };
    const ICONS = {
      pick: ["M3 2.5L12.5 8L8.2 9.2L6.5 13.5L3 2.5Z"],
      interact: ["M5.5 2.5V8.5", "M5.5 5.5C5.5 4.7 6.1 4.2 6.8 4.2C7.5 4.2 8 4.7 8 5.5V8.2", "M8 6.2C8 5.4 8.6 5 9.3 5C10 5 10.5 5.5 10.5 6.2V8.4", "M10.5 7C10.5 6.3 11.1 5.9 11.7 5.9C12.4 5.9 12.9 6.4 12.9 7.1V10.2C12.9 12.3 11.3 13.8 9.2 13.8H7.8C6.2 13.8 5 12.9 4.2 11.5L2.9 9.2C2.6 8.6 2.9 7.8 3.6 7.6C4.2 7.4 4.8 7.8 5.1 8.3L5.5 9"],
      dockLeft: ["M2.5 3.5H13.5V12.5H2.5Z", "M6 3.5V12.5"],
      dockRight: ["M2.5 3.5H13.5V12.5H2.5Z", "M10 3.5V12.5"],
      collapse: ["M4.5 9.5L8 6L11.5 9.5"],
      expand: ["M4.5 6.5L8 10L11.5 6.5"],
      close: ["M4.5 4.5L11.5 11.5", "M11.5 4.5L4.5 11.5"],
      reset: ["M3.5 6.5H10C11.65 6.5 13 7.85 13 9.5C13 11.15 11.65 12.5 10 12.5H6", "M6 4L3.5 6.5L6 9"],
    };
    const style = make("style", shadow);
    style.textContent = `
      :host {
        all: initial;
        color-scheme: light dark;
        --editor-bg: light-dark(rgba(249, 250, 252, 0.92), rgba(26, 28, 34, 0.90));
        --editor-surface: light-dark(rgba(255, 255, 255, 0.88), rgba(255, 255, 255, 0.055));
        --editor-surface-hover: light-dark(rgba(0, 0, 0, 0.055), rgba(255, 255, 255, 0.10));
        --editor-segment-bg: light-dark(rgba(0, 0, 0, 0.065), rgba(255, 255, 255, 0.08));
        --editor-segment-active: light-dark(#ffffff, rgba(255, 255, 255, 0.16));
        --editor-ink: light-dark(#15181e, #f2f4f8);
        --editor-muted: light-dark(#566070, #a2acb9);
        --editor-faint: light-dark(#768090, #7c8696);
        --editor-accent: light-dark(#006ee6, #0a6fe0);
        --editor-accent-track: light-dark(#0071e3, #3b93ff);
        --editor-accent-ink: #ffffff;
        --editor-focus: light-dark(#006ee6, #5ca7ff);
        --editor-danger: light-dark(#c62828, #ff7b82);
        --editor-danger-bg: light-dark(rgba(198, 40, 40, 0.09), rgba(255, 105, 114, 0.14));
        --editor-warn: light-dark(#b25e09, #ffba52);
        --editor-edge: light-dark(rgba(15, 23, 42, 0.11), rgba(255, 255, 255, 0.11));
        --editor-edge-strong: light-dark(rgba(15, 23, 42, 0.19), rgba(255, 255, 255, 0.20));
        --editor-track: light-dark(rgba(15, 23, 42, 0.22), rgba(255, 255, 255, 0.26));
        --editor-shadow: light-dark(0 18px 44px rgba(15, 23, 42, 0.18), 0 22px 54px rgba(0, 0, 0, 0.52));
        --editor-thumb-shadow: 0 1px 3px rgba(0, 0, 0, 0.32), 0 0 0 0.5px rgba(0, 0, 0, 0.18);
        font: 12.5px/1.42 -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
        color: var(--editor-ink);
        accent-color: var(--editor-accent-track);
        -webkit-font-smoothing: antialiased;
      }
      :host([data-studio-theme="dark"]) { color-scheme: only dark; }
      :host([data-studio-theme="light"]) { color-scheme: only light; }
      * { box-sizing: border-box; }
      .sr-only {
        position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px;
        overflow: hidden; clip: rect(0, 0, 0, 0); white-space: nowrap; border: 0;
      }
      .panel, dialog {
        color: var(--editor-ink);
        accent-color: var(--editor-accent-track);
        background: var(--editor-bg);
        border: 1px solid var(--editor-edge);
        box-shadow: var(--editor-shadow);
        backdrop-filter: blur(24px) saturate(165%);
        -webkit-backdrop-filter: blur(24px) saturate(165%);
        font: inherit;
      }
      .panel {
        position: fixed;
        top: 14px;
        right: 14px;
        left: auto;
        margin: 0;
        width: min(352px, calc(100vw - 24px));
        max-height: calc(100dvh - 28px);
        border-radius: 14px;
        overflow: hidden;
        padding: 0;
      }
      .panel[data-dock="left"] { left: 14px; right: auto; }
      .panel:not([popover]), .panel:popover-open {
        display: flex;
        flex-direction: column;
      }
      .panel[data-collapsed="true"] {
        width: min(292px, calc(100vw - 24px));
        max-height: none;
      }
      .panel[data-collapsed="true"] .studio-chrome,
      .panel[data-collapsed="true"] .studio-scroll,
      .panel[data-collapsed="true"] .studio-footer { display: none; }
      .panel:not([data-collapsed="true"]) .mini-bar { display: none; }

      .studio-header {
        display: flex;
        align-items: center;
        gap: 8px;
        padding: 10px 12px 9px 14px;
        border-bottom: 1px solid var(--editor-edge);
        cursor: grab;
        flex-shrink: 0;
        user-select: none;
      }
      .studio-header:active { cursor: grabbing; }
      .title-wrap {
        min-width: 0;
        flex: 1;
        display: grid;
        gap: 1px;
      }
      .title-row {
        display: flex;
        align-items: center;
        gap: 6px;
        min-width: 0;
      }
      .title-wrap h2 {
        margin: 0;
        font-size: 13px;
        font-weight: 600;
        letter-spacing: -0.01em;
        line-height: 1.25;
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
      }
      .dirty-dot {
        width: 6.5px;
        height: 6.5px;
        border-radius: 999px;
        background: var(--editor-warn);
        flex-shrink: 0;
        opacity: 0;
        transition: opacity 150ms ease;
      }
      .dirty-dot[data-dirty="true"] { opacity: 1; }
      .title-meta {
        margin: 0;
        font-size: 11px;
        color: var(--editor-muted);
        display: flex;
        align-items: center;
        gap: 5px;
        min-width: 0;
      }
      .theme-name {
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
      }
      .part-chip {
        flex-shrink: 0;
        font-size: 10.5px;
        font-weight: 500;
        padding: 1px 6px;
        border-radius: 999px;
        background: var(--editor-segment-bg);
        color: var(--editor-ink);
      }
      .chrome-actions {
        display: flex;
        align-items: center;
        gap: 3px;
        flex-shrink: 0;
      }
      .icon-btn {
        display: inline-flex;
        align-items: center;
        justify-content: center;
        width: 26px;
        height: 26px;
        padding: 0;
        border: 0;
        border-radius: 7px;
        background: transparent;
        color: var(--editor-muted);
        cursor: pointer;
        transition: background-color 140ms ease, color 140ms ease;
      }
      .icon-btn:hover:not(:disabled) {
        background: var(--editor-surface-hover);
        color: var(--editor-ink);
      }

      .mini-bar {
        display: flex;
        align-items: center;
        gap: 6px;
        padding: 7px 10px 8px;
        flex-wrap: nowrap;
      }
      .mini-bar .mini-btn {
        min-height: 26px;
        padding: 3px 9px;
        font-size: 11.5px;
        border-radius: 7px;
      }
      .mini-bar .mini-spacer { flex: 1; }

      .studio-chrome {
        padding: 9px 12px 8px;
        display: grid;
        gap: 7px;
        border-bottom: 1px solid var(--editor-edge);
        flex-shrink: 0;
      }
      .segmented {
        display: grid;
        grid-template-columns: 1fr 1fr;
        gap: 2px;
        padding: 2px;
        border-radius: 8px;
        background: var(--editor-segment-bg);
      }
      .segmented button {
        display: inline-flex;
        align-items: center;
        justify-content: center;
        gap: 5px;
        min-height: 26px;
        padding: 3px 8px;
        border: 0;
        border-radius: 6.5px;
        background: transparent;
        color: var(--editor-muted);
        font-size: 12px;
        font-weight: 500;
        cursor: pointer;
        user-select: none;
        transition: background-color 150ms ease, color 150ms ease, box-shadow 150ms ease;
      }
      .segmented button:hover:not(:disabled):not([aria-pressed="true"]) {
        color: var(--editor-ink);
      }
      .segmented button[aria-pressed="true"] {
        background: var(--editor-segment-active);
        color: var(--editor-ink);
        box-shadow: 0 1px 3px rgba(0, 0, 0, 0.18);
      }
      .mode-hint {
        margin: 0;
        font-size: 11px;
        line-height: 1.38;
        color: var(--editor-muted);
      }
      .part-tabs {
        display: flex;
        align-items: center;
        gap: 2px;
        padding: 2px;
        border-radius: 8px;
        background: var(--editor-segment-bg);
      }
      .part-tabs button {
        flex: 1 0 auto;
        min-height: 25px;
        padding: 3px 6px;
        border: 0;
        border-radius: 6px;
        background: transparent;
        color: var(--editor-muted);
        font-size: 11px;
        font-weight: 500;
        cursor: pointer;
        white-space: nowrap;
        text-align: center;
        user-select: none;
        transition: background-color 140ms ease, color 140ms ease, box-shadow 140ms ease;
      }
      .part-tabs button:hover:not(:disabled):not([aria-pressed="true"]) {
        color: var(--editor-ink);
      }
      .part-tabs button[aria-pressed="true"] {
        background: var(--editor-segment-active);
        color: var(--editor-ink);
        box-shadow: 0 1px 2px rgba(0, 0, 0, 0.16);
      }
      @media (max-width: 380px) {
        .part-tabs { flex-wrap: wrap; }
      }
      .preset-row {
        display: flex;
        align-items: center;
        gap: 6px;
      }
      .preset-row label {
        font-size: 11.5px;
        color: var(--editor-muted);
        flex-shrink: 0;
      }
      .preset-row select {
        flex: 1;
        min-width: 0;
        min-height: 26px;
        padding: 3px 8px;
        font-size: 12px;
      }

      .studio-scroll {
        flex: 1 1 auto;
        min-height: 120px;
        overflow-y: auto;
        overscroll-behavior: contain;
        padding: 10px 12px 12px;
        scrollbar-color: var(--editor-edge-strong) transparent;
        scrollbar-width: auto;
      }
      .fields {
        display: grid;
        gap: 10px;
      }
      .group {
        border: 1px solid var(--editor-edge);
        border-radius: 10px;
        background: var(--editor-surface);
        overflow: hidden;
      }
      .group > summary {
        list-style: none;
        display: flex;
        align-items: center;
        gap: 6px;
        padding: 8px 10px;
        font-size: 11.5px;
        font-weight: 600;
        color: var(--editor-ink);
        cursor: pointer;
        user-select: none;
      }
      .group > summary::-webkit-details-marker { display: none; }
      .group > summary::before {
        content: "";
        width: 10px;
        height: 10px;
        flex-shrink: 0;
        background: currentColor;
        opacity: 0.65;
        clip-path: polygon(25% 15%, 80% 50%, 25% 85%);
        transition: rotate 180ms ease;
        rotate: 0deg;
      }
      .group[open] > summary::before { rotate: 90deg; }
      .group > summary:hover { background: var(--editor-surface-hover); }
      .group::details-content {
        interpolate-size: allow-keywords;
        overflow: clip;
        contain: layout;
      }
      .group:not([open])::details-content { block-size: 0; }
      @media (prefers-reduced-motion: no-preference) {
        .group::details-content {
          transition: block-size 180ms ease, content-visibility 180ms ease allow-discrete;
        }
      }
      .group-body {
        display: grid;
        border-top: 1px solid var(--editor-edge);
      }
      .row {
        padding: 7px 10px;
        display: grid;
        gap: 4px;
      }
      .row + .row { border-top: 1px solid var(--editor-edge); }
      .row-inline {
        display: flex;
        align-items: center;
        justify-content: space-between;
        gap: 8px;
      }
      .row-label {
        font-size: 12px;
        color: var(--editor-ink);
        min-width: 0;
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
      }
      .row-right {
        display: flex;
        align-items: center;
        gap: 6px;
        flex-shrink: 0;
      }
      .value {
        font-size: 11.5px;
        color: var(--editor-muted);
        font-variant-numeric: tabular-nums;
      }
      .value[data-set="true"] { color: var(--editor-ink); }
      .reset {
        display: inline-flex;
        align-items: center;
        justify-content: center;
        min-height: 22px;
        padding: 1px 6px;
        border: 1px solid var(--editor-edge);
        border-radius: 5px;
        background: transparent;
        color: var(--editor-muted);
        font-size: 11px;
        cursor: pointer;
        user-select: none;
        transition: background-color 140ms ease, color 140ms ease;
      }
      .reset:hover:not(:disabled) {
        background: var(--editor-surface-hover);
        color: var(--editor-ink);
      }
      .reset:disabled { opacity: 0.32; cursor: default; }

      button, select, input {
        font: inherit;
        color: inherit;
        accent-color: var(--editor-accent);
      }
      select {
        min-height: 28px;
        padding: 4px 8px;
        border: 1px solid var(--editor-edge-strong);
        border-radius: 7px;
        background: var(--editor-surface);
        color: var(--editor-ink);
        cursor: pointer;
      }
      .btn {
        display: inline-flex;
        align-items: center;
        justify-content: center;
        gap: 5px;
        min-height: 29px;
        padding: 4px 12px;
        border: 1px solid var(--editor-edge-strong);
        border-radius: 7px;
        background: var(--editor-surface);
        color: var(--editor-ink);
        font-size: 12px;
        font-weight: 500;
        cursor: pointer;
        user-select: none;
        transition: background-color 140ms ease, opacity 140ms ease;
      }
      .btn:hover:not(:disabled) { background: var(--editor-surface-hover); }
      .btn.primary, .primary {
        background: var(--editor-accent);
        color: var(--editor-accent-ink);
        border-color: transparent;
      }
      .btn.primary:hover:not(:disabled), .primary:hover:not(:disabled) { filter: brightness(1.06); }
      .btn.danger {
        color: var(--editor-danger);
        border-color: transparent;
        background: var(--editor-danger-bg);
      }
      button:disabled, select:disabled, input:disabled { opacity: 0.48; cursor: default; }
      :focus-visible { outline: 2px solid var(--editor-focus); outline-offset: 2px; }

      /* Brand-consistent native range slider with live track fill */
      input[type="range"] {
        --slider-track-size: 4px;
        --slider-thumb-size: 14px;
        --slider-track-color: var(--editor-track);
        --slider-fill-color: var(--editor-accent-track);
        --slider-thumb-color: #ffffff;
        --attr-min: 0;
        --attr-max: 100;
        --control-value: 0;
        --slider-progress: calc(progress(var(--control-value), var(--attr-min), var(--attr-max)) * 100%);
        appearance: none;
        -webkit-appearance: none;
        width: 100%;
        height: 24px;
        margin: 0;
        padding: 0;
        border: 0;
        background: transparent;
        cursor: pointer;
      }
      @supports not (opacity: progress(1, 0, 100)) {
        input[type="range"] {
          --slider-progress: calc((var(--control-value) - var(--attr-min)) / (var(--attr-max) - var(--attr-min)) * 100%);
        }
      }
      input[type="range"]::-webkit-slider-runnable-track {
        height: var(--slider-track-size);
        border-radius: 999px;
        background: linear-gradient(to right, var(--slider-fill-color) var(--slider-progress), var(--slider-track-color) var(--slider-progress));
      }
      input[type="range"]::-webkit-slider-thumb {
        -webkit-appearance: none;
        appearance: none;
        width: var(--slider-thumb-size);
        height: var(--slider-thumb-size);
        margin-top: calc((var(--slider-track-size) - var(--slider-thumb-size)) / 2);
        border-radius: 50%;
        border: 0;
        background: var(--slider-thumb-color);
        box-shadow: var(--editor-thumb-shadow);
      }
      input[type="range"]::-moz-range-track {
        height: var(--slider-track-size);
        border: 0;
        border-radius: 999px;
        background: var(--slider-track-color);
      }
      input[type="range"]::-moz-range-progress {
        height: var(--slider-track-size);
        border-radius: 999px;
        background: var(--slider-fill-color);
      }
      input[type="range"]::-moz-range-thumb {
        width: var(--slider-thumb-size);
        height: var(--slider-thumb-size);
        border: 0;
        border-radius: 50%;
        background: var(--slider-thumb-color);
        box-shadow: var(--editor-thumb-shadow);
      }
      input[type="range"]:focus-visible { outline: 2px solid var(--editor-focus); outline-offset: 2px; border-radius: 6px; }

      /* Compact color swatch */
      input[type="color"] {
        appearance: none;
        -webkit-appearance: none;
        width: 30px;
        height: 22px;
        padding: 0;
        border: 1px solid var(--editor-edge-strong);
        border-radius: 6px;
        background: transparent;
        cursor: pointer;
        overflow: hidden;
        flex-shrink: 0;
        transition: opacity 140ms ease;
      }
      input[type="color"][data-inherited="true"] {
        opacity: 0.42;
        border-style: dashed;
      }
      input[type="color"]::-webkit-color-swatch-wrapper { padding: 0; }
      input[type="color"]::-webkit-color-swatch { border: 0; border-radius: 5px; }
      input[type="color"]::-moz-color-swatch { border: 0; border-radius: 5px; }

      /* Apple-style native checkbox switch */
      .switch-label {
        display: flex;
        align-items: center;
        justify-content: space-between;
        gap: 10px;
        cursor: pointer;
        font-size: 12px;
        color: var(--editor-ink);
      }
      input[type="checkbox"].switch {
        appearance: none;
        -webkit-appearance: none;
        position: relative;
        width: 32px;
        height: 18px;
        margin: 0;
        border-radius: 999px;
        background: var(--editor-track);
        cursor: pointer;
        flex-shrink: 0;
        transition: background-color 160ms ease;
      }
      input[type="checkbox"].switch::before {
        content: "";
        position: absolute;
        top: 2px;
        left: 2px;
        width: 14px;
        height: 14px;
        border-radius: 50%;
        background: #ffffff;
        box-shadow: 0 1px 2px rgba(0, 0, 0, 0.28);
        transition: transform 160ms ease;
      }
      input[type="checkbox"].switch:checked { background: var(--editor-accent-track); }
      input[type="checkbox"].switch:checked::before { transform: translateX(14px); }

      .area-note {
        margin: 0;
        padding: 7px 10px;
        border-radius: 8px;
        background: var(--editor-segment-bg);
        font-size: 11px;
        color: var(--editor-muted);
        line-height: 1.4;
      }

      .studio-footer {
        padding: 9px 12px 11px;
        border-top: 1px solid var(--editor-edge);
        display: grid;
        gap: 8px;
        flex-shrink: 0;
      }
      .status {
        margin: 0;
        min-height: 1.45em;
        font-size: 11px;
        line-height: 1.4;
        color: var(--editor-muted);
        overflow-wrap: anywhere;
      }
      .status[data-error] {
        color: var(--editor-danger);
        background: var(--editor-danger-bg);
        padding: 6px 8px;
        border-radius: 7px;
      }
      .footer-actions {
        display: flex;
        align-items: center;
        justify-content: flex-end;
        gap: 8px;
      }

      .confirmation {
        max-width: min(360px, calc(100vw - 32px));
        border-radius: 14px;
        padding: 18px;
      }
      .confirmation[open] { display: grid; gap: 14px; }
      .confirmation h1 { margin: 0; font-size: 15px; font-weight: 600; line-height: 1.3; }
      .confirmation p { margin: 0; font-size: 12.5px; color: var(--editor-muted); line-height: 1.48; }
      .confirmation footer { display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 8px; }
      dialog:modal { overscroll-behavior: contain; }
      dialog::backdrop {
        background: rgba(0, 0, 0, 0.42);
        backdrop-filter: blur(4px);
        overflow: hidden;
        overscroll-behavior: contain;
      }
      ::selection { color: var(--editor-accent-ink); background: var(--editor-accent); }
      @media (forced-colors: active) {
        .panel, dialog, .group, .btn, select { border: 1px solid CanvasText; }
      }
      @media (max-height: 540px) {
        .studio-chrome { padding: 8px 10px 7px; gap: 6px; }
        .studio-scroll { padding: 8px 10px; }
        .studio-footer { padding: 7px 10px 8px; gap: 6px; }
      }
      @media (prefers-reduced-motion: reduce) {
        *, *::before { transition: none !important; }
      }
    `;

    const listeners = new AbortController();
    const button = (parent, label, action, attributes = {}, iconPaths = null, hideLabel = false) => {
      const control = make("button", parent, "", { type: "button", ...attributes });
      if (iconPaths) control.appendChild(svgIcon(iconPaths, 13));
      if (label) {
        if (hideLabel) make("span", control, label, { class: "sr-only" });
        else make("span", control, label);
      }
      control.addEventListener("click", () => { if (check()) action(); }, { signal: listeners.signal });
      return control;
    };

    const panel = make("section", shadow, "", {
      class: "panel",
      role: "dialog",
      "aria-labelledby": "editor-title",
      "data-dock": dockSide,
      "data-collapsed": "false",
    });

    // Header (draggable grip + theme identity + selected part pill + Dock / Collapse / Close)
    const header = make("header", panel, "", { class: "studio-header" });
    const titleWrap = make("div", header, "", { class: "title-wrap" });
    const titleRow = make("div", titleWrap, "", { class: "title-row" });
    make("h2", titleRow, text("Appearance Studio", "外观工作室"), { id: "editor-title" });
    const dirtyDot = make("span", titleRow, "", { class: "dirty-dot", "data-dirty": "false", "aria-hidden": "true" });
    const titleMeta = make("p", titleWrap, "", { class: "title-meta" });
    make("span", titleMeta, themeDisplayName, { class: "theme-name", title: themeDisplayName });
    const partChip = make("span", titleMeta, areaLabel("global"), { class: "part-chip", id: "editor-part-chip" });

    const chromeActions = make("div", header, "", { class: "chrome-actions" });
    const dockButton = button(chromeActions, text("Move to left", "停靠左侧"), () => toggleDock(), {
      class: "icon-btn",
      id: "editor-dock",
      title: text("Switch dock side", "切换停靠位置"),
    }, ICONS.dockLeft, true);
    const collapseButton = button(chromeActions, text("Collapse", "收起面板"), () => setCollapsed(!collapsed), {
      class: "icon-btn",
      id: "editor-collapse",
      "aria-expanded": "true",
      title: text("Collapse panel", "收起面板"),
    }, ICONS.collapse, true);
    button(chromeActions, text("Close", "关闭"), () => requestClose(), {
      class: "icon-btn",
      id: "editor-close",
      title: text("Close (Esc)", "关闭 (Esc)"),
    }, ICONS.close, true);

    // Mode segmented bar + 5-part pill selector + Preset selector
    const studioChrome = make("div", panel, "", { class: "studio-chrome" });
    const modes = make("div", studioChrome, "", { class: "segmented", role: "group", "aria-label": text("Interaction mode", "交互模式") });
    const pickButton = button(modes, text("Pick a part", "选择部件"), () => setMode("pick"), {}, ICONS.pick);
    const interactButton = button(modes, text("Try the app", "体验应用"), () => setMode("interact"), {}, ICONS.interact);
    const hint = make("p", studioChrome, "", { class: "mode-hint" });

    // Accessible native select kept in sync with 1-click visual part tabs
    const area = make("select", studioChrome, "", { id: "editor-area", class: "sr-only", tabindex: "-1", "aria-hidden": "true" });
    const partTabs = make("div", studioChrome, "", { class: "part-tabs", role: "group", "aria-label": text("Appearance area", "外观区域") });
    const tabButtons = new Map();
    for (const [val, english, chinese] of AREAS) {
      make("option", area, text(english, chinese), { value: val });
      const tb = button(partTabs, text(english, chinese), () => {
        if (pending || area.value === val) return;
        area.value = val;
        clearPick();
        syncAreaChrome();
        renderFields();
      }, { "data-area": val, "aria-pressed": String(val === "global") });
      tabButtons.set(val, tb);
    }

    const presetRow = make("div", studioChrome, "", { class: "preset-row" });
    make("label", presetRow, text("Preset", "内置预设"), { for: "editor-preset" });
    const presetSelect = make("select", presetRow, "", { id: "editor-preset" });
    make("option", presetSelect, text("Custom / Theme", "自定义 / 跟随主题"), { value: "" });
    for (const key of Object.keys(appearancePresets)) {
      const names = PRESET_NAMES[key];
      make("option", presetSelect, names ? text(names[0], names[1]) : key, { value: key });
    }
    const resetAllButton = button(presetRow, text("Reset all", "全部继承"), () => {
      if (pending || !hasAnyOverride()) return;
      draft = {};
      customize();
      preview();
      renderFields();
      syncChrome();
    }, { class: "reset", id: "editor-reset-all", title: text("Reset all overrides to theme defaults", "清除全部覆盖并恢复主题默认") });

    // Scrollable fields container
    const scrollArea = make("div", panel, "", { class: "studio-scroll" });
    const fields = make("div", scrollArea, "", { class: "fields" });

    // Sticky footer (status + Cancel / Save)
    const footer = make("footer", panel, "", { class: "studio-footer" });
    const status = make("p", footer, text("Preview only. Save applies these settings locally.", "当前仅为预览，保存后写入本机设置。"), {
      class: "status",
      role: "status",
      "aria-live": "polite",
    });
    const actions = make("div", footer, "", { class: "footer-actions" });
    button(actions, text("Cancel", "取消"), () => requestClose(), { class: "btn" });
    const saveButton = button(actions, text("Save", "保存"), () => save(), { class: "btn primary" });

    // Collapsed mini floating bar (placed after main controls in DOM so visible main buttons match first)
    const miniBar = make("div", panel, "", { class: "mini-bar" });
    const miniModeBtn = button(miniBar, text("Try the app", "体验应用"), () => setMode(mode === "pick" ? "interact" : "pick"), {
      class: "btn mini-btn",
      id: "editor-mini-mode",
    });
    make("span", miniBar, "", { class: "mini-spacer" });
    const miniSaveBtn = button(miniBar, text("Save", "保存"), () => save(), {
      class: "btn primary mini-btn",
      id: "editor-mini-save",
    });

    // Native modal confirmation dialog (no role="dialog"/aria-modal per HTML dialog spec)
    const confirmation = make("dialog", shadow, "", {
      class: "confirmation",
      closedby: "none",
      "aria-labelledby": "editor-confirm-title",
      "aria-describedby": "editor-confirm-description",
    });
    make("h1", confirmation, text("Save your changes?", "保存更改？"), { id: "editor-confirm-title" });
    make("p", confirmation, text("Your preview has unsaved changes. Save them, discard them, or keep editing.",
      "预览中有尚未保存的更改。可以保存、放弃更改或继续编辑。"), { id: "editor-confirm-description" });
    const confirmActions = make("footer", confirmation);
    button(confirmActions, text("Discard", "放弃更改"), () => finish(false), { class: "btn danger" });
    button(confirmActions, text("Continue editing", "继续编辑"), () => confirmation.close(), { class: "btn", autofocus: "" });
    button(confirmActions, text("Save", "保存"), () => { confirmation.close(); save(); }, { class: "btn primary" });

    // Clean, non-intrusive hover & picked highlight rules inside host page
    const pickerStyle = document.createElement("style");
    pickerStyle.textContent = [
      'html[data-dream-skin="active"] [data-dream-editor-hover]:not([data-dream-editor-picked]) { outline: 1.5px dashed rgba(76, 157, 255, 0.72) !important; outline-offset: -2px !important; }',
      'html[data-dream-skin="active"] [data-dream-editor-picked] { outline: 2px solid #4588ed !important; outline-offset: -2px !important; }',
    ].join("\n");

    const clearHover = () => { hoveredPart?.removeAttribute("data-dream-editor-hover"); hoveredPart = null; };
    const clearPick = () => {
      clearHover();
      picked?.removeAttribute("data-dream-editor-picked");
      picked = null;
    };

    const syncPanelTheme = () => {
      const shell = resolvedShell();
      host.setAttribute("data-studio-theme", shell);
    };

    const panelMetrics = () => {
      const width = panel.offsetWidth || (collapsed ? 292 : Math.min(352, Math.max(240, window.innerWidth - 24)));
      const height = panel.offsetHeight || (collapsed ? 84 : Math.min(620, Math.max(240, window.innerHeight - 28)));
      const left = draggedPos ? draggedPos.x : (dockSide === "right" ? Math.max(12, window.innerWidth - width - 16) : 16);
      const top = draggedPos ? draggedPos.y : 16;
      return { width, height, left, top };
    };

    const spanText = (label, className = "") => {
      const node = document.createElement("span");
      if (className) node.className = className;
      node.textContent = label;
      return node;
    };

    const clampPanelToViewport = () => {
      if (!draggedPos) return;
      const metrics = panelMetrics();
      const maxX = Math.max(12, window.innerWidth - Math.max(metrics.width, 220) - 12);
      const maxY = Math.max(12, window.innerHeight - Math.max(metrics.height, 44) - 12);
      draggedPos.x = clamp(draggedPos.x, 12, maxX);
      draggedPos.y = clamp(draggedPos.y, 12, maxY);
      panel.style.left = `${Math.round(draggedPos.x)}px`;
      panel.style.top = `${Math.round(draggedPos.y)}px`;
      panel.style.right = "auto";
    };

    const toggleDock = () => {
      draggedPos = null;
      panel.style.left = "";
      panel.style.top = "";
      panel.style.right = "";
      dockSide = dockSide === "right" ? "left" : "right";
      panel.setAttribute("data-dock", dockSide);
      const lbl = dockSide === "right" ? text("Move to left", "停靠左侧") : text("Move to right", "停靠右侧");
      dockButton.title = lbl;
      dockButton.replaceChildren(
        svgIcon(dockSide === "right" ? ICONS.dockLeft : ICONS.dockRight, 13),
        spanText(lbl, "sr-only"),
      );
    };

    const setCollapsed = (next) => {
      collapsed = Boolean(next);
      panel.setAttribute("data-collapsed", String(collapsed));
      collapseButton.setAttribute("aria-expanded", String(!collapsed));
      const lbl = collapsed ? text("Expand", "展开面板") : text("Collapse", "收起面板");
      collapseButton.title = lbl;
      collapseButton.replaceChildren(
        svgIcon(collapsed ? ICONS.expand : ICONS.collapse, 13),
        spanText(lbl, "sr-only"),
      );
      if (collapsed) clearHover();
      clampPanelToViewport();
    };

    // Header drag support (stays strictly inside viewport; ignores clicks on chrome buttons)
    let dragOffset = null;
    header.addEventListener("pointerdown", (event) => {
      if (event.button !== 0 || event.target.closest("button") || pending) return;
      const metrics = panelMetrics();
      dragOffset = { dx: event.clientX - metrics.left, dy: event.clientY - metrics.top };
      header.setPointerCapture?.(event.pointerId);
    }, { signal: listeners.signal });
    header.addEventListener("pointermove", (event) => {
      if (!dragOffset) return;
      draggedPos = { x: event.clientX - dragOffset.dx, y: event.clientY - dragOffset.dy };
      clampPanelToViewport();
    }, { signal: listeners.signal });
    const stopDrag = () => { dragOffset = null; };
    header.addEventListener("pointerup", stopDrag, { signal: listeners.signal });
    header.addEventListener("pointercancel", stopDrag, { signal: listeners.signal });
    window.addEventListener("resize", () => clampPanelToViewport(), { signal: listeners.signal });

    const finish = (saved) => {
      if (!alive) return;
      alive = false;
      pending = false;
      message = saved ? null : { kind: "cancel" };
      listeners.abort();
      if (heartbeat) clearInterval(heartbeat);
      clearPick();
      if (confirmation.open) confirmation.close();
      if (typeof panel.hidePopover === "function" && panel.matches(":popover-open")) panel.hidePopover();
      host.remove();
      pickerStyle.remove();
      if (activeAppearanceEditor === editor) activeAppearanceEditor = null;
      if (!saved) {
        appearanceEntry = baseline;
        appearanceOverrides = baseline.appearanceOverrides ?? {};
        if (window[STATE_KEY]?.installToken === installToken && !window[DISABLED_KEY]) applyRootState(document.documentElement);
      }
    };

    const check = () => {
      const current = window[STATE_KEY];
      if (alive && (current !== state || current.themeId !== config.themeID || current.revision !== config.revision
        || current.appearanceEditor !== editor || editor.token !== config.token || window[DISABLED_KEY] || !host.isConnected
        || Date.now() - lastPoll > 30000)) finish(false);
      return alive;
    };

    const preview = () => {
      if (!check() || pending) return;
      appearanceEntry = draft;
      appearanceOverrides = draft.appearanceOverrides ?? {};
      applyRootState(document.documentElement);
      syncPanelTheme();
    };

    const syncAreaChrome = () => {
      const currentArea = area.value;
      partChip.textContent = areaLabel(currentArea);
      for (const [val, btn] of tabButtons) {
        btn.setAttribute("aria-pressed", String(val === currentArea));
      }
    };

    const syncChrome = () => {
      const dirty = isDirty();
      dirtyDot.setAttribute("data-dirty", String(dirty));
      presetSelect.value = typeof draft.appearancePreset === "string" && Object.hasOwn(appearancePresets, draft.appearancePreset)
        ? draft.appearancePreset : "";
      resetAllButton.disabled = pending || !hasAnyOverride();
      syncAreaChrome();
    };

    const customize = () => {
      delete draft.appearancePreset;
      delete draft.appearancePresetEditable;
      status.textContent = text("Unsaved preview", "尚未保存的预览");
      status.removeAttribute("data-error");
      syncChrome();
    };

    const controlSyncs = [];
    const renderFields = () => {
      fields.replaceChildren();
      controlSyncs.length = 0;

      const makeGroup = (groupKey, title) => {
        const details = make("details", fields, "", { class: "group", "data-group": groupKey });
        if (openGroups[groupKey] !== false) details.open = true;
        make("summary", details, title);
        details.addEventListener("toggle", () => { openGroups[groupKey] = details.open; }, { signal: listeners.signal });
        return make("div", details, "", { class: "group-body" });
      };

      const addRangeOrColor = (parent, group, key, label, maximum = 100, color = false) => {
        const row = make("div", parent, "", { class: "row" });
        const identifier = `editor-${key}`;
        const source = () => group ? draft[group]?.[key] : draft[key];

        if (color) {
          const top = make("div", row, "", { class: "row-inline" });
          make("label", top, label, { for: identifier, class: "row-label" });
          const right = make("div", top, "", { class: "row-right" });
          const output = make("span", right, "", { class: "value" });
          const input = make("input", right, "", { id: identifier, type: "color" });
          const reset = button(right, text("Inherit", "继承"), () => {
            if (pending) return;
            customize();
            if (group) {
              delete draft[group]?.[key];
              if (!Object.keys(draft[group] ?? {}).length) delete draft[group];
            } else delete draft[key];
            preview(); update(); syncChrome();
          }, { class: "reset", "aria-label": `${label}: ${text("inherit", "继承")}` });
          const update = () => {
            const val = source();
            input.value = String(val ?? "#000000");
            input.setAttribute("data-inherited", String(val === undefined));
            output.textContent = val === undefined ? text("Inherited", "已继承") : val.toUpperCase();
            output.setAttribute("data-set", String(val !== undefined));
            reset.disabled = pending || val === undefined;
          };
          input.addEventListener("input", () => {
            if (!check()) return;
            if (pending) { update(); return; }
            customize();
            if (group) (draft[group] ??= {})[key] = input.value;
            else draft[key] = input.value;
            preview(); update(); syncChrome();
          }, { signal: listeners.signal });
          controlSyncs.push(update);
          update();
          return;
        }

        const top = make("div", row, "", { class: "row-inline" });
        make("label", top, label, { for: identifier, class: "row-label" });
        const right = make("div", top, "", { class: "row-right" });
        const output = make("span", right, "", { class: "value" });
        const reset = button(right, text("Inherit", "继承"), () => {
          if (pending) return;
          customize();
          if (group) {
            delete draft[group]?.[key];
            if (!Object.keys(draft[group] ?? {}).length) delete draft[group];
          } else delete draft[key];
          preview(); update(); syncChrome();
        }, { class: "reset", "aria-label": `${label}: ${text("inherit", "继承")}` });
        const input = make("input", row, "", { id: identifier, type: "range", min: "0", max: String(maximum), step: "0.01" });
        const update = () => {
          const val = source();
          const num = val ?? 0;
          input.value = String(num);
          input.style.setProperty("--attr-min", "0");
          input.style.setProperty("--attr-max", String(maximum));
          input.style.setProperty("--control-value", String(num));
          output.textContent = val === undefined ? text("Inherited", "已继承") : `${val}${maximum === 60 ? " px" : "%"}`;
          output.setAttribute("data-set", String(val !== undefined));
          input.setAttribute("aria-valuetext", output.textContent);
          reset.disabled = pending || val === undefined;
        };
        input.addEventListener("input", () => {
          if (!check()) return;
          if (pending) { update(); return; }
          customize();
          const num = Number(input.value);
          if (group) (draft[group] ??= {})[key] = num;
          else draft[key] = num;
          if (group === "surfaceTransparency" || key === "transparency") {
            draft.followTheme = false;
            draft.transparencyEnabled = true;
          }
          preview();
          for (const fn of controlSyncs) fn();
          syncChrome();
        }, { signal: listeners.signal });
        controlSyncs.push(update);
        update();
      };

      const addSwitch = (parent, key, label, defaultValue, onToggle) => {
        const row = make("div", parent, "", { class: "row" });
        const identifier = `editor-${key}`;
        const wrap = make("label", row, "", { class: "switch-label", for: identifier });
        make("span", wrap, label);
        const input = make("input", wrap, "", { id: identifier, type: "checkbox", class: "switch" });
        const update = () => {
          const currentVal = draft[key];
          input.checked = currentVal === undefined ? defaultValue : Boolean(currentVal);
        };
        input.addEventListener("change", () => {
          if (!check()) return;
          if (pending) { update(); return; }
          customize();
          onToggle(input.checked);
          preview();
          for (const fn of controlSyncs) fn();
          syncChrome();
        }, { signal: listeners.signal });
        controlSyncs.push(update);
        update();
      };

      const addShellSelect = (parent) => {
        const row = make("div", parent, "", { class: "row" });
        const top = make("div", row, "", { class: "row-inline" });
        make("label", top, text("Appearance mode", "深浅外观"), { for: "editor-shell", class: "row-label" });
        const select = make("select", top, "", { id: "editor-shell" });
        for (const [val, en, zh] of [
          ["", "Theme default", "跟随主题"],
          ["auto", "Follow app", "跟随应用"],
          ["light", "Light", "浅色"],
          ["dark", "Dark", "深色"],
        ]) make("option", select, text(en, zh), { value: val });
        const update = () => { select.value = draft.appearanceOverrides?.shell ?? ""; };
        select.addEventListener("change", () => {
          if (!check()) return;
          if (pending) { update(); return; }
          customize();
          if (select.value) (draft.appearanceOverrides ??= {}).shell = select.value;
          else if (draft.appearanceOverrides) {
            delete draft.appearanceOverrides.shell;
            if (!Object.keys(draft.appearanceOverrides).length) delete draft.appearanceOverrides;
          }
          preview(); update(); syncChrome();
        }, { signal: listeners.signal });
        controlSyncs.push(update);
        update();
      };

      if (area.value === "global") {
        const surfaceGroup = makeGroup("surface", text("Surface & Mode", "表面透明度与模式"));
        addRangeOrColor(surfaceGroup, null, "transparency", text("Transparency", "透明度"));
        addSwitch(surfaceGroup, "transparencyEnabled", text("Enable transparency", "启用透明度"), true, (checked) => {
          if (!checked) draft.transparencyEnabled = false;
          else if (initialClone.transparencyEnabled !== undefined || draft.transparency !== undefined || draft.surfaceTransparency) {
            draft.transparencyEnabled = true;
          } else delete draft.transparencyEnabled;
        });
        addSwitch(surfaceGroup, "followTheme", text("Follow theme transparency", "透明度跟随主题"), false, (checked) => {
          if (checked) draft.followTheme = true;
          else if (initialClone.followTheme !== undefined) draft.followTheme = false;
          else delete draft.followTheme;
        });
        addShellSelect(surfaceGroup);

        const wallGroup = makeGroup("wallpaper", text("Wallpaper & Borders", "壁纸遮罩与边框"));
        addRangeOrColor(wallGroup, "appearanceOverrides", "overlayColor", text("Overlay color", "遮罩颜色"), 100, true);
        addRangeOrColor(wallGroup, "appearanceOverrides", "overlayOpacity", text("Overlay opacity", "遮罩不透明度"));
        addRangeOrColor(wallGroup, "appearanceOverrides", "borderOpacity", text("Border opacity", "边框浓度"));

        const colorGroup = makeGroup("colors", text("Text & Accent Colors", "文字与强调配色"));
        addRangeOrColor(colorGroup, "appearanceOverrides", "accentColor", text("Accent color", "强调色"), 100, true);
        addRangeOrColor(colorGroup, "appearanceOverrides", "textColor", text("Text color", "文字颜色"), 100, true);
        addRangeOrColor(colorGroup, "appearanceOverrides", "mutedColor", text("Muted text color", "次要文字颜色"), 100, true);
        addRangeOrColor(colorGroup, "appearanceOverrides", "caretColor", text("Caret color", "输入光标颜色"), 100, true);
      } else if (area.value === "menu") {
        const menuGroup = makeGroup("surface", text("Menus & Popovers", "弹出菜单与浮层"));
        addRangeOrColor(menuGroup, "appearanceOverrides", "menuColor", text("Menu color", "菜单底色"), 100, true);
        addRangeOrColor(menuGroup, "appearanceOverrides", "menuTransparency", text("Menu transparency", "菜单透明度"));
        addRangeOrColor(menuGroup, "appearanceOverrides", "menuBlur", text("Menu blur", "菜单模糊"), 60);
      } else {
        const partGroup = makeGroup("surface", areaLabel(area.value));
        addRangeOrColor(partGroup, "surfaceTransparency", area.value, text("Transparency", "透明度"));
        if (area.value === "message" || area.value === "composer") {
          addRangeOrColor(partGroup, "surfaceTransparency", `${area.value}Focused`, text("Focused transparency", "聚焦时透明度"));
        }
        if (area.value === "composer") {
          addRangeOrColor(partGroup, "appearanceOverrides", "composerColor", text("Composer color", "输入框底色"), 100, true);
          addRangeOrColor(partGroup, "appearanceOverrides", "composerBlur", text("Blur", "模糊"), 60);
        }
        if (draft.transparencyEnabled === false || draft.followTheme === true) {
          make("p", fields, draft.transparencyEnabled === false
            ? text("Global transparency is turned off. Dragging a slider re-enables it.", "全局透明度已关闭；拖动任意透明度滑块会自动重新启用。")
            : text("Follow theme transparency is on. Dragging a slider switches to custom transparency.", "当前开启了透明度跟随主题；拖动滑块会切换为自定义透明度。"),
            { class: "area-note" });
        }
      }
      syncChrome();
    };

    const setMode = (value) => {
      mode = value;
      clearPick();
      pickButton.setAttribute("aria-pressed", String(mode === "pick"));
      interactButton.setAttribute("aria-pressed", String(mode === "interact"));
      const miniLabel = mode === "pick" ? text("Try the app", "体验应用") : text("Pick a part", "选择部件");
      miniModeBtn.replaceChildren(spanText(miniLabel));
      hint.textContent = mode === "pick"
        ? text("Click a sidebar, message or composer to select it. Other controls work normally.", "点击侧栏、消息或输入框直接选中；其他控件正常工作。")
        : text("Use the app normally to inspect real hover and focus. Switch back to Pick to select parts.", "正常体验真实悬停与聚焦效果；切回选择部件可继续点选。");
    };

    const setPending = (value) => {
      pending = value;
      for (const node of shadow.querySelectorAll("button, input, select")) node.disabled = value;
      panel.setAttribute("aria-busy", String(value));
      const saveLabel = value ? text("Saving…", "正在保存…") : text("Save", "保存");
      saveButton.replaceChildren(spanText(saveLabel));
      miniSaveBtn.replaceChildren(spanText(saveLabel));
      if (!value) {
        for (const fn of controlSyncs) fn();
        syncChrome();
      }
    };

    const save = () => {
      if (!check() || pending) return;
      const entry = copyAppearanceEntry(draft);
      if (!entry) return;
      if (JSON.stringify(entry).length > 4096) return;
      message = { kind: "save", entry };
      setPending(true);
      status.removeAttribute("data-error");
      status.textContent = text("Waiting for the local app to save…", "等待本机应用确认保存…");
    };

    const requestClose = () => {
      if (pending) return;
      if (!isDirty()) finish(false);
      else if (!confirmation.open) confirmation.showModal();
    };

    const targetPart = (event) => {
      if (event.composedPath().includes(host)) return null;
      return event.composedPath().find((node) => partNodes.has(node)
        && ["sidebar", "message", "composer"].includes(node.getAttribute(PART_ATTR))) ?? null;
    };

    const onPointerHover = (event) => {
      if (!check() || mode !== "pick" || pending || confirmation.open || collapsed) {
        clearHover();
        return;
      }
      const target = targetPart(event);
      if (target === hoveredPart) return;
      clearHover();
      if (target) {
        hoveredPart = target;
        hoveredPart.setAttribute("data-dream-editor-hover", "");
      }
    };

    const pick = (event) => {
      if (!check() || mode !== "pick" || pending || confirmation.open) return;
      const target = targetPart(event);
      if (!target) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.type !== "click") return;
      clearPick();
      picked = target;
      picked.setAttribute("data-dream-editor-picked", "");
      area.value = target.getAttribute(PART_ATTR);
      if (collapsed) setCollapsed(false);
      syncAreaChrome();
      renderFields();
      status.removeAttribute("data-error");
      status.textContent = text("Selected: ", "已选择：") + areaLabel(area.value);
    };

    const editor = {
      token: config.token,
      takeMessage() { check(); if (alive) lastPoll = Date.now(); const next = message; message = null; return next; },
      resolveSave(result) {
        if (!check() || !pending || typeof result?.saved !== "boolean") return;
        message = null;
        if (result.saved) finish(true);
        else {
          setPending(false);
          if (collapsed) setCollapsed(false);
          status.setAttribute("data-error", "");
          status.textContent = typeof result.message === "string" && result.message.trim()
            ? result.message.slice(0, 512) : text("Could not save. Keep editing or retry Save.", "保存失败。可以继续编辑或重试保存。");
        }
      },
      close() { finish(false); },
      check,
    };

    activeAppearanceEditor = editor;
    state.appearanceEditor = editor;
    heartbeat = setInterval(check, 5000);

    area.addEventListener("change", () => {
      if (check() && !pending) {
        clearPick();
        syncAreaChrome();
        renderFields();
      }
    }, { signal: listeners.signal });

    presetSelect.addEventListener("change", () => {
      if (!check() || pending) return;
      const key = presetSelect.value;
      if (!key) {
        customize();
        return;
      }
      const templateEntry = copyAppearanceEntry(appearancePresets[key]);
      if (!templateEntry) { syncChrome(); return; }
      draft = {
        ...templateEntry,
        transparencyEnabled: true,
        followTheme: false,
        appearancePreset: key,
        appearancePresetEditable: true,
      };
      status.removeAttribute("data-error");
      const names = PRESET_NAMES[key];
      status.textContent = text("Preset applied: ", "已应用预设：") + (names ? text(names[0], names[1]) : key);
      preview();
      renderFields();
      syncChrome();
    }, { signal: listeners.signal });

    for (const type of ["pointerdown", "mousedown", "click", "dblclick"]) {
      window.addEventListener(type, pick, { capture: true, signal: listeners.signal });
    }
    window.addEventListener("pointermove", onPointerHover, { capture: true, passive: true, signal: listeners.signal });
    window.addEventListener("keydown", (event) => {
      if (!check() || confirmation.open) return;
      const inStudio = event.composedPath().includes(host);
      if (inStudio && (event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "s") {
        event.preventDefault();
        event.stopImmediatePropagation();
        save();
        return;
      }
      if (inStudio && event.altKey && event.key.toLowerCase() === "p") {
        event.preventDefault();
        event.stopImmediatePropagation();
        setMode(mode === "pick" ? "interact" : "pick");
        return;
      }
      if (event.key !== "Escape") return;
      if (!inStudio && (mode !== "pick" || !targetPart(event))) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      requestClose();
    }, { capture: true, signal: listeners.signal });
    confirmation.addEventListener("cancel", (event) => {
      event.stopPropagation();
      event.preventDefault();
      confirmation.close();
    }, { signal: listeners.signal });

    syncPanelTheme();
    document.body.appendChild(host);
    (document.head || document.documentElement).appendChild(pickerStyle);
    renderFields();
    setMode("pick");
    if (typeof panel.showPopover === "function") {
      panel.setAttribute("popover", "manual");
      panel.showPopover();
    }
    return true;
  };

  window[STATE_KEY] = {
    ensure,
    cleanup,
    openAppearanceEditor,
    rootObserver,
    partObserver,
    timer: null,
    scheduler,
    mediaQuery,
    mediaHandler,
    navigation: navigationApi,
    navigationHandler,
    artUrl,
    installToken,
    styleMode,
    styleNode,
    styleSheet,
    styleRevision: STYLE_REVISION,
    analysis: artAnalysis,
    artMetadata: ART_METADATA,
    scope: null,
    selectorsSchema: SELECTOR_CONTRACT.schema,
    metrics,
    version: VERSION,
    themeId: THEME.id || "custom",
    revision: PAYLOAD_REVISION,
    detectShellAppearance,
  };
  const firstEnsureStartedAt = now();
  ensure({ root: true, parts: true, scope: true });
  const initialScope = window[STATE_KEY].scope;
  metrics.firstEnsureMs = Number((now() - firstEnsureStartedAt).toFixed(3));

  const observeAttributes = (node) => {
    if (!rootObserver || !node) return;
    rootObserver.observe(node, {
      attributes: true,
      attributeFilter: ["class", "data-theme", "data-appearance", "data-color-mode"],
    });
  };
  const observePartTree = (node) => {
    if (!partObserver || !node) return;
    partObserver.observe(node, {
      childList: true, subtree: true,
      attributes: true, attributeOldValue: true,
      attributeFilter: [
        "class", "role", "data-testid", "data-app-shell-main-surface",
        "data-app-shell-active-page", "data-rail-home-surface", "data-codex-composer-root", "type",
        "data-mention-list-scroll-area", "data-anchor-positioning",
        "data-local-conversation-final-assistant", "data-state",
        "data-app-shell-main-content-top-fade", "data-settings-panel-slug",
        "data-app-shell-titlebar", "data-app-shell-header-edge-scroll",
        "data-composer-surface-variant", "data-composer-radius-variant",
        "data-composer-footer-responsive", "data-radix-popper-content-wrapper",
        "data-message-author-role", "data-local-conversation-user-anchor",
        "contenteditable", "aria-modal", "aria-label", "name",
      ],
    });
  };
  observeAttributes(document.documentElement);
  const observeBody = () => {
    observeAttributes(document.body);
    observePartTree(document.body);
  };
  if (document.body) observeBody();
  else if (typeof document.addEventListener === "function") {
    bodyReadyHandler = () => {
      if (!window[DISABLED_KEY]) {
        observeBody();
        scheduleEnsure({ scope: true, parts: true }, 0);
      }
    };
    document.addEventListener("DOMContentLoaded", bodyReadyHandler, { once: true });
  }
  const timer = setInterval(() => {
    metrics.safetyPasses += 1;
    ensure({ root: true });
  }, 30000);
  window[STATE_KEY].timer = timer;
  if (mediaHandler && mediaQuery && typeof mediaQuery.addEventListener === "function") {
    mediaQuery.addEventListener("change", mediaHandler);
  }
  if (navigationHandler && navigationApi) {
    navigationApi.addEventListener("navigate", navigationHandler);
  }
  if (typeof document.addEventListener === "function") {
    document.addEventListener("focusin", onDocumentFocusIn, true);
    document.addEventListener("focusout", onDocumentFocusOut, true);
  }
  if (typeof window.addEventListener === "function") {
    window.addEventListener("blur", onWindowBlur);
    window.addEventListener("focus", onWindowFocus);
  }
  const analysisPromise = artAnalysis ? Promise.resolve(null) : analyzeArt();
  window[STATE_KEY].analysisTimer = analysisTimer;
  analysisPromise.then((analysis) => {
    const state = window[STATE_KEY];
    if (!analysis || state?.installToken !== installToken || window[DISABLED_KEY]) return;
    artAnalysis = analysis;
    state.analysis = analysis;
    if (typeof THEME.artKey === "string") {
      analysisCache.set(THEME.artKey, analysis);
      while (analysisCache.size > 8) analysisCache.delete(analysisCache.keys().next().value);
    }
    ensure({ root: true });
  }).catch(() => {});
  return {
    installed: true,
    version: VERSION,
    themeId: THEME.id || "custom",
    revision: PAYLOAD_REVISION,
    shell: resolvedShell(),
    scope: initialScope,
    styleMode,
    analysis: artAnalysis,
  };
})(__DREAM_SKIN_CSS_JSON__, __DREAM_SKIN_ART_JSON__, __DREAM_SKIN_THEME_JSON__)
