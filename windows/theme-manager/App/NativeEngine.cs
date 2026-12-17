using System.Diagnostics;
using System.Text;
using System.Text.Json.Nodes;
using System.IO.Compression;

namespace DreamSkin.ThemeManager;

internal sealed class NativeEngine(ThemeStore store)
{
    internal string Root { get; init; } = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", ".."));
    private string? node;
    internal string Version
    {
        get
        {
            var path = Path.Combine(Root, "VERSION");
            SafeFiles.CheckPath(path);
            if (!File.Exists(path)) return "";
            using var reader = new StreamReader(path);
            char[] value = new char[65]; int count = reader.ReadBlock(value, 0, value.Length);
            return count <= 64 ? new string(value, 0, count).Trim() : throw new StoreException("invalidVersion");
        }
    }
    internal ProcessStartInfo Script(string script, params string[] arguments)
    {
        var path = Path.Combine(Root, "scripts", script);
        SafeFiles.CheckPath(path);
        var info = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell", "v1.0", "powershell.exe"))
        { UseShellExecute = false, CreateNoWindow = true };
        // Let Windows PowerShell 5.1 discover its own modules even when the parent is PowerShell 7.
        info.Environment.Remove("PSModulePath");
        foreach (var argument in new[] { "-NoProfile", "-STA", "-ExecutionPolicy", "RemoteSigned", "-File", path }.Concat(arguments)) info.ArgumentList.Add(argument);
        return info;
    }
    internal async Task<JsonObject> InvokeAsync(string action, string? path = null, string? value = null)
    {
        var arguments = new List<string> { "-Action", action };
        if (path != null) { arguments.Add("-Path"); arguments.Add(path); }
        if (value != null) { arguments.Add("-Value"); arguments.Add(value); }
        var output = await RunForOutputAsync(Script("native-manager.ps1", arguments.ToArray()));
        return JsonNode.Parse(output) as JsonObject ?? throw new StoreException("invalidData");
    }
    internal static async Task RunForExitAsync(ProcessStartInfo info)
    {
        using var process = Process.Start(info) ?? throw new StoreException("operationFailed");
        await process.WaitForExitAsync();
        if (process.ExitCode != 0) throw new StoreException("operationFailed");
    }
    private static async Task<string> RunForOutputAsync(ProcessStartInfo info)
    {
        info.RedirectStandardOutput = info.RedirectStandardError = true;
        info.StandardOutputEncoding = info.StandardErrorEncoding = Encoding.UTF8;
        using var process = Process.Start(info) ?? throw new StoreException("operationFailed");
        var stdout = ReadBoundedAsync(process.StandardOutput, 64 * 1024);
        var stderr = ReadBoundedAsync(process.StandardError, 64 * 1024);
        await process.WaitForExitAsync();
        var output = await stdout;
        await stderr; // Native errors can contain private paths; show a local message instead.
        if (process.ExitCode != 0) throw new StoreException("operationFailed");
        return output.TrimStart('\uFEFF');
    }
    internal static async Task<string> ReadBoundedAsync(StreamReader reader, int limit)
    {
        var builder = new StringBuilder(); var buffer = new char[4096]; int count;
        bool overflow = false;
        while ((count = await reader.ReadAsync(buffer)) > 0)
        {
            if (builder.Length + count <= limit) builder.Append(buffer, 0, count);
            else overflow = true;
        }
        return overflow ? throw new StoreException("invalidData") : builder.ToString();
    }
    private async Task<string> NodeAsync()
    {
        if (node != null) return node;
        node = (await InvokeAsync("Runtime"))["node"]?.GetValue<string>() ?? throw new StoreException("runtimeMissing");
        SafeFiles.CheckPath(node);
        return node;
    }
    internal async Task ValidateCSSAsync(string css)
    {
        var info = new ProcessStartInfo(await NodeAsync())
        { UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
        var script = Path.Combine(Root, "scripts", "validate-native-css.mjs"); SafeFiles.CheckPath(script);
        info.ArgumentList.Add(script);
        using var process = Process.Start(info) ?? throw new StoreException("runtimeMissing");
        var output = ReadBoundedAsync(process.StandardOutput, 4096);
        var error = ReadBoundedAsync(process.StandardError, 4096);
        await process.StandardInput.WriteAsync(css);
        process.StandardInput.Close();
        await process.WaitForExitAsync(); await output; var detail = await error;
        if (process.ExitCode != 0) throw new CSSValidationException(detail);
    }
    internal async Task<NativeAppearanceConnection> ConnectAsync(SavedTheme theme, JsonObject entry, bool chinese)
    {
        var runtime = await NodeAsync();
        var connection = await InvokeAsync("Connection");
        var info = new ProcessStartInfo(runtime)
        { UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, StandardInputEncoding = new UTF8Encoding(false), StandardOutputEncoding = Encoding.UTF8 };
        foreach (var argument in new[] { Path.Combine(Root, "scripts", "injector.mjs"), "--edit-appearance", "--port", connection["port"]!.ToString(),
            "--browser-id", connection["browserId"]!.GetValue<string>(), "--theme-dir", Path.Combine(store.Root, "active-theme") }) info.ArgumentList.Add(argument);
        var result = new NativeAppearanceConnection(info);
        try { await result.StartAsync(theme.Id, entry, chinese); return result; }
        catch { await result.DisposeAsync(); throw; }
    }
    internal async Task ApplyAsync(SavedTheme? theme)
    {
        var arguments = new List<string> { "-PromptRestart" };
        if (theme != null) { arguments.Add("-SavedThemeDirectory"); arguments.Add(theme.Directory); }
        var token = Guid.NewGuid().ToString("N"); arguments.Add("-ResultToken"); arguments.Add(token);
        // The long-running injector can inherit redirected pipes. Apply gets its result from the token-bound file.
        await RunForExitAsync(Script("start-dream-skin.ps1", arguments.ToArray()));
        var resultPath = Path.Combine(store.Root, ".start-result-" + token + ".json");
        var result = SafeFiles.ReadObject(resultPath, 4096);
        if (result["schemaVersion"]?.GetValue<int>() != 1 || result["token"]?.GetValue<string>() != token ||
            result["outcome"]?.GetValue<string>() != "success" || result["category"]?.GetValue<string>() != "none") throw new StoreException("renderUnconfirmed");
        SafeFiles.CheckPath(resultPath); File.Delete(resultPath);
    }
    internal void ValidateSaved(SavedTheme theme)
    {
        var parent = Path.GetDirectoryName(Path.GetFullPath(theme.Directory));
        if (!string.Equals(parent, store.SavedRoot, StringComparison.OrdinalIgnoreCase) || Path.GetFileName(theme.Directory).StartsWith('.')) throw new StoreException("unsafePath");
        SafeFiles.CheckTree(theme.Directory);
        if (ThemeStore.ReadTheme(theme.Directory).Id != theme.Id) throw new StoreException("themeChanged");
    }
    internal void Rename(SavedTheme theme, string name)
    {
        if (!AppearanceProfileSession.IsValidName(name) || name.Length > 64) throw new StoreException("invalidName");
        using var lease = new OperationLease(); ValidateSaved(theme);
        var path = Path.Combine(theme.Directory, "theme.json"); var data = SafeFiles.ReadObject(path);
        data["name"] = name;
        ThemeSafeCSSStore.AtomicWrite(path, Encoding.UTF8.GetBytes(data.ToJsonString()));
    }
    internal async Task ExportAsync(SavedTheme theme, string destination)
    {
        ValidateSaved(theme);
        var css = ThemeSafeCSSStore.Read(Path.Combine(theme.Directory, "theme.css")); await ValidateCSSAsync(css);
        using var lease = new OperationLease(); ValidateSaved(theme);
        if (ThemeSafeCSSStore.Read(Path.Combine(theme.Directory, "theme.css")) != css) throw new StoreException("cssChanged");
        var artwork = ThemeArtwork.Read(ThemeArtwork.ReadSource(theme));
        var config = SafeFiles.ReadObject(Path.Combine(theme.Directory, "theme.json"));
        var imageName = config["image"]!.GetValue<string>();
        destination = Path.GetFullPath(destination);
        var libraryPrefix = Path.TrimEndingDirectorySeparator(store.Root) + Path.DirectorySeparatorChar;
        if (destination.StartsWith(libraryPrefix, StringComparison.OrdinalIgnoreCase)) throw new StoreException("unsafePath");
        SafeFiles.CheckPath(destination);
        var temporary = destination + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            using (var file = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            using (var zip = new ZipArchive(file, ZipArchiveMode.Create))
            {
                void Add(string name, byte[] bytes) { using var entry = zip.CreateEntry(name).Open(); entry.Write(bytes); }
                Add("theme.json", Encoding.UTF8.GetBytes(config.ToJsonString()));
                Add("theme.css", Encoding.UTF8.GetBytes(css)); Add(imageName, artwork.Bytes);
            }
            SafeFiles.CheckPath(destination); File.Move(temporary, destination, overwrite: true);
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
}

internal sealed class CSSValidationException(string detail) : Exception(detail) { }

internal sealed class NativeAppearanceConnection : IAsyncDisposable
{
    private readonly Process process;
    private readonly SemaphoreSlim commands = new(1, 1);
    private readonly Dictionary<int, TaskCompletionSource<JsonObject>> pending = [];
    private readonly TaskCompletionSource ready = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private int nextID;
    private bool disposed;
    private Task? reader;
    private Task? errors;
    internal event Action<string?>? Picked;
    internal event Action? Disconnected;
    internal NativeAppearanceConnection(ProcessStartInfo info) => process = Process.Start(info) ?? throw new StoreException("previewUnavailable");
    internal async Task StartAsync(string id, JsonObject entry, bool chinese)
    {
        reader = ReadAsync(); errors = NativeEngine.ReadBoundedAsync(process.StandardError, 64 * 1024);
        await process.StandardInput.WriteLineAsync(new JsonObject { ["themeID"] = id, ["entry"] = entry.DeepClone(), ["language"] = chinese ? "zh" : "en", ["controlMode"] = "native" }.ToJsonString());
        await ready.Task.WaitAsync(TimeSpan.FromSeconds(35));
    }
    private async Task ReadAsync()
    {
        try
        {
            while (!disposed)
            {
                // The protocol limits every response to 16 KiB. Read a bounded
                // line before parsing, rather than allocating an unbounded line.
                var line = new StringBuilder();
                var one = new char[1];
                while (await process.StandardOutput.ReadAsync(one) > 0 && one[0] != '\n')
                { if (line.Length >= 16 * 1024) throw new StoreException("invalidData"); line.Append(one[0]); }
                if (line.Length == 0) break;
                var message = JsonNode.Parse(line.ToString()) as JsonObject ?? throw new StoreException("invalidData");
                switch (message["kind"]?.GetValue<string>())
                {
                    case "ready": ready.TrySetResult(); break;
                    case "control-result":
                        var id = message["id"]!.GetValue<int>();
                        lock (pending) { if (pending.Remove(id, out var completion)) completion.TrySetResult(message); }
                        break;
                    case "picked":
                        var part = message["part"]!.GetValue<string>();
                        if (!SafeCSSPart.IsRegistered(part)) throw new StoreException("invalidData");
                        Picked?.Invoke(part); break;
                    case "pick-cancelled": Picked?.Invoke(null); break;
                    case "error": throw new StoreException("previewUnavailable");
                }
            }
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or StoreException or System.Text.Json.JsonException) { }
        finally
        {
            ready.TrySetException(new StoreException("previewUnavailable"));
            lock (pending) { foreach (var item in pending.Values) item.TrySetException(new StoreException("previewUnavailable")); pending.Clear(); }
            if (!disposed) Disconnected?.Invoke();
        }
    }
    internal async Task SendAsync(string kind, string key, JsonNode? value)
    {
        await commands.WaitAsync();
        try
        {
            if (disposed) throw new StoreException("previewUnavailable");
            int id = ++nextID;
            var completion = new TaskCompletionSource<JsonObject>(TaskCreationOptions.RunContinuationsAsynchronously);
            lock (pending) pending.Add(id, completion);
            try
            {
                await process.StandardInput.WriteLineAsync(new JsonObject { ["kind"] = kind, ["id"] = id, [key] = value?.DeepClone() }.ToJsonString());
                var result = await completion.Task.WaitAsync(TimeSpan.FromSeconds(8));
                if (result["saved"]?.GetValue<bool>() != true) throw new CSSValidationException(result["message"]?.GetValue<string>() ?? "Invalid Safe CSS");
            }
            finally { lock (pending) pending.Remove(id); }
        }
        finally { commands.Release(); }
    }
    public async ValueTask DisposeAsync()
    {
        if (disposed) return;
        disposed = true;
        process.StandardInput.Close(); // EOF closes the renderer lease and rolls back the in-memory preview.
        try { await process.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(5)); }
        catch (TimeoutException) { if (!process.HasExited) process.Kill(); }
        if (reader != null) await reader;
        if (errors != null) { try { await errors; } catch (StoreException) { } }
        process.Dispose();
    }
}
