import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const testsRoot = path.dirname(fileURLToPath(import.meta.url));
const traySource = readFileSync(path.join(testsRoot, "../scripts/tray-dream-skin.ps1"), "utf8");

test("Windows tray wakes ThemeManager via kernel EventWaitHandle without 400ms timer polling", () => {
  assert.doesNotMatch(traySource, /\$showTimer\b/, "400ms $showTimer polling must stay removed");
  assert.match(traySource, /class TrayShowSignalHost : Control/);
  assert.match(traySource, /ThreadPool\.RegisterWaitForSingleObject\(/);
  assert.match(traySource, /Timeout\.Infinite/);
  assert.match(traySource, /this\.BeginInvoke\(\(MethodInvoker\)RaiseShowRequested\)/);
  assert.match(traySource, /Interlocked\.Exchange\(ref waitRegistration, null\)/);
  assert.match(traySource, /\$showHost\.add_ShowRequested\(/);
  assert.match(traySource, /\$showHost\.Attach\(\$showEvent\)/);
  assert.match(traySource, /if \(\$null -ne \$showHost\) \{ \$showHost\.Dispose\(\) \}/);
  // On PowerShell 7 (Core), pass WinForms + ComponentModel.Primitives so Control's base type
  // resolves without shadowing $PSHOME/ref with runtime System.Threading/mscorlib forwarders.
  assert.match(traySource, /\$PSVersionTable\.PSEdition -eq 'Core'/);
  assert.ok(traySource.includes("'System.Windows.Forms.Primitives'"));
  assert.ok(traySource.includes("'System.ComponentModel.Primitives'"));
  assert.doesNotMatch(traySource, /'System\.Threading'|'mscorlib'|System\.Threading\.EventWaitHandle\]\.Assembly/);
  // Keep C# 5.0 compatibility for Windows PowerShell 5.1 csc.exe (no null-conditional ?. or nameof).
  const csharpBlock = traySource.match(/Add-Type[\s\S]*?-TypeDefinition @'\r?\n([\s\S]*?)\r?\n'@/);
  assert.ok(csharpBlock, "TrayShowSignalHost C# block must exist");
  assert.doesNotMatch(csharpBlock[1], /\?\./, "C# 5.0 compatibility: avoid null-conditional operator");
  assert.doesNotMatch(csharpBlock[1], /\bnameof\s*\(/, "C# 5.0 compatibility: avoid nameof()");
});
