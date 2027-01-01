import assert from "node:assert/strict";
import fs from "node:fs/promises";
import path from "node:path";
import test from "node:test";
import vm from "node:vm";

const source = await fs.readFile(new URL("../scripts/injector.mjs", import.meta.url), "utf8");
const between = (startToken, endToken) => {
  const start = source.indexOf(startToken);
  const end = source.indexOf(endToken, start);
  assert.ok(start > 0 && end > start, `Missing slice ${startToken} .. ${endToken}`);
  return source.slice(start, end);
};

const watchOpSource = between("async function watchOperationState(", "\nasync function runWatch(");
const runWatchSource = between("async function runWatch(", "\nasync function runOneShotAndExit(");

test("closed Codex outage skips preference reads, cache invalidation, and payload rebuilds", async () => {
  let tick = 100_000;
  let pollCount = 0;
  let loadCalls = 0;
  let prefCalls = 0;
  let invalidateCalls = 0;
  let stampCalls = 0;
  const handlers = new Map();

  class FakeDate extends Date {
    constructor(...args) { super(...(args.length ? args : [tick])); }
    static now() { return tick; }
  }
  const context = {
    Map, Set, Promise, Math, JSON,
    Date: FakeDate,
    process: { pid: 1, on: (name, handler) => handlers.set(name, handler) },
    console: { log() {}, error() {} },
    DISCOVERY_BACKOFF: { initialMs: 100 },
    nextDiscoveryDelayMs: () => 30_000,
    discoveryLogIntervalMs: () => 60_000,
    loadPayload: async () => {
      loadCalls += 1;
      return {
        revision: "r1",
        payload: "r1",
        theme: { id: "fixture", name: "Fixture", image: "bg.png" },
        preferences: {},
        sourceStamp: { themeStamp: "t1", staticStamp: "s1" },
        timings: { buildMs: 1 },
      };
    },
    readPayloadSourceStamp: async () => {
      stampCalls += 1;
      return { themeStamp: "t1", staticStamp: "s1" };
    },
    readThemePreferences: async () => {
      prefCalls += 1;
      return {};
    },
    themePreferencesPath: () => "/fixture/preferences.json",
    invalidateStaticPayloadAssets() { invalidateCalls += 1; },
    watchPayloadSources: () => () => {},
    watchOperationState: async () => () => {},
    listAppTargets: async () => { throw new Error("ECONNREFUSED"); },
    connectTarget: async () => { throw new Error("unexpected connect"); },
    waitForCodexProbe: async () => ({ codex: true }),
    earlyPayloadFor: () => "early",
    nextOperationToken: () => "op",
    applyToSession: async () => {},
    waitForVerifiedSession: async () => ({ pass: true }),
    presentOperationUi: async () => {},
    bestEffortOperationUi: async () => true,
    setTimeout(callback) {
      tick += 35_000;
      pollCount += 1;
      if (pollCount >= 4) handlers.get("SIGTERM")();
      queueMicrotask(callback);
      return 1;
    },
    clearTimeout() {},
  };

  await vm.runInNewContext(`${runWatchSource}\nrunWatch({ themeDir: "/fixture", timeoutMs: 100 });`, context);
  assert.equal(loadCalls, 1, "must only load payload once at startup while Codex stays closed");
  assert.equal(invalidateCalls, 0, "must never invalidate static payload cache while Codex is closed");
  assert.equal(prefCalls, 0, "must not poll theme preferences while Codex is closed");
  assert.equal(stampCalls, 0, "must not stat payload sources while Codex is closed");
});

