export function assessRendererReadiness(renderer, nativeWindow, expected, platform) {
  if (platform !== "macos" && platform !== "windows") {
    throw new Error("Unknown renderer readiness platform");
  }
  const macos = platform === "macos";
  const width = Number(renderer.viewport?.width);
  const height = Number(renderer.viewport?.height);
  const viewportPass = width >= 320 && height >= 240 && (!macos || (
    Number.isFinite(width) && Number.isFinite(height) && width <= 65536 && height <= 65536
  ));
  const documentPass = renderer.documentVisibility === "visible" &&
    (macos || !renderer.documentHidden);
  const homeRoute = renderer.scope?.baseState === "home" ||
    (macos && renderer.homeRoute) || renderer.homePresent;
  const settings = macos ? renderer.settings : renderer.settingsAnchor;
  const l1ScopePass = renderer.scope?.level === "L1" &&
    Array.isArray(renderer.scope?.missingL1) && renderer.scope.missingL1.length === 0;
  const genericHomeVisible = homeRoute &&
    (macos ? renderer.homePresent : renderer.homeSurface?.visible);
  const genericStructurePass = l1ScopePass && Boolean(renderer.genericMain?.visible) &&
    Boolean(renderer.genericInput?.visible || genericHomeVisible);
  const l0StructurePass = renderer.scope?.level === "L0" &&
    renderer.scope?.baseState === "settings" && Boolean(settings?.visible);
  const structurePass = l0StructurePass || (l1ScopePass && (
    Boolean(renderer.shell?.visible && renderer.sidebar?.visible) || genericStructurePass
  ));
  const nativeWindowPass = macos ? nativeWindow?.status === "ready" : nativeWindow?.pass === true;
  const fallbackWindowPass = macos ? nativeWindow?.status === "unsupported" : nativeWindow?.unsupported === true;
  const nativeOrFallbackPass = nativeWindowPass || fallbackWindowPass;
  const windowPass = macos
    ? documentPass && viewportPass && nativeOrFallbackPass : nativeOrFallbackPass;
  const payloadPass = (!expected.expectedThemeId || renderer.themeId === expected.expectedThemeId) &&
    (!expected.expectedRevision || renderer.revision === expected.expectedRevision);
  const homeComposer = renderer.composer ?? renderer.genericInput;
  const homeComposerPass = !homeRoute || Boolean(homeComposer?.visible && homeComposer.withinViewport);
  const visibleSuggestionLabels = Array.isArray(renderer.suggestionLabels)
    ? renderer.suggestionLabels.filter((item) => item?.visible) : [];
  const suggestionsPass = (!macos && !renderer.suggestionsPresent) || renderer.visibleCardCount === 0 || (
    visibleSuggestionLabels.length >= renderer.visibleCardCount && renderer.suggestionLabelColorsMatch
  );
  const homePass = !homeRoute || (
    (macos || (homeComposerPass && Boolean(renderer.homeSurface?.visible))) &&
    renderer.homePresent && (
      (renderer.hero?.visible && renderer.hero.width >= 280 && renderer.hero.height >= 120) ||
      Boolean(renderer.genericMain?.visible)
    ) && suggestionsPass
  );
  const overflowX = macos ? renderer.documentOverflow?.x : renderer.documentOverflow.x;
  const pass = Boolean(renderer.installed && renderer.version === expected.skinVersion &&
    renderer.stylePresent && renderer.businessClassPollution === 0 && !overflowX &&
    documentPass && viewportPass && structurePass && windowPass && payloadPass && homePass);
  return {
    pass, documentPass, viewportPass, structurePass, nativeWindowPass,
    fallbackWindowPass, windowPass, payloadPass, homeComposerPass, homeRoute,
  };
}
