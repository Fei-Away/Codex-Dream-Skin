import assert from "node:assert/strict";
import fs from "node:fs/promises";
import { PassThrough } from "node:stream";
import test from "node:test";
import vm from "node:vm";
import {
  APPEARANCE_LINE_LIMIT, AppearanceProtocol, appearanceEditorExpression,
  runAppearanceEditor, validateAppearanceEntry,
} from "../scripts/injector.mjs";

const initial = { themeID: "fixture", entry: {}, language: "en" };
const binding = { ...initial, revision: "revision", token: "editor-token" };

function renderer(messages = [], options = {}) {
  const resolutions = [];
  const intervals = new Map();
  let tick = 0;
  let closed = 0;
  let opened = 0;
  let timerID = 0;
  let projected = "draft";
  const state = {
    themeId: "fixture", revision: "revision", installToken: "install-token",
    openAppearanceEditor(request) {
      opened += 1;
      this.appearanceEditor = {
        token: request.token,
        takeMessage() { return messages.shift() ?? null; },
        preview(entry) { projected = entry; return true; },
        resolveSave(result) {
          resolutions.push(result);
          if (result.saved) projected = "saved";
          options.onResolution?.(result, messages);
        },
        close() {
          closed += 1;
          if (projected !== "saved") projected = "baseline";
          state.appearanceEditor = null;
        },
      };
      return true;
    },
  };
  const context = vm.createContext({
    window: { __CODEX_DREAM_SKIN_STATE__: state }, TextEncoder,
    Date: { now: () => tick },
    setInterval(callback) { intervals.set(++timerID, callback); return timerID; },
    clearInterval(identifier) { intervals.delete(identifier); },
  });
  const handlers = new Map();
  const session = {
    target: { id: "one" }, closed: false,
    on(name, callback) { handlers.set(name, callback); },
    async evaluate(expression) { return JSON.parse(JSON.stringify(vm.runInContext(expression, context))); },
    close() { this.closed = true; },
  };
  return {
    state, context, session, resolutions, messages, handlers,
    evaluate: (action, value) => session.evaluate(appearanceEditorExpression(action, binding, value)),
    advance(milliseconds) { tick += milliseconds; for (const callback of intervals.values()) callback(); },
    get closed() { return closed; }, get opened() { return opened; }, get projected() { return projected; },
    get leases() { return intervals.size; },
  };
}

async function runFixture({ messages = [], targets = ["one"], onMessage, onResolution, onReady,
  inputChunks, load, staleVerification = false, native = false } = {}) {
  const page = renderer(messages, { onResolution });
  const input = new PassThrough();
  const output = new PassThrough();
  const sent = [];
  const connections = [];
  output.on("data", (bytes) => {
    for (const line of bytes.toString().trim().split("\n")) {
      const message = JSON.parse(line);
      sent.push(message);
      if (message.kind === "ready") onReady?.(page, input);
      onMessage?.(message, input, page);
    }
  });
  const running = runAppearanceEditor({ port: 9341, themeDir: "/fixture", timeoutMs: 1000 }, {
    input, output, pollMs: 2,
    load: load ?? (async () => ({ theme: { id: "fixture" }, revision: "revision" })),
    list: async () => targets.map((id) => ({ id })),
    connect: async (target) => {
      const session = target.id === "one" ? page.session : { ...page.session, target, closed: false };
      connections.push(session);
      return session;
    },
    probe: async () => ({ codex: true }),
    verify: async () => ({ pass: true, themeId: "fixture", revision: staleVerification ? "old" : "revision" }),
  });
  for (const chunk of inputChunks ?? [JSON.stringify({ ...initial, ...(native ? { controlMode: "native" } : {}) }) + "\n"]) input.write(chunk);
  const success = await running;
  return { page, sent, success, input, connections };
}

