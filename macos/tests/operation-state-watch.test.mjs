import assert from "node:assert/strict";
import fs from "node:fs/promises";
import path from "node:path";
import vm from "node:vm";
import test from "node:test";

const source = await fs.readFile(new URL("../scripts/injector.mjs", import.meta.url), "utf8");
const between = (start, end) => {
  const first = source.indexOf(start);
  const last = source.indexOf(end, first);
  assert.ok(first >= 0 && last > first);
  return source.slice(first, last);
};
const uiSource = between("function operationUiExpression(", "\nasync function removeFromSession(");
const watchSource = between("async function watchOperationState(", "\nasync function runWatch(");
const runWatchSource = between("async function runWatch(", "\nasync function runOneShotAndExit(");
const token = "123:1234567890123:1";
const newerToken = "456:1234567890124:1";

function rendererFixture() {
  let host = null;
  let time = 1000;
  let sequence = 0;
  const timers = new Map();
  const nodes = new Set();
  const createNode = () => ({
    dataset: {}, style: { setProperty() {} }, setAttribute() {}, append() {},
    attachShadow() {
      this.shadowRoot = { append() {}, querySelector() { return null; } };
      return this.shadowRoot;
    },
    remove() { nodes.delete(this); if (host === this) host = null; },
  });
  const context = vm.createContext({
    OPERATION_UI_HOST_ID: "operation", OPERATION_UI_REGISTRY_KEY: "operationRegistry",
    OPERATION_UI_CSS: "", selectorLiteral: () => JSON.stringify('[role="main"]'),
    Date: { now: () => time }, window: {},
    document: {
      getElementById() { return host; }, querySelector() { return null; },
      createElement: createNode, body: {},
      documentElement: {
        getBoundingClientRect() { return { top: 0, left: 0, width: 1000, height: 800 }; },
        append(node) { host = node; nodes.add(node); },
      },
    },
    innerWidth: 1000, innerHeight: 800,
    getComputedStyle: () => ({ backgroundColor: "rgb(255, 255, 255)" }),
    matchMedia: () => ({ matches: true }),
    setTimeout(callback, delay) { const id = ++sequence; timers.set(id, { at: time + delay, callback }); return id; },
    clearTimeout(id) { timers.delete(id); },
    console,
  });
  vm.runInContext(uiSource, context);
  const evaluate = (expression) => vm.runInContext(expression, context);
  const session = { closed: false, evaluate: async (expression) => evaluate(expression) };
  return {
    context, nodes, session, get host() { return host; },
    ui(action, operationToken = token, state = "loading") {
      return evaluate(context.operationUiExpression(action, operationToken, state, state));
    },
    async present(operationToken, state) {
      return context.presentOperationUi(session, operationToken, state, state);
    },
    advance(ms) {
      const until = time + ms;
      while (true) {
        const next = [...timers].filter(([, timer]) => timer.at <= until)
          .sort((left, right) => left[1].at - right[1].at)[0];
        if (!next) break;
        time = next[1].at;
        timers.delete(next[0]);
        next[1].callback();
      }
      time = until;
    },
  };
}

test("delayed loading cannot cancel a pending terminal update", async () => {
  const fixture = rendererFixture();
  await fixture.present(token, "loading");
  assert.equal(fixture.ui("update", token, "success").deferred, true);
  await fixture.present(token, "loading");
  fixture.advance(701);
  assert.equal(fixture.host.dataset.state, "success");
});

test("completed progress cannot reopen after its terminal card expires", async () => {
  const fixture = rendererFixture();
  await fixture.present(token, "loading");
  fixture.advance(701);
  await fixture.present(token, "success");
  fixture.advance(1801);
  assert.equal(fixture.host, null);
  await fixture.present(token, "loading");
  assert.equal(fixture.host, null);
});

test("completion before loading arrives still closes that token", async () => {
  const fixture = rendererFixture();
  fixture.ui("hide");
  await fixture.present(token, "loading");
  assert.equal(fixture.host, null);
});

test("old completion and old terminal timers preserve the newer card", async () => {
  const fixture = rendererFixture();
  await fixture.present(token, "loading");
  fixture.ui("update", token, "success");
  await fixture.present(newerToken, "loading");
  fixture.ui("hide", token);
  fixture.advance(701);
  assert.equal(fixture.host.dataset.operationToken, newerToken);
  assert.equal(fixture.host.dataset.state, "loading");
  assert.equal(fixture.nodes.size, 1);
});

for (const state of ["error", "cancelled"]) {
  test(`delayed loading preserves ${state} feedback`, async () => {
    const fixture = rendererFixture();
    await fixture.present(token, "loading");
    fixture.ui("update", token, state);
    await fixture.present(token, "loading");
    fixture.advance(701);
    assert.equal(fixture.host.dataset.state, state);
    assert.equal(fixture.host.dataset.visible, "true");
  });
}

test("operation watcher reconciles a missed filesystem event and cleans its timer", async () => {
  let snapshot = { token, status: "applying", updatedAt: 1 };
  let audit;
  let read;
  let closed = false;
  let timerCleared = false;
  const events = [];
  const watch = vm.runInNewContext(`(${watchSource})`, {
    path, console,
    readOperationState: async () => snapshot,
    watchFs: () => ({ on() {}, close() { closed = true; } }),
    setTimeout(callback) { read = callback; return 1; }, clearTimeout() {},
    setInterval(callback) { audit = callback; return { unref() {} }; },
    clearInterval() { timerCleared = true; },
  });
  const stop = await watch("/fixture/operation-state.plist", (operation) => events.push(operation.status));
  try {
    snapshot = { token, status: "success", updatedAt: 2 };
    audit?.();
    await read?.();
    assert.deepEqual(events, ["applying", "success"]);
    audit();
    await read();
    assert.equal(events.length, 2);
  } finally { stop(); }
  assert.equal(closed, true);
  assert.equal(timerCleared, true);
});