test("connected idle watch skips payload rebuild when source stamps are unchanged and reloads only what changed", async () => {
  let tick = 100_000;
  let pollCount = 0;
  let loadCalls = 0;
  let invalidateCalls = 0;
  let revision = "r1";
  let currentStamp = { themeStamp: "t1", staticStamp: "s1" };
  const handlers = new Map();

  class FakeDate extends Date {
    constructor(...args) { super(...(args.length ? args : [tick])); }
    static now() { return tick; }
  }
  const context = {
    Map, Set, Promise, Math, JSON,
    Date: FakeDate,
    process: { pid: 1, on: (name, handler) => handlers.set(name, handler) },
    console: { log() {}, error() {} },
    DISCOVERY_BACKOFF: { initialMs: 100 },
    loadPayload: async () => {
      loadCalls += 1;
      return {
        revision,
        payload: revision,
        theme: { id: "fixture", name: "Fixture", image: "bg.png" },
        preferences: {},
        sourceStamp: { ...currentStamp },
        timings: { buildMs: 1 },
      };
    },
    readPayloadSourceStamp: async () => ({ ...currentStamp }),
    readThemePreferences: async () => ({}),
    themePreferencesPath: () => "/fixture/preferences.json",
    invalidateStaticPayloadAssets() { invalidateCalls += 1; },
    watchPayloadSources: () => () => {},
    watchOperationState: async () => () => {},
    listAppTargets: async () => [{ id: "one" }],
    connectTarget: async () => ({
      closed: false,
      on() {},
      send: async () => ({ identifier: "early-1" }),
      evaluate: async () => false,
      close() { this.closed = true; },
    }),
    waitForCodexProbe: async () => ({ codex: true }),
    earlyPayloadFor: () => "early",
    nextOperationToken: () => "op",
    applyToSession: async () => {},
    waitForVerifiedSession: async () => ({ pass: true, revision }),
    presentOperationUi: async () => {},
    bestEffortOperationUi: async () => true,
    setTimeout(callback) {
      tick += 35_000;
      pollCount += 1;
      // Poll 1 & 2: nothing changed on disk over 70s -> must NOT rebuild or invalidate.
      if (pollCount === 3) {
        // Poll 3: only theme file changed -> must reload without invalidating static assets.
        currentStamp = { themeStamp: "t2", staticStamp: "s1" };
        revision = "r2";
      } else if (pollCount === 4) {
        // Poll 4: static asset changed -> must invalidate static cache AND reload.
        currentStamp = { themeStamp: "t2", staticStamp: "s2" };
        revision = "r3";
      } else if (pollCount >= 5) {
        handlers.get("SIGTERM")();
      }
      queueMicrotask(callback);
      return 1;
    },
    clearTimeout() {},
  };

  await vm.runInNewContext(`${runWatchSource}\nrunWatch({ themeDir: "/fixture", timeoutMs: 100 });`, context);
  assert.equal(loadCalls, 3, "expected 1 initial load + 1 theme change + 1 static change (no idle rebuilds)");
  assert.equal(invalidateCalls, 1, "static cache must invalidate only when staticStamp changes");
});

test("watchOperationState skips plutil reads when plist file stamp is unchanged and retries after read errors", async () => {
  const token = "123:1700000000000:1";
  let fileStamp = "100:64:11";
  let snapshot = { token, status: "applying", updatedAt: 1 };
  let failRead = false;
  let readCalls = 0;
  let audit;
  let scheduled;
  let fsEvent;
  const events = [];

  const watch = vm.runInNewContext(`(${watchOpSource})`, {
    path,
    console: { log() {}, error() {} },
    readOperationStateStamp: async () => fileStamp,
    readOperationState: async () => {
      readCalls += 1;
      if (failRead) throw new Error("transient plutil failure");
      return snapshot;
    },
    watchFs: (_dir, _opts, cb) => {
      fsEvent = cb;
      return { on() {}, close() {} };
    },
    setTimeout(callback) { scheduled = callback; return 1; },
    clearTimeout() {},
    setInterval(callback) { audit = callback; return { unref() {} }; },
    clearInterval() {},
  });

  const stop = await watch("/fixture/operation-state.plist", (op) => events.push(op.status));
  try {
    assert.equal(readCalls, 1, "initial read must run once");
    assert.deepEqual(events, ["applying"]);

    // Repeated audit ticks with unchanged file stamp must not invoke readOperationState (plutil).
    audit(); await scheduled();
    audit(); await scheduled();
    audit(); await scheduled();
    assert.equal(readCalls, 1, "unchanged file stamp must skip plutil subprocess calls");

    // When stamp changes but plutil transiently fails, stamp must not latch; next audit retries.
    fileStamp = "200:70:12";
    snapshot = { token, status: "success", updatedAt: 2 };
    failRead = true;
    audit(); await scheduled();
    assert.equal(readCalls, 2);
    assert.deepEqual(events, ["applying"]);

    failRead = false;
    audit(); await scheduled();
    assert.equal(readCalls, 3);
    assert.deepEqual(events, ["applying", "success"]);

    // Subsequent unchanged audit ticks stay quiet again.
    audit(); await scheduled();
    assert.equal(readCalls, 3);

    // Direct fs.watch event forces a read even if stat matches.
    snapshot = { token, status: "paused", updatedAt: 3 };
    fsEvent("change", "operation-state.plist");
    await scheduled();
    assert.equal(readCalls, 4);
    assert.deepEqual(events, ["applying", "success", "paused"]);
  } finally {
    stop();
  }
});

