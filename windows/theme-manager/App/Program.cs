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
        Application.SetDefaultFont(new Font("Segoe UI Variable Text", 10));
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
    { "zh" or "zh-cn" => true, "en" or "en-us" => false, _ => culture.TwoLetterISOLanguageName == "zh" };
    private readonly Icon? ownedIcon;
    private readonly ThemeStore store = new(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CodexDreamSkin"));
    private readonly NativeEngine engine;
    private readonly AppAutoUpdater updater;
    private readonly CancellationTokenSource lifetime = new();
    private ClientSettings settings;
    private bool chinese;
    private readonly TableLayoutPanel shell = new() { Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1, Margin = new Padding(0) };
    private readonly Panel sidebar = new() { Dock = DockStyle.Fill, Padding = new Padding(14, 24, 14, 12) };
    private readonly Panel content = new() { Dock = DockStyle.Fill, Margin = new Padding(0) };
    private readonly Panel library = new() { Dock = DockStyle.Fill };
    private readonly ThemeGallery gallery = new() { Dock = DockStyle.Fill };
    private readonly Label count = NativeUi.Label("");
    private readonly Label sessionStatus = NativeUi.Label("");
    private readonly Label sessionTheme = NativeUi.Label("");
    private readonly Label selectionName = NativeUi.Label("");
    private readonly Label selectionState = NativeUi.Label("");
    private readonly Label status = NativeUi.Label("");
    private readonly Label updateStatus = NativeUi.Label("");
    private readonly ProgressBar updateProgress = new() { Minimum = 0, Maximum = 100, Width = 280, Height = 6, Visible = false };
    private readonly Button installUpdate = NativeUi.ActionButton("");
    private readonly Font utilityFont = new("Segoe UI", 8.5f);
    private readonly Button customizeNav = NativeUi.ActionButton("");
    private readonly Button libraryNav = NativeUi.ActionButton("");
    private readonly Button pause = NativeUi.ActionButton("");
    private readonly Button apply = NativeUi.ActionButton("");
    private readonly Button customize = NativeUi.ActionButton("");
    private readonly Button delete = NativeUi.ActionButton("");
    private readonly TextBox search = new() { Width = 220, PlaceholderText = "" };
    private readonly WallpaperPreview wallpaper = new() { Dock = DockStyle.Fill };
    private readonly System.Windows.Forms.Timer refreshTimer = new() { Interval = 2000 };
    private readonly System.Windows.Forms.Timer updatesTimer = new() { Interval = 6 * 60 * 60 * 1000 };
    private IReadOnlyList<SavedTheme> themes = [];
    private SavedTheme? active;
    private AppearanceWorkspace? editor;
    private bool busy;
    private bool updating;
    private bool closeReady;
    private bool closingWindow;
    private bool updateReady;
    private bool systemDark;
    private string fingerprint = "";
    private string page = "library";
    private AppReleaseAssetPlan? updatePlan;
    private CancellationTokenSource? updateCancellation;
    private string T(string en, string zh) => chinese ? zh : en;

    internal ManagerForm()
    {
        engine = new NativeEngine(store); updater = new AppAutoUpdater(Path.Combine(store.Root, "updates"));
        try { settings = ClientSettings.Read(store.Root); } catch { settings = new ClientSettings { BackgroundUpdates = false }; }
        chinese = UsesChinese(Environment.GetEnvironmentVariable("DREAMSKIN_LANG") ?? settings.Language, CultureInfo.CurrentUICulture);
        systemDark = ClientPalette.SystemDark; ClientPalette.Set(settings.Appearance);
        Text = T("DreamSkin · My Themes", "DreamSkin · 我的主题");
        ownedIcon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); Icon = ownedIcon;
        AutoScaleMode = AutoScaleMode.Dpi; AutoScaleDimensions = new SizeF(96, 96);
        ClientSize = new Size(1180, 790); MinimumSize = new Size(920, 650); StartPosition = FormStartPosition.CenterScreen;
        NativeUi.FitOnLoad(this);
        shell.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 216)); shell.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        shell.RowStyles.Add(new RowStyle(SizeType.Percent, 100)); shell.Controls.Add(sidebar, 0, 0); shell.Controls.Add(content, 1, 0); Controls.Add(shell);
        BuildSidebar(); BuildLibrary(); content.Controls.Add(library);
        ClientPalette.Apply(this); ApplySidebarPalette();
        Resize += (_, _) => shell.ColumnStyles[0].Width = (ClientSize.Width / (DeviceDpi / 96d) < 1040 ? 196 : 216) * DeviceDpi / 96f;
        Shown += async (_, _) => { RefreshStore(true); refreshTimer.Start(); updatesTimer.Start(); if (settings.BackgroundUpdates) await CheckUpdatesAsync(false); };
        refreshTimer.Tick += async (_, _) =>
        {
            if (busy || closingWindow) return;
            RefreshStore(false);
            var dark = ClientPalette.SystemDark;
            if (dark == systemDark) return;
            systemDark = dark;
            if (settings.Appearance == "system") ApplyPalette();
            if (settings.AutoThemeSwitch && editor == null)
            {
                var id = dark ? settings.DarkThemeID : settings.LightThemeID;
                var target = themes.FirstOrDefault(theme => theme.Id == id);
                if (target != null && target.Id != active?.Id) await OperateAsync(async () => await engine.ApplyAsync(target), T("Theme switched with Windows appearance.", "已随 Windows 外观切换主题。"));
            }
        };
        updatesTimer.Tick += async (_, _) => { if (settings.BackgroundUpdates) await CheckUpdatesAsync(false); };
        FormClosing += async (_, e) =>
        {
            if (closeReady) return;
            e.Cancel = true;
            if (closingWindow || busy) return;
            closingWindow = true;
            if (!await LeaveEditorAsync()) { closingWindow = false; return; }
            lifetime.Cancel(); closeReady = true; Close();
        };
    }
    private void BuildSidebar()
    {
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 3, Margin = new Padding(0) };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100)); layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 0)); layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        var nav = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, FlowDirection = FlowDirection.TopDown, WrapContents = false };
        var brand = NativeUi.Label("◈  DreamSkin"); brand.Margin = new Padding(8, 0, 0, 20); nav.Controls.Add(brand);
        nav.Controls.Add(NativeUi.Label(T("LIBRARY", "主题库")));
        void Nav(Button button, string title, Action action)
        {
            button.Text = title; button.TextAlign = ContentAlignment.MiddleLeft; button.AutoSize = false; button.Height = 36; button.Width = 184; button.Margin = new Padding(0, 2, 0, 2);
            button.Click += (_, _) => action(); nav.Controls.Add(button);
        }
        Nav(libraryNav, T("My Themes", "我的主题"), async () => await NavigateAsync("library"));
        count.Margin = new Padding(3); count.AutoSize = true; count.Padding = new Padding(6, 2, 6, 2);
        var libraryRow = new TableLayoutPanel { ColumnCount = 2, AutoSize = true, Width = 184, Margin = new Padding(0) };
        libraryRow.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); libraryRow.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        nav.Controls.Remove(libraryNav); libraryNav.Dock = DockStyle.Fill;
        libraryRow.Controls.Add(libraryNav, 0, 0); libraryRow.Controls.Add(count, 1, 0); nav.Controls.Add(libraryRow);
        Nav(customizeNav, T("   Customize", "   自定义外观"), async () => await EditSelectedAsync()); customizeNav.Visible = false;
        var section = NativeUi.Label(T("EXPLORE & HELP", "发现与帮助")); section.Margin = new Padding(0, 18, 0, 8); nav.Controls.Add(section);
        Nav(NativeUi.ActionButton(""), T("Theme Gallery  ↗", "主题广场  ↗"), () => Open("https://dreamskin.cc/gallery"));
        Nav(NativeUi.ActionButton(""), T("Online Studio  ↗", "在线 Studio  ↗"), () => Open("https://dreamskin.cc/studio"));
        Nav(NativeUi.ActionButton(""), T("User Guide", "使用指南"), async () => await NavigateAsync("guide"));
        var navScroll = new Panel { Dock = DockStyle.Fill, AutoScroll = true, Margin = new Padding(0) };
        navScroll.Controls.Add(nav); layout.Controls.Add(navScroll, 0, 0);
        var bottom = new TableLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, ColumnCount = 1 };
        bottom.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        var session = new RoundedPanel { Dock = DockStyle.Top, AutoSize = true, Padding = new Padding(12), Margin = new Padding(0, 0, 0, 16) };
        var sessionContent = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, FlowDirection = FlowDirection.TopDown, WrapContents = false };
        sessionStatus.MaximumSize = new Size(145, 0); sessionTheme.MaximumSize = new Size(145, 0);
        sessionContent.Controls.Add(sessionStatus); sessionContent.Controls.Add(sessionTheme);
        var open = NativeUi.ActionButton(T("Open Codex", "打开 Codex")); open.Click += async (_, _) => await ApplyAsync(null); sessionContent.Controls.Add(open);
        pause.Text = T("Pause", "暂停"); pause.Click += async (_, _) => await OperateAsync(async () => { await engine.InvokeAsync(File.Exists(Path.Combine(store.Root, "paused")) ? "Resume" : "Pause"); }, T("Theme state updated.", "主题状态已更新。")); sessionContent.Controls.Add(pause);
        session.Controls.Add(sessionContent); bottom.Controls.Add(session);
        var settingsButton = NativeUi.ActionButton(T("Settings & Maintenance", "设置与维护")); settingsButton.Dock = DockStyle.Fill; settingsButton.Click += async (_, _) => await NavigateAsync("settings"); bottom.Controls.Add(settingsButton);
        var utilities = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, ColumnCount = 3, Margin = new Padding(0, 12, 0, 0) };
        utilities.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize)); utilities.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); utilities.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 32));
        var version = NativeUi.Label("v" + engine.Version); version.Font = utilityFont; version.Margin = new Padding(0, 8, 2, 0);
        var updates = NativeUi.ActionButton(T("Updates", "检查更新")); updates.Font = utilityFont; updates.AutoSize = false; updates.Dock = DockStyle.Fill; updates.MinimumSize = Size.Empty; updates.Padding = new Padding(2, 4, 2, 4); updates.Click += async (_, _) => { await NavigateAsync("settings"); await CheckUpdatesAsync(true); };
        var appearanceToggle = NativeUi.ActionButton("◐"); appearanceToggle.MinimumSize = Size.Empty; appearanceToggle.Padding = new Padding(2); appearanceToggle.AccessibleName = T("Toggle light or dark appearance", "切换浅色或深色外观"); appearanceToggle.Click += (_, _) => { settings = settings with { Appearance = ClientPalette.Current == ClientPalette.Dark ? "light" : "dark" }; SaveSettings(); ApplyPalette(); };
        utilities.Controls.Add(version, 0, 0); utilities.Controls.Add(updates, 1, 0); utilities.Controls.Add(appearanceToggle, 2, 0); bottom.Controls.Add(utilities);
        sidebar.SizeChanged += (_, _) => { int width = Math.Max(1, sidebar.ClientSize.Width - sidebar.Padding.Horizontal); foreach (Control child in nav.Controls) if (child is Button || child == libraryRow) child.Width = width; };
        layout.Controls.Add(bottom, 0, 2); sidebar.Controls.Add(layout);
    }
    private void BuildLibrary()
    {
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 4, Padding = new Padding(8, 20, 8, 12) };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize)); layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100)); layout.RowStyles.Add(new RowStyle(SizeType.AutoSize)); layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        var toolbar = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(12, 0, 12, 12) };
        toolbar.Controls.Add(NativeUi.Label(T("My Themes", "我的主题")));
        search.PlaceholderText = T("Search themes", "搜索主题"); search.AccessibleName = search.PlaceholderText; search.Margin = new Padding(12, 2, 12, 0); search.TextChanged += (_, _) => Filter(); toolbar.Controls.Add(search);
        var import = NativeUi.ActionButton(T("Import ZIP…", "导入 ZIP…")); import.Click += async (_, _) => await ImportAsync(false); toolbar.Controls.Add(import);
        var image = NativeUi.ActionButton(T("New from image…", "从图片新建…")); image.Margin = new Padding(8, 0, 0, 0); image.Click += async (_, _) => await ImportAsync(true); toolbar.Controls.Add(image);
        layout.Controls.Add(toolbar, 0, 0);
        gallery.SelectionChanged += UpdateSelection; gallery.OpenPreview += QuickLook; gallery.ApplySelection += async () => await ApplyAsync(gallery.Selected?.Theme);
        layout.Controls.Add(gallery, 0, 1);
        var dock = new RoundedPanel { Dock = DockStyle.Fill, AutoSize = true, Padding = new Padding(14), Margin = new Padding(12, 8, 12, 8) };
        var dockContent = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, ColumnCount = 2, RowCount = 2 };
        dockContent.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 134)); dockContent.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        wallpaper.Size = new Size(124, 76); wallpaper.MinimumSize = new Size(124, 76); dockContent.Controls.Add(wallpaper, 0, 0); dockContent.SetRowSpan(wallpaper, 2);
        var labels = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false };
        selectionName.MaximumSize = new Size(450, 0); selectionState.MaximumSize = new Size(450, 0); labels.Controls.Add(selectionName); labels.Controls.Add(selectionState); dockContent.Controls.Add(labels, 1, 0);
        var actions = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        void Action(Button button, string title, Action handler) { button.Text = title; button.MinimumSize = Size.Empty; button.Margin = new Padding(0, 4, 6, 0); button.Click += (_, _) => handler(); actions.Controls.Add(button); }
        Action(apply, T("Apply Theme", "应用主题"), async () => await ApplyAsync(gallery.Selected?.Theme));
        Action(customize, T("Customize", "自定义外观"), async () => await EditSelectedAsync());
        Action(NativeUi.ActionButton(""), T("Preview", "预览"), QuickLook);
        Action(NativeUi.ActionButton(""), T("Rename", "重命名"), Rename);
        Action(NativeUi.ActionButton(""), T("Export ZIP", "导出 ZIP"), async () => await ExportAsync());
        Action(NativeUi.ActionButton(""), T("Show in Explorer", "在资源管理器显示"), () => { if (gallery.Selected != null) Open(gallery.Selected.Theme.Directory); });
        Action(delete, T("Delete…", "删除…"), DeleteSelected);
        dockContent.Controls.Add(actions, 1, 1); dock.Controls.Add(dockContent); layout.Controls.Add(dock, 0, 2);
        status.MaximumSize = new Size(700, 0); status.Margin = new Padding(14, 0, 14, 0); layout.Controls.Add(status, 0, 3); library.Controls.Add(layout);
    }
    private void RefreshStore(bool force)
    {
        if (editor != null || busy) return;
        try
        {
            active = store.Active(); themes = store.List();
            var next = string.Join("|", themes.Select(theme => theme.Id + ":" + theme.Name)) + ":" + active?.Id + ":" + File.Exists(Path.Combine(store.Root, "paused"));
            sessionStatus.Text = File.Exists(Path.Combine(store.Root, "paused")) ? T("Theme paused", "主题已暂停") : active == null ? T("Ready to customize", "准备好自定义") : T("● Codex configured", "● Codex 已配置");
            sessionTheme.Text = active?.Name ?? T("Choose a theme", "选择一个主题"); pause.Text = File.Exists(Path.Combine(store.Root, "paused")) ? T("Resume", "继续") : T("Pause", "暂停");
            count.Text = themes.Count.ToString(CultureInfo.CurrentCulture); customizeNav.Visible = active != null || editor != null;
            if (!force && next == fingerprint) return;
            fingerprint = next; if (force) gallery.ClearImages(); Filter();
        }
        catch { status.Text = T("Theme data could not be read. Check your saved theme files.", "无法读取主题数据，请检查已保存主题文件。"); }
    }
    private void Filter()
    {
        var selected = gallery.Selected?.Theme.Id ?? active?.Id;
        var rows = themes.Where(theme => theme.Name.Contains(search.Text.Trim(), StringComparison.CurrentCultureIgnoreCase)).Select(theme =>
        {
            ArtworkSource? art = null; try { art = ThemeArtwork.ReadSource(theme); } catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or StoreException or System.Text.Json.JsonException or InvalidOperationException) { }
            return new ThemeLibraryRow(theme, art, theme.Id == active?.Id ? T("● Configured", "● 已配置") : T("Saved theme", "已保存主题"));
        }).ToList();
        gallery.ActiveID = active?.Id; gallery.EmptyText = search.Text.Length > 0 ? T("No matching themes. Try a different search.", "未找到主题，请更换搜索词。") : T("Make this space yours. Import a ZIP or create a theme from an image.", "从喜欢的壁纸开始。导入 ZIP 或从图片新建主题。");
        gallery.SetRows(rows, selected);
    }
    private void UpdateSelection()
    {
        var row = gallery.Selected;
        selectionName.Text = row?.Theme.Name ?? T("Your next workspace", "你的下一个工作空间");
        wallpaper.SetSource(row?.Artwork, T("No wallpaper preview", "暂无壁纸预览"));
        var metadata = wallpaper.Metadata;
        selectionState.Text = row == null ? T("Importing saves a theme without applying it.", "导入仅保存主题，不会自动应用。") : row.State + (metadata == null ? "" : $" · {metadata.Width} × {metadata.Height} · {metadata.Format}");
        apply.Enabled = customize.Enabled = row != null && !busy; delete.Enabled = row != null && row.Theme.Id != active?.Id && !busy;
    }
    private async Task NavigateAsync(string destination)
    {
        if (busy || !await LeaveEditorAsync()) return;
        page = destination;
        updateStatus.Parent?.Controls.Remove(updateStatus); updateProgress.Parent?.Controls.Remove(updateProgress); installUpdate.Parent?.Controls.Remove(installUpdate);
        foreach (Control child in content.Controls.Cast<Control>().ToArray()) { content.Controls.Remove(child); if (child != library) child.Dispose(); }
        if (destination == "library") content.Controls.Add(library);
        else if (destination == "guide") content.Controls.Add(BuildGuide());
        else content.Controls.Add(BuildSettings());
        ApplyPalette();
    }
    private async Task EditSelectedAsync()
    {
        if (busy || editor != null) return;
        var theme = gallery.Selected?.Theme ?? themes.FirstOrDefault(item => item.Id == active?.Id);
        if (theme == null) return;
        try
        {
            engine.ValidateSaved(theme);
            var workspace = new AppearanceWorkspace(store, engine, theme, chinese);
            editor = workspace; page = "editor"; content.Controls.Remove(library); content.Controls.Add(workspace);
            customizeNav.Visible = true; workspace.Finished += async () => { if (await LeaveEditorAsync()) { await NavigateAsync("library"); RefreshStore(true); } };
            ApplyPalette(); await workspace.ConnectAsync();
        }
        catch { ShowError(T("This theme could not be opened. Check theme.json and theme.css.", "无法打开主题，请检查 theme.json 和 theme.css。")); }
    }
    private async Task<bool> LeaveEditorAsync()
    {
        var current = editor; if (current == null) return true;
        if (current.HasChanges)
        {
            var result = MessageBox.Show(this, T("Save your appearance changes before leaving?", "离开前保存外观修改？"), T("Unsaved changes", "有未保存的修改"), MessageBoxButtons.YesNoCancel, MessageBoxIcon.Question, MessageBoxDefaultButton.Button3);
            if (result == DialogResult.Cancel || result == DialogResult.Yes && !await current.SaveAsync()) return false;
        }
        await current.ClosePreviewAsync(); editor = null; content.Controls.Remove(current); current.Dispose(); return true;
    }
    private async Task OperateAsync(Func<Task> operation, string success)
    {
        if (busy) return;
        busy = true; shell.Enabled = false;
        try { await operation(); status.Text = success; }
        catch { ShowError(T("The operation did not complete. Your saved themes are preserved; retry or check the runtime from Settings.", "操作未完成，已保存主题仍保留。请重试或从设置中检查运行时。")); }
        finally { busy = false; if (!IsDisposed) { shell.Enabled = true; RefreshStore(true); } }
    }
    private async Task ApplyAsync(SavedTheme? theme)
    {
        if (busy || !await LeaveEditorAsync()) return;
        await OperateAsync(async () => await engine.ApplyAsync(theme), T("Theme applied and verified in Codex.", "主题已应用，并已在 Codex 中验证。"));
    }
    private async Task ImportAsync(bool image)
    {
        using var dialog = new OpenFileDialog { Filter = image ? "Wallpaper|*.png;*.jpg;*.jpeg;*.webp" : "Theme ZIP|*.zip", Multiselect = false };
        if (dialog.ShowDialog(this) != DialogResult.OK) return;
        await OperateAsync(async () => { await engine.InvokeAsync(image ? "CreateImage" : "Import", path: dialog.FileName); }, T("Theme saved to My Themes. Select Apply Theme when you are ready.", "主题已保存到“我的主题”，准备好后请手动应用。"));
    }
    private void QuickLook()
    {
        var row = gallery.Selected; if (row == null) return;
        using var form = new Form { Text = row.Theme.Name, StartPosition = FormStartPosition.CenterParent, ClientSize = new Size(1000, 640), MinimumSize = new Size(600, 400), AutoScaleMode = AutoScaleMode.Dpi, KeyPreview = true, BackColor = ClientPalette.Current.Canvas };
        var preview = new WallpaperPreview(); preview.SetSource(row.Artwork, T("No wallpaper preview", "暂无壁纸预览")); form.Controls.Add(preview);
        form.KeyDown += (_, e) => { if (e.KeyCode is Keys.Escape or Keys.Space) { form.Close(); e.Handled = true; } }; NativeUi.FitOnLoad(form); form.ShowDialog(this);
    }
    private void Rename()
    {
        var row = gallery.Selected; if (row == null) return;
        using var dialog = new Form { Text = T("Rename theme", "重命名主题"), ClientSize = new Size(420, 146), FormBorderStyle = FormBorderStyle.FixedDialog, StartPosition = FormStartPosition.CenterParent, AutoScaleMode = AutoScaleMode.Dpi, MaximizeBox = false, MinimizeBox = false, Padding = new Padding(18) };
        var input = new TextBox { Text = row.Theme.Name, Dock = DockStyle.Top, MaxLength = 64 };
        var ok = NativeUi.ActionButton(T("Rename", "重命名")); var cancel = NativeUi.ActionButton(T("Cancel", "取消"));
        ok.DialogResult = DialogResult.OK; cancel.DialogResult = DialogResult.Cancel;
        var actions = NativeUi.DialogActions(ok, cancel); actions.Dock = DockStyle.Bottom; dialog.Controls.Add(actions); dialog.Controls.Add(input); dialog.AcceptButton = ok; dialog.CancelButton = cancel;
        ClientPalette.Apply(dialog);
        if (dialog.ShowDialog(this) != DialogResult.OK) return;
        try { engine.Rename(row.Theme, input.Text.Trim()); RefreshStore(true); } catch { ShowError(T("The theme could not be renamed. Use 1–64 visible characters and retry.", "无法重命名，请输入 1–64 个可见字符后重试。")); }
    }
    private async Task ExportAsync()
    {
        var row = gallery.Selected; if (row == null) return;
        using var dialog = new SaveFileDialog { Filter = "Theme ZIP|*.zip", DefaultExt = "zip", FileName = "DreamSkin-theme.zip", AddExtension = true };
        if (dialog.ShowDialog(this) == DialogResult.OK) await OperateAsync(async () => await engine.ExportAsync(row.Theme, dialog.FileName), T("Theme ZIP exported.", "主题 ZIP 已导出。"));
    }
    private void DeleteSelected()
    {
        var row = gallery.Selected; if (row == null || busy) return;
        if (MessageBox.Show(this, T($"Move “{row.Theme.Name}” to the Recycle Bin? You can restore it there. Your source ZIP is kept.", $"将“{row.Theme.Name}”移到回收站？可从回收站恢复，原始 ZIP 会保留。"), Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.OK) return;
        try { using var lease = new OperationLease(); store.ValidateDeletion(row.Theme); RecycleBin.MoveDirectory(row.Theme.Directory, Handle); RefreshStore(true); }
        catch { ShowError(T("The theme could not be deleted. Switch away from the active theme and retry.", "无法删除主题，请先切换到其他主题后重试。")); }
    }
    private void Open(string location)
    {
        try { if (!location.StartsWith("https://", StringComparison.Ordinal)) SafeFiles.CheckPath(location); using var process = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(location) { UseShellExecute = true }); }
        catch { ShowError(T("Windows could not open this location.", "Windows 无法打开此位置。")); }
    }
    private void ShowError(string message) => MessageBox.Show(this, message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
    private void ApplyPalette() { ClientPalette.Set(settings.Appearance); ClientPalette.Apply(this); ApplySidebarPalette(); editor?.RefreshPalette(); gallery.Invalidate(); }
    private void ApplySidebarPalette()
    {
        void Apply(Control control, Color background)
        {
            control.BackColor = background;
            foreach (Control child in control.Controls) Apply(child, control is RoundedPanel ? ClientPalette.Current.Card : background);
        }
        Apply(sidebar, ClientPalette.Current.Sidebar); count.BackColor = ClientPalette.Current.Selected; count.ForeColor = ClientPalette.Current.Accent; libraryNav.BackColor = page == "library" ? ClientPalette.Current.Selected : ClientPalette.Current.Sidebar;
    }
    protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
    {
        if (keyData == Keys.F5 && editor == null) { RefreshStore(true); return true; }
        if (keyData == (Keys.Control | Keys.F) && page == "library") { search.Focus(); return true; }
        return base.ProcessCmdKey(ref msg, keyData);
    }
    protected override void Dispose(bool disposing)
    {
        if (disposing) { lifetime.Cancel(); refreshTimer.Dispose(); updatesTimer.Dispose(); updater.Dispose(); lifetime.Dispose(); library.Dispose(); utilityFont.Dispose(); updateStatus.Dispose(); updateProgress.Dispose(); installUpdate.Dispose(); ownedIcon?.Dispose(); }
        base.Dispose(disposing);
    }
    private Panel Page(out TableLayoutPanel body)
    {
        var scroll = new Panel { Dock = DockStyle.Fill, AutoScroll = true, Padding = new Padding(28) };
        body = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, ColumnCount = 1, Padding = new Padding(0, 0, 16, 0) };
        body.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); scroll.Controls.Add(body); return scroll;
    }
    private static void PageRow(TableLayoutPanel body, Control control)
    {
        int row = body.RowCount++; body.RowStyles.Add(new RowStyle(SizeType.AutoSize)); body.Controls.Add(control, 0, row);
    }
    private static void TextCard(TableLayoutPanel body, string title, string text)
    {
        var card = new RoundedPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 0, 0, 16) };
        var layout = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, ColumnCount = 1 };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        var heading = NativeUi.Label(title); var copy = NativeUi.Label(text); copy.MaximumSize = new Size(650, 0);
        layout.Controls.Add(heading, 0, 0); layout.Controls.Add(copy, 0, 1); card.Controls.Add(layout); PageRow(body, card);
    }
    private Panel BuildGuide()
    {
        var view = Page(out var body); PageRow(body, NativeUi.Label(T("User Guide", "使用指南")));
        TextCard(body, T("Get started in three steps", "3 步快速上手"), T(
            "1. Import a theme ZIP or create a theme from an image. This saves it to your library.\n\n2. Select a theme. Press Space to see its wallpaper, then choose Apply Theme.\n\n3. Choose Customize. Preview changes live in Codex and select Save when ready.",
            "1. 导入主题 ZIP，或从图片新建主题，主题将保存到本地主题库。\n\n2. 选中主题，按空格查看壁纸，确认后点击“应用主题”。\n\n3. 点击“自定义外观”，在 Codex 中预览修改，满意后点击“保存”。"));
        TextCard(body, T("Part tiles and live picking", "部件卡片与实时点选"), T(
            "The 19 tiles represent public Codex UI regions. Default follows the theme, ● Unsaved marks your draft, and ✓ Saved marks a saved customization. Filter All / Edited to find changed regions. Click a tile to highlight its matching regions in Codex.\n\nPick in Codex lets you choose a region directly. Tab / Shift+Tab cycles parent and child containers; Alt+Click interacts normally so you can open a menu; Esc cancels picking.",
            "19 张卡片对应 Codex 的公开区域。默认表示跟随主题；● 待保存表示草稿；✓ 已保存表示已保存的自定义样式。用“全部 / 已配置”筛选修改过的区域，点击卡片可在 Codex 中高亮对应部件。\n\n“在 Codex 中点选”可直接选择区域。Tab / Shift+Tab 切换父子容器；Alt+Click 正常操作 Codex，可先打开菜单再点选；Esc 取消点选。"));
        TextCard(body, T("If something does not look right", "遇到问题时"), T(
            "Live preview needs an applied theme and a running managed Codex session. Open Codex, apply the theme, then reopen Customize. If the connection drops, your draft stays in the editor.\n\nSave refuses to overwrite files changed elsewhere. Cancel and reopen the editor to load the latest files. Cancel discards the in-memory preview. Your source ZIP and saved wallpapers remain in your library. Repair checks the installed runtime; Restore in Settings returns Codex to its original appearance.",
            "实时预览需要已应用的主题和由 DreamSkin 启动的 Codex。打开 Codex，应用主题后重新进入自定义外观。连接中断时，草稿仍保留在编辑器中。\n\n如果文件已在其他位置修改，保存会拒绝覆盖。取消后重新打开可加载最新文件。取消会放弃内存预览，原始 ZIP 和已保存壁纸仍保留。设置中的修复可检查运行时，恢复可还原 Codex 原始外观。"));
        var actions = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill };
        var customizeButton = NativeUi.ActionButton(T("Customize active theme", "自定义当前主题")); customizeButton.Click += async (_, _) => { await NavigateAsync("library"); await EditSelectedAsync(); };
        var settingsButton = NativeUi.ActionButton(T("Open Settings", "打开设置")); settingsButton.Margin = new Padding(8, 0, 0, 0); settingsButton.Click += async (_, _) => await NavigateAsync("settings");
        actions.Controls.Add(customizeButton); actions.Controls.Add(settingsButton); PageRow(body, actions); return view;
    }
    private void SaveSettings()
    {
        try { settings.Save(store.Root); }
        catch { ShowError(T("Settings could not be saved. Check the DreamSkin data folder.", "设置未能保存，请检查 DreamSkin 数据文件夹。")); }
    }
    private Panel BuildSettings()
    {
        var view = Page(out var body); PageRow(body, NativeUi.Label(T("Settings & Maintenance", "设置与维护")));
        TableLayoutPanel Group(string title)
        {
            var card = new RoundedPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 0, 0, 16) };
            var table = new TableLayoutPanel { AutoSize = true, Dock = DockStyle.Top, ColumnCount = 1 }; table.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            PageRow(table, NativeUi.Label(title)); card.Controls.Add(table); PageRow(body, card); return table;
        }
        var client = Group(T("Client", "客户端"));
        var language = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 250 };
        language.Items.AddRange([T("Language · System", "语言 · 跟随系统"), "English", "简体中文"]);
        language.SelectedIndex = settings.Language switch { "en" => 1, "zh" => 2, _ => 0 };
        language.SelectedIndexChanged += async (_, _) =>
        {
            var value = language.SelectedIndex switch { 1 => "en", 2 => "zh", _ => "system" };
            try { await engine.InvokeAsync("Language", value: value); settings = settings with { Language = value }; SaveSettings(); MessageBox.Show(this, T("Language will change the next time you open DreamSkin.", "下次打开 DreamSkin 时切换语言。"), Text); }
            catch { ShowError(T("Language could not be saved.", "无法保存语言设置。")); }
        }; PageRow(client, language);
        var mode = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 250, Margin = new Padding(3, 10, 3, 10) };
        mode.Items.AddRange([T("Appearance · System", "外观 · 跟随系统"), T("Light", "浅色"), T("Dark", "深色")]); mode.SelectedIndex = settings.Appearance switch { "light" => 1, "dark" => 2, _ => 0 };
        mode.SelectedIndexChanged += (_, _) => { settings = settings with { Appearance = mode.SelectedIndex switch { 1 => "light", 2 => "dark", _ => "system" } }; SaveSettings(); ApplyPalette(); }; PageRow(client, mode);
        var login = new CheckBox { AutoSize = true, Text = T("Launch at login", "登录时启动"), Checked = File.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "Codex Dream Skin.lnk")) };
        login.CheckedChanged += async (_, _) => { login.Enabled = false; try { await engine.InvokeAsync("LaunchAtLogin", value: login.Checked ? "true" : "false"); } catch { ShowError(T("Login launch could not be changed.", "无法修改登录启动设置。")); } finally { if (!login.IsDisposed) login.Enabled = true; } }; PageRow(client, login);
        var automatic = Group(T("Automatic light / dark themes", "自动切换浅色／深色主题"));
        var auto = new CheckBox { AutoSize = true, Checked = settings.AutoThemeSwitch, Text = T("Switch saved themes with Windows appearance", "随 Windows 外观切换已保存主题") };
        auto.CheckedChanged += (_, _) => { settings = settings with { AutoThemeSwitch = auto.Checked }; SaveSettings(); }; PageRow(automatic, auto);
        var choices = themes.ToArray();
        void ThemeChoice(bool dark)
        {
            var combo = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 320, Margin = new Padding(3, 8, 3, 8), AccessibleName = dark ? T("Dark theme", "深色主题") : T("Light theme", "浅色主题") };
            combo.Items.Add(dark ? T("Dark · Keep current", "深色 · 保持当前主题") : T("Light · Keep current", "浅色 · 保持当前主题"));
            combo.Items.AddRange(choices.Select(theme => (object)theme.Name).ToArray());
            var id = dark ? settings.DarkThemeID : settings.LightThemeID;
            combo.SelectedIndex = choices.ToList().FindIndex(theme => theme.Id == id) + 1;
            combo.SelectedIndexChanged += (_, _) => { var selected = combo.SelectedIndex <= 0 ? null : choices[combo.SelectedIndex - 1].Id; settings = dark ? settings with { DarkThemeID = selected } : settings with { LightThemeID = selected }; SaveSettings(); }; PageRow(automatic, combo);
        }
        ThemeChoice(false); ThemeChoice(true);
        var updates = Group(T("Version & Updates", "版本与更新")); PageRow(updates, NativeUi.Label("DreamSkin v" + engine.Version));
        var background = new CheckBox { AutoSize = true, Checked = settings.BackgroundUpdates, Text = T("Download verified updates in the background", "后台自动下载并校验更新") };
        background.CheckedChanged += async (_, _) => { settings = settings with { BackgroundUpdates = background.Checked }; SaveSettings(); if (background.Checked) await CheckUpdatesAsync(false); else updateCancellation?.Cancel(); }; PageRow(updates, background);
        updateStatus.Parent?.Controls.Remove(updateStatus); updateProgress.Parent?.Controls.Remove(updateProgress); installUpdate.Parent?.Controls.Remove(installUpdate);
        updateStatus.MaximumSize = new Size(600, 0); updateStatus.Margin = new Padding(0, 12, 0, 8); PageRow(updates, updateStatus); PageRow(updates, updateProgress);
        var check = NativeUi.ActionButton(T("Check for updates", "检查更新")); check.Click += async (_, _) => await CheckUpdatesAsync(true); PageRow(updates, check);
        installUpdate.Text = T("Restart & Install", "重启并安装"); installUpdate.Enabled = updateReady; installUpdate.Visible = updateReady; installUpdate.Click -= InstallUpdate; installUpdate.Click += InstallUpdate; PageRow(updates, installUpdate);
        var maintenance = Group(T("Folders & Maintenance", "文件夹与维护"));
        void Link(string text, Action action) { var button = NativeUi.ActionButton(text); button.Margin = new Padding(0, 4, 0, 4); button.Click += (_, _) => action(); PageRow(maintenance, button); }
        Link(T("Open saved themes", "打开已保存主题文件夹"), () => Open(store.SavedRoot));
        Link(T("Open images", "打开图片文件夹"), () => Open(Path.Combine(store.Root, "images")));
        Link(T("Open DreamSkin data", "打开 DreamSkin 数据文件夹"), () => Open(store.Root));
        Link(T("Verify runtime", "检查运行时"), async () => await MaintenanceAsync(false));
        Link(T("Repair engine…", "修复引擎…"), async () => await RepairAsync());
        Link(T("Restore original appearance…", "恢复原始外观…"), async () => await MaintenanceAsync(true));
        Link(T("Uninstall DreamSkin integration…", "卸载 DreamSkin 集成…"), async () => await MaintenanceAsync(true, uninstall: true));
        PageRow(maintenance, NativeUi.Label(T("Restore opens the existing native recovery flow. Your themes are kept unless you explicitly remove local data.", "恢复将打开现有原生恢复流程，除非明确选择删除本地数据，否则会保留主题。")));
        return view;
    }
    private async Task MaintenanceAsync(bool restore, bool uninstall = false)
    {
        if (busy) return;
        if (restore && MessageBox.Show(this, uninstall
            ? T("Remove DreamSkin launch shortcuts and restore Codex? Your saved themes will be kept.", "删除 DreamSkin 启动快捷方式并恢复 Codex？已保存主题会保留。")
            : T("Restore Codex to its original appearance? Your saved themes will be kept.", "将 Codex 恢复为原始外观？已保存主题会保留。"), Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.OK) return;
        await OperateAsync(async () =>
        {
            var arguments = restore ? uninstall ? new[] { "-PromptRestart", "-Uninstall" } : new[] { "-PromptRestart" } : Array.Empty<string>();
            var info = engine.Script(restore ? "restore-dream-skin.ps1" : "verify-dream-skin.ps1", arguments);
            info.CreateNoWindow = false; info.RedirectStandardOutput = false; info.RedirectStandardError = false;
            info.StandardOutputEncoding = null; info.StandardErrorEncoding = null;
            using var process = System.Diagnostics.Process.Start(info) ?? throw new StoreException("operationFailed");
            await process.WaitForExitAsync(); if (process.ExitCode != 0) throw new StoreException("operationFailed");
        }, T("Maintenance finished.", "维护已完成。"));
    }
    private async Task RepairAsync()
    {
        if (busy || !await LeaveEditorAsync()) return;
        if (MessageBox.Show(this, T("Close Codex first. DreamSkin will close this window and reinstall its engine using the existing installer, preserving your themes. Continue?", "请先关闭 Codex。DreamSkin 将关闭此窗口，通过现有安装程序重新安装引擎，并保留主题。是否继续？"), Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.OK) return;
        try
        {
            var info = engine.Script("install-dream-skin.ps1");
            info.CreateNoWindow = false; info.RedirectStandardOutput = false; info.RedirectStandardError = false;
            info.StandardOutputEncoding = null; info.StandardErrorEncoding = null;
            info.ArgumentList.Insert(0, "-NoExit");
            using var process = System.Diagnostics.Process.Start(info) ?? throw new StoreException("operationFailed");
            closeReady = true; lifetime.Cancel(); Close();
        }
        catch { ShowError(T("The repair installer could not be opened.", "无法打开修复安装程序。")); }
    }
    private async Task CheckUpdatesAsync(bool manual)
    {
        if (updating || closingWindow) return;
        updating = true; updateCancellation = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
        var cancellation = updateCancellation.Token;
        updateReady = false; installUpdate.Enabled = false; installUpdate.Visible = false;
        updateStatus.Text = T("Checking for updates…", "正在检查更新…");
        try
        {
            var plan = await updater.LatestAsync(cancellation);
            if (!AppReleaseAssetPlan.IsNewer(plan.Tag, "v" + engine.Version)) { updateStatus.Text = T("You are up to date.", "当前已是最新版本。"); return; }
            updatePlan = plan;
            if (!settings.BackgroundUpdates && !manual) return;
            updateStatus.Text = T($"Downloading {plan.Tag}…", $"正在下载 {plan.Tag}…"); updateProgress.Visible = true;
            var cached = updater.CachedVerifiedInstaller(plan);
            if (cached == null) await updater.DownloadAsync(plan, new Progress<int>(percent => { if (!IsDisposed) updateProgress.Value = Math.Clamp(percent, 0, 100); }), cancellation);
            updateStatus.Text = T($"{plan.Tag} is ready. Restart & Install will open the verified Windows installer.", $"{plan.Tag} 已准备好。“重启并安装”将打开已校验的 Windows 安装程序。");
            updateReady = true; installUpdate.Enabled = true; installUpdate.Visible = true;
        }
        catch (OperationCanceledException) { if (!closingWindow) updateStatus.Text = T("Background download paused.", "后台下载已暂停。"); }
        catch { updateStatus.Text = T("Update could not be downloaded or verified. Your current installation is unchanged. Try again later.", "无法下载或校验更新，当前安装未受影响，请稍后重试。"); }
        finally { updateCancellation?.Dispose(); updateCancellation = null; updating = false; if (!IsDisposed) updateProgress.Visible = false; }
    }
    private async void InstallUpdate(object? sender, EventArgs e)
    {
        if (!updateReady || updatePlan == null || busy || !await LeaveEditorAsync()) return;
        try { updater.LaunchVerifiedInstaller(updatePlan); closeReady = true; lifetime.Cancel(); Close(); }
        catch { ShowError(T("The installer could not be verified or opened. Download the update again.", "无法校验或打开安装程序，请重新下载更新。")); }
    }
}
