#!/usr/bin/env node
/**
 * Codex Dream Skin · DOM 结构快照工具（macOS / Windows 双端通用）
 * ================================================================
 * 从一个正在运行、带本机 CDP 调试端口的官方 Codex 桌面端导出
 * 「脱敏 DOM 结构快照」（fixture），用于：
 *   1. 对比 macOS / Windows 同版本 DOM 的已审阅结构锚点（不保存任意类名/hash）
 *   2. 离线回归：Codex 升级后在快照上批量验证皮肤选择器（doctor / CI）
 *
 * 用法（两端完全相同，需 Node >= 22）：
 *   node capture-dom-fixture.mjs                     # 单次快照：抓当前屏幕状态
 *   node capture-dom-fixture.mjs --watch             # 巡游模式：挂着脚本，你在 app 里点一圈，
 *                                                    #   每个新状态（路由/菜单/明暗…）自动抓一份，
 *                                                    #   Ctrl+C 结束并写盘
 *   node capture-dom-fixture.mjs --port 9341         # 指定端口
 *   node capture-dom-fixture.mjs --out fixture.json  # 指定输出文件
 *   node capture-dom-fixture.mjs --wait 45           # 等待 Codex 就绪的秒数（默认 30）
 *
 * 前提：Codex 需带 --remote-debugging-port 启动（Dream Skin 启动器默认如此；
 *       mac 默认端口 9341，Windows 默认 9335，被占用时会自动偏移，本脚本会扫描）。
 *
 * 隐私边界（脚本对页面只读，不写入任何内容）：
 *   - 不采集任何文本内容（仅记录「该节点是否含直接文本」的布尔值）
 *   - 属性名和值、标签、类名和 testid 仅保留代码内已审阅的结构枚举；未知项丢弃
 *   - CSS Modules 只保留合成前缀，不保留 hash；URL/路由只保留协议与类别
 *   - 皮肤元数据只记录布尔状态；CDP 只记录类别；错误只记录固定错误码
 *   - 页面采集、巡游签名、终端摘要和写盘共用同一策略，写盘前再次投影
 *   - 皮肤自身注入的节点 / 类名 / 属性会被过滤，快照 ≈ 原生 DOM（皮肤开着也能抓）
 */

import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import process from "node:process";

const TOOL_VERSION = "1.2.0";
const DEFAULT_WAIT_SECONDS = 30;
const MAX_TARGETS = 4;

const SELECTOR_CONTRACT_PATH = new URL("./selectors.json", import.meta.url);
const SELECTOR_CONTRACT = JSON.parse(await fs.readFile(SELECTOR_CONTRACT_PATH, "utf8"));
const PROBES = SELECTOR_CONTRACT.selectors.map(({ key, selector, tier, scope, required }) => ({
  key,
  selector,
  tier,
  scope,
  required,
}));

const CAPTURE_CFG = {
  maxNodes: 30000,
  maxDepth: 45,
  maxChildren: 300,
};

