using System.Globalization;
using System.Text.Json.Nodes;

namespace DreamSkin.ThemeManager;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        using var instance = new SingleInstance();
        if (!instance.IsPrimary) return;
        ApplicationConfiguration.Initialize();
        using var form = new ManagerForm();
        using var activationTimer = new System.Windows.Forms.Timer { Interval = 150 };
        activationTimer.Tick += (_, _) =>
        {
            if (!instance.TakeActivationRequest()) return;
            if (form.WindowState == FormWindowState.Minimized) form.WindowState = FormWindowState.Normal;
            form.Show();
            form.Activate();
        };
        form.Shown += (_, _) => activationTimer.Start();
        Application.Run(form);
    }
}

internal sealed class ManagerForm : Form
{
    internal static bool UsesChinese(string? language, CultureInfo culture) => language?.Trim().ToLowerInvariant() switch
    {
        "zh" or "zh-cn" => true,
        "en" or "en-us" => false,
        _ => culture.TwoLetterISOLanguageName == "zh"
    };
    private readonly bool chinese = UsesChinese(Environment.GetEnvironmentVariable("DREAMSKIN_LANG"), CultureInfo.CurrentUICulture);
    private readonly ThemeStore store = new(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CodexDreamSkin"));
    private readonly Label activeLabel = new() { AutoSize = true, MaximumSize = new Size(450, 0), UseMnemonic = false };
    private readonly Label status = new() { AutoSize = true, MaximumSize = new Size(560, 0) };
    private readonly Button appearance = new() { AutoSize = true };
    private readonly Button delete = new() { AutoSize = true };
    private readonly ListBox themes = new() { Dock = DockStyle.Fill, IntegralHeight = false, HorizontalScrollbar = true, DisplayMember = nameof(ThemeRow.Title) };
    private readonly System.Windows.Forms.Timer refreshTimer = new() { Interval = 1500 };
    private SavedTheme? active;
    private bool dialogOpen;
    private string Copy(string en, string zh) => chinese ? zh : en;
    private sealed record ThemeRow(SavedTheme Theme, string Title);

    public ManagerForm()
    {
        Text = Copy("DreamSkin · Theme Manager", "DreamSkin · 主题管理");
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(620, 380);
        MinimumSize = new Size(490, 330);
        StartPosition = FormStartPosition.CenterScreen;
        Font = new Font("Segoe UI", 10);
        var viewport = new Panel { Dock = DockStyle.Fill, AutoScroll = true };
        var layout = new TableLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            Dock = DockStyle.Top, Padding = new Padding(20), ColumnCount = 2, RowCount = 5 };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        layout.Resize += (_, _) =>
        {
            var width = Math.Max(200, layout.ClientSize.Width - layout.Padding.Horizontal - 12);
            activeLabel.MaximumSize = new Size(Math.Max(160, width - appearance.PreferredSize.Width - 10), 0);
            status.MaximumSize = new Size(width, 0);
        };
        for (int i = 0; i < layout.RowCount; i++) layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.Controls.Add(activeLabel, 0, 0);
        appearance.Text = Copy("Appearance…", "外观…");
        appearance.Click += (_, _) => EditAppearance();
        layout.Controls.Add(appearance, 1, 0);
        var savedLabel = new Label { AutoSize = true, Text = Copy("Saved themes", "已保存主题") };
        layout.Controls.Add(savedLabel, 0, 1);
        themes.AccessibleName = savedLabel.Text;
        themes.Height = 140;
        layout.Controls.Add(themes, 0, 2);
        layout.SetColumnSpan(themes, 2);
        delete.Text = Copy("Move to Recycle Bin…", "移到回收站…");
        delete.Margin = new Padding(0, 10, 0, 10);
        layout.Controls.Add(delete, 0, 3);
        layout.Controls.Add(status, 0, 4);
        layout.SetColumnSpan(status, 2);
        viewport.Controls.Add(layout);
        Controls.Add(viewport);
        themes.SelectedIndexChanged += (_, _) => UpdateDelete();
        delete.Click += (_, _) => DeleteSelected();
        refreshTimer.Tick += (_, _) => { if (!dialogOpen) RefreshStore(); };
        Shown += (_, _) => { RefreshStore(); refreshTimer.Start(); };
        FormClosed += (_, _) => refreshTimer.Dispose();
    }

