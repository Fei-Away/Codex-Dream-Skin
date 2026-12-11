using System.Globalization;
using System.Text.Json.Nodes;

namespace DreamSkin.ThemeManager;

internal sealed class AppearanceWorkspace : UserControl
{
    private readonly ThemeStore store;
    private readonly NativeEngine engine;
    private readonly SavedTheme theme;
    private readonly bool chinese;
    private readonly ThemeSafeCSSStore cssStore;
    private ThemeSafeCSSStore? activeCSSStore;
    private JsonObject baseline;
    private JsonObject baselineDraft;
    private JsonObject? profiles;
    private readonly JsonObject draft;
    private string baselineCSS;
    private SafeCSSDocument? document;
    private SafeCSSDocument? savedDocument;
    private readonly TextBox source = new() { Multiline = true, ScrollBars = ScrollBars.Both, AcceptsTab = true, WordWrap = false, Height = 200, Dock = DockStyle.Fill, MaxLength = ThemeSafeCSSStore.MaxBytes };
    private readonly Label status = NativeUi.Label("");
    private readonly Button save = NativeUi.ActionButton("");
    private readonly Button pick = NativeUi.ActionButton("");
    private readonly FlowLayoutPanel tiles = new() { AutoSize = true, Dock = DockStyle.Top, WrapContents = true, Margin = new Padding(0, 8, 0, 16) };
    private readonly TableLayoutPanel inspector = new() { AutoSize = true, Dock = DockStyle.Top, ColumnCount = 3, Padding = new Padding(4, 12, 4, 12) };
    private readonly Dictionary<string, Button> partTiles = [];
    private readonly ComboBox state = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 160 };
    private readonly CheckBox edited = new() { AutoSize = true };
    private readonly System.Windows.Forms.Timer previewTimer = new() { Interval = 180 };
    private readonly List<Action> refresh = [];
    private NativeAppearanceConnection? connection;
    private string selectedPart = "sidebar";
    private bool updating;
    private bool closing;
    private bool picking;
    private bool saving;
    private bool connecting;
    private int previewGeneration;
    internal event Action? Finished;
    internal bool HasChanges => source.Text != baselineCSS || !JsonNode.DeepEquals(draft, baselineDraft);
    private string T(string en, string zh) => chinese ? zh : en;
    private SafeCSSState State => (SafeCSSState)Math.Max(0, state.SelectedIndex);

    internal AppearanceWorkspace(ThemeStore store, NativeEngine engine, SavedTheme theme, bool chinese)
    {
        this.store = store; this.engine = engine; this.theme = theme; this.chinese = chinese;
        (baseline, profiles) = store.ReadAppearanceState(theme.Id);
        var catalog = ThemeStore.ReadAppearancePresets(Path.Combine(engine.Root, "assets", "appearance-presets.json"));
        draft = new AppearanceProfileSession(baseline, profiles, catalog, _ => "").Draft;
        baselineDraft = (JsonObject)draft.DeepClone();
        cssStore = new ThemeSafeCSSStore(theme, _ => { });
        baselineCSS = cssStore.InitialCSS;
        document = SafeCSSDocument.Parse(baselineCSS); savedDocument = SafeCSSDocument.Parse(baselineCSS);
        var active = store.Active();
        if (active != null && active.Id == theme.Id) activeCSSStore = new ThemeSafeCSSStore(active, _ => { });
        Dock = DockStyle.Fill; AutoScaleMode = AutoScaleMode.Dpi; AutoScaleDimensions = new SizeF(96, 96);
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, RowCount = 3, ColumnCount = 1, Padding = new Padding(24, 16, 24, 16) };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize)); layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100)); layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        var toolbar = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, Margin = new Padding(0, 0, 0, 12) };
        toolbar.Controls.Add(NativeUi.Label(theme.Name + " / " + T("Customize", "自定义外观")));
        pick.Text = T("Pick in Codex", "在 Codex 中点选"); pick.Enabled = false; toolbar.Controls.Add(pick);
        pick.Click += async (_, _) => { picking = !picking; await SendAsync("pick", "active", JsonValue.Create(picking)); pick.Text = picking ? T("Cancel picking · Esc", "取消点选 · Esc") : T("Pick in Codex", "在 Codex 中点选"); };
        layout.Controls.Add(toolbar, 0, 0);
        var scroll = new Panel { Dock = DockStyle.Fill, AutoScroll = true, Margin = new Padding(0) };
        var content = new TableLayoutPanel { AutoSize = true, Dock = DockStyle.Top, ColumnCount = 1, Padding = new Padding(0, 0, 14, 0) };
        content.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        void Add(Control control) { int row = content.RowCount++; content.RowStyles.Add(new RowStyle(SizeType.AutoSize)); content.Controls.Add(control, 0, row); }
        var composition = Group(T("Wallpaper composition", "壁纸构图"));
        AddAppearanceSlider(composition, "imageFocusX", T("Horizontal position", "水平位置"), 0, 100, 50);
        AddAppearanceSlider(composition, "imageFocusY", T("Vertical position", "垂直位置"), 0, 100, 50);
        AddAppearanceSlider(composition, "imageZoom", T("Zoom (%)", "缩放（%）"), 100, 200, 100); Add(composition);
        var global = Group(T("Color & glass", "颜色与玻璃"));
        AddGlobalColor(global, "overlayColor", T("Wallpaper tint", "壁纸遮罩"));
        AddGlobalColor(global, "textColor", T("Text and icons", "文字与图标"));
        AddGlobalColor(global, "accentColor", T("Accent", "强调色"));
        AddAppearanceSlider(global, "overlayOpacity", T("Tint strength (%)", "遮罩浓度（%）"), 0, 100, 35);
        AddAppearanceSlider(global, "composerBlur", T("Composer blur", "输入框模糊"), 0, 60, 0);
        AddAppearanceSlider(global, "menuBlur", T("Menu blur", "菜单模糊"), 0, 60, 0);
        AddAppearanceSlider(global, "menuTransparency", T("Menu transparency (%)", "菜单透明度（%）"), 0, 100, 30);
        var alpha = new TrackBar { Minimum = 0, Maximum = 100, Value = (int)ThemeStore.ResolveTransparency(draft, null, theme.AuthoredTransparency).Value, TickStyle = TickStyle.None, Width = 230, AccessibleName = T("Transparency", "透明度") };
        var follow = new CheckBox { AutoSize = true, Text = T("Follow theme transparency", "透明度跟随主题"), Checked = draft["transparency"] == null || draft["followTheme"]?.GetValue<bool>() == true };
        alpha.Enabled = !follow.Checked;
        alpha.ValueChanged += (_, _) => { DetachPreset(); draft["transparency"] = alpha.Value; draft.Remove("followTheme"); draft.Remove("transparencyEnabled"); QueuePreview(); };
        follow.CheckedChanged += (_, _) => { DetachPreset(); alpha.Enabled = !follow.Checked; if (follow.Checked) { draft.Remove("transparency"); draft["followTheme"] = true; } else { draft.Remove("followTheme"); draft["transparency"] = alpha.Value; } QueuePreview(); };
        Row(global, follow, alpha); Add(global);
        Add(NativeUi.Label(T("Part styles · 19 public regions", "部件样式 · 19 个公开区域")));
        var filters = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill };
        edited.Text = T("Edited only", "仅显示已配置"); filters.Controls.Add(edited);
        filters.Controls.Add(NativeUi.Label(T("All / Edited · Default · ● Unsaved · ✓ Saved", "全部 / 已配置 · 默认 · ● 待保存 · ✓ 已保存")));
        edited.CheckedChanged += (_, _) => RefreshTiles(); Add(filters);
        foreach (var part in SafeCSSPart.All)
        {
            var button = NativeUi.ActionButton(""); button.AutoSize = false; button.Size = new Size(152, 66); button.Margin = new Padding(0, 0, 8, 8); button.Tag = part.Id;
            button.Click += async (_, _) => { SelectPart(part.Id); await SendAsync("highlight", "part", JsonValue.Create(part.Id)); };
            partTiles.Add(part.Id, button); tiles.Controls.Add(button);
        }
        tiles.SizeChanged += (_, _) => { int gap = (int)Math.Round(8 * DeviceDpi / 96d); int minimum = (int)Math.Round(144 * DeviceDpi / 96d); int columns = Math.Max(2, tiles.ClientSize.Width / (minimum + gap)); foreach (var button in partTiles.Values) { button.Width = Math.Max(minimum, (tiles.ClientSize.Width - columns * gap) / columns); button.Margin = new Padding(0, 0, gap, gap); } };
        Add(tiles);
        var selection = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill };
        state.Items.AddRange([T("Default", "默认"), ":hover", ":focus-visible"]); state.SelectedIndex = 0; selection.Controls.Add(state);
        var highlight = NativeUi.ActionButton(T("Highlight", "高亮定位")); selection.Controls.Add(highlight);
        highlight.Click += async (_, _) => await SendAsync("highlight", "part", JsonValue.Create(selectedPart));
        state.SelectedIndexChanged += (_, _) => RefreshInspector(); Add(selection);
        inspector.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 40)); inspector.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 40)); inspector.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 20));
        AddPartColor("background-color", T("Background", "背景色")); AddPartColor("color", T("Text", "文字色")); AddPartColor("border-color", T("Border color", "边框色"));
        AddPartNumber("opacity", T("Opacity (%)", "不透明度（%）"), 65, 100, 100, amount => (amount / 100d).ToString("0.##", CultureInfo.InvariantCulture), value => double.Parse(value, CultureInfo.InvariantCulture) * 100);
        AddPartNumber("backdrop-filter", T("Blur (px)", "模糊（px）"), 0, 30, 0, amount => $"blur({amount}px)", value => double.Parse(value[5..^3], CultureInfo.InvariantCulture));
        AddPartNumber("border-radius", T("Radius (px)", "圆角（px）"), 0, 28, 0);
        AddPartNumber("border-width", T("Border (px)", "边框（px）"), 0, 4, 0);
        AddPartNumber("font-size", T("Font size (px)", "字号（px）"), 12, 20, 14);
        AddPartChoice("font-weight", T("Weight", "字重"), ["400", "500", "600", "700"]);
        AddPartChoice("box-shadow", T("Shadow", "阴影"), ["none", "0 4px 16px rgba(0, 0, 0, 0.18)", "0 12px 32px rgba(0, 0, 0, 0.32)"]);
        Add(inspector);
        var disclosure = new CheckBox { Text = T("Safe CSS source", "Safe CSS 源码"), AutoSize = true };
        source.Visible = false; source.Text = baselineCSS;
        disclosure.CheckedChanged += (_, _) => source.Visible = disclosure.Checked;
        source.TextChanged += (_, _) => { if (updating) return; document = SafeCSSDocument.Parse(source.Text); RefreshTiles(); RefreshInspector(); QueuePreview(); };
        Add(disclosure); Add(source);
        scroll.Controls.Add(content); layout.Controls.Add(scroll, 0, 1);
        var footer = new TableLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, ColumnCount = 2, Padding = new Padding(0, 12, 0, 0) };
        footer.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); footer.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        status.MaximumSize = new Size(460, 0); status.Text = T("Connecting live preview…", "正在连接实时预览…");
        footer.Controls.Add(status, 0, 0);
        var actions = new FlowLayoutPanel { AutoSize = true, WrapContents = false };
        var cancel = NativeUi.ActionButton(T("Cancel", "取消")); save.Text = T("Save", "保存"); actions.Controls.Add(cancel); actions.Controls.Add(save);
        cancel.Click += (_, _) => Finished?.Invoke();
        save.Click += async (_, _) => await SaveAsync(); footer.Controls.Add(actions, 1, 0); layout.Controls.Add(footer, 0, 2);
        Controls.Add(layout); RefreshTiles(); RefreshInspector();
        previewTimer.Tick += async (_, _) => { previewTimer.Stop(); await PreviewAsync(); };
    }
    internal async Task ConnectAsync()
    {
        if (connecting || closing) return;
        if (store.Active()?.Id != theme.Id) { status.Text = T("Offline editing · Apply this theme to preview in Codex.", "离线编辑 · 应用此主题后可在 Codex 中预览。"); return; }
        connecting = true;
        try
        {
            var next = await engine.ConnectAsync(theme, draft, chinese);
            if (closing) { await next.DisposeAsync(); return; }
            connection = next;
            next.Picked += part => { if (closing || IsDisposed || !IsHandleCreated) return; BeginInvoke((Action)(() => { picking = false; pick.Text = T("Pick in Codex", "在 Codex 中点选"); if (part != null) { edited.Checked = false; SelectPart(part); } })); };
            next.Disconnected += () => { if (closing || IsDisposed || !IsHandleCreated) return; BeginInvoke((Action)(() => { pick.Enabled = false; status.Text = T("Live preview disconnected. Your draft is kept; save or cancel before reopening.", "实时预览已断开。草稿已保留，可保存或取消后重新打开。"); })); };
            pick.Enabled = true; status.Text = T("Live preview · changes stay in memory until Save.", "实时预览 · 点击保存前，修改仅保留在内存中。");
        }
        catch { status.Text = T("Live preview unavailable. You can still edit and save this theme.", "实时预览不可用，仍可离线编辑并保存主题。"); }
        finally { connecting = false; }
    }
    private TableLayoutPanel Group(string title)
    {
        var table = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, ColumnCount = 2, Margin = new Padding(0, 0, 0, 18) };
        table.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 42)); table.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 58));
        var label = NativeUi.Label(title); table.Controls.Add(label, 0, 0); table.SetColumnSpan(label, 2); table.RowCount = 1;
        return table;
    }
    private static void Row(TableLayoutPanel table, Control first, Control second, Control? third = null)
    {
        int row = table.RowCount++; table.RowStyles.Add(new RowStyle(SizeType.AutoSize)); table.Controls.Add(first, 0, row); table.Controls.Add(second, 1, row); if (third != null) table.Controls.Add(third, 2, row);
    }
    private void DetachPreset() { draft.Remove("appearancePreset"); draft.Remove("appearancePresetEditable"); }
    private void SetAppearance(string key, JsonNode? value)
    {
        var settings = draft["appearanceOverrides"] as JsonObject ?? new JsonObject();
        if (value == null) settings.Remove(key); else settings[key] = value;
        if (settings.Count == 0) draft.Remove("appearanceOverrides"); else if (settings.Parent == null) draft["appearanceOverrides"] = settings;
        draft.Remove("appearancePreset"); draft.Remove("appearancePresetEditable"); QueuePreview();
    }
    private void AddAppearanceSlider(TableLayoutPanel table, string key, string title, int minimum, int maximum, int fallback)
    {
        var custom = new CheckBox { Text = title, AutoSize = true, Checked = draft["appearanceOverrides"]?[key] != null, Margin = new Padding(0, 8, 0, 8) };
        var slider = new TrackBar { Minimum = minimum, Maximum = maximum, Value = (int)(draft["appearanceOverrides"]?[key]?.GetValue<double>() ?? fallback), TickStyle = TickStyle.None, Width = 240, AccessibleName = title, Enabled = custom.Checked };
        slider.ValueChanged += (_, _) => { if (!updating) SetAppearance(key, JsonValue.Create(slider.Value)); };
        custom.CheckedChanged += (_, _) => { slider.Enabled = custom.Checked; SetAppearance(key, custom.Checked ? JsonValue.Create(slider.Value) : null); };
        Row(table, custom, slider);
    }
    private void AddGlobalColor(TableLayoutPanel table, string key, string title)
    {
        var button = NativeUi.ActionButton(draft["appearanceOverrides"]?[key]?.GetValue<string>() ?? T("Theme default", "跟随主题"));
        var group = new FlowLayoutPanel { AutoSize = true };
        group.Controls.Add(button); var reset = NativeUi.ActionButton(T("Reset", "重置")); group.Controls.Add(reset);
        button.Click += (_, _) => { using var dialog = new ColorDialog { FullOpen = true }; if (dialog.ShowDialog(this) != DialogResult.OK) return; var color = $"#{dialog.Color.R:X2}{dialog.Color.G:X2}{dialog.Color.B:X2}"; button.Text = color; SetAppearance(key, JsonValue.Create(color)); };
        reset.Click += (_, _) => { button.Text = T("Theme default", "跟随主题"); SetAppearance(key, null); }; Row(table, NativeUi.Label(title), group);
    }
    private void AddPartColor(string property, string title)
    {
        var button = NativeUi.ActionButton(""); var reset = NativeUi.ActionButton(T("Reset", "重置"));
        button.Click += (_, _) => { using var dialog = new ColorDialog { FullOpen = true }; if (dialog.ShowDialog(this) == DialogResult.OK) SetProperty(property, $"#{dialog.Color.R:X2}{dialog.Color.G:X2}{dialog.Color.B:X2}"); };
        reset.Click += (_, _) => SetProperty(property, null);
        refresh.Add(() => { button.Text = document?.Value(selectedPart, State, property) ?? T("Theme default", "跟随主题"); button.Enabled = document != null; reset.Enabled = document?.Value(selectedPart, State, property) != null; });
        Row(inspector, NativeUi.Label(title), button, reset);
    }
    private void AddPartNumber(string property, string title, int min, int max, int fallback, Func<int, string>? format = null, Func<string, double>? parse = null)
    {
        var custom = new CheckBox { Text = title, AutoSize = true };
        var number = new NumericUpDown { Minimum = min, Maximum = max, Width = 90, AccessibleName = title };
        refresh.Add(() =>
        {
            var value = document?.Value(selectedPart, State, property); double amount = fallback;
            bool parsed = false;
            if (value != null) { try { amount = parse != null ? parse(value) : double.Parse(value.EndsWith("px", StringComparison.Ordinal) ? value[..^2] : value, CultureInfo.InvariantCulture); parsed = double.IsFinite(amount) && amount >= min && amount <= max; } catch (Exception ex) when (ex is FormatException or OverflowException or ArgumentOutOfRangeException) { } }
            number.Value = (decimal)(parsed ? amount : fallback); custom.Checked = parsed;
            custom.Enabled = document != null; number.Enabled = parsed && document != null;
        });
        string Format() => format?.Invoke((int)number.Value) ?? $"{number.Value.ToString(CultureInfo.InvariantCulture)}px";
        custom.CheckedChanged += (_, _) => { if (updating) return; SetProperty(property, custom.Checked ? Format() : null); };
        number.ValueChanged += (_, _) => { if (!updating && custom.Checked) SetProperty(property, Format()); };
        Row(inspector, custom, number);
    }
    private void AddPartChoice(string property, string title, string[] values)
    {
        var picker = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 230 };
        picker.Items.Add(T("Theme default", "跟随主题")); picker.Items.AddRange(values.Cast<object>().ToArray());
        refresh.Add(() => { var index = Array.IndexOf(values, document?.Value(selectedPart, State, property)); picker.SelectedIndex = index + 1; picker.Enabled = document != null; });
        picker.SelectedIndexChanged += (_, _) => { if (!updating) SetProperty(property, picker.SelectedIndex <= 0 ? null : values[picker.SelectedIndex - 1]); };
        Row(inspector, NativeUi.Label(title), picker);
    }
    private void SetProperty(string property, string? value)
    {
        if (document == null) return;
        document.Set(selectedPart, State, property, value);
        if (property == "border-width" && value != null) document.Set(selectedPart, State, "border-style", value == "0px" ? "none" : "solid");
        updating = true; source.Text = document.Serialize(); updating = false;
        RefreshTiles(); RefreshInspector(); QueuePreview();
    }
    internal void RefreshPalette() { RefreshTiles(); RefreshInspector(); }
    private void SelectPart(string id) { selectedPart = id; RefreshTiles(); RefreshInspector(); }
    private void RefreshInspector()
    {
        updating = true; try { foreach (var action in refresh) action(); } finally { updating = false; }
        inspector.Enabled = document != null;
    }
    private void RefreshTiles()
    {
        int changed = 0; var palette = ClientPalette.Current;
        foreach (var (id, tile) in partTiles)
        {
            var part = SafeCSSPart.All.First(item => item.Id == id);
            bool dirty = document?.PartSignature(id) != savedDocument?.PartSignature(id);
            bool configured = document?.IsCustomized(id) == true;
            if (dirty) changed++;
            tile.Text = part.Title(chinese) + "\n" + (dirty ? T("● Unsaved", "● 待保存") : configured ? T("✓ Saved", "✓ 已保存") : T("Default", "默认"));
            tile.ForeColor = dirty ? Color.FromArgb(177, 116, 24) : configured ? Color.FromArgb(33, 151, 98) : palette.Muted;
            tile.BackColor = id == selectedPart ? palette.Selected : palette.Card;
            tile.Visible = !edited.Checked || configured || dirty;
            tile.AccessibleName = tile.Text;
        }
        save.Text = T("Save", "保存") + (changed > 0 ? $" · {changed}" : "");
    }
    private void QueuePreview() { previewGeneration++; if (closing) return; previewTimer.Stop(); previewTimer.Start(); }
    private async Task SendAsync(string kind, string key, JsonNode? value)
    {
        if (connection == null || closing) return;
        try { await connection.SendAsync(kind, key, value); }
        catch { if (!closing) status.Text = T("Live preview unavailable; your draft is kept.", "实时预览不可用，草稿已保留。"); }
    }
    private async Task PreviewAsync()
    {
        if (closing || saving) return;
        int generation = previewGeneration;
        var css = source.Text;
        var entry = (JsonObject)draft.DeepClone();
        try
        {
            await engine.ValidateCSSAsync(string.IsNullOrWhiteSpace(css) ? SafeCSSDocument.FallbackCSS : css);
            if (closing || generation != previewGeneration || saving) return;
            var live = connection;
            if (live != null)
            {
                await live.SendAsync("preview", "entry", entry);
                if (generation != previewGeneration || saving || closing) return;
                await live.SendAsync("preview-css", "css", JsonValue.Create(css));
                status.Text = T("Preview updated in Codex · not saved", "Codex 预览已更新 · 尚未保存");
            }
            else status.Text = T("Valid Safe CSS · offline draft", "Safe CSS 校验通过 · 离线草稿");
        }
        catch (CSSValidationException ex) { status.Text = ex.Message; }
        catch { if (!closing) status.Text = T("Preview could not be updated. Your draft is kept.", "无法更新预览，草稿已保留。"); }
    }
    internal async Task<bool> SaveAsync()
    {
        if (saving || closing || connecting) return false;
        saving = true; Enabled = false; previewTimer.Stop(); previewGeneration++;
        try
        {
            var css = string.IsNullOrWhiteSpace(source.Text) ? SafeCSSDocument.FallbackCSS : source.Text;
            await engine.ValidateCSSAsync(css);
            using (var lease = new OperationLease())
            {
                engine.ValidateSaved(theme); cssStore.CheckConflict();
                var current = store.ReadAppearanceState(theme.Id);
                if (!JsonNode.DeepEquals(current.Entry, baseline) || !JsonNode.DeepEquals(current.Library, profiles)) throw new StoreException("preferencesChanged");
                var active = store.Active();
                var activeCSS = active != null && active.Id == theme.Id ? activeCSSStore ?? new ThemeSafeCSSStore(active, _ => { }) : null;
                activeCSS?.CheckConflict();
                var oldCSS = cssStore.InitialCSS; var oldActive = activeCSS?.InitialCSS;
                var nextProfiles = (JsonObject?)profiles?.DeepClone();
                bool changedAppearance = !JsonNode.DeepEquals(draft, baselineDraft);
                var desired = changedAppearance ? draft : baseline;
                if (changedAppearance) nextProfiles?.Remove("selected");
                try
                {
                    cssStore.Save(css); activeCSS?.Save(css);
                    store.SaveAppearanceState(theme.Id, baseline, profiles, desired, nextProfiles, requireActive: false);
                }
                catch
                {
                    if (cssStore.InitialCSS != oldCSS) cssStore.Save(oldCSS);
                    if (oldActive != null && activeCSS?.InitialCSS != oldActive) activeCSS?.Save(oldActive);
                    throw;
                }
                activeCSSStore = activeCSS;
                profiles = nextProfiles; baseline = (JsonObject)desired.DeepClone(); baselineDraft = (JsonObject)draft.DeepClone(); baselineCSS = css;
                updating = true; source.Text = css; updating = false;
                document = SafeCSSDocument.Parse(css); savedDocument = SafeCSSDocument.Parse(css);
            }
            // Release the preview lease so the watcher can apply the newly saved
            // revision. The next editor connection verifies that saved revision.
            await ClosePreviewAsync(); closing = false;
            RefreshTiles(); status.Text = T("Saved. Reconnecting to the saved theme…", "已保存，正在重新连接已保存主题…");
            await ConnectAsync(); return true;
        }
        catch (CSSValidationException ex) { status.Text = ex.Message; return false; }
        catch (StoreException ex) when (ex.Message is "cssChanged" or "preferencesChanged" or "themeChanged")
        { status.Text = T("This theme changed elsewhere. Your draft is kept. Cancel and reopen to load the latest files.", "主题已在其他位置更改。草稿已保留，请取消后重新打开以加载最新文件。"); return false; }
        catch { status.Text = T("Could not save. Your draft is kept; check the theme files and retry.", "保存失败，草稿已保留。请检查主题文件后重试。"); return false; }
        finally { saving = false; if (!IsDisposed) Enabled = true; }
    }
    internal async Task ClosePreviewAsync()
    {
        closing = true; previewGeneration++; previewTimer.Stop(); pick.Enabled = false;
        var previous = connection; connection = null;
        if (previous != null) await previous.DisposeAsync();
    }
    protected override void Dispose(bool disposing) { if (disposing) { closing = true; previewTimer.Dispose(); } base.Dispose(disposing); }
}