test("bounded protocol accepts split UTF-8 and rejects malformed or unsolicited frames", async () => {
  for (const frame of ["{bad}\n", "\n", Buffer.from([0xff, 10]),
    JSON.stringify({ ...initial, language: "invalid" }) + "\n",
    JSON.stringify({ ...initial, extra: true }) + "\n",
    JSON.stringify({ ...initial, entry: { transparency: true } }) + "\n",
    "x".repeat(APPEARANCE_LINE_LIMIT + 1)]) {
    const input = new PassThrough();
    const protocol = new AppearanceProtocol(input, new PassThrough());
    const result = protocol.read("initial", 100);
    input.write(frame);
    await assert.rejects(result);
    protocol.dispose();
  }
  const input = new PassThrough();
  const protocol = new AppearanceProtocol(input, new PassThrough());
  const result = protocol.read("initial", 100);
  const bytes = Buffer.from(JSON.stringify({ ...initial, themeID: "主题" }) + "\n");
  for (const byte of bytes) input.write(Buffer.from([byte]));
  assert.equal((await result).themeID, "主题");
  input.write(JSON.stringify(initial) + "\n");
  assert.throws(() => protocol.check());
  protocol.dispose();
});

test("canonical entry validation rejects unknown fields, invalid nested values and bounds", () => {
  for (const entry of [null, [], { path: "/private" }, { transparency: 101 }, { transparency: true },
    { surfaceTransparency: { sidebar: -1 } }, { surfaceTransparency: {} },
    { appearanceOverrides: { composerBlur: 61 } }, { appearanceOverrides: { imageZoom: 99 } },
    { appearanceOverrides: { imageFocusX: 101 } }, { appearanceOverrides: { imageZoom: "150" } }, { appearanceOverrides: { sidebarBlur: 2 } },
    { appearanceOverrides: { textColor: "url(secret)" } }, { appearanceOverrides: null },
    { followTheme: "true" }, { appearancePresetEditable: true }]) {
    assert.throws(() => validateAppearanceEntry(entry));
  }
  assert.deepEqual(validateAppearanceEntry({}), {});
  const composition = { appearanceOverrides: { imageFocusX: 0, imageFocusY: 100, imageZoom: 200 } };
  assert.deepEqual(validateAppearanceEntry(composition), composition);
  assert.deepEqual(validateAppearanceEntry({ transparency: 100, surfaceTransparency: { sidebar: 0 },
    appearanceOverrides: { composerBlur: 60, textColor: "#aabbcc" } }), {
    transparency: 100, surfaceTransparency: { sidebar: 0 },
    appearanceOverrides: { composerBlur: 60, textColor: "#aabbcc" },
  });
});

test("save waits for native acknowledgement and a rejected save retains the editor", async () => {
  let proposals = 0;
  const result = await runFixture({
    messages: [{ kind: "save", entry: { transparency: 22 } }],
    onResolution(result, messages) {
      if (!result.saved) messages.push({ kind: "save", entry: { transparency: 33 } });
    },
    onMessage(message, input, page) {
      if (message.kind !== "save") return;
      proposals += 1;
      assert.equal(page.closed, 0);
      assert.equal(page.resolutions.length, proposals - 1);
      setTimeout(() => input.write(JSON.stringify({ kind: "save-result", saved: proposals === 2,
        ...(proposals === 1 ? { message: "Try again." } : {}) }) + "\n"), 5);
    },
  });
  assert.equal(result.success, true);
  assert.deepEqual(result.sent.map((message) => message.kind), ["ready", "save", "save", "finishing", "finished"]);
  assert.deepEqual(result.page.resolutions.map((result) => result.saved), [false, true]);
  assert.equal(result.page.closed, 1);
  assert.equal(result.page.projected, "saved");
  assert.equal(result.page.leases, 0);
  assert.ok(result.connections.every((connection) => connection.closed));
});

test("cancel restores baseline and never emits a save request", async () => {
  const result = await runFixture({ messages: [{ kind: "cancel" }] });
  assert.equal(result.success, true);
  assert.equal(result.page.projected, "baseline");
  assert.deepEqual(result.sent.map((message) => message.kind), ["ready", "finishing", "finished"]);
});

