import assert from "node:assert/strict";
import { once } from "node:events";
import fs from "node:fs/promises";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";
import { gzipSync } from "node:zlib";
import test from "node:test";
import { CDP_JSON_LIMITS, fetchCdpJson, readCdpJson } from "../runtime/cdp-json.mjs";

const root = new URL("../", import.meta.url);
const version = {
  Browser: "Chrome/151.0.0.0",
  "Protocol-Version": "1.3",
  "User-Agent": "fixture",
  "V8-Version": "15.1",
  "WebKit-Version": "537.36",
  webSocketDebuggerUrl: "ws://127.0.0.1:9341/devtools/browser/browser-1",
};
const target = {
  id: "page-1",
  type: "page",
  title: "合成测试",
  description: "",
  url: "app://local/index.html",
  webSocketDebuggerUrl: "ws://127.0.0.1:9341/devtools/page/page-1",
};

async function withServer(handler, action) {
  const server = http.createServer(handler);
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  try {
    return await action(server.address().port);
  } finally {
    const closed = new Promise((resolve) => server.close(resolve));
    server.closeAllConnections();
    await closed;
  }
}

test("both discovery resources pass through the loopback HTTP transport", async () => {
  await withServer((request, response) => {
    response.setHeader("Content-Type", "application/json; charset=UTF-8");
    response.end(JSON.stringify(request.url === "/json/list" ? [target] : version));
  }, async (port) => {
    assert.deepEqual(await fetchCdpJson(port, "/json/list"), [target]);
    assert.deepEqual(await fetchCdpJson(port, "/json/version"), version);
  });
});

test("the exact byte limit is accepted and either side of it is enforced", async () => {
  const exact = "[]" + " ".repeat(CDP_JSON_LIMITS.bytes - 2);
  assert.deepEqual(await readCdpJson(new Response(exact, {
    headers: { "content-length": String(CDP_JSON_LIMITS.bytes) },
  }), "/json/list"), []);
  assert.deepEqual(await readCdpJson(new Response(exact.slice(0, -1)), "/json/list"), []);
  await assert.rejects(readCdpJson(new Response(exact + " "), "/json/list"), /byte limit/);
});

test("oversized and invalid declared lengths cancel without acquiring a reader", async () => {
  for (const length of [String(CDP_JSON_LIMITS.bytes + 1), "9007199254740992", "-1", "1x", "1, 2"]) {
    let reads = 0;
    let cancelled = false;
    const response = {
      ok: true,
      redirected: false,
      headers: new Headers({ "content-length": length }),
      body: {
        getReader() { reads += 1; throw new Error("must not read"); },
        cancel() { cancelled = true; return Promise.resolve(); },
      },
    };
    await assert.rejects(readCdpJson(response, "/json/list"), /Content-Length/);
    assert.equal(reads, 0);
    assert.equal(cancelled, true);
  }
});

test("stream bytes override a misleading small Content-Length and cancel on overflow", async () => {
  let cancelled = false;
  let chunks = 0;
  const stream = new ReadableStream({
    pull(controller) {
      chunks += 1;
      controller.enqueue(new Uint8Array(64 * 1024).fill(32));
    },
    cancel() { cancelled = true; },
  });
  await assert.rejects(readCdpJson(new Response(stream, {
    headers: { "content-length": "2" },
  }), "/json/list"), /byte limit/);
  assert.equal(cancelled, true);
  assert.ok(chunks <= CDP_JSON_LIMITS.bytes / (64 * 1024) + 2);
  assert.equal(stream.locked, false);
});

test("chunked and compressed HTTP responses are limited by decoded bytes", async () => {
  const oversized = "[]" + " ".repeat(CDP_JSON_LIMITS.bytes);
  for (const compressed of [false, true]) {
    await withServer((_request, response) => {
      if (compressed) {
        const bytes = gzipSync(oversized);
        response.setHeader("Content-Encoding", "gzip");
        response.setHeader("Content-Length", bytes.length);
        response.end(bytes);
      } else {
        response.write(oversized.slice(0, 1024));
        response.end(oversized.slice(1024));
      }
    }, async (port) => {
      await assert.rejects(fetchCdpJson(port, "/json/list"), /byte limit/);
    });
  }
});

test("split UTF-8 succeeds while malformed UTF-8 and JSON errors stay bounded", async () => {
  const encoded = new TextEncoder().encode(JSON.stringify([target]));
  let offset = 0;
  const stream = new ReadableStream({
    pull(controller) {
      if (offset < encoded.length) controller.enqueue(encoded.subarray(offset, ++offset));
      else controller.close();
    },
  });
  assert.deepEqual(await readCdpJson(new Response(stream), "/json/list"), [target]);
  for (const input of [new Uint8Array([0x5b, 0xc3, 0x28, 0x5d]), new Uint8Array([0x5b, 0xe2]),
    "{PRIVATE_CANARY:" + "x".repeat(2000)]) {
    await assert.rejects(readCdpJson(new Response(input), "/json/list"), (error) => {
      assert.ok(error.message.length < 100);
      assert.ok(!error.message.includes("PRIVATE_CANARY"));
      return true;
    });
  }
});