async function discoveryFixture(status, { verificationPass = true } = {}) {
  const fixture = rendererFixture();
  let operationCallback;
  const handlers = new Map();
  const errors = [];
  const operation = { token, status: "applying", updatedAt: Date.now() / 1000 };
  const context = {
    console: { log() {}, error(message) { errors.push(message); } },
    process: { pid: 123, on(name, callback) { handlers.set(name, callback); } },
    DISCOVERY_BACKOFF: { initialMs: 1 },
    loadPayload: async () => ({ revision: "r1", payload: "r1", theme: { id: "fixture", name: "Fixture" }, preferences: {}, timings: { buildMs: 1 } }),
    readThemePreferences: async () => ({}), themePreferencesPath: () => "/fixture/preferences.json",
    invalidateStaticPayloadAssets() {}, watchPayloadSources: () => () => {},
    watchOperationState: async (_path, callback) => { operationCallback = callback; await callback(operation); return () => {}; },
    isFreshBusyOperation: (value) => value.status === "applying",
    operationKindMessage: () => "applying",
    listAppTargets: async () => [{ id: "main" }],
    connectTarget: async () => ({
      ...fixture.session, on() {}, close() { this.closed = true; },
      send: async () => ({ identifier: "early" }),
      evaluate: async () => false,
    }),
    waitForCodexProbe: async () => {
      await operationCallback({ ...operation, status });
      return { codex: true };
    },
    earlyPayloadFor: () => "early", applyToSession: async () => {},
    nextOperationToken: () => newerToken,
    waitForVerifiedSession: async () => ({ pass: verificationPass, revision: "r1" }),
    presentOperationUi: (_session, operationToken, state) => fixture.present(operationToken, state),
    bestEffortOperationUi: async (_session, action, operationToken, state) => fixture.ui(action, operationToken, state),
    setTimeout(callback) { handlers.get("SIGTERM")(); queueMicrotask(callback); return 1; }, clearTimeout() {},
  };
  await vm.runInNewContext(`${runWatchSource}\nrunWatch({ themeDir: "/fixture", operationState: "/fixture/state", timeoutMs: 100 });`, context);
  fixture.advance(701);
  assert.equal(errors.length, verificationPass ? 0 : 1, errors.join(", "));
  if (!verificationPass) assert.match(errors[0], /Initial theme verification failed/);
  return fixture;
}

test("success while a new renderer is probing cannot strand loading", async () => {
  const fixture = await discoveryFixture("success");
  assert.equal(fixture.host, null);
});

for (const queued of [false, true]) {
  test(`${queued ? "queued" : "loading"} refresh keeps its token after foreground completion`, async () => {
    const fixture = rendererFixture();
    await fixture.present(token, "loading");
    const record = { session: fixture.session, appliedRevision: "before", earlyScriptIds: new Set() };
    const refreshSource = between("  const refreshPayload = async (", "\n  const queuePayloadRefresh =");
    const queueSource = between("  const queuePayloadRefresh =", "\n  const closePayloadWatchers =");
    let pendingRefresh;
    const context = {
      console: { log() {}, error(message) { throw new Error(message); } },
      activeOperation: { token, status: "applying" }, refreshGeneration: 1,
      mutationEpoch: 0, controlOnly: false, sessions: new Map([["main", record]]),
      reloadChain: Promise.resolve(), reloadTimer: null,
      setTimeout(callback) { pendingRefresh = callback; return 1; }, clearTimeout() {},
      options: { themeDir: "/fixture", timeoutMs: 100 },
      current: { revision: "before", theme: { id: "fixture", name: "Fixture" } },
      loadPayload: async () => {
        fixture.ui("hide", token);
        context.activeOperation = null;
        return { revision: "after", payload: "payload", theme: { id: "fixture", name: "Fixture" }, timings: { buildMs: 1 } };
      },
      nextOperationToken: () => newerToken,
      presentOperationUi: (_session, operationToken, state) => fixture.present(operationToken, state),
      registerEarlyForRecord: async () => "early", removeEarlyIdentifier: async () => {},
      applyToSession: async () => {}, waitForVerifiedSession: async () => ({ pass: true }),
    };
    if (queued) {
      vm.runInNewContext(`${refreshSource}\n${queueSource}\nqueuePayloadRefresh();`, context);
      fixture.ui("hide", token);
      context.activeOperation = null;
      pendingRefresh();
      await context.reloadChain;
    } else {
      await vm.runInNewContext(`${refreshSource}\nrefreshPayload();`, context);
    }
    assert.equal(fixture.host, null);
    assert.equal(record.operationToken, token);
    assert.equal(record.appliedRevision, "after");
  });
}

for (const [status, state] of [["failed", "error"], ["cancelled", "cancelled"]]) {
  for (const verificationPass of [true, false]) {
    test(`${status} while probing retains feedback when verification ${verificationPass ? "passes" : "fails"}`, async () => {
      const fixture = await discoveryFixture(status, { verificationPass });
      assert.equal(fixture.host?.dataset.state, state);
    });
  }
}