test("multiple verified windows and stale payload revisions never open an editor", async () => {
  for (const options of [{ targets: ["one", "two"] }, { targets: ["one", "one"] },
    { staleVerification: true }, { targets: [] }]) {
    const result = await runFixture(options);
    assert.equal(result.success, false);
    assert.equal(result.page.opened, 0);
    assert.ok(result.connections.every((connection) => connection.closed));
    assert.deepEqual(result.sent.map((message) => message.kind), ["error"]);
  }
});

test("malformed ACKs, unknown page messages, oversized entries and EOF discard the draft", async () => {
  const badAcks = [{ kind: "save-result", saved: "true" }, { kind: "save-result", saved: true, extra: 1 },
    { kind: "save-result", saved: false, message: "x".repeat(241) }, { kind: "other", saved: true }];
  for (const ack of badAcks) {
    const result = await runFixture({ messages: [{ kind: "save", entry: { transparency: 20 } }],
      onMessage(message, input) { if (message.kind === "save") input.write(JSON.stringify(ack) + "\n"); } });
    assert.equal(result.success, false);
    assert.equal(result.page.resolutions.length, 0);
    assert.equal(result.page.projected, "baseline");
  }
  for (const message of [{ kind: "navigate", path: "/private" }, { kind: "cancel", extra: 1 },
    { kind: "save", entry: { path: "x".repeat(APPEARANCE_LINE_LIMIT) } }]) {
    const result = await runFixture({ messages: [message] });
    assert.equal(result.success, false);
    assert.equal(result.page.resolutions.length, 0);
    assert.equal(result.page.projected, "baseline");
  }
  const result = await runFixture({ onReady(_page, input) { input.end(); } });
  assert.equal(result.success, false);
  assert.equal(result.page.projected, "baseline");
});

test("reload, replacement and disconnect reject late acknowledgements", async () => {
  for (const stale of ["reload", "replacement", "disconnect", "token", "revision"]) {
    const result = await runFixture({ messages: [{ kind: "save", entry: { transparency: 20 } }],
      onMessage(message, input, page) {
        if (message.kind !== "save") return;
        if (stale === "reload") page.handlers.get("Runtime.executionContextsCleared")();
        if (stale === "replacement") page.context.window.__CODEX_DREAM_SKIN_STATE__ = { ...page.state };
        if (stale === "disconnect") page.session.closed = true;
        if (stale === "token") page.state.installToken = "new-token";
        if (stale === "revision") page.state.revision = "new-revision";
        input.write('{"kind":"save-result","saved":true}\n');
      },
    });
    assert.equal(result.success, false, stale);
    assert.equal(result.page.resolutions.length, 0, stale);
    result.page.advance(4000);
    assert.equal(result.page.projected, "baseline", stale);
  }
});

test("renderer lease restores unsaved CSS after a dead transport and never closes another token", async () => {
  const page = renderer();
  assert.equal(await page.evaluate("open"), true);
  const wrongToken = appearanceEditorExpression("close", { ...binding, token: "other" });
  assert.equal(await page.session.evaluate(wrongToken), false);
  assert.equal(page.closed, 0);
  page.advance(2500);
  await page.evaluate("poll");
  page.advance(2500);
  assert.equal(page.closed, 0);
  page.advance(501);
  assert.equal(page.closed, 1);
  assert.equal(page.projected, "baseline");
  assert.equal(page.leases, 0);
});

test("opening again accepts a closed renderer registry and refuses an active editor", async () => {
  const page = renderer();
  page.state.appearanceEditor = { check: () => false };
  assert.equal(await page.evaluate("open"), true);
  await page.evaluate("close");
  page.state.appearanceEditor = { check: () => true };
  assert.equal(await page.evaluate("open"), false);
  assert.equal(page.opened, 1);
});

test("protocol read deadline and premature EOF are bounded", async () => {
  for (const end of [true, false]) {
    const input = new PassThrough();
    const protocol = new AppearanceProtocol(input, new PassThrough());
    const result = protocol.read("initial", 5);
    if (end) input.end('{"themeID":');
    await assert.rejects(result);
    protocol.dispose();
  }
});

