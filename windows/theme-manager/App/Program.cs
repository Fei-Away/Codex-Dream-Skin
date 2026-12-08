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
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.SetDefaultFont(new Font("Segoe UI", 10));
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
    private readonly Label activeLabel = NativeUi.Label("");
    private readonly Label status = NativeUi.Label("");
    private readonly Button appearance = NativeUi.ActionButton("");
    private readonly Button delete = NativeUi.ActionButton("");
    private readonly ListBox themes = new()
    {
        Dock = DockStyle.Fill, IntegralHeight = false, HorizontalScrollbar = true,
        DisplayMember = nameof(ThemeRow.Title), Margin = new Padding(0), TabIndex = 1,
    };
    private readonly System.Windows.Forms.Timer refreshTimer = new() { Interval = 1500 };
    private SavedTheme? active;
    private bool dialogOpen;
    private string Copy(string en, string zh) => chinese ? zh : en;
    private sealed record ThemeRow(SavedTheme Theme, string Title);

    public ManagerForm()
    {
        Text = Copy("DreamSkin · Theme Manager", "DreamSkin · 主题管理");
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(640, 460);
        MinimumSize = new Size(540, 420);
        StartPosition = FormStartPosition.CenterScreen;
        NativeUi.FitOnLoad(this);
        var layout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill, Padding = new Padding(20), ColumnCount = 1, RowCount = 5,
        };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        var current = new TableLayoutPanel
        {
            AutoSize = true, Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1,
            Margin = new Padding(0, 0, 0, 24), TabIndex = 0,
        };
        current.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        current.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        activeLabel.Font = new Font(Font, FontStyle.Bold);
        activeLabel.Anchor = AnchorStyles.Left;
        activeLabel.Margin = new Padding(0, 0, 16, 0);
        current.Controls.Add(activeLabel, 0, 0);
        NativeUi.WrapInCell(current, activeLabel);
        appearance.Text = Copy("Appearance…", "外观…");
        appearance.TabIndex = 0;
        appearance.Anchor = AnchorStyles.Top | AnchorStyles.Right;
        appearance.Click += (_, _) => EditAppearance();
        current.Controls.Add(appearance, 1, 0);
        layout.Controls.Add(current, 0, 0);

        var savedLabel = NativeUi.Label(Copy("Saved themes", "已保存主题"));
        savedLabel.Font = new Font(Font, FontStyle.Bold);
        layout.Controls.Add(savedLabel, 0, 1);
        themes.AccessibleName = savedLabel.Text;
        layout.Controls.Add(themes, 0, 2);
        delete.Text = Copy("Move to Recycle Bin…", "移到回收站…");
        delete.TabIndex = 2;
        delete.Margin = new Padding(0, 12, 0, 16);
        layout.Controls.Add(delete, 0, 3);
        layout.Controls.Add(status, 0, 4);
        status.Margin = new Padding(0);
        NativeUi.WrapInCell(layout, status);
        Controls.Add(layout);
        themes.SelectedIndexChanged += (_, _) => UpdateDelete();
        delete.Click += (_, _) => DeleteSelected();
        refreshTimer.Tick += (_, _) => { if (!dialogOpen) RefreshStore(); };
        Shown += (_, _) => { RefreshStore(); refreshTimer.Start(); };
        FormClosed += (_, _) => refreshTimer.Dispose();
    }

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
                latest = store.ReplaceAppearancePreview(selected.Id, latest, library, draft);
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
                try { store.ReplaceAppearancePreview(selected.Id, latest, library, original, restoring: true); }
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
