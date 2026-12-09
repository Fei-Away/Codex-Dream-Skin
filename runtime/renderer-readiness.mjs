function collectRendererSignals(selectors) {
  const box = (node) => {
    if (!node) return null;
    const r = node.getBoundingClientRect();
    const style = getComputedStyle(node);
    const opacity = Number.parseFloat(style.opacity);
    const right = Number.isFinite(r.right) ? r.right : r.x + r.width;
    const bottom = Number.isFinite(r.bottom) ? r.bottom : r.y + r.height;
    let cssVisible = r.width > 0 && r.height > 0 && style.display !== 'none' &&
      style.visibility !== 'hidden' && style.visibility !== 'collapse' &&
      style.contentVisibility !== 'hidden' && (!Number.isFinite(opacity) || opacity > 0);
    try {
      if (typeof node.checkVisibility === 'function') {
        cssVisible = cssVisible && node.checkVisibility({
          checkOpacity: true,
          checkVisibilityCSS: true,
        });
      }
    } catch {}
    const intersectsViewport = right > 0 && bottom > 0 && r.x < innerWidth && r.y < innerHeight;
    return {
      x: Math.round(r.x), y: Math.round(r.y),
      width: Math.round(r.width), height: Math.round(r.height),
      visible: Boolean(node.isConnected !== false && cssVisible && intersectsViewport),
      withinViewport: r.x >= 0 && r.y >= 0 && right <= innerWidth && bottom <= innerHeight,
    };
  };
  const activeNodes = (selector) => [...document.querySelectorAll(selector)]
    .filter((node) => !node.closest?.('[data-app-shell-active-page="false"]'));
  // Hidden home-icon is an intentional theme rule: use ancestry for signals,
  // and the existing visibility test only for measured layout landmarks.
  const firstActive = (selector) => activeNodes(selector)[0] ?? null;
  const firstVisible = (selector) => {
    const nodes = activeNodes(selector);
    return nodes.find((node) => box(node)?.visible) ?? nodes[0] ?? null;
  };
  const homeIndicator = firstActive(selectors["home-icon"]);
  const homeSignal = homeIndicator ?? firstActive(selectors["game-source"]) ??
    firstActive(selectors["home-suggestions"]);
  const homeRoute = firstActive(selectors["work-home-route"]) ??
    homeSignal?.closest('[role="main"]') ?? null;
  // Codex 26.721.x can render the home content before home-icon. Reuse the
  // already-resolved semantic home container so a healthy home session is
  // not rejected solely because the stricter home-icon selector is late.
  const home = firstVisible(selectors["home-route"]) ??
    firstVisible(selectors["work-home-route"]) ?? homeRoute;
  const suggestions = home?.querySelector(selectors["home-suggestions"]) ?? null;
  const cardButtons = suggestions ? [...suggestions.querySelectorAll('button')] : [];
  const cardBoxes = cardButtons.map(box);
  const visibleCards = cardBoxes.filter((item) => item?.visible);
  const suggestionLabels = cardButtons.flatMap((button) => {
    const expectedColor = getComputedStyle(button).color;
    return [...button.querySelectorAll('*')]
      .filter((node) => [...node.childNodes].some((child) =>
        child.nodeType === 3 && child.textContent.trim()))
      .map((node) => ({
        ...box(node),
        text: node.textContent.trim().slice(0, 80),
        color: getComputedStyle(node).color,
        expectedColor,
      }));
  });
  const visibleSuggestionLabels = suggestionLabels.filter((item) => item?.visible);
  const suggestionLabelColorsMatch = visibleSuggestionLabels.every((item) =>
    item.color === item.expectedColor);
  // Codex 26.721+ moved the real home content out of home.firstElementChild's
  // descendant chain: that wrapper now only holds the (usually empty) native
  // .home-banners slot, and the actual content became its sibling instead
  // (see #244). Prefer a sibling of the banner-holding wrapper when present;
  // fall back to the pre-26.721 first-child chain (deepest visible node)
  // otherwise, so older Codex builds keep working unchanged.
  const homeChildren = home?.children ? Array.from(home.children) : [];
  const bannerHolder = homeChildren.find((el) => el.querySelector(selectors["home-banners"]));
  const siblingCandidates = homeChildren.filter((el) => el !== bannerHolder).map(box);
  const heroChain = [];
  for (let node = home?.firstElementChild ?? null; node && heroChain.length < 3;
    node = node.firstElementChild) heroChain.push(node);
  const boxableChain = heroChain.filter((node) => typeof node?.getBoundingClientRect === "function");
  const chainCandidates = boxableChain.map(box);
  const hero = siblingCandidates.find((item) => item?.visible && item.width >= 280 && item.height >= 120)
    ?? chainCandidates.findLast((item) => item?.visible)
    ?? siblingCandidates.find((item) => item?.visible)
    ?? box(boxableChain[boxableChain.length - 1]);
  const projectButton = box(home?.querySelector(selectors["project-selector"] + " > button"));
  const shell = box(firstVisible(selectors["shell-main"]));
  const composer = box(firstVisible(selectors["composer-chrome"]));
  const sidebar = box(firstVisible(selectors["left-panel"]));
  const genericMain = box(firstVisible('[data-ds-part="main"], [data-ds-part="home"]'));
  const genericInput = box(firstVisible('[data-ds-part="composer"]'));
  const settingsBoxes = [
    box(firstVisible(selectors["settings-panel"])),
    box(firstVisible(selectors["appearance-radio"])),
    box(firstVisible('[data-testid="theme-preview"]')),
  ];
  const settings = settingsBoxes.find((item) => item?.visible) ??
    settingsBoxes.find(Boolean) ?? null;
  const runtime = window.__CODEX_DREAM_SKIN_STATE__;
  const adopted = runtime?.styleMode === 'adopted' &&
    [...document.adoptedStyleSheets].includes(runtime.styleSheet);
  const fallback = runtime?.styleMode === 'style' &&
    document.getElementById('codex-dream-skin-style') === runtime.styleNode;
  const result = {
    installed: document.documentElement.getAttribute('data-dream-skin') === 'active',
    documentVisibility: document.visibilityState ?? null,
    documentHidden: document.hidden === true,
    version: runtime?.version ?? null,
    themeId: runtime?.themeId ?? null,
    revision: runtime?.revision ?? null,
    styleMode: runtime?.styleMode ?? null,
    stylePresent: Boolean(adopted || fallback),
    scope: runtime?.scope ?? null,
    businessClassPollution: [...document.querySelectorAll('[class]')].filter((node) =>
      [...node.classList].some((name) => /^(?:dream-|codex-dream-skin(?:-|$))/.test(name))
    ).length,
    homeRoute: Boolean(homeRoute),
    homePresent: Boolean(home),
    homeSurface: box(home),
    suggestionsPresent: Boolean(suggestions),
    hero,
    cards: cardBoxes,
    visibleCardCount: visibleCards.length,
    suggestionLabels,
    suggestionLabelColorsMatch,
    projectButton,
    shell,
    composer,
    sidebar,
    genericMain,
    genericInput,
    settings,
    settingsAnchor: settings,
    viewport: { width: innerWidth, height: innerHeight },
    documentOverflow: {
      x: document.documentElement.scrollWidth > document.documentElement.clientWidth,
      y: document.documentElement.scrollHeight > document.documentElement.clientHeight,
    },
  };
  return result;
}