test("a failed CDP handshake closes only its own socket", async () => {
  const source = await fs.readFile(new URL("../scripts/injector.mjs", import.meta.url), "utf8");
  const sessionStart = source.indexOf("class CdpSession {");
  const sessionEnd = source.indexOf("\nasync function listAppTargets", sessionStart);
  const connectStart = source.indexOf("async function connectTarget(target, port) {");
  const connectEnd = source.indexOf("\nfunction unavailableNativeWindow", connectStart);
  let closed = 0;
  class Socket {
    constructor() { this.listeners = new Map(); }
    addEventListener(name, listener) {
      this.listeners.set(name, listener);
      if (name === "open") queueMicrotask(listener);
    }
    send(raw) {
      const message = JSON.parse(raw);
      queueMicrotask(() => this.listeners.get("message")({ data: JSON.stringify({ id: message.id,
        error: { code: -32000, message: "Rejected" } }) }));
    }
    close() { closed += 1; }
  }
  const pending = vm.runInNewContext(`${source.slice(sessionStart, sessionEnd)}\n${source.slice(connectStart, connectEnd)}\nconnectTarget({id:'fixture'},9341);`, {
    WebSocket: Socket, parseCdpMessage: JSON.parse, validatedDebuggerUrl: () => "ws://127.0.0.1:9341/devtools/page/fixture",
    setTimeout, clearTimeout, console,
  });
  await assert.rejects(pending, /Rejected/);
  assert.equal(closed, 1);
});


test("native host preview is acknowledged in memory; conflict retains draft until explicit save", async () => {
  let saves = 0;
  const result = await runFixture({ native: true,
    onMessage(message, input, page) {
      const send = (value) => input.write(JSON.stringify(value) + "\n");
      if (message.kind === "ready") send({ kind: "preview", id: 1, entry: { transparency: 22 } });
      if (message.kind === "save") {
        saves += 1;
        send({ kind: "save-result", saved: saves === 2 });
      }
      if (message.kind === "control-result") {
        if (message.id === 1) {
          assert.equal(saves, 0);
          assert.deepEqual(JSON.parse(JSON.stringify(page.projected)), { transparency: 22 });
          send({ kind: "save", id: 2, entry: { transparency: 22 } });
        } else if (message.id === 2) {
          assert.equal(message.saved, false);
          assert.equal(page.closed, 0);
          send({ kind: "save", id: 3, entry: { transparency: 33 } });
        }
      }
    },
  });
  assert.equal(result.success, true, JSON.stringify(result.sent));
  assert.equal(saves, 2);
  assert.equal(result.page.projected, "saved");
});

test("native host EOF, invalid commands and target replacement discard the preview without saving", async () => {
  for (const mode of ["eof", "invalid", "replacement", "disconnect"]) {
    const result = await runFixture({ native: true,
      onMessage(message, input, page) {
        if (message.kind === "ready") input.write('{"kind":"preview","id":1,"entry":{"transparency":77}}\n');
        if (message.kind === "control-result") {
          assert.deepEqual(JSON.parse(JSON.stringify(page.projected)), { transparency: 77 });
          if (mode === "eof") input.end();
          if (mode === "invalid") input.write('{"kind":"preview","id":2,"entry":{"transparency":101}}\n');
          if (mode === "replacement") page.state.revision = "changed";
          if (mode === "disconnect") page.session.closed = true;
        }
      },
    });
    assert.equal(result.success, false, mode);
    assert.equal(result.sent.some((message) => message.kind === "save"), false);
    result.page.advance(4000);
    assert.equal(result.page.projected, "baseline", mode);
  }
});

