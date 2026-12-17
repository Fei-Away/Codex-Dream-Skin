import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";
import test from "node:test";
import * as macos from "../macos/scripts/injector.mjs";
import * as windows from "../windows/scripts/injector.mjs";
import { assessRendererReadiness } from "../runtime/renderer-readiness.mjs";

const matrix = JSON.parse(await fs.readFile(new URL("fixtures/renderer-readiness.json", import.meta.url), "utf8"));

for (const [platform, assess] of [["macos", macos.assessRendererVerification], ["windows", windows.assessRendererVerification]]) {
  for (const fixture of matrix.cases) {
    test(`${platform}: ${fixture.name}`, async () => {
      const renderer = {
        version: macos.SKIN_VERSION,
        expectedVersion: macos.SKIN_VERSION,
        ...structuredClone(matrix.renderer),
        ...structuredClone(matrix.routes[fixture.route ?? "thread"]),
        ...structuredClone(fixture.renderer ?? {}),
      };
      const nativeWindow = structuredClone(matrix.nativeWindows[fixture.nativeWindow ?? "ready"][platform]);
      const expected = {
        skinVersion: macos.SKIN_VERSION,
        expectedThemeId: "fixture-theme",
        expectedRevision: "fixture-revision",
        ...fixture.expected,
      };
      const original = structuredClone({ renderer, nativeWindow, expected });
      const result = await assess(renderer, nativeWindow, expected);
      assert.equal(result.pass, fixture.pass);
      const verdict = assessRendererReadiness(renderer,
        matrix.nativeWindows[fixture.nativeWindow ?? "ready"].macos, expected);
      assert.equal(verdict.pass, result.pass);
      assert.deepEqual(result.readiness, verdict, "Both adapters expose the complete shared diagnostic verdict");
      if (fixture.failedChecks) assert.deepEqual(verdict.failedChecks, fixture.failedChecks);
      const checks = platform === "macos" ? result.checks : result.readiness;
      for (const key of ["windowPass", "viewportPass", "structurePass", "nativeWindowPass", "fallbackWindowPass"]) {
        assert.equal(checks[key], verdict[key], key);
      }
      if (platform === "macos") {
        assert.equal(checks.documentVisible, verdict.documentPass);
        assert.equal(checks.payloadPass, verdict.payloadPass);
      } else {
        assert.equal(checks.documentPass, verdict.documentPass);
        assert.equal(result.homeComposerPass, verdict.homeComposerPass);
      }
      assert.deepEqual({ renderer, nativeWindow, expected }, original, "Assessment must not mutate observations");
    });
  }
}

test("both packaged trees require the generated readiness module at startup", async () => {
  const root = new URL("../", import.meta.url);
  const canonical = await fs.readFile(new URL("runtime/renderer-readiness.mjs", root), "utf8");
  const temporary = await fs.mkdtemp(path.join(os.tmpdir(), "dream-skin-readiness-"));
  try {
    for (const platform of ["macos", "windows"]) {
      const platformRoot = new URL(`${platform}/`, root);
      assert.equal(await fs.readFile(new URL("assets/renderer-readiness.mjs", platformRoot), "utf8"), canonical);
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
      await fs.unlink(path.join(bundle, "assets", "renderer-readiness.mjs"));
      const absent = invoke();
      assert.notEqual(absent.status, 0);
      assert.match(absent.stderr, /ERR_MODULE_NOT_FOUND/);
      assert.match(absent.stderr, /renderer-readiness\.mjs/);
    }
  } finally {
    await fs.rm(temporary, { recursive: true, force: true });
  }
});
