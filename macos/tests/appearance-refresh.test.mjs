import assert from "node:assert/strict";
import fs from "node:fs/promises";
import vm from "node:vm";

const source = await fs.readFile(new URL("../scripts/injector.mjs", import.meta.url), "utf8");
const start = source.indexOf("async function runWatch(options) {");
const end = source.indexOf("\nasync function runOneShotAndExit", start);
assert.ok(start > 0 && end > start);

async function runFixture({ supersede = false } = {}) {
  let tick = 100000;
  let pollCount = 0;
  let revision = "initial";
  let preferences = {};
  let dirty;
  let firstNext = true;
  let identifier = 0;
  const handlers = new Map();
  const applications = [];
  const confirmations = [];
  const failures = [];
  const sessionById = new Map();
  const context = {
    Map, Set, Promise, Math, JSON,
    Date: { now: () => tick },
    process: { pid: 1, on: (name, handler) => handlers.set(name, handler) },
    console: { log() {}, error(message) { failures.push(message); } },
    DISCOVERY_BACKOFF: { initialMs: 1 },
    loadPayload: async () => ({
      revision, payload: revision, theme: { id: "fixture", name: "Fixture" },
      preferences, timings: { buildMs: 1 },
    }),
    readThemePreferences: async () => preferences,
    themePreferencesPath: () => "/fixture/preferences.json",
    invalidateStaticPayloadAssets() {},
    watchPayloadSources(_directory, callback) { dirty = callback; return () => {}; },
    watchOperationState: async () => () => {},
    listAppTargets: async () => [{ id: "one" }, { id: "two" }],
    connectTarget: async (target) => {
      const session = {
        id: target.id, closed: false, installed: null,
        on() {},
        send: async (method) => method === "Page.addScriptToEvaluateOnNewDocument"
          ? { identifier: String(++identifier) } : {},
        evaluate: async () => false,
        close() { this.closed = true; },
      };
      sessionById.set(target.id, session);
      return session;
    },
    waitForCodexProbe: async () => ({ codex: true }),
    earlyPayloadFor: (_payload, generation) => generation,
    nextOperationToken: () => "operation",
    applyToSession: async (session, payload) => {
      session.installed = payload;
      applications.push([session.id, payload]);
    },
    waitForVerifiedSession: async (session) => {
      if (session.installed === "next" && session.id === "one" && firstNext) {
        firstNext = false;
        if (supersede) {
          revision = "final";
          preferences = { transparency: 100 };
          dirty({});
        } else return { pass: false, revision: "next" };
      }
      return { pass: true, revision: session.installed };
    },
    presentOperationUi: async (session, _token, state) => {
      confirmations.push([session.id, session.installed, state]);
    },
    bestEffortOperationUi: async () => true,
    setTimeout(callback, delay) {
      if (delay === 45) {
        queueMicrotask(callback);
      } else {
        tick += 1200;
        pollCount += 1;
        if (pollCount === 1) {
          revision = "next";
          preferences = { transparency: 60 };
        }
        if (pollCount >= 5) handlers.get("SIGTERM")();
        queueMicrotask(callback);
      }
      return 1;
    },
    clearTimeout() {},
  };
  await vm.runInNewContext(`${source.slice(start, end)}\nrunWatch({ themeDir: "/fixture", timeoutMs: 100 });`, context);
  assert.equal(pollCount, 5);
  assert.ok([...sessionById.values()].every((session) => session.closed));
  return { applications, confirmations, failures };
}

const retry = await runFixture();
assert.equal(retry.applications.filter(([id, revision]) => id === "one" && revision === "next").length, 2);
assert.equal(retry.applications.filter(([id, revision]) => id === "two" && revision === "next").length, 1);
assert.equal(retry.confirmations.filter(([id, revision, state]) => id === "one" && revision === "next" && state === "success").length, 1);
assert.equal(retry.confirmations.filter(([id, revision, state]) => id === "one" && revision === "next" && state === "error").length, 1);
assert.ok(retry.failures.some((message) => message.includes("Theme refresh verification failed")));

const latest = await runFixture({ supersede: true });
assert.equal(latest.confirmations.filter(([, revision, state]) => revision === "next" && state === "success").length, 0);
for (const id of ["one", "two"]) {
  assert.ok(latest.applications.some(([target, revision]) => target === id && revision === "final"));
  assert.equal(latest.confirmations.filter(([target, revision, state]) => target === id && revision === "final" && state === "success").length, 1);
}
console.log("PASS: missed preference events converge, failed revisions retry per renderer, and superseded previews never claim success");