test("runAppearanceEditor waits briefly for transient revision or visibility settle before failing closed", async () => {
  for (const mode of ["stale-revision", "hidden-document"]) {
    const page = renderer();
    const input = new PassThrough();
    const output = new PassThrough();
    let checks = 0;
    const sent = [];
    output.on("data", (chunk) => {
      for (const line of String(chunk).split("\n").filter(Boolean)) {
        const msg = JSON.parse(line);
        sent.push(msg);
        if (msg.kind === "ready") input.end();
      }
    });
    const running = runAppearanceEditor({ port: 9341, themeDir: "/fixture", timeoutMs: 1000 }, {
      input, output, pollMs: 5,
      load: async () => ({ theme: { id: "fixture" }, revision: "revision" }),
      list: async () => [{ id: "one" }],
      connect: async () => page.session,
      probe: async () => ({ codex: true }),
      verify: async () => {
        checks += 1;
        if (checks < 2) {
          return mode === "stale-revision"
            ? { pass: true, themeId: "fixture", revision: "old-revision" }
            : { pass: false, themeId: "fixture", revision: "revision", documentPass: false };
        }
        return { pass: true, themeId: "fixture", revision: "revision", documentPass: true };
      },
    });
    input.write(JSON.stringify({ ...initial, controlMode: "native" }) + "\n");
    await running;
    assert.equal(checks, 2, mode);
    assert.equal(sent.some((m) => m.kind === "ready"), true, mode);
  }
});

test("native controlMode accepts an occluded target only when all non-visibility readiness checks pass", async () => {
  const occludedReadiness = {
    installedPass: true, versionPass: true, stylePass: true, pollutionPass: true,
    overflowPass: true, viewportPass: true, structurePass: true, payloadPass: true,
    homePass: true, fallbackWindowPass: true, documentPass: false, windowPass: false,
    pass: false, failedChecks: ["documentPass", "windowPass"],
  };
  // 1. Native mode with occluded-only readiness -> accepted
  {
    const page = renderer();
    const input = new PassThrough();
    const output = new PassThrough();
    const sent = [];
    output.on("data", (chunk) => {
      for (const line of String(chunk).split("\n").filter(Boolean)) {
        const msg = JSON.parse(line);
        sent.push(msg);
        if (msg.kind === "ready") input.end();
      }
    });
    const running = runAppearanceEditor({ port: 9341, themeDir: "/fixture", timeoutMs: 1000 }, {
      input, output, pollMs: 5,
      load: async () => ({ theme: { id: "fixture" }, revision: "revision" }),
      list: async () => [{ id: "one" }],
      connect: async () => page.session,
      probe: async () => ({ codex: true }),
      verify: async () => ({ pass: false, themeId: "fixture", revision: "revision", readiness: occludedReadiness }),
    });
    input.write(JSON.stringify({ ...initial, controlMode: "native" }) + "\n");
    await running;
    assert.equal(sent.some((m) => m.kind === "ready"), true);
  }
  // 2. Native mode with a structural failure -> still rejected (fail closed)
  {
    const page = renderer();
    const input = new PassThrough();
    const output = new PassThrough();
    const sent = [];
    output.on("data", (chunk) => {
      for (const line of String(chunk).split("\n").filter(Boolean)) sent.push(JSON.parse(line));
    });
    const running = runAppearanceEditor({ port: 9341, themeDir: "/fixture", timeoutMs: 1000 }, {
      input, output, pollMs: 5,
      load: async () => ({ theme: { id: "fixture" }, revision: "revision" }),
      list: async () => [{ id: "one" }],
      connect: async () => page.session,
      probe: async () => ({ codex: true }),
      verify: async () => ({
        pass: false, themeId: "fixture", revision: "revision",
        readiness: { ...occludedReadiness, structurePass: false, failedChecks: ["documentPass", "structurePass"] },
      }),
    });
    input.write(JSON.stringify({ ...initial, controlMode: "native" }) + "\n");
    assert.equal(await running, false);
    assert.equal(sent.some((m) => m.kind === "ready"), false);
  }
  // 3. Page mode (non-native) with occluded readiness -> still rejected
  {
    const page = renderer();
    const input = new PassThrough();
    const output = new PassThrough();
    const sent = [];
    output.on("data", (chunk) => {
      for (const line of String(chunk).split("\n").filter(Boolean)) sent.push(JSON.parse(line));
    });
    const running = runAppearanceEditor({ port: 9341, themeDir: "/fixture", timeoutMs: 1000 }, {
      input, output, pollMs: 5,
      load: async () => ({ theme: { id: "fixture" }, revision: "revision" }),
      list: async () => [{ id: "one" }],
      connect: async () => page.session,
      probe: async () => ({ codex: true }),
      verify: async () => ({ pass: false, themeId: "fixture", revision: "revision", readiness: occludedReadiness }),
    });
    input.write(JSON.stringify(initial) + "\n");
    assert.equal(await running, false);
    assert.equal(sent.some((m) => m.kind === "ready"), false);
  }
});

