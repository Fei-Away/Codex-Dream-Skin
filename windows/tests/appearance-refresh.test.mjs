import assert from "node:assert/strict";
import fs from "node:fs/promises";
import vm from "node:vm";

const source = await fs.readFile(new URL("../scripts/injector.mjs", import.meta.url), "utf8");
const start = source.indexOf("async function runWatch(options) {");
const end = source.indexOf('\nif (path.resolve(process.argv[1]', start);
assert.ok(start > 0 && end > start);
let tick = 100000;
let polls = 0;
let revision = "initial";
let preferences = {};
let firstRefresh = true;
const handlers = new Map();
const applications = [];
const verifications = [];
const failures = [];
const connections = [];
const anchor = { closed: false, close() { this.closed = true; } };
const candidate = () => ({
  fingerprint: revision, sourceStamp: "same", theme: { id: "fixture" }, preferences,
});
const context = {
  Map, Set, Math, JSON, Promise,
  Date: { now: () => tick },
  process: { on: (name, callback) => handlers.set(name, callback) },
  console: { log() {}, error(message) { failures.push(message); } },
  STRONG_THEME_AUDIT_MS: 30000,
  CdpIdentityMismatchError: class extends Error {},
  connectBrowserIdentityAnchor: async () => anchor,
  fileExists: async () => false,
  listAppTargets: async () => [{ id: "one" }, { id: "two" }],
  readThemePreferences: async () => preferences,
  themePreferencesPath: () => "/fixture/preferences.json",
  readThemeSourceStamp: async () => "same",
  loadTheme: async () => candidate(),
  loadPayload: async (_directory, loaded = candidate()) => ({
    ...loaded, payload: loaded.fingerprint, revision: loaded.fingerprint,
  }),
  connectTarget: async ({ id }) => {
    const session = {
      id, installed: null, closed: false,
      events: new Map(),
      on(name, callback) { this.events.set(name, callback); },
      evaluate: async () => false, close() { this.closed = true; },
    };
    connections.push(session);
    return session;
  },
  registerEarlyPayload: async () => "early",
  removeEarlyPayload: async () => {},
  invalidateEarlyPayload: async () => {},
  earlyPayloadFor: (_payload, generation) => generation,
  waitForCodexProbe: async () => ({ codex: true }),
  applyToSession: async (session, payload) => {
    session.installed = payload;
    applications.push([session.id, payload]);
  },
  waitForVerifiedSession: async (session, id, _timeout, _theme, expectedRevision) => {
    verifications.push([id, expectedRevision]);
    if (expectedRevision === "next" && id === "one" && firstRefresh) {
      firstRefresh = false;
      return { pass: false };
    }
    return { pass: session.installed === expectedRevision };
  },
  setTimeout(callback) {
    polls += 1;
    tick += 1200;
    if (polls === 1) {
      revision = "next";
      preferences = { appearanceOverrides: { composerBlur: 0 } };
    }
    if (polls === 3) {
      const reloading = connections.find(s => s.id === "two" && !s.closed);
      reloading.installed = null;
      reloading.events.get("Runtime.executionContextsCleared")();
    }
    if (polls >= 5) handlers.get("SIGTERM")();
    queueMicrotask(callback);
  },
};
await vm.runInNewContext(`${source.slice(start, end)}\nrunWatch({ themeDir: "/fixture", timeoutMs: 100 });`, context);
for (const id of ["one", "two"]) {
  assert.ok(verifications.some(([target, revision]) => target === id && revision === "initial"));
  assert.ok(verifications.some(([target, revision]) => target === id && revision === "next"));
}
assert.equal(applications.filter(([id, revision]) => id === "one" && revision === "next").length, 2);
assert.equal(applications.filter(([id, revision]) => id === "two" && revision === "next").length, 2,
  "A new document in the same target must recover the current theme after a reload.");
assert.equal(connections.filter(s => s.id === "two").at(-1).installed, "next");
assert.ok(failures.some((message) => message.includes("Theme refresh verification failed")));
assert.ok(connections.every((session) => session.closed));
assert.equal(anchor.closed, true);
console.log("PASS: Windows polls appearance-only changes, verifies initial and refreshed payloads, and reconnects after failed verification");