test("watchOperationState does not latch stale operation when plist changes mid-read", async () => {
  const token = "123:1700000000000:2";
  let fileStamp = "100:64:21";
  let snapshot = { token, status: "pausing", updatedAt: 1 };
  let readCalls = 0;
  let scheduled = null;
  let fsEvent;
  const events = [];

  const watch = vm.runInNewContext(`(${watchOpSource})`, {
    path,
    console: { log() {}, error() {} },
    readOperationStateStamp: async () => fileStamp,
    readOperationState: async () => {
      readCalls += 1;
      const result = snapshot;
      if (readCalls === 2) {
        // Simulate atomic replacement happening while plutil is still reading old inode.
        fileStamp = "300:72:23";
        snapshot = { token, status: "failed", updatedAt: 2 };
      }
      return result;
    },
    watchFs: (_dir, _opts, cb) => {
      fsEvent = cb;
      return { on() {}, close() {} };
    },
    setTimeout(callback) { scheduled = callback; return 1; },
    clearTimeout() {},
    setInterval() { return { unref() {} }; },
    clearInterval() {},
  });

  const stop = await watch("/fixture/operation-state.plist", (op) => events.push(op.status));
  try {
    assert.deepEqual(events, ["pausing"]);
    fsEvent("change", "operation-state.plist");
    const first = scheduled;
    scheduled = null;
    await first();
    assert.ok(scheduled, "mid-read file stamp change must schedule an immediate follow-up read");
    const followUp = scheduled;
    scheduled = null;
    await followUp();
    assert.deepEqual(events, ["pausing", "failed"]);
  } finally {
    stop();
  }
});

test("same-revision stamp change updates current.sourceStamp instead of rebuilding every 30s", async () => {
  let tick = 100_000;
  let pollCount = 0;
  let loadCalls = 0;
  let currentStamp = { themeStamp: "t1", staticStamp: "s1" };
  const handlers = new Map();

  const context = {
    Map, Set, Promise, Math, JSON,
    Date: { now: () => tick },
    process: { pid: 1, on: (name, handler) => handlers.set(name, handler) },
    console: { log() {}, error() {} },
    DISCOVERY_BACKOFF: { initialMs: 100 },
    loadPayload: async () => {
      loadCalls += 1;
      return {
        revision: "same-rev",
        payload: "same-rev",
        theme: { id: "fixture", name: "Fixture", image: "bg.png" },
        preferences: {},
        sourceStamp: { ...currentStamp },
        timings: { buildMs: 1 },
      };
    },
    readPayloadSourceStamp: async () => ({ ...currentStamp }),
    readThemePreferences: async () => ({}),
    themePreferencesPath: () => "/fixture/preferences.json",
    invalidateStaticPayloadAssets() {},
    watchPayloadSources: () => () => {},
    watchOperationState: async () => () => {},
    listAppTargets: async () => [{ id: "one" }],
    connectTarget: async () => ({
      closed: false,
      on() {},
      send: async () => ({ identifier: "early-1" }),
      evaluate: async () => false,
      close() { this.closed = true; },
    }),
    waitForCodexProbe: async () => ({ codex: true }),
    earlyPayloadFor: () => "early",
    nextOperationToken: () => "op",
    applyToSession: async () => {},
    waitForVerifiedSession: async () => ({ pass: true, revision: "same-rev" }),
    presentOperationUi: async () => {},
    bestEffortOperationUi: async () => true,
    setTimeout(callback) {
      tick += 35_000;
      pollCount += 1;
      if (pollCount === 1) {
        // Touch mtime / edit unrelated theme preference -> stamp changes, revision stays identical.
        currentStamp = { themeStamp: "t2-same-content", staticStamp: "s1" };
      }
      if (pollCount >= 5) handlers.get("SIGTERM")();
      queueMicrotask(callback);
      return 1;
    },
    clearTimeout() {},
  };

  await vm.runInNewContext(`${runWatchSource}\nrunWatch({ themeDir: "/fixture", timeoutMs: 100 });`, context);
  assert.equal(loadCalls, 2, "must reload once to verify unchanged content, then stay idle on subsequent 30s audits");
});