function createPrivacyPolicy() {
  const tags = "html head body main aside header footer nav section article div span p a button input textarea select option label form ul ol li h1 h2 h3 h4 h5 h6 svg path g circle rect line polyline polygon defs use symbol clipPath mask img picture canvas pre code blockquote table thead tbody tr th td hr br strong em b i small details summary dialog template style link meta title script".toLowerCase().split(" ");
  const classNames = ["electron-dark", "electron-light", "electron-opaque", "macos-window-backdrop",
    "main-surface", "app-shell-left-panel", "app-header-tint", "app-shell-main-content-top-fade",
    "home-banners", "composer-surface-chrome", "group/home-suggestions", "group/project-selector", "thread-scroll-container"];
  const moduleNames = ["MainContentSurface", "Header", "MainContentTopFade", "ComposerLayoutRoot",
    "ComposerLayoutBody", "ComposerLayoutFooter", "ComposerHomeUtilityBar", "homeUtilityBar", "footer", "markdown"];
  const testids = ["app-shell-header-context-menu-surface", "home-icon", "theme-preview"];
  const themes = ["light", "dark", "system", "auto"];
  const schemes = ["normal", "light", "dark", "light dark", "dark light", "only light", "only dark"];
  const values = {
    role: ["main", "navigation", "complementary", "banner", "contentinfo", "button", "textbox", "menu", "menuitem", "menuitemcheckbox", "menuitemradio", "dialog", "alertdialog", "listbox", "option", "tab", "tablist", "tabpanel", "checkbox", "radio", "radiogroup", "switch", "tooltip", "separator", "status", "alert", "presentation", "none"],
    type: ["button", "submit", "reset", "text", "search", "email", "password", "number", "checkbox", "radio", "range", "file", "hidden"],
    dir: ["ltr", "rtl", "auto"], name: ["appearance-theme"],
    hidden: ["", "hidden", "until-found"], disabled: ["", "disabled"],
    contenteditable: ["", "true", "false", "plaintext-only"], tabindex: ["-1", "0"],
    "data-testid": testids, "data-theme": themes, "data-appearance": themes, "data-color-mode": themes,
    "data-state": ["open", "closed", "checked", "unchecked", "on", "off", "active", "inactive"],
    "data-rail-home-surface": ["home"], "data-feature": ["game-source"],
    "data-markdown-text-style": ["assistant-message"], "data-message-author-role": ["user", "assistant", "system", "developer", "tool"],
    "data-settings-panel-slug": ["general-settings", "appearance"],
    "aria-current": ["false", "true", "page", "step", "location", "date", "time"],
    "aria-haspopup": ["false", "true", "menu", "listbox", "tree", "grid", "dialog"],
    "aria-orientation": ["horizontal", "vertical"], "aria-live": ["off", "polite", "assertive"],
  };
  ["aria-expanded", "aria-selected", "aria-hidden", "aria-modal", "aria-disabled"].forEach((key) => {
    values[key] = ["true", "false"];
  });
  values["aria-checked"] = values["aria-pressed"] = ["true", "false", "mixed"];
  const presence = ["href", "src", "title", "aria-label", "placeholder", "value", "style", "for",
    "data-app-shell-surface-backing", "data-app-shell-main-surface", "data-app-shell-header-edge-scroll",
    "data-app-shell-titlebar", "data-app-shell-main-content-top-fade", "data-composer-surface-variant",
    "data-composer-radius-variant", "data-composer-footer-responsive", "data-local-conversation-user-anchor",
    "data-local-conversation-final-assistant", "data-radix-popper-content-wrapper"];
  const pick = (value, choices, fallback = null) => choices.includes(value) ? value : fallback;
  const number = (value, max = 1000000) => typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= max ? value : 0;
  const count = (value) => Math.floor(number(value));
  const tag = (value) => pick(value, tags, "other");
  function classes(list) {
    const out = new Set();
    for (const value of Array.from(list || []).slice(0, 4000)) {
      if (classNames.includes(value)) out.add(value);
      else if (typeof value === "string") {
        for (const name of moduleNames) {
          const prefix = `_${name}${name === "markdown" ? "" : "_"}`;
          if (value.startsWith(prefix)) out.add(prefix);
        }
      }
    }
    return Array.from(out).sort();
  }
  function attributes(list) {
    const retained = {}, names = new Set();
    for (const { name, value } of list) {
      if (Object.hasOwn(values, name) && values[name].includes(value)) retained[name] = value;
      else if (presence.includes(name)) names.add(name);
    }
    return { a: Object.fromEntries(Object.keys(retained).sort().map((key) => [key, retained[key]])), o: Array.from(names).sort() };
  }
  function themeAttrs(attrs) {
    const out = {};
    for (const key of ["data-theme", "data-appearance", "data-color-mode"]) {
      if (themes.includes(attrs?.[key])) out[key] = attrs[key];
    }
    return out;
  }
  const protocol = (value) => pick(value, ["app:", "http:", "https:", "file:", "about:"], "other:");
  function route(value) {
    if (typeof value !== "string") return "other";
    const first = value.split(/[?#]/)[0].replace(/^\/+/, "").split("/")[0];
    if (["", "index.html", "home"].includes(first)) return "home";
    if (["thread", "threads", "conversation", "conversations", "c"].includes(first)) return "thread";
    if (["task", "tasks"].includes(first)) return "task";
    return pick(first, ["settings", "detail"], "other");
  }
  function locationRoute(loc) {
    return route(typeof loc?.hash === "string" && loc.hash.length > 1 ? loc.hash.slice(1) : loc?.pathname);
  }
  function targetUrl(value) {
    try {
      const url = new URL(value);
      return `${protocol(url.protocol)}//fixture/${locationRoute(url)}`;
    } catch { return "other://fixture/other"; }
  }
  const error = (value) => pick(value, ["capture-failed", "invalid-capture", "page-not-ready", "probe-failed",
    "cdp-command-failed", "page-evaluation-failed", "cdp-connect-timeout", "cdp-connect-failed",
    "cdp-session-closed", "cdp-command-timeout", "invalid-arguments", "invalid-port", "invalid-wait"], "capture-failed");
  function signature(data, probeCount) {
    if (!data || data.notReady || !Array.isArray(data.bits)) return { notReady: true };
    const clean = {
      bits: Array.from({ length: probeCount }, (unusedValue, index) => pick(data?.bits?.[index], [0, 1, 8], 8)),
      route: route(data?.route), rootClasses: classes(data?.rootClasses),
      scheme: pick(data?.scheme, schemes, "unknown"),
    };
    return { ...clean, s: JSON.stringify(clean) };
  }
  function capture(data, probes) {
    if (data?.notReady) return { notReady: true, readyState: pick(data.readyState, ["loading", "interactive", "complete", "no-document"], "unknown") };
    if (data?.error) return { error: error(data.error) };
    if (!data?.tree || typeof data.tree !== "object") return { error: "invalid-capture" };
    let nodes = 0;
    function node(raw, depth) {
      if (!raw || typeof raw !== "object" || nodes >= 30000 || depth > 45) return null;
      nodes += 1;
      const out = { t: tag(raw.t) };
      if (raw.i === "root") out.i = "root";
      const retainedClasses = classes(raw.c);
      if (retainedClasses.length) out.c = retainedClasses;
      const attrs = attributes(Object.entries(raw.a || {}).map(([name, value]) => ({ name, value })));
      if (Object.keys(attrs.a).length) out.a = attrs.a;
      const names = [...new Set([...attrs.o, ...(Array.isArray(raw.o) ? raw.o.filter((key) => presence.includes(key)) : [])])].sort();
      if (names.length) out.o = names;
      if (raw.x === 1) out.x = 1;
      for (const key of ["sr", "d", "n"]) if (typeof raw[key] === "number") out[key] = count(raw[key]);
      if (Array.isArray(raw.k) && depth < 45) {
        const children = raw.k.slice(0, 300).map((child) => node(child, depth + 1)).filter(Boolean);
        if (children.length) out.k = children;
      }
      return out;
    }
    const tree = node(data.tree, 0);
    const summaryClasses = classes(data.summaries?.classes);
    const modules = {};
    for (const name of moduleNames) {
      if (summaryClasses.includes(`_${name}${name === "markdown" ? "" : "_"}`)) modules[name] = ["present"];
    }
    const size = (raw) => ({ width: number(raw?.width, 65536), height: number(raw?.height, 65536) });
    const stats = {};
    for (const key of ["nodes", "truncatedDepth", "truncatedChildren", "truncatedMax", "skinNodesSkipped", "skinClassesFiltered"]) stats[key] = count(data.stats?.[key]);
    const features = {};
    for (const key of ["hasSelector", "adoptedStyleSheets", "constructableStyleSheet", "navigationApi", "registerProperty"]) features[key] = data.features?.[key] === true;
    return {
      meta: { devicePixelRatio: number(data.meta?.devicePixelRatio, 16), viewport: size(data.meta?.viewport), screen: size(data.meta?.screen),
        urlProtocol: protocol(data.meta?.urlProtocol), route: route(data.meta?.route) },
      skin: { active: data.skin?.active === true, disabled: data.skin?.disabled === true },
      appearance: { rootClasses: classes(data.appearance?.rootClasses), bodyClasses: classes(data.appearance?.bodyClasses),
        rootThemeAttrs: themeAttrs(data.appearance?.rootThemeAttrs), bodyThemeAttrs: themeAttrs(data.appearance?.bodyThemeAttrs),
        computedColorScheme: pick(data.appearance?.computedColorScheme, schemes, "unknown"),
        prefersDark: pick(data.appearance?.prefersDark, [true, false]) },
      features, summaries: { uniqueClassCount: summaryClasses.length, classes: summaryClasses,
        classesTruncated: data.summaries?.classesTruncated === true, modules,
        testids: testids.filter((id) => Array.isArray(data.summaries?.testids) && data.summaries.testids.includes(id)),
        roles: values.role.filter((role) => Array.isArray(data.summaries?.roles) && data.summaries.roles.includes(role)) },
      probes: probes.map((probe, index) => {
        const raw = data.probes?.[index];
        const out = { key: probe.key, tier: probe.tier, selector: probe.selector, count: count(raw?.count) };
        if (raw?.error) out.error = "probe-failed";
        else if (raw?.sample) {
          out.sample = { t: tag(raw.sample.t), c: classes(raw.sample.c) };
          if (testids.includes(raw.sample.testid)) out.sample.testid = raw.sample.testid;
        }
        return out;
      }), stats, tree,
    };
  }
  function cdp(version) {
    return { browser: typeof version?.Browser === "string" && /^(?:Headless)?Chrome\//.test(version.Browser) ? "chromium" : "other",
      protocol: pick(version?.["Protocol-Version"], ["1.3"], "other") };
  }
  return { classes, attributes, tag, themeAttrs, protocol, locationRoute, targetUrl, error, signature, capture, cdp };
}

const PRIVACY = createPrivacyPolicy();

function pageCapture(CFG, PROBE_LIST, privacy) {
  if (typeof document === "undefined" || !document?.documentElement || document.readyState === "loading") {
    return { notReady: true, readyState: typeof document === "undefined" ? "no-document" : document.readyState === "loading" ? "loading" : "unknown" };
  }
  const stats = { nodes: 0, truncatedDepth: 0, truncatedChildren: 0, truncatedMax: 0, skinNodesSkipped: 0, skinClassesFiltered: 0 };
  const classSet = new Set(), testidSet = new Set(), roleSet = new Set();
  const skinIds = ["codex-dream-skin-style", "codex-dream-skin-chrome", "chatgpt-dream-skin-operation"];
  function nativeClasses(el) {
    return privacy.classes(Array.from(el?.classList || []));
  }
  function serialize(el, depth) {
    if (!el?.tagName) return null;
    if (stats.nodes >= CFG.maxNodes) { stats.truncatedMax += 1; return null; }
    if (skinIds.includes(el.id)) { stats.skinNodesSkipped += 1; return null; }
    stats.nodes += 1;
    const node = { t: privacy.tag(el.tagName.toLowerCase()) };
    if (el.id === "root") node.i = "root";
    const rawClasses = Array.from(el.classList);
    stats.skinClassesFiltered += rawClasses.filter((cls) => /^(?:dream-|codex-dream-skin(?:-|$))/.test(cls)).length;
    const classes = privacy.classes(rawClasses);
    if (classes.length) node.c = classes;
    classes.forEach((cls) => classSet.add(cls));
    const attrs = privacy.attributes(Array.from(el.attributes));
    if (Object.keys(attrs.a).length) node.a = attrs.a;
    if (attrs.o.length) node.o = attrs.o;
    if (attrs.a["data-testid"]) testidSet.add(attrs.a["data-testid"]);
    if (attrs.a.role) roleSet.add(attrs.a.role);
    for (let child = el.firstChild; child; child = child.nextSibling) {
      if (child.nodeType === 3 && child.nodeValue?.trim()) { node.x = 1; break; }
    }
    if (el.shadowRoot) node.sr = el.shadowRoot.childElementCount;
    if (el.children.length) {
      if (depth >= CFG.maxDepth) { stats.truncatedDepth += 1; node.d = el.children.length; }
      else {
        if (el.children.length > CFG.maxChildren) { stats.truncatedChildren += 1; node.n = el.children.length; }
        const out = [];
        for (const child of Array.from(el.children).slice(0, CFG.maxChildren)) {
          const serialized = serialize(child, depth + 1);
          if (serialized) out.push(serialized);
          if (stats.nodes >= CFG.maxNodes) break;
        }
        if (out.length) node.k = out;
      }
    }
    return node;
  }
  const root = document.documentElement;
  const tree = serialize(root, 0);
  const probes = PROBE_LIST.map((probe) => {
    try {
      const found = document.querySelectorAll(probe.selector);
      const entry = { count: found.length };
      if (found.length) entry.sample = { t: privacy.tag(found[0].tagName.toLowerCase()), c: nativeClasses(found[0]), testid: found[0].getAttribute("data-testid") };
      return entry;
    } catch { return { error: "probe-failed" }; }
  });
  const themeAttrs = (el) => privacy.themeAttrs(Object.fromEntries(["data-theme", "data-appearance", "data-color-mode"].map((key) => [key, el?.getAttribute(key)])));
  const attempt = (fn, fallback = false) => { try { return fn(); } catch { return fallback; } };
  return privacy.capture({
    meta: { devicePixelRatio: window.devicePixelRatio, viewport: { width: window.innerWidth, height: window.innerHeight },
      screen: { width: screen.width, height: screen.height }, urlProtocol: location.protocol, route: privacy.locationRoute(location) },
    skin: { active: Boolean(window.__CODEX_DREAM_SKIN_STATE__), disabled: window.__CODEX_DREAM_SKIN_DISABLED__ === true },
    appearance: { rootClasses: nativeClasses(root), bodyClasses: nativeClasses(document.body),
      rootThemeAttrs: themeAttrs(root), bodyThemeAttrs: themeAttrs(document.body),
      computedColorScheme: attempt(() => getComputedStyle(root).colorScheme, "unknown"),
      prefersDark: attempt(() => window.matchMedia("(prefers-color-scheme: dark)").matches, null) },
    features: { hasSelector: attempt(() => CSS.supports("selector(:has(*))")), adoptedStyleSheets: "adoptedStyleSheets" in document,
      constructableStyleSheet: attempt(() => Boolean(new CSSStyleSheet())),
      navigationApi: typeof navigation !== "undefined" && typeof navigation?.addEventListener === "function",
      registerProperty: typeof CSS !== "undefined" && typeof CSS.registerProperty === "function" },
    summaries: { classes: Array.from(classSet).sort(), testids: Array.from(testidSet), roles: Array.from(roleSet) },
    probes, stats, tree,
  }, PROBE_LIST);
}

function pageSignature(PROBE_LIST, privacy) {
  if (typeof document === "undefined" || !document?.documentElement) return { notReady: true };
  return privacy.signature({
    bits: PROBE_LIST.map((probe) => { try { return document.querySelectorAll(probe.selector).length ? 1 : 0; } catch { return 8; } }),
    route: privacy.locationRoute(location), rootClasses: Array.from(document.documentElement.classList),
    scheme: (() => { try { return getComputedStyle(document.documentElement).colorScheme; } catch { return "unknown"; } })(),
  }, PROBE_LIST.length);
}

function parseArgs(argv) {
  const options = { port: null, out: null, waitSeconds: DEFAULT_WAIT_SECONDS, watch: false };
  for (let i = 2; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--port") options.port = Number(argv[++i]);
    else if (arg === "--out") options.out = path.resolve(argv[++i]);
    else if (arg === "--wait") options.waitSeconds = Number(argv[++i]);
    else if (arg === "--watch") options.watch = true;
    else if (arg === "--help" || arg === "-h") {
      console.log("用法: node capture-dom-fixture.mjs [--watch] [--port N] [--out file.json] [--wait 秒]");
      process.exit(0);
    } else throw new Error("invalid-arguments");
  }
  if (options.port !== null && (!Number.isInteger(options.port) || options.port < 1024 || options.port > 65535)) {
    throw new Error("invalid-port");
  }
  if (!Number.isFinite(options.waitSeconds) || options.waitSeconds < 0 || options.waitSeconds > 600) {
    throw new Error("invalid-wait");
  }
  return options;
}

async function fetchJson(port, pathname, timeoutMs = 900) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const response = await fetch(`http://127.0.0.1:${port}${pathname}`, { signal: controller.signal });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return await response.json();
  } finally {
    clearTimeout(timeout);
  }
}

