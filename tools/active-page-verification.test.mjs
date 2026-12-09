import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import test from 'node:test';
import vm from 'node:vm';
import * as macos from '../macos/scripts/injector.mjs';
import * as windows from '../windows/scripts/injector.mjs';

const matrix = JSON.parse(await fs.readFile(new URL('fixtures/renderer-readiness.json', import.meta.url), 'utf8'));

const selectors = {
  shell: 'main:is(.main-surface, [data-app-shell-main-surface], [class*="_MainContentSurface_"])',
  sidebar: 'aside.app-shell-left-panel',
  composer: ':is(.composer-surface-chrome, [class*="_ComposerLayoutRoot_"], [data-composer-surface-variant][data-composer-radius-variant])',
  home: '[role="main"]:has([data-testid="home-icon"])',
  workHome: '[data-rail-home-surface="home"] main[data-app-shell-main-surface] [role="main"]',
  icon: '[data-testid="home-icon"]',
  main: '[data-ds-part="main"], [data-ds-part="home"]',
  input: '[data-ds-part="composer"]',
  settings: 'input[name="appearance-theme"]',
};
function element({ visible = true, connected = true, inactive = false, x = 10, y = 10 } = {}) {
  return {
    closest: (selector) => selector === '[data-app-shell-active-page="false"]' && inactive ? {} : null,
    isConnected: connected, children: [], childNodes: [],
    getBoundingClientRect: () => ({ x, y, width: 800, height: 600, right: x + 800, bottom: y + 600 }),
    checkVisibility: () => visible,
    querySelector: () => null, querySelectorAll: () => [],
    _style: { display: visible ? 'block' : 'none', visibility: 'visible', opacity: '1' },
  };
}
function fixture(version, overrides = {}, baseState = 'thread', observations = {}) {
  const nodes = {
    shell: [element()], sidebar: [element()], composer: [element()],
    home: [], icon: [], main: [], input: [], ...overrides,
  };
  const lookup = (selector) => nodes[Object.keys(selectors).find((key) => selectors[key] === selector)] ?? [];
  const styleNode = {};
  return {
    innerWidth: observations.viewport?.width ?? 1280, innerHeight: observations.viewport?.height ?? 800,
    getComputedStyle: (node) => node._style,
    document: {
      visibilityState: 'visible', hidden: false, adoptedStyleSheets: [],
      documentElement: { scrollWidth: 1280, clientWidth: 1280, scrollHeight: 800, clientHeight: 800,
        getAttribute: () => 'active', ...observations.documentElement },
      querySelector: (selector) => lookup(selector)[0] ?? null,
      querySelectorAll: lookup,
      getElementById: () => styleNode,
      ...observations.document,
    },
    window: { __CODEX_DREAM_SKIN_STATE__: { version, themeId: 'fixture', revision: 'r1',
      styleMode: 'style', styleNode, scope: observations.scope ?? { level: 'L1', baseState, missingL1: [] },
      ...observations.runtime } },
  };
}
async function verify(api, overrides, baseState, observations = {}) {
  const dom = fixture(api.SKIN_VERSION, overrides, baseState, observations);
  const session = {
    target: { id: 'target' },
    evaluate: async (expression) => vm.runInNewContext(expression, dom),
    send: async (method) => {
      const bounds = { width: 1280, height: 800, windowState: observations.nativeWindow === 'minimized' ? 'minimized' : 'normal' };
      if (method === 'Browser.getWindowForTarget') {
        if (observations.nativeWindow === 'unsupported') throw Object.assign(new Error('Method not found'), { cdpCode: -32601 });
        if (observations.nativeWindow === 'unknown') throw new Error('CDP connection closed');
        return { windowId: 42, bounds };
      }
      if (method === 'Browser.getWindowBounds') return { bounds };
      throw new Error(`Unexpected CDP method ${method}`);
    },
  };
  return api === windows
    ? api.verifySession(session, 'target', 'fixture', 'r1')
    : api.verifySession(session, 'fixture', 'r1');
}

