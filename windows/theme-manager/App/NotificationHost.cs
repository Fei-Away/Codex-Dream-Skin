using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Xml.Linq;
using Microsoft.Win32;
using Windows.UI.Notifications;
using Windows.Data.Xml.Dom;

namespace DreamSkin.ThemeManager;

// Only the injector's anonymous pipes carry events. No protocol handler, COM
// server or command line is registered for activation of these notifications.
internal sealed class NotificationHost
{
    private const string Identity = "CodexDreamSkin.Notifications";
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SetCurrentProcessExplicitAppUserModelID(string identity);
    private readonly Dictionary<string, ToastNotification> active = new();
    private readonly ToastNotifier notifier = ToastNotificationManager.CreateToastNotifier(Identity);
    private readonly TextWriter output = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)) { AutoFlush = true };
    private readonly object gate = new();

    internal record Request(string Key, string? Title, string? Body, string[]? Actions, string? Reply, bool Silent);
    internal static string ToastXml(Request item)
    {
        if (item is not { Title.Length: <= 256, Body.Length: <= 2048, Actions.Length: <= 4 }
            || item.Actions.Any(s => string.IsNullOrWhiteSpace(s) || s.Length > 80) || item.Reply?.Length > 100)
            throw new InvalidDataException();
        var actions = new XElement("actions");
        if (!string.IsNullOrWhiteSpace(item.Reply))
        {
            actions.Add(new XElement("input", new XAttribute("id", "reply"), new XAttribute("type", "text"),
                new XAttribute("placeHolderContent", item.Reply)));
            actions.Add(new XElement("action", new XAttribute("content", CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh" ? "发送" : "Send"),
                new XAttribute("arguments", "reply"), new XAttribute("hint-inputId", "reply")));
        }
        for (int i = 0; i < item.Actions.Length; i++)
            actions.Add(new XElement("action", new XAttribute("content", item.Actions[i]), new XAttribute("arguments", i)));
        return new XElement("toast", new XAttribute("launch", "open"),
            new XElement("visual", new XElement("binding", new XAttribute("template", "ToastGeneric"),
                new XElement("text", item.Title), new XElement("text", item.Body))),
            actions.HasElements ? actions : null, item.Silent ? new XElement("audio", new XAttribute("silent", true)) : null)
            .ToString(SaveOptions.DisableFormatting);
    }

    private void Emit(string key, string kind, string? reply = null) =>
        output.WriteLine(JsonSerializer.Serialize(new { key, kind, reply }));

    private void Complete(string key, string kind, string? reply = null)
    {
        lock (gate)
        {
            if (!active.Remove(key)) return;
            try { Emit(key, kind, reply); } catch (IOException) { }
        }
    }

    private void Handle(Request item)
    {
        if (item.Key is not { Length: 16 } || !item.Key.All(char.IsAsciiHexDigit)) return;
        lock (gate)
        {
            if (item.Title == null)
            {
                if (active.Remove(item.Key, out var previous)) notifier.Hide(previous);
                return;
            }
            if (active.ContainsKey(item.Key)) return;
            if (active.Count >= 32) { Emit(item.Key, "failed"); return; }
            try
            {
                if (notifier.Setting != NotificationSetting.Enabled) { Emit(item.Key, "disabled"); return; }
            }
            catch (COMException error) when (error.HResult == unchecked((int)0x80070490))
            {
                // Windows creates the per-app settings record on first Show.
                // Show still enforces the current system policy.
            }
            try
            {
                var xml = new XmlDocument();
                xml.LoadXml(ToastXml(item));
                var toast = new ToastNotification(xml) { Tag = item.Key, ExpirationTime = DateTimeOffset.Now.AddDays(1) };
                toast.Activated += (_, args) =>
                {
                    if (args is not ToastActivatedEventArgs click) { Complete(item.Key, "open"); return; }
                    string? reply = null;
                    if (click.Arguments == "reply" && click.UserInput.TryGetValue("reply", out var value)) reply = value as string;
                    Complete(item.Key, click.Arguments, reply);
                };
                toast.Dismissed += (_, e) =>
                {
                    // The banner has timed out, but the user can still click it in Notification Center.
                    if (e.Reason != ToastDismissalReason.TimedOut) Complete(item.Key, "dismissed");
                };
                toast.Failed += (_, _) => Complete(item.Key, "failed");
                active.Add(item.Key, toast);
                notifier.Show(toast);
                Emit(item.Key, "shown");
            }
            catch
            {
                active.Remove(item.Key);
                Emit(item.Key, "failed");
            }
        }
    }

    internal static void Run()
    {
        if (!Console.IsInputRedirected || !Console.IsOutputRedirected) return;
        try
        {
            using var stop = new EventWaitHandle(false, EventResetMode.ManualReset,
                $@"Local\CodexDreamSkin.NotificationHost.{Environment.ProcessId}");
            // A private, volatile identity lets Windows route a click to this
            // live ToastNotification without activating the Store application.
            using var identity = Registry.CurrentUser.CreateSubKey(@"Software\Classes\AppUserModelId\" + Identity,
                RegistryKeyPermissionCheck.ReadWriteSubTree, RegistryOptions.Volatile);
            identity.SetValue("DisplayName", "Codex Dream Skin");
            identity.SetValue("IconUri", Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "codex-dream-skin.ico")));
            Marshal.ThrowExceptionForHR(SetCurrentProcessExplicitAppUserModelID(Identity));
            var host = new NotificationHost();
            using var input = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false, true));
            // A headless notifier has no main window for setup to close.
            // Wake the pipe reader on maintenance without force-killing it.
            var read = Task.Run(() => host.Read(input));
            var completed = ((IAsyncResult)read).AsyncWaitHandle;
            try
            {
                if (WaitHandle.WaitAny([completed, stop]) == 0) read.GetAwaiter().GetResult();
            }
            finally
            {
                lock (host.gate)
                {
                    var remaining = host.active.Values.ToArray();
                    host.active.Clear();
                    foreach (var toast in remaining) host.notifier.Hide(toast);
                }
            }
        }
        catch (Exception error)
        {
            using var diagnostic = new StreamWriter(Console.OpenStandardError());
            diagnostic.WriteLine($"{error.GetType().Name} {error.HResult:X8} {error.TargetSite?.Name}");
            Environment.ExitCode = 1;
        }
    }

    private void Read(TextReader input)
    {
        var line = new StringBuilder();
        int ch;
        while ((ch = input.Read()) != -1)
        {
            if (line.Length > 32768) return;
            if (ch != '\n') { line.Append((char)ch); continue; }
            var request = JsonSerializer.Deserialize<Request>(line.ToString());
            if (request != null) Handle(request);
            line.Clear();
        }
    }
}