test("native controlMode supports preview-css validation, pick/picked events, and highlight", async () => {
  const events = [];
  const page = renderer();
  const origOpen = page.state.openAppearanceEditor.bind(page.state);
  page.state.openAppearanceEditor = (request) => {
    const ok = origOpen(request);
    if (!ok) return false;
    let queued = null;
    page.state.appearanceEditor.previewCss = (runtimeSource) => {
      events.push({ kind: "previewCss", hasLayer: runtimeSource.includes("@layer dreamskin-community"), raw: runtimeSource });
      return true;
    };
    page.state.appearanceEditor.setPickMode = (active) => {
      events.push({ kind: "pick", active });
      if (active) queued = { kind: "picked", part: "composer" };
      return true;
    };
    page.state.appearanceEditor.highlightPart = (part) => {
      events.push({ kind: "highlight", part });
      return true;
    };
    const origTake = page.state.appearanceEditor.takeMessage;
    page.state.appearanceEditor.takeMessage = () => {
      if (queued) { const m = queued; queued = null; return m; }
      return origTake();
    };
    return true;
  };
  const input = new PassThrough();
  const output = new PassThrough();
  const sent = [];
  let sawPicked = false;
  output.on("data", (chunk) => {
    for (const line of String(chunk).split("\n").filter(Boolean)) {
      const msg = JSON.parse(line);
      sent.push(msg);
      const send = (obj) => input.write(JSON.stringify(obj) + "\n");
      if (msg.kind === "ready") {
        // 1. Unsafe CSS must fail closed without calling previewCss
        send({ kind: "preview-css", id: 1, css: 'body { background: url("https://evil.test/x.png"); }' });
      } else if (msg.kind === "control-result" && msg.id === 1) {
        assert.equal(msg.saved, false);
        assert.equal(typeof msg.message, "string");
        // 2. Valid Safe CSS compiles and calls previewCss
        send({ kind: "preview-css", id: 2, css: '[data-ds-part="composer"] { border-radius: 16px; }' });
      } else if (msg.kind === "control-result" && msg.id === 2) {
        assert.equal(msg.saved, true);
        send({ kind: "highlight", id: 3, part: "sidebar" });
      } else if (msg.kind === "control-result" && msg.id === 3) {
        assert.equal(msg.saved, true);
        send({ kind: "pick", id: 4, active: true });
      } else if (msg.kind === "picked") {
        assert.equal(msg.part, "composer");
        sawPicked = true;
        input.end();
      }
    }
  });
  const running = runAppearanceEditor({ port: 9341, themeDir: "/fixture", timeoutMs: 2000 }, {
    input, output, pollMs: 5,
    load: async () => ({ theme: { id: "fixture" }, revision: "revision" }),
    list: async () => [{ id: "one" }],
    connect: async () => page.session,
    probe: async () => ({ codex: true }),
    verify: async () => ({ pass: true, themeId: "fixture", revision: "revision" }),
  });
  input.write(JSON.stringify({ ...initial, controlMode: "native" }) + "\n");
  await running;
  assert.equal(sawPicked, true);
  assert.equal(events.filter((e) => e.kind === "previewCss").length, 1);
  assert.equal(events.find((e) => e.kind === "previewCss").hasLayer, true);
  assert.deepEqual(events.find((e) => e.kind === "highlight"), { kind: "highlight", part: "sidebar" });
});