/** 读取双端 Dream Skin 状态文件里记录的实际端口（端口被占用时会偏移）。 */
async function stateFilePorts() {
  const files = [];
  if (process.platform === "darwin") {
    files.push(path.join(os.homedir(), "Library/Application Support/CodexDreamSkinStudio/state.json"));
  } else if (process.platform === "win32" && process.env.LOCALAPPDATA) {
    const root = path.join(process.env.LOCALAPPDATA, "CodexDreamSkin");
    files.push(path.join(root, "state.json"));
    try {
      for (const entry of await fs.readdir(root)) {
        if (entry.endsWith(".json")) files.push(path.join(root, entry));
      }
    } catch {}
  }
  const ports = [];
  for (const file of files.slice(0, 12)) {
    try {
      const stat = await fs.stat(file);
      if (stat.size > 256 * 1024) continue;
      const data = JSON.parse(await fs.readFile(file, "utf8"));
      for (const key of ["port", "cdpPort", "debugPort"]) {
        const value = Number(data?.[key]);
        if (Number.isInteger(value) && value >= 1024 && value <= 65535) ports.push(value);
      }
    } catch {}
  }
  return ports;
}

async function candidatePorts(options) {
  const list = [];
  if (options.port) list.push(options.port);
  const envPort = Number(process.env.CODEX_DREAM_SKIN_PORT);
  if (Number.isInteger(envPort) && envPort >= 1024) list.push(envPort);
  list.push(...(await stateFilePorts()));
  for (let offset = 0; offset < 5; offset += 1) list.push(9341 + offset);
  for (let offset = 0; offset < 5; offset += 1) list.push(9335 + offset);
  list.push(9222);
  return [...new Set(list)];
}