export function rendererReadinessExpression(contract) {
  const selectors = Object.fromEntries(contract.selectors.map(({ key, selector }) => [key, selector]));
  for (const key of [
    "home-icon", "game-source", "home-suggestions", "work-home-route", "home-route",
    "home-banners", "project-selector", "shell-main", "composer-chrome", "left-panel",
    "settings-panel", "appearance-radio",
  ]) {
    if (!selectors[key]) throw new Error(`Selector contract is missing ${key}`);
  }
  if (!contract.stableTestids?.includes("theme-preview")) {
    throw new Error("Selector contract is missing stable testid theme-preview");
  }
  return `(${collectRendererSignals.toString()})(${JSON.stringify(selectors)})`;
}

export function assessRendererReadiness(renderer, nativeWindow, expected) {
  const width = Number(renderer.viewport?.width);
  const height = Number(renderer.viewport?.height);
  const viewportPass = Number.isFinite(width) && Number.isFinite(height) &&
    width >= 320 && height >= 240 && width <= 65536 && height <= 65536;
  const documentPass = renderer.documentVisibility === "visible" && !renderer.documentHidden;
  const homeRoute = Boolean(renderer.scope?.baseState === "home" || renderer.homeRoute || renderer.homePresent);
  const l1ScopePass = renderer.scope?.level === "L1" &&
    Array.isArray(renderer.scope?.missingL1) && renderer.scope.missingL1.length === 0;
  const genericStructurePass = l1ScopePass && Boolean(renderer.genericMain?.visible) &&
    Boolean(renderer.genericInput?.visible || (homeRoute && renderer.homeSurface?.visible));
  const l0StructurePass = renderer.scope?.level === "L0" &&
    renderer.scope?.baseState === "settings" && Boolean(renderer.settings?.visible);
  const structurePass = l0StructurePass || (l1ScopePass && (
    Boolean(renderer.shell?.visible && renderer.sidebar?.visible) || genericStructurePass
  ));
  const nativeWindowPass = nativeWindow?.status === "ready";
  const fallbackWindowPass = nativeWindow?.status === "unsupported";
  const windowPass = documentPass && viewportPass && (nativeWindowPass || fallbackWindowPass);
  const payloadPass = (!expected.expectedThemeId || renderer.themeId === expected.expectedThemeId) &&
    (!expected.expectedRevision || renderer.revision === expected.expectedRevision);
  const homeComposer = renderer.composer ?? renderer.genericInput;
  const homeComposerPass = !homeRoute || Boolean(homeComposer?.visible && homeComposer.withinViewport);
  const visibleSuggestionLabels = Array.isArray(renderer.suggestionLabels)
    ? renderer.suggestionLabels.filter((item) => item?.visible) : [];
  const suggestionsPass = renderer.visibleCardCount === 0 || (
    visibleSuggestionLabels.length >= renderer.visibleCardCount && renderer.suggestionLabelColorsMatch
  );
  const homePass = !homeRoute || Boolean(
    renderer.homePresent && renderer.homeSurface?.visible && homeComposerPass && (
      (renderer.hero?.visible && renderer.hero.width >= 280 && renderer.hero.height >= 120) ||
      renderer.genericMain?.visible
    ) && suggestionsPass
  );
  const checks = {
    installedPass: Boolean(renderer.installed),
    versionPass: renderer.version === expected.skinVersion,
    stylePass: Boolean(renderer.stylePresent),
    pollutionPass: renderer.businessClassPollution === 0,
    overflowPass: !renderer.documentOverflow?.x,
    documentPass, viewportPass, structurePass, windowPass, payloadPass, homePass,
  };
  const failedChecks = Object.keys(checks).filter((key) => !checks[key]);
  return {
    ...checks, pass: failedChecks.length === 0, failedChecks,
    nativeWindowPass, fallbackWindowPass, homeComposerPass, homeRoute,
  };
}
