import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import path from "node:path";
import test from "node:test";
import vm from "node:vm";

const source = await readFile(new URL("./capture-dom-fixture.mjs", import.meta.url), "utf8");
const contract = JSON.parse(await readFile(new URL("./selectors.json", import.meta.url), "utf8"));
const CANARY = "PRIVATE_CANARY_282";

function element(tag, attrs = {}, children = []) {
  const values = { ...attrs };
  return {
    tagName: tag.toUpperCase(), id: values.id || "",
    classList: (values.class || "").split(/\s+/).filter(Boolean),
    attributes: Object.entries(values).map(([name, value]) => ({ name, value })),
    children, firstChild: { nodeType: 3, nodeValue: CANARY },
    getAttribute(name) { return values[name] ?? null; },
  };
}

function syntheticPage({ poison = true, probeError = false } = {}) {
  const bad = poison ? CANARY : "unreviewed";
  const main = element("main", {
    id: bad, class: `main-surface _MainContentSurface_${bad} ${bad} dream-private`,
    role: "main", "data-testid": bad, [`data-${bad}`]: bad,
    "data-opaque": bad, name: bad, "aria-label": bad, [`aria-${bad}`]: bad,
    "data-app-shell-main-surface": bad, tabindex: "0", "data-state": "open",
  }, [element(bad, { [bad]: bad }), element("input", { name: "appearance-theme", type: "radio" }),
    element("div", { "data-testid": "home-icon", class: "electron-dark" })]);
  const body = element("body", { class: `electron-dark ${bad}`, "data-theme": bad }, [main]);
  const root = element("html", { class: `electron-dark ${bad}`, "data-appearance": bad }, [body]);
  return {
    document: {
      readyState: "complete", documentElement: root, body,
      querySelectorAll(selector) {
        if (probeError) throw new Error(bad);
        return /shell|main|home-icon/.test(selector) ? [main] : [];
      },
    },
    location: { protocol: "app:", pathname: `/${bad}/index.html`, hash: `#/thread/${bad}?q=${bad}`, search: `?${bad}` },
    navigator: { userAgent: bad, platform: bad, language: bad },
    window: {
      __CODEX_DREAM_SKIN_STATE__: { version: bad, themeId: bad, revision: bad },
      devicePixelRatio: 2, innerWidth: 1280, innerHeight: 800,
      matchMedia: () => ({ matches: true }),
    },
    screen: { width: 1920, height: 1080 },
    CSS: { supports: () => true, registerProperty() {} }, CSSStyleSheet: class {},
    getComputedStyle: () => ({ colorScheme: poison ? bad : "dark" }),
  };
}

function harness(page = syntheticPage(), stopAfter = 2) {
  const logs = [], writes = [], events = new Map(), forbiddenCalls = [];
  let sleeps = 0;
  const forbidden = () => { forbiddenCalls.push(true); throw new Error("Unexpected real capture I/O"); };
  const context = vm.createContext({
    ...page, URL, AbortController, WebSocket: class { constructor() { forbidden(); } }, fetch: forbidden,
    setTimeout: forbidden, clearTimeout() {},
    console: { log: (...args) => logs.push(args.join(" ")), error: (...args) => logs.push(args.join(" ")) },
    process: { argv: ["node", "capture", "--out", `/synthetic/${CANARY}.json`], version: "v22.0.0", platform: "test",
      env: {}, on: (name, callback) => events.set(name, callback), exit: (code) => { throw new Error(`exit-${code}`); } },
    os: { platform: () => "darwin", release: () => CANARY, arch: () => "arm64", homedir: forbidden }, path,
    fs: { readFile: forbidden, readdir: forbidden, stat: forbidden,
      mkdir: async () => { writes.push({ kind: "mkdir" }); },
      writeFile: async (_file, body) => { assertPrivate(JSON.parse(body)); writes.push({ kind: "file", body }); } },
    testSleep: async () => { if (++sleeps === stopAfter) events.get("SIGINT")?.(); },
  });
  const script = source.replace(/^import .*;\n/gm, "")
    .replace('const SELECTOR_CONTRACT_PATH = new URL("./selectors.json", import.meta.url);', "")
    .replace('const SELECTOR_CONTRACT = JSON.parse(await fs.readFile(SELECTOR_CONTRACT_PATH, "utf8"));',
      `const SELECTOR_CONTRACT = ${JSON.stringify(contract)};`)
    .replace("const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));", "const sleep = testSleep;")
    .split("main().catch((error)")[0];
  vm.runInContext(script, context);
  return { context, logs, writes, events, forbiddenCalls, run: (code) => vm.runInContext(code, context) };
}

function assertPrivate(value) {
  assert.equal(JSON.stringify(value).toLowerCase().includes(CANARY.toLowerCase()), false, "diagnostic output contains a private canary");
}

test("page capture excludes private keys and values", () => {
  const captureHarness = harness();
  assertPrivate(captureHarness.run("eval(buildExpression())"));
});

test("watch signature excludes private classes, route IDs, queries and fragments", () => {
  const captureHarness = harness();
  assertPrivate(captureHarness.run("eval(buildSignatureExpression())"));
});