function isValidPageTarget(item, port) {
  if (item?.type !== "page" || !item.webSocketDebuggerUrl) return false;
  try {
    const url = new URL(item.webSocketDebuggerUrl);
    const loopback = url.hostname === "127.0.0.1" || url.hostname === "localhost" ||
      url.hostname === "::1" || url.hostname === "[::1]";
    return url.protocol === "ws:" && loopback && Number(url.port) === port &&
      url.pathname.startsWith("/devtools/page/");
  } catch {
    return false;
  }
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function discover(options) {
  const deadline = Date.now() + options.waitSeconds * 1000;
  const candidates = await candidatePorts(options);
  let announced = false;
  for (;;) {
    for (const port of candidates) {
      try {
        const version = await fetchJson(port, "/json/version");
        return { port, version };
      } catch {}
    }
    if (Date.now() >= deadline) return null;
    if (!announced) {
      console.log(`未发现 CDP 端口，等待 Codex 就绪…（扫描 ${candidates.join(", ")}，共 ${options.waitSeconds}s）`);
      announced = true;
    }
    await sleep(1500);
  }
}

async function waitForPageTargets(port, deadline) {
  for (;;) {
    let targets = [];
    try {
      const list = await fetchJson(port, "/json/list", 2000);
      targets = (Array.isArray(list) ? list : []).filter((item) => isValidPageTarget(item, port));
    } catch {}
    const appTargets = targets.filter((item) => String(item.url || "").startsWith("app://"));
    if (appTargets.length) return { targets: appTargets, appShell: true };
    if (Date.now() >= deadline) return { targets, appShell: false };
    await sleep(1200);
  }
}

class CdpSession {
  constructor(target, port) {
    this.ws = new WebSocket(new URL(target.webSocketDebuggerUrl).href);
    this.nextId = 1;
    this.pending = new Map();
    this.closed = false;
    void port;
  }

  async open() {
    await new Promise((resolve, reject) => {
      const timeout = setTimeout(() => {
        try { this.ws.close(); } catch {}
        reject(new Error("cdp-connect-timeout"));
      }, 6000);
      this.ws.addEventListener("open", () => { clearTimeout(timeout); resolve(); }, { once: true });
      this.ws.addEventListener("error", () => { clearTimeout(timeout); reject(new Error("cdp-connect-failed")); }, { once: true });
    });
    this.ws.addEventListener("message", (event) => this.onMessage(event));
    this.ws.addEventListener("close", () => this.close());
    this.ws.addEventListener("error", () => this.close());
    return this;
  }

  onMessage(event) {
    let message;
    try {
      message = JSON.parse(String(event.data));
    } catch {
      return;
    }
    if (!message?.id) return;
    const waiter = this.pending.get(message.id);
    if (!waiter) return;
    clearTimeout(waiter.timeout);
    this.pending.delete(message.id);
    if (message.error) waiter.reject(new Error("cdp-command-failed"));
    else waiter.resolve(message.result);
  }

  send(method, params = {}, timeoutMs = 30000) {
    if (this.closed) return Promise.reject(new Error("cdp-session-closed"));
    return new Promise((resolve, reject) => {
      const id = this.nextId++;
      const timeout = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error("cdp-command-timeout"));
      }, timeoutMs);
      this.pending.set(id, { resolve, reject, timeout });
      try {
        this.ws.send(JSON.stringify({ id, method, params }));
      } catch (error) {
        clearTimeout(timeout);
        this.pending.delete(id);
        reject(new Error("cdp-command-failed"));
      }
    });
  }

  async evaluate(expression) {
    const result = await this.send("Runtime.evaluate", {
      expression,
      awaitPromise: true,
      returnByValue: true,
      userGesture: false,
    });
    if (result.exceptionDetails) {
      throw new Error("page-evaluation-failed");
    }
    return result.result?.value;
  }

  close() {
    for (const waiter of this.pending.values()) {
      clearTimeout(waiter.timeout);
      waiter.reject(new Error("cdp-session-closed"));
    }
    this.pending.clear();
    if (!this.closed) {
      try { this.ws.close(); } catch {}
    }
    this.closed = true;
  }
}