for (const [platform, api] of [['macOS', macos], ['Windows', windows]]) {
  const verifyOnPlatform = (overrides, baseState) => verify(api, overrides, baseState);
  test(`${platform}: inactive cached Home does not invalidate visible thread`, async () => {
    const home = element({ visible: false, inactive: true });
    home.firstElementChild = element({ visible: false });
    const icon = element({ visible: false });
    icon.closest = (selector) => selector === '[role="main"]' ? home : home.closest(selector);
    const result = await verifyOnPlatform({ home: [home], icon: [icon] });
    assert.equal(result.homePresent, false);
    assert.notEqual(result.homeRoute, true);
    assert.equal(result.pass, true);
  });
  test(`${platform}: Work Home verifies without a legacy icon and ignores inactive copies`, async () => {
    const cached = element({ inactive: true });
    const home = element();
    home.firstElementChild = element();
    const result = await verifyOnPlatform({ workHome: [cached, home] }, 'home');
    assert.equal(result.homePresent, true);
    assert.equal(result.pass, true);
    const thread = await verifyOnPlatform({ workHome: [cached] });
    assert.equal(thread.homePresent, false);
    assert.equal(thread.pass, true);
  });
  test(`${platform}: later visible shell, sidebar and composer win over cached matches`, async () => {
    const result = await verifyOnPlatform(Object.fromEntries(['shell', 'sidebar', 'composer'].map((key) =>
      [key, [element({ visible: false }), element()]])));
    for (const key of ['shell', 'sidebar', 'composer']) assert.equal(result[key]?.visible, true, key);
    assert.equal(result.pass, true);
  });
  test(`${platform}: hidden Home icon identifies its visible parent route`, async () => {
    const home = element();
    home.firstElementChild = element();
    const icon = element({ visible: false });
    icon.closest = (selector) => selector === '[role="main"]' ? home : home.closest(selector);
    // No strict :has match: home identity can come from the signal's parent.
    const result = await verifyOnPlatform({ icon: [icon] }, 'home');
    assert.equal(result.homePresent, true);
    assert.equal(result.pass, true);
  });
  test(`${platform}: later active Home is selected after cached Home and hidden signals`, async () => {
    const cached = element({ visible: false, inactive: true });
    const active = element();
    active.firstElementChild = element();
    const icons = [cached, active].map((home) => Object.assign(element({ visible: false }), { closest: (selector) => selector === '[role="main"]' ? home : home.closest(selector) }));
    const result = await verifyOnPlatform({ home: [cached, active], icon: icons }, 'home');
    assert.equal(result.homePresent, true);
    assert.equal(result.hero?.visible, true);
    assert.equal(result.pass, true);
  });
  test(`${platform}: inactive anchors are rejected even before cached layout disappears`, async () => {
    const result = await verifyOnPlatform({ shell: [element({ inactive: true })],
      composer: [element({ inactive: true })] });
    assert.notEqual(result.shell?.visible, true);
    assert.notEqual(result.composer?.visible, true);
    assert.equal(result.pass, false);
  });
  test(`${platform}: all-hidden composer never supplies visible fallback structure`, async () => {
    const result = await verifyOnPlatform({ shell: [], sidebar: [], main: [element()],
      composer: [element({ visible: false })], input: [element({ visible: false })] });
    assert.notEqual(result.composer?.visible, true);
    assert.notEqual(result.genericInput?.visible, true);
    assert.equal(result.pass, false);
  });
  test(`${platform}: detached and offscreen anchors cannot verify a renderer`, async () => {
    for (const invalid of [{ connected: false }, { x: 1400 }]) {
      const result = await verifyOnPlatform({ shell: [element(invalid)] });
      assert.notEqual(result.shell?.visible, true);
      assert.equal(result.pass, false);
    }
  });
}

for (const scene of matrix.domCases) {
  test(`shared DOM fixture: ${scene.name}`, async () => {
    const results = [];
    for (const api of [macos, windows]) {
      const overrides = {};
      if (scene.route === 'home') {
        const home = element(scene.nodes?.home ?? {});
        home.firstElementChild = element();
        overrides.home = [home];
      } else if (scene.route === 'settings') {
        overrides.shell = [];
        overrides.sidebar = [];
        overrides.settings = [element()];
      }
      for (const [key, value] of Object.entries(scene.nodes ?? {})) {
        if (key === 'home') continue;
        overrides[key] = value === null ? [] : [element(value)];
      }
      const observations = { ...scene };
      if (scene.route === 'settings') observations.scope = { level: 'L0', baseState: 'settings' };
      const result = await verify(api, overrides, scene.route ?? 'thread', observations);
      assert.equal(result.pass, scene.pass);
      results.push({ readiness: result.readiness, observations: structuredClone(Object.fromEntries(
        ['documentVisibility', 'documentHidden', 'viewport', 'documentOverflow', 'scope', 'homeRoute',
          'homePresent', 'homeSurface', 'shell', 'sidebar', 'composer', 'settings'].map((key) => [key, result[key]]),
      )) });
    }
    assert.deepEqual(results[0], results[1], 'The same DOM must yield the same signals and diagnostic verdict');
  });
}