test("loadStaticPayloadAssets binds staticStamp at cache load time rather than re-stamping on cache hit", () => {
  const staticFn = between("async function loadStaticPayloadAssets()", "\nfunction invalidateStaticPayloadAssets()");
  assert.match(staticFn, /staticStampBefore = await readStaticAssetStamp\(\)/);
  assert.match(staticFn, /staticStampAfter = await readStaticAssetStamp\(\)/);
  assert.match(staticFn, /return \{ css, template, appearancePresets, staticStamp \}/);
  const loadPayloadFn = between("export async function loadPayload(", "\nexport function assertPayloadIntegrity(");
  assert.match(loadPayloadFn, /loaded\.imageFileStamp/, "loadPayload must bind themeStamp to the exact opened image FD stat");
});

test("watchOperationState falls back to 1s audit instead of spinning when stat returns null", async () => {
  const token = "123:1700000000000:3";
  let scheduled = null;
  let readCalls = 0;

  const watch = vm.runInNewContext(`(${watchOpSource})`, {
    path,
    console: { log() {}, error() {} },
    readOperationStateStamp: async () => null,
    readOperationState: async () => {
      readCalls += 1;
      return { token, status: "success", updatedAt: 1 };
    },
    watchFs: () => ({ on() {}, close() {} }),
    setTimeout(callback) { scheduled = callback; return 1; },
    clearTimeout() {},
    setInterval() { return { unref() {} }; },
    clearInterval() {},
  });

  const stop = await watch("/fixture/operation-state.plist", () => {});
  try {
    assert.equal(readCalls, 1);
    assert.equal(scheduled, null, "stat failure must not trigger an immediate 10ms retry loop");
  } finally {
    stop();
  }
});

test("preference key-order changes with identical revision sync current.preferences instead of reloading every second", async () => {
  let tick = 100_000;
  let pollCount = 0;
  let loadCalls = 0;
  let prefs = { a: 1, b: 2 };
  const handlers = new Map();

  const context = {
    Map, Set, Promise, Math, JSON,
    Date: { now: () => tick },
    process: { pid: 1, on: (name, handler) => handlers.set(name, handler) },
    console: { log() {}, error() {} },
    DISCOVERY_BACKOFF: { initialMs: 100 },
    loadPayload: async () => {
      loadCalls += 1;
      return {
        revision: "same-rev",
        payload: "same-rev",
        theme: { id: "fixture", name: "Fixture", image: "bg.png" },
        preferences: { ...prefs },
        sourceStamp: { themeStamp: "t1", staticStamp: "s1" },
        timings: { buildMs: 1 },
      };
    },
    readPayloadSourceStamp: async () => ({ themeStamp: "t1", staticStamp: "s1" }),
    readThemePreferences: async () => ({ ...prefs }),
    themePreferencesPath: () => "/fixture/preferences.json",
    invalidateStaticPayloadAssets() {},
    watchPayloadSources: () => () => {},
    watchOperationState: async () => () => {},
    listAppTargets: async () => [{ id: "one" }],
    connectTarget: async () => ({
      closed: false,
      on() {},
      send: async () => ({ identifier: "early-1" }),
      evaluate: async () => false,
      close() { this.closed = true; },
    }),
    waitForCodexProbe: async () => ({ codex: true }),
    earlyPayloadFor: () => "early",
    nextOperationToken: () => "op",
    applyToSession: async () => {},
    waitForVerifiedSession: async () => ({ pass: true, revision: "same-rev" }),
    presentOperationUi: async () => {},
    bestEffortOperationUi: async () => true,
    setTimeout(callback) {
      tick += 1200;
      pollCount += 1;
      if (pollCount === 1) {
        // Reorder keys without changing revision.
        prefs = { b: 2, a: 1 };
      }
      if (pollCount >= 5) handlers.get("SIGTERM")();
      queueMicrotask(callback);
      return 1;
    },
    clearTimeout() {},
  };

  await vm.runInNewContext(`${runWatchSource}\nrunWatch({ themeDir: "/fixture", timeoutMs: 100 });`, context);
  assert.equal(loadCalls, 2, "must sync reordered preferences once and stop reloading on subsequent polls");
});