function buildExpression() {
  return `(${pageCapture.toString()})(${JSON.stringify(CAPTURE_CFG)}, ${JSON.stringify(PROBES)}, (${createPrivacyPolicy.toString()})())`;
}

function buildSignatureExpression() {
  return `(${pageSignature.toString()})(${JSON.stringify(PROBES)}, (${createPrivacyPolicy.toString()})())`;
}

function deriveLabel(data) {
  const hit = (key) => (data.probes.find((probe) => probe.key === key)?.count ?? 0) > 0;
  let base = "state";
  if (hit("overlay-dialog")) base = "dialog";
  else if (hit("overlay-menu") || hit("overlay-popper")) base = "menu";
  else if (hit("home-icon")) base = "home";
  else if (hit("markdown")) base = "thread";
  else if (hit("shell-main")) base = "route";
  const scheme = data.appearance?.computedColorScheme || "";
  return scheme ? `${base}-${scheme}` : base;
}

async function connectFirstAppTarget(port) {
  const { targets } = await waitForPageTargets(port, Date.now() + 15000);
  if (!targets.length) return null;
  const target = targets[0];
  const session = await new CdpSession(target, port).open();
  return { session, url: PRIVACY.targetUrl(target.url) };
}

async function watchMode(options, found) {
  const expression = buildExpression();
  const signatureExpression = buildSignatureExpression();
  const states = [];
  const seen = new Set();
  let stopped = false;
  let interrupts = 0;
  process.on("SIGINT", () => {
    interrupts += 1;
    if (interrupts >= 2) process.exit(130);
    stopped = true;
    console.log("\n收到 Ctrl+C，正在写盘…（再按一次强制退出）");
  });

  console.log(
    "\n巡游模式已启动：请在 Codex 里依次操作，每个新状态会自动抓取——\n" +
    "  1. 首页（建议卡片那屏）\n" +
    "  2. 打开一个会话/任务页（最好有 AI 回复内容）\n" +
    "  3. 收起再展开左侧栏\n" +
    "  4. 打开头像/设置菜单（能看到外观选项的那个）\n" +
    "  5. 切换 亮色/暗色 外观（再切回来）\n" +
    "  6. 打开项目选择下拉\n" +
    "全部点完后回到终端按 Ctrl+C 结束。\n",
  );

  let connection = null;
  let pendingSignature = null;
  let stableTicks = 0;
  const deadline = Date.now() + 15 * 60 * 1000;
  while (!stopped && Date.now() < deadline && states.length < 16) {
    if (!connection || connection.session.closed) {
      connection?.session.close();
      connection = await connectFirstAppTarget(found.port).catch(() => null);
      if (!connection) {
        await sleep(1500);
        continue;
      }
    }
    let signature = null;
    try {
      signature = PRIVACY.signature(await connection.session.evaluate(signatureExpression), PROBES.length);
    } catch {
      await sleep(900);
      continue;
    }
    if (!signature || signature.notReady) {
      await sleep(900);
      continue;
    }
    if (signature.s !== pendingSignature) {
      pendingSignature = signature.s;
      stableTicks = 0;
    } else {
      stableTicks += 1;
    }
    // 同一签名连续两拍（约 1.4s）才算稳定，避开动画/过渡半态
    if (stableTicks === 1 && !seen.has(signature.s)) {
      try {
        const data = PRIVACY.capture(await connection.session.evaluate(expression), PROBES);
        if (data?.notReady) {
          // 页面加载完毕后签名可能不变，下一拍仍需尝试抓取。
          stableTicks = 0;
        } else if (data && !data.error) {
          seen.add(signature.s);
          const label = deriveLabel(data);
          states.push({ index: states.length + 1, label, url: connection.url, signature, data });
          console.log(`  ✔ 状态 #${states.length}: ${label}（节点 ${data.stats.nodes}）`);
        }
      } catch (error) {
        console.log(`  ⚠ 本状态抓取失败: ${PRIVACY.error(error?.message)}（继续监听）`);
      }
    }
    await sleep(700);
  }
  connection?.session.close();
  if (states.length >= 16) console.log("已达单次巡游状态上限（16）。");
  if (!states.length) {
    console.error("没有捕获到任何状态。");
    process.exit(4);
  }

  const body = serializeFixture("watch", found, states);
  const outFile = options.out ??
    path.resolve(`codex-dom-fixture-${os.platform()}-watch-${timestamp()}.json`);
  await fs.mkdir(path.dirname(outFile), { recursive: true });
  await fs.writeFile(outFile, body);
  console.log(`\n共捕获 ${states.length} 个状态:`);
  for (const state of states) console.log(`  #${state.index} ${state.label}`);
  console.log(`→ 已写入指定快照文件（${(body.length / 1024 / 1024).toFixed(2)} MB）`);
  console.log("下一步: 把该 JSON 文件发回分析方。");
  process.exitCode = 0;
}