    // Keep the active theme and saved list current when the appearance dialog is closed.
    private void RefreshStore()
    {
        try
        {
            using var lease = new OperationLease();
            var selected = (themes.SelectedItem as ThemeRow)?.Theme.Directory;
            active = store.Active();
            var saved = store.List();
            activeLabel.Text = active == null ? Copy("No active theme", "暂无当前主题") : Copy($"Current theme: {active.Name}", $"当前主题：{active.Name}");
            appearance.Enabled = active != null;
            var rows = saved.Select(t => new ThemeRow(t, t.Name + ((active != null && ThemeStore.SameThemeId(t.Id, active.Id)) ? Copy(" (Current)", "（当前）") : ""))).ToArray();
            if (!themes.Items.Cast<ThemeRow>().SequenceEqual(rows))
            {
                themes.BeginUpdate();
                try
                {
                    themes.Items.Clear(); themes.Items.AddRange(rows);
                    if (selected != null) themes.SelectedItem = rows.FirstOrDefault(r => r.Theme.Directory == selected);
                }
                finally { themes.EndUpdate(); }
            }
            status.Text = saved.Count == 0 ? Copy("Import a theme from the DreamSkin tray to get started.", "从 DreamSkin 托盘导入主题后即可管理。") : Copy("Choose another theme in the tray before deleting the current theme.", "如需删除当前主题，请先在托盘切换到其他主题。");
            UpdateDelete();
        }
        catch (Exception ex)
        {
            appearance.Enabled = delete.Enabled = false;
            status.Text = ErrorText(ex);
        }
    }

    private void UpdateDelete() => delete.Enabled = themes.SelectedItem is ThemeRow row && (active == null || !ThemeStore.SameThemeId(row.Theme.Id, active.Id));

    // Preview and Save compare the active entry and profile library under the operation lease.
    private void EditAppearance()
    {
        var selected = active;
        if (selected == null) return;
        dialogOpen = true;
        try
        {
            var path = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "appearance-presets.json"));
            var catalog = ThemeStore.ReadAppearancePresets(path);
            JsonObject original;
            JsonObject? library;
            using (var lease = new OperationLease())
            {
                if (store.Active()?.Id != selected.Id) throw new StoreException("activeChanged");
                (original, library) = store.ReadAppearanceState(selected.Id);
            }
            var latest = original;
            void Preview(JsonObject draft)
            {
                using var lease = new OperationLease();
                if (!JsonNode.DeepEquals(store.ReadAppearanceState(selected.Id).Library, library))
                    throw new StoreException("preferencesChanged");
                latest = store.ReplaceAppearancePreview(selected.Id, latest, draft);
            }
            void Save(JsonObject draft, JsonObject? profiles)
            {
                using var lease = new OperationLease();
                store.SaveAppearanceState(selected.Id, latest, library, draft, profiles);
            }
            void Discard()
            {
                if (JsonNode.DeepEquals(latest, original)) return;
                using var lease = new OperationLease();
                // Equal renderer values can still belong to a different profile selected elsewhere.
                if (!JsonNode.DeepEquals(store.ReadAppearanceState(selected.Id).Library?["selected"], library?["selected"]))
                    return;
                try { store.ReplaceAppearancePreview(selected.Id, latest, original, restoring: true); }
                catch (StoreException ex) when (ex.Message == "preferencesChanged") { }
            }
            using var dialog = new AppearanceDialog(selected, original, library, catalog, chinese, Preview, Save, Discard, ErrorText);
            dialog.ShowDialog(this);
        }
        catch (Exception ex) { ShowError(ex); }
        finally { dialogOpen = false; RefreshStore(); }
    }

    private void DeleteSelected()
    {
        if (themes.SelectedItem is not ThemeRow row) return;
        dialogOpen = true;
        try
        {
            var prompt = Copy($"Move “{row.Theme.Name}” to the Recycle Bin?\n\nYou can restore it from the Recycle Bin. Your source ZIP is kept.", $"将“{row.Theme.Name}”移到回收站？\n\n可从回收站恢复，原始 ZIP 文件会保留。");
            if (MessageBox.Show(this, prompt, Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.OK) return;
            using var lease = new OperationLease();
            store.ValidateDeletion(row.Theme);
            RecycleBin.MoveDirectory(row.Theme.Directory, Handle);
            RefreshStore();
        }
        catch (Exception ex) { RefreshStore(); ShowError(ex); }
        finally { dialogOpen = false; }
    }

    private void ShowError(Exception ex) => MessageBox.Show(this, ErrorText(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
    private string ErrorText(Exception ex) => ex.Message switch
    {
        "busy" => Copy("Another DreamSkin operation is running. Try again when it finishes.", "DreamSkin 正在执行其他操作，请完成后重试。"),
        "activeChanged" or "themeChanged" => Copy("The theme changed. Select it again and retry.", "主题已发生变化，请重新选择后重试。"),
        "preferencesChanged" => Copy("The theme settings changed elsewhere. Close and reopen the editor to refresh.", "主题设置已在其他位置更改。请关闭后重新打开编辑器。"),
        "activeTheme" => Copy("Switch to another theme before deleting this one.", "请先切换到其他主题再删除。"),
        "unsafePath" => Copy("The theme location contains a link or is outside the saved theme library.", "主题路径包含链接或不在已保存主题库中。"),
        "recoveryPending" => Copy("A theme import needs recovery. Open the saved themes menu in the tray, then retry.", "主题导入尚需恢复，请先打开托盘中的已保存主题菜单，再重试。"),
        "recycleFailed" => Copy("The theme could not be moved to the Recycle Bin.", "未能将主题移到回收站。"),
        _ => Copy("Theme data could not be read or saved. Check the theme files and try again.", "无法读取或保存主题数据，请检查主题文件后重试。")
    };
}