test("known structural diagnostics survive, deterministically, without module hashes", () => {
  const captureHarness = harness(syntheticPage({ poison: false }));
  const data = captureHarness.run("eval(buildExpression())");
  assert.equal(JSON.stringify(data), JSON.stringify(captureHarness.run("eval(buildExpression())")));
  assert.equal(data.tree.k[0].k[0].t, "main");
  assert.ok(data.summaries.classes.includes("main-surface"));
  assert.ok(data.summaries.classes.includes("_MainContentSurface_"));
  assert.ok(data.summaries.testids.includes("home-icon"));
  assert.equal(data.tree.k[0].k[0].a.role, "main");
  assert.equal(data.tree.k[0].k[0].a.tabindex, "0");
  assert.ok(data.tree.k[0].k[0].o.includes("data-app-shell-main-surface"));
  assert.equal(data.tree.k[0].k[0].k[0].t, "other");
  assert.equal(data.tree.k[0].k[0].k[1].a.name, "appearance-theme");
  assert.equal(data.tree.k[0].k[0].x, 1);
  assert.equal(JSON.stringify(data).includes("unreviewed"), false);
  assert.equal(data.meta.route, "thread");
  assert.equal(data.appearance.computedColorScheme, "dark");
  assert.ok(data.probes.some((probe) => probe.count > 0));
});

test("page probe failures contain only a stable category", () => {
  const captureHarness = harness(syntheticPage({ probeError: true }));
  const data = captureHarness.run("eval(buildExpression())");
  assertPrivate(data);
  assert.ok(data.probes.every((probe) => probe.error === "probe-failed"));
});

test("watch retries a loading page and saves its unchanged signature only once", async () => {
  const captureHarness = harness(syntheticPage(), 5);
  captureHarness.run(`
    document.readyState = "loading";
    let captures = 0;
    connectFirstAppTarget = async () => ({
      url: "app://host/index.html",
      session: {
        close() {},
        async evaluate(expression) {
          const result = eval(expression);
          if (expression.includes("function pageCapture")) {
            captures++;
            document.readyState = "complete";
          }
          return result;
        }
      }
    });
  `);
  await captureHarness.run('watchMode({out: "fixture.json"}, {port: 9341, version: {}})');
  assert.equal(captureHarness.run("captures"), 2);
  const files = captureHarness.writes.filter(entry => entry.kind === "file");
  assert.equal(files.length, 1);
  assert.equal(JSON.parse(files[0].body).targets.length, 1);
  assertPrivate(captureHarness.logs);
  assert.deepEqual(captureHarness.forbiddenCalls, []);
});

for (const watch of [false, true]) {
  test(`${watch ? "watch" : "one-shot"} sanitizes fixture and console before in-memory output`, async () => {
    const captureHarness = harness();
    captureHarness.run(`
      discover = async () => ({ port: 9341, version: { Browser: "Chrome/${CANARY}",
        "Protocol-Version": "${CANARY}", "${CANARY}": "${CANARY}", webSocketDebuggerUrl: "${CANARY}" } });
      waitForPageTargets = async () => ({ appShell: true, targets: [{url: "app://private/${CANARY}?${CANARY}#/${CANARY}"}] });
      CdpSession = class { closed = false; async open() { return this; }
        async evaluate(expression) { return eval(expression); } close() { this.closed = true; } };
      ${watch ? 'process.argv.push("--watch");' : ""}
    `);
    await captureHarness.run("main()");
    const file = captureHarness.writes.find((entry) => entry.kind === "file");
    assert.ok(file, "mode writes its fixture through the stub");
    const fixture = JSON.parse(file.body);
    assertPrivate(fixture);
    assertPrivate(captureHarness.logs);
    assert.equal(fixture.targets.length, 1);
    assert.equal(fixture.targets[0].data.summaries.modules.MainContentSurface[0], "present");
    assert.deepEqual(fixture.cdp.version, { browser: "chromium", protocol: "other" });
    assert.deepEqual(captureHarness.forbiddenCalls, []);
    if (watch) assert.deepEqual(JSON.parse(fixture.targets[0].signature).rootClasses, ["electron-dark"]);
  });
}

test("unknown attributes disappear even when only their names contain canaries", () => {
  const page = syntheticPage({ poison: false });
  page.document.documentElement.children.push(element("div", {
    [`data-${CANARY}`]: "", [`aria-${CANARY}`]: "false", [CANARY]: "",
    role: CANARY, type: CANARY, "aria-expanded": CANARY, "data-state": CANARY,
    "data-theme": CANARY, "data-testid": CANARY,
  }));
  const captureHarness = harness(page);
  assertPrivate(captureHarness.run("eval(buildExpression())"));
});

test("private identifier changes do not create watch states; structural changes do", () => {
  const captureHarness = harness(syntheticPage({ poison: false }));
  const before = captureHarness.run("eval(buildSignatureExpression()).s");
  captureHarness.run(`location.hash = '#/thread/${CANARY}-changed?${CANARY}'; document.documentElement.classList.push('${CANARY}-changed');`);
  assert.equal(captureHarness.run("eval(buildSignatureExpression()).s"), before);
  captureHarness.run("location.hash = '#/settings/appearance';");
  const settings = captureHarness.run("eval(buildSignatureExpression()).s");
  assert.notEqual(settings, before);
  captureHarness.run('getComputedStyle = () => ({colorScheme: "light"});');
  assert.notEqual(captureHarness.run("eval(buildSignatureExpression()).s"), settings);
});