function serializeFixture(mode, found, targets) {
  const platform = ["darwin", "win32", "linux"].includes(os.platform()) ? os.platform() : "other";
  const arch = ["arm64", "x64", "ia32"].includes(os.arch()) ? os.arch() : "other";
  const cleanTargets = targets.map((entry, index) => {
    const data = PRIVACY.capture(entry.data, PROBES);
    if (data.notReady) throw new Error("page-not-ready");
    const clean = { index: index + 1, url: PRIVACY.targetUrl(entry.url), data };
    if (mode === "watch") {
      clean.label = deriveLabel(data);
      clean.signature = PRIVACY.signature(entry.signature, PROBES.length).s;
    }
    return clean;
  });
  return JSON.stringify({
    schema: "codex-dom-fixture/1",
    tool: { name: "capture-dom-fixture", version: TOOL_VERSION, mode },
    capturedAt: new Date().toISOString(), host: { platform, arch },
    cdp: { port: Number.isInteger(found.port) && found.port >= 1024 && found.port <= 65535 ? found.port : null,
      version: PRIVACY.cdp(found.version) },
    targets: cleanTargets,
  }, null, 1);
}

function timestamp() {
  const now = new Date();
  const pad = (value) => String(value).padStart(2, "0");
  return `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}-${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
}

function printTargetSummary(entry) {
  const data = PRIVACY.capture(entry.data, PROBES);
  console.log(`\n── 页面 ${entry.index} · ${PRIVACY.targetUrl(entry.url)} ──`);
  if (data.error) {
    console.log(`  采集失败: ${data.error}`);
    return;
  }
  const skin = data.skin.active
    ? "皮肤已注入（快照已过滤皮肤痕迹）"
    : "无皮肤（原生 DOM）";
  console.log(`  ${skin}`);
  console.log(`  节点 ${data.stats.nodes} · 唯一类名 ${data.summaries.uniqueClassCount} · testid ${data.summaries.testids.length} · 外观 ${data.appearance.computedColorScheme || "?"}`);
  for (const probe of data.probes) {
    const status = probe.error ? `⚠ ${probe.error}` : probe.count > 0 ? `✔ ${probe.count}` : "✘ 0";
    console.log(`  ${probe.tier.padEnd(4)} ${probe.selector.padEnd(46)} ${status}`);
  }
  const features = data.features;
  console.log(`  特性: :has ${features.hasSelector ? "✔" : "✘"} · adoptedStyleSheets ${features.adoptedStyleSheets ? "✔" : "✘"} · constructable ${features.constructableStyleSheet ? "✔" : "✘"} · navigationApi ${features.navigationApi ? "✔" : "✘"} · registerProperty ${features.registerProperty ? "✔" : "✘"}`);
}

async function main() {
  if (typeof WebSocket !== "function") {
    console.error("此脚本需要 Node.js 22+（内置 WebSocket）。");
    process.exit(2);
  }
  const options = parseArgs(process.argv);
  const found = await discover(options);
  if (!found) {
    console.error(
      "未发现可用的 CDP 端口。请先用 Dream Skin 启动器启动 Codex：\n" +
      "  macOS   : ~/.codex/codex-dream-skin-studio/scripts/start-dream-skin-macos.sh（或仓库 macos/scripts/ 下同名脚本）\n" +
      "  Windows : powershell -File .\\windows\\scripts\\start-dream-skin.ps1\n" +
      "或手动: <Codex 可执行文件> --remote-debugging-address=127.0.0.1 --remote-debugging-port=9341\n" +
      "然后重跑本脚本（可用 --port 指定端口，--wait 延长等待）。",
    );
    process.exit(2);
  }
  console.log(`✔ CDP 端口 ${found.port} · ${PRIVACY.cdp(found.version).browser}`);

  if (options.watch) {
    await watchMode(options, found);
    return;
  }

  const { targets, appShell } = await waitForPageTargets(found.port, Date.now() + 15000);
  if (!targets.length) {
    console.error("该端口上没有可用的页面 target（Codex 窗口尚未创建？稍后重试或加大 --wait）。");
    process.exit(3);
  }
  if (!appShell) console.log("提示: 未发现 app:// 页面，将采集该端口上的全部页面 target。");

  const expression = buildExpression();
  const captured = [];
  for (const [index, target] of targets.slice(0, MAX_TARGETS).entries()) {
    const safeUrl = PRIVACY.targetUrl(target.url);
    let session = null;
    try {
      session = await new CdpSession(target, found.port).open();
      let data = PRIVACY.capture(await session.evaluate(expression), PROBES);
      const readyDeadline = Date.now() + 25000;
      while (data?.notReady && Date.now() < readyDeadline) {
        await sleep(1200);
        data = PRIVACY.capture(await session.evaluate(expression), PROBES);
      }
      if (data?.notReady) data = { error: "page-not-ready" };
      captured.push({ index: index + 1, url: safeUrl, data });
    } catch (error) {
      captured.push({ index: index + 1, url: safeUrl, data: { error: PRIVACY.error(error?.message) } });
    } finally {
      session?.close();
    }
  }

  const usable = captured.filter((entry) => !entry.data.error);
  if (!usable.length) {
    for (const entry of captured) printTargetSummary(entry);
    console.error("\n所有页面采集均失败。");
    process.exit(4);
  }

  const body = serializeFixture("one-shot", found, captured);
  const outFile = options.out ??
    path.resolve(`codex-dom-fixture-${os.platform()}-${timestamp()}.json`);
  await fs.mkdir(path.dirname(outFile), { recursive: true });
  await fs.writeFile(outFile, body);

  for (const entry of captured) printTargetSummary(entry);
  console.log(`\n→ 已写入指定快照文件（${(body.length / 1024 / 1024).toFixed(2)} MB）`);
  console.log("下一步: 把该 JSON 文件发回分析方；另一平台运行同一脚本后对比两份快照。");
}

process.on("unhandledRejection", (reason) => {
  console.error(`警告: ${PRIVACY.error(reason?.message)}`);
});

main().catch((error) => {
  console.error(`失败: ${PRIVACY.error(error?.message)}`);
  process.exit(1);
});