test("list schema rejects invalid roots, target counts, records and fields", async () => {
  const invalid = [null, {}, "text", [null], [[]], [{ ...target, url: null }],
    [{ ...target, type: "" }], [{ type: "page", url: "app://local/" }],
    Array.from({ length: CDP_JSON_LIMITS.targets + 1 }, () => target),
    [{ ...target, id: "x".repeat(201) }],
    [{ ...target, title: "x".repeat(CDP_JSON_LIMITS.string + 1) }],
    [{ ...target, metadata: {} }], [{ ...target, ["x".repeat(65)]: "" }],
    [{ ...target, ...Object.fromEntries(Array.from({ length: 33 }, (_, index) => [`field${index}`, ""])) }]];
  for (const value of invalid) {
    await assert.rejects(readCdpJson(new Response(JSON.stringify(value)), "/json/list"), /CDP discovery:/);
  }
  const maximum = Array.from({ length: CDP_JSON_LIMITS.targets }, () => target);
  assert.equal((await readCdpJson(new Response(JSON.stringify(maximum)), "/json/list")).length, 256);
  assert.deepEqual(await readCdpJson(new Response(JSON.stringify([{ ...target, url: "" }])), "/json/list"),
    [{ ...target, url: "" }]);
});

test("version schema requires bounded Browser, protocol and debugger identity fields", async () => {
  const invalid = [[], null, {}, { ...version, Browser: "" }, { ...version, Browser: 1 },
    { ...version, "Protocol-Version": "1.3/other" }, { ...version, webSocketDebuggerUrl: "" },
    { ...version, webSocketDebuggerUrl: "x".repeat(2049) }];
  for (const value of invalid) {
    await assert.rejects(readCdpJson(new Response(JSON.stringify(value)), "/json/version"), /CDP discovery:/);
  }
});

test("redirects and non-success responses reject without following the redirect", async () => {
  let requests = 0;
  await withServer((_request, response) => {
    requests += 1;
    response.writeHead(302, { Location: "/redirected-private" });
    response.end("PRIVATE_CANARY");
  }, async (port) => {
    await assert.rejects(fetchCdpJson(port, "/json/list"), /request failed/);
  });
  assert.equal(requests, 1);
  await assert.rejects(readCdpJson(new Response("PRIVATE_CANARY", { status: 503 }), "/json/list"),
    /HTTP response rejected/);
});

test("timeout covers a stalled response body, not only response headers", async () => {
  await withServer((_request, response) => {
    response.writeHead(200);
    response.write("[");
  }, async (port) => {
    await assert.rejects(fetchCdpJson(port, "/json/list"), /interrupted response/);
  });
});

test("interrupted HTTP streams reject and do not expose response content", async () => {
  await withServer((_request, response) => {
    response.writeHead(200, { "Content-Length": "10000" });
    response.write("PRIVATE_CANARY");
    response.destroy();
  }, async (port) => {
    await assert.rejects(fetchCdpJson(port, "/json/list"), (error) => {
      assert.ok(!error.message.includes("PRIVATE_CANARY"));
      return true;
    });
  });
});

test("invalid ports and resource paths reject before network access", async () => {
  for (const port of [0, 1023, 65536, NaN, 9341.5, "9341"]) {
    await assert.rejects(fetchCdpJson(port, "/json/list"), /invalid port/);
  }
  for (const resource of ["/json", "/json/list?secret=1", "http://elsewhere/"]) {
    await assert.rejects(fetchCdpJson(9341, resource), /unsupported resource/);
  }
});

test("both staged modules match the canonical reader and injectors require it", async () => {
  const canonical = await fs.readFile(new URL("runtime/cdp-json.mjs", root), "utf8");
  const temporary = await fs.mkdtemp(path.join(os.tmpdir(), "dream-skin-cdp-"));
  try {
    for (const platform of ["macos", "windows"]) {
      const platformRoot = new URL(`${platform}/`, root);
      assert.equal(await fs.readFile(new URL("assets/cdp-json.mjs", platformRoot), "utf8"), canonical);
      const bundle = path.join(temporary, platform);
      await fs.mkdir(path.join(bundle, "assets"), { recursive: true });
      await fs.mkdir(path.join(bundle, "scripts"));
      for (const filename of await fs.readdir(new URL("assets/", platformRoot))) {
        if (!/\.(mjs|json)$/.test(filename)) continue;
        await fs.copyFile(new URL(`assets/${filename}`, platformRoot), path.join(bundle, "assets", filename));
      }
      const scripts = ["injector.mjs", "image-metadata.mjs"];
      if (platform === "windows") scripts.push("notifications.mjs");
      for (const filename of scripts) {
        await fs.copyFile(new URL(`scripts/${filename}`, platformRoot), path.join(bundle, "scripts", filename));
      }
      const injector = pathToFileURL(path.join(bundle, "scripts", "injector.mjs")).href;
      const invoke = () => spawnSync(process.execPath, ["--input-type=module", "-e",
        "await import(process.argv[1]);", injector], { encoding: "utf8", timeout: 10000 });
      const present = invoke();
      assert.equal(present.status, 0, `${platform}: ${present.stderr}`);
      await fs.unlink(path.join(bundle, "assets", "cdp-json.mjs"));
      const absent = invoke();
      assert.notEqual(absent.status, 0);
      assert.match(absent.stderr, /ERR_MODULE_NOT_FOUND/);
      assert.match(absent.stderr, /cdp-json\.mjs/);
    }
  } finally {
    await fs.rm(temporary, { recursive: true, force: true });
  }
});