test("URL projection is categorical and idempotent for paths, hashes, queries and custom schemes", () => {
  const captureHarness = harness();
  for (const [url, expected] of [
    [`app://host/index.html#/thread/${CANARY}?q=${CANARY}`, "app://fixture/thread"],
    [`https://${CANARY}.invalid/settings/appearance?q=${CANARY}`, "https://fixture/settings"],
    [`file:///${CANARY}/index.html`, "file://fixture/other"],
    [`${CANARY}://host/${CANARY}`, "other://fixture/other"],
  ]) {
    const result = captureHarness.run(`PRIVACY.targetUrl(${JSON.stringify(url)})`);
    assert.equal(result, expected);
    assert.equal(captureHarness.run(`PRIVACY.targetUrl(${JSON.stringify(result)})`), result);
  }
});

test("host projection drops forged page fields, summary keys, probe selectors and serialized signatures", () => {
  const captureHarness = harness();
  const data = captureHarness.run("eval(buildExpression())");
  data[CANARY] = CANARY;
  data.tree.a = { [CANARY]: CANARY, "data-state": CANARY };
  data.tree.o = [CANARY];
  data.summaries.modules = { [CANARY]: [CANARY] };
  data.probes[0] = { key: CANARY, selector: CANARY, tier: CANARY, error: CANARY };
  captureHarness.context.rawData = data;
  const fixture = JSON.parse(captureHarness.run(`serializeFixture("watch", {port: 9341, version: {Browser: "${CANARY}"}}, [{
    url: "app://host/#/${CANARY}", label: "${CANARY}", data: rawData,
    signature: { bits: ["${CANARY}"], route: "${CANARY}", rootClasses: ["${CANARY}"], s: "${CANARY}" }
  }])`));
  assertPrivate(fixture);
  assert.equal(fixture.targets[0].data.probes[0].selector, contract.selectors[0].selector);
  assert.deepEqual(captureHarness.writes, []);
});

for (const watch of [false, true]) {
  test(`${watch ? "watch" : "one-shot"} performs final privacy projection before any capture filesystem call`, async () => {
    const captureHarness = harness();
    captureHarness.run(`
      discover = async () => ({port: 9341, version: {}});
      waitForPageTargets = async () => ({appShell: true, targets: [{url: "app://host/index.html"}]});
      CdpSession = class { closed = false; async open() { return this; } close() {};
        async evaluate(expression) { return eval(expression); }
      };
      serializeFixture = () => { throw new Error("privacy-projection-failed"); };
      ${watch ? 'process.argv.push("--watch");' : ""}
    `);
    await assert.rejects(captureHarness.run("main()"), /privacy-projection-failed/);
    assert.deepEqual(captureHarness.writes, [], "even mkdir must follow successful privacy projection");
    assertPrivate(captureHarness.logs);
    assert.deepEqual(captureHarness.forbiddenCalls, []);
  });

  test(`${watch ? "watch" : "one-shot"} errors never write a partial fixture or print error content`, async () => {
    const captureHarness = harness();
    captureHarness.run(`
      discover = async () => ({port: 9341, version: {}});
      waitForPageTargets = async () => ({appShell: true, targets: [{url: "app://host/${CANARY}"}]});
      CdpSession = class { closed = false; async open() { return this; } close() {};
        async evaluate(expression) {
          if (expression.includes('function pageSignature')) return eval(expression);
          throw new Error('${CANARY}');
        }
      };
      ${watch ? 'process.argv.push("--watch");' : ""}
    `);
    await assert.rejects(captureHarness.run("main()"), /exit-4/);
    assertPrivate(captureHarness.logs);
    assert.deepEqual(captureHarness.writes, []);
    assert.deepEqual(captureHarness.forbiddenCalls, []);
  });
}

test("CDP protocol and evaluation errors discard descriptions at the source", async () => {
  const captureHarness = harness();
  const error = captureHarness.run(`(() => {
    const session = Object.create(CdpSession.prototype);
    let failure;
    session.pending = new Map([[1, {timeout: null, reject: (error) => {failure = error.message;}}]]);
    session.onMessage({data: JSON.stringify({id: 1, error: {message: '${CANARY}', code: '${CANARY}'}})});
    return failure;
  })()`);
  assert.equal(error, "cdp-command-failed");
  await assert.rejects(captureHarness.run(`(() => {
    const session = Object.create(CdpSession.prototype);
    session.send = async () => ({exceptionDetails: {text: '${CANARY}', exception: {description: '${CANARY}'}}});
    return session.evaluate('');
  })()`), /^Error: page-evaluation-failed$/);
  captureHarness.events.get("unhandledRejection")(new Error(CANARY));
  assertPrivate(captureHarness.logs);
  assert.deepEqual(captureHarness.forbiddenCalls, []);
});
