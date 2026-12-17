using System.Diagnostics;
using DreamSkin.ThemeManager;

internal static class ApplyTests
{
    internal static void Run()
    {
        var root = Directory.CreateTempSubdirectory("DreamSkin-Apply-").FullName;
        var store = new ThemeStore(root);
        try
        {
            Task.Run(() => CheckLauncherAsync(store)).GetAwaiter().GetResult();
            CheckClose(store);
        }
        finally { Directory.Delete(root, recursive: true); }
    }

    private static async Task CheckLauncherAsync(ThemeStore store)
    {
        var engine = new NativeEngine(store) { Root = store.Root };
        var scripts = Directory.CreateDirectory(Path.Combine(store.Root, "scripts")).FullName;
        File.WriteAllText(Path.Combine(scripts, "native-manager.ps1"), """
            param([string]$Action)
            $ErrorActionPreference = 'Stop'
            @{ action = $Action; hash = (Get-FileHash -LiteralPath $PSCommandPath).Hash } | ConvertTo-Json -Compress
            """);
        var originalModules = Environment.GetEnvironmentVariable("PSModulePath");
        try
        {
            Environment.SetEnvironmentVariable("PSModulePath", scripts);
            if (engine.Script("native-manager.ps1").Environment.ContainsKey("PSModulePath"))
                throw new Exception("The child inherited the parent module path.");
            var reply = await engine.InvokeAsync("Runtime");
            if (reply["action"]?.GetValue<string>() != "Runtime" || reply["hash"]?.GetValue<string>().Length != 64 ||
                Environment.GetEnvironmentVariable("PSModulePath") != scripts)
                throw new Exception("Windows PowerShell module discovery or JSON output failed.");
        }
        finally { Environment.SetEnvironmentVariable("PSModulePath", originalModules); }
        Console.WriteLine("PASS Windows PowerShell can hash files and return JSON with an isolated module path");

        File.WriteAllText(Path.Combine(scripts, "start-dream-skin.ps1"), """
            param([switch]$PromptRestart, [string]$SavedThemeDirectory, [string]$ResultToken)
            $ErrorActionPreference = 'Stop'
            $root = Split-Path -Parent $PSScriptRoot
            $result = @{ schemaVersion = 1; token = $ResultToken; outcome = 'success'; category = 'none' }
            if (!$SavedThemeDirectory) {
                $worker = Start-Process -FilePath "$PSHOME\powershell.exe" -PassThru -WindowStyle Hidden `
                    -ArgumentList '-NoProfile -NonInteractive -Command "Start-Sleep -Seconds 6"' `
                    -RedirectStandardOutput "$root\out.log" -RedirectStandardError "$root\err.log"
                [IO.File]::WriteAllText("$root\worker.pid", [string]$worker.Id)
            }
            if ($SavedThemeDirectory -eq 'wrong-token') { $result.token = 'wrong' }
            if ($SavedThemeDirectory -eq 'failed') { $result.outcome = 'failure' }
            [IO.File]::WriteAllText("$root\.start-result-$ResultToken.json", ($result | ConvertTo-Json -Compress))
            if ($SavedThemeDirectory -eq 'nonzero') { exit 1 }
            """);
        var elapsed = Stopwatch.StartNew();
        await engine.ApplyAsync(null).WaitAsync(TimeSpan.FromSeconds(20));
        elapsed.Stop();
        using var worker = Process.GetProcessById(int.Parse(File.ReadAllText(Path.Combine(store.Root, "worker.pid"))));
        try
        {
            if (worker.HasExited || Directory.EnumerateFiles(store.Root, ".start-result-*.json").Any())
                throw new Exception("Apply failed to consume the result while the background worker was alive.");
            Console.WriteLine($"PASS Apply returned in {elapsed.ElapsedMilliseconds} ms with worker alive and result consumed");
            foreach (var mode in new[] { "wrong-token", "failed", "nonzero" })
            {
                try { await engine.ApplyAsync(new SavedTheme(mode, "test", "Test", 0)); }
                catch (StoreException error) when (error.Message == (mode == "nonzero" ? "operationFailed" : "renderUnconfirmed"))
                {
                    Console.WriteLine($"PASS rejected {mode}");
                    continue;
                }
                throw new Exception($"Apply accepted {mode}.");
            }
        }
        finally { await worker.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(15)); }
    }

    private static void CheckClose(ThemeStore store)
    {
        new ClientSettings { BackgroundUpdates = false }.Save(store.Root);
        using var form = new ManagerForm(store);
        _ = form.Handle;
        var release = new TaskCompletionSource();
        var operation = form.OperateAsync(() => release.Task, "Complete");
        form.Close();
        form.Close();
        if (form.IsDisposed || form.Controls[0].Enabled) throw new Exception("Busy operation was interrupted.");
        release.SetResult();
        Application.DoEvents();
        if (!operation.IsCompletedSuccessfully || !form.IsDisposed)
            throw new Exception("A close request was lost while busy.");
        Console.WriteLine("PASS repeated close requests wait for operation completion and then close the window");
    }
}
