using System.Text.Json.Nodes;

namespace DreamSkin.ThemeManager;

internal sealed class AppearanceDialog : Form
{
    private readonly bool chinese;
    private readonly AppearanceProfileSession session;
    private readonly Action<JsonObject> preview;
    private readonly Action<JsonObject, JsonObject?> saveAppearance;
    private readonly Action discardPreview;
    private readonly Func<Exception, string> errorText;
    private readonly System.Windows.Forms.Timer previewTimer = new() { Interval = 180 };
    private readonly ToolTip help = new();
    private readonly Label status = new() { AutoSize = true, ForeColor = SystemColors.ControlText };
    private readonly TabControl tabs = new() { Dock = DockStyle.Fill };
    private readonly List<Action> refreshControls = [];
    private JsonObject draft => session.Draft;
    private bool refreshing;
    private CheckBox enabled = null!;
    private CheckBox followTheme = null!;
    private sealed record PresetChoice(string? Id, string? Profile, string Label);

    // The draft belongs to this editor. Preview and rollback callbacks perform guarded store writes.
    public AppearanceDialog(SavedTheme theme, JsonObject original, JsonObject? library, JsonObject catalog, bool chinese,
        Action<JsonObject> preview, Action<JsonObject, JsonObject?> saveAppearance, Action discardPreview,
        Func<Exception, string> errorText)
    {
        this.chinese = chinese;
        this.preview = preview;
        this.saveAppearance = saveAppearance;
        this.discardPreview = discardPreview;
        this.errorText = errorText;
        session = new AppearanceProfileSession(original, library, catalog,
            id => Copy($"{PresetTitle(id)} Profile", $"{PresetTitle(id)}方案"));

        Text = Copy($"Appearance · {theme.Name}", $"外观 · {theme.Name}");
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(660, 580);
        MinimumSize = new Size(520, 470);
        MinimizeBox = MaximizeBox = ShowInTaskbar = false;
        StartPosition = FormStartPosition.CenterParent;

        AddPresets(AddGroup(Copy("Profiles", "外观方案")));
        var wallpaper = AddGroup(Copy("Wallpaper", "壁纸"));
        AddColor(wallpaper, "overlayColor", Copy("Overlay color", "壁纸遮罩颜色"), "#17191F");
        AddAppearanceNumber(wallpaper, "overlayOpacity", Copy("Overlay opacity (%)", "壁纸遮罩浓度（%）"), 100, 35);

        var colors = AddGroup(Copy("Colors", "颜色"));
        AddShell(colors);
        AddColor(colors, "textColor", Copy("Main text and icons", "主要文字和图标"), "#F3F4F6");
        AddColor(colors, "mutedColor", Copy("Status and timestamp text", "状态和时间文字"), "#CFD3DA");
        AddColor(colors, "caretColor", Copy("Input caret color", "输入光标颜色"), "#F3F4F6");
        AddColor(colors, "accentColor", Copy("Accent color", "强调色"), "#67DCE7");

        var glass = AddGroup(Copy("Glass & Transparency", "玻璃与透明度"));
        AddColor(glass, "composerColor", Copy("Input box background", "输入框底色"), "#20232C");
        AddAppearanceNumber(glass, "composerBlur", Copy("Input box blur (px)", "输入框模糊（px）"), 60, 0);
        AddColor(glass, "menuColor", Copy("Menu background", "菜单底色"), "#20232C");
        AddAppearanceNumber(glass, "menuBlur", Copy("Menu blur (px)", "菜单模糊（px）"), 60, 0);
        AddAppearanceNumber(glass, "menuTransparency", Copy("Menu transparency (%)", "菜单透明度（%）"), 100, 37);
        AddAppearanceNumber(glass, "borderOpacity", Copy("Border opacity (%)", "边框不透明度（%）"), 100, 14);
        AddTransparencyModes(glass);
        AddSurface(glass, null, Copy("Other backgrounds (%)", "其他背景（%）"), theme.AuthoredTransparency);
        AddSurface(glass, "sidebar", Copy("Left sidebar (%)", "左侧栏（%）"), theme.AuthoredSurfaces["sidebar"]);
        AddSurface(glass, "message", Copy("Conversation (%)", "会话信息卡片（%）"), theme.AuthoredSurfaces["message"]);
        AddSurface(glass, "messageFocused", Copy("Conversation · selected (%)", "会话信息卡片 · 选中（%）"), theme.AuthoredSurfaces["messageFocused"]);
        AddSurface(glass, "composer", Copy("Input box (%)", "输入框（%）"), theme.AuthoredSurfaces["composer"]);
        AddSurface(glass, "composerFocused", Copy("Input box · selected (%)", "输入框 · 选中（%）"), theme.AuthoredSurfaces["composerFocused"]);

        var save = new Button { Text = Copy("Save", "保存"), AutoSize = true };
        var cancel = new Button { Text = Copy("Cancel", "取消"), AutoSize = true, DialogResult = DialogResult.Cancel };
        var actions = new FlowLayoutPanel
        {
            AutoSize = true, Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft,
            WrapContents = false, Margin = new Padding(0, 6, 0, 0),
        };
        actions.Controls.Add(cancel);
        actions.Controls.Add(save);
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 3, Padding = new Padding(12) };
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.Controls.Add(tabs, 0, 0);
        layout.Controls.Add(status, 0, 1);
        layout.Controls.Add(actions, 0, 2);
        layout.Resize += (_, _) => status.MaximumSize = new Size(Math.Max(200, layout.ClientSize.Width - 30), 0);
        Controls.Add(layout);
        AcceptButton = save;
        CancelButton = cancel;

        previewTimer.Tick += (_, _) => PreviewNow();
        save.Click += (_, _) => Save();
        FormClosing += (_, args) =>
        {
            previewTimer.Stop();
            if (DialogResult == DialogResult.OK) return;
            try { discardPreview(); }
            catch (Exception ex)
            {
                status.Text = errorText(ex);
                args.Cancel = true;
            }
        };
        RefreshDraft();
    }

    private string Copy(string en, string zh) => chinese ? zh : en;

    // Fit each group in a scrollable native tab while preserving keyboard navigation.
    private TableLayoutPanel AddGroup(string label)
    {
        var page = new TabPage(label) { AutoScroll = true, UseVisualStyleBackColor = true };
        var table = new TableLayoutPanel
        {
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Dock = DockStyle.Top,
            ColumnCount = 3, Padding = new Padding(8),
        };
        for (var column = 0; column < 3; column++)
            table.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        page.Controls.Add(table);
        tabs.TabPages.Add(page);
        return table;
    }

    // Insert an auto-sized row and return its first control for spanning columns.
    private static Control AddRow(TableLayoutPanel table, params Control[] controls)
    {
        var row = table.RowCount++;
        table.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        for (var column = 0; column < controls.Length; column++)
            table.Controls.Add(controls[column], column, row);
        return controls[0];
    }

    // Mark built-in templates and saved profiles distinctly in the native picker.
    private void AddPresets(TableLayoutPanel table)
    {
        var choices = new List<PresetChoice> { new(null, null, Copy("Unnamed settings", "未命名设置")) };
        foreach (var id in new[] { "author", "hacker-green", "heavy-frost", "night-glaze",
            "readability-first", "true-color", "purple-mood" })
            choices.Add(new(id, null, Copy($"Built-in · {PresetTitle(id)}", $"内置 · {PresetTitle(id)}")));
        foreach (var name in session.ProfileNames.OrderBy(name => name, StringComparer.CurrentCultureIgnoreCase))
            choices.Add(new(null, name, Copy($"Custom · {name}", $"自定义 · {name}")));
        var label = Copy("Appearance profile", "外观方案");
        var presets = new ComboBox
        {
            DropDownStyle = ComboBoxStyle.DropDownList, DisplayMember = nameof(PresetChoice.Label),
            Width = 265, DropDownWidth = 390, AccessibleName = label,
        };
        presets.Items.AddRange(choices.ToArray());
        AddRow(table, new Label { Text = label, AutoSize = true, Anchor = AnchorStyles.Left }, presets);
        table.SetColumnSpan(presets, 2);
        refreshControls.Add(() => presets.SelectedItem =
            choices.First(choice => choice.Id == session.SelectedPreset && choice.Profile == session.SelectedProfile));
        presets.SelectionChangeCommitted += (_, _) =>
        {
            if (refreshing || presets.SelectedItem is not PresetChoice selected) return;
            if (selected.Profile != null) session.SelectProfile(selected.Profile);
            else if (selected.Id != null) session.SelectPreset(selected.Id);
            else session.Detach();
            RefreshDraft();
            PreviewNow();
        };

        var original = new Button { AutoSize = true, Text = Copy("Original (transparency only)", "恢复原版（仅透明度）") };
        var hint = Copy("Restore the theme’s appearance and keep your current transparency settings.",
                        "恢复主题原本的外观，保留当前透明度设置。");
        var question = new Button { Text = "?", AutoSize = true, AccessibleName = Copy("About Original", "关于恢复原版"),
            AccessibleDescription = hint };
        help.SetToolTip(question, hint);
        question.Click += (_, _) => help.Show(hint, question, 4000);
        original.Click += (_, _) =>
        {
            var menuTransparency = ReadAppearance("menuTransparency")?.DeepClone();
            draft.Remove("appearanceOverrides");
            SetAppearance("menuTransparency", menuTransparency);
            session.Detach();
            RefreshDraft();
            PreviewNow();
        };
        var reset = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0, 10, 0, 0) };
        reset.Controls.Add(original);
        reset.Controls.Add(question);
        table.SetColumnSpan(AddRow(table, reset), 3);
        var note = new Label
        {
            Text = Copy("Changes preview in Codex. Save an edited built-in as a custom profile. Save changes to an existing profile in place.",
                        "改动实时预览。修改内置预设后，可另存为自定义方案。修改已有自定义方案时直接保存。"),
            AutoSize = true, MaximumSize = new Size(480, 0),
        };
        table.SetColumnSpan(AddRow(table, note), 3);
    }

    // Use the picker title as the base for localized Save As suggestions.
    private string PresetTitle(string id) => id switch
    {
        "author" => Copy("Author’s preset", "作者自用"),
        "hacker-green" => Copy("Hacker Green", "黑客绿"),
        "heavy-frost" => Copy("Heavy frost", "重磨砂"),
        "night-glaze" => Copy("Night glaze", "暗夜釉色"),
        "readability-first" => Copy("Readability first", "可读优先"),
        "true-color" => Copy("True color", "原色直出"),
        "purple-mood" => Copy("Purple Mood", "紫色心情"),
        _ => id,
    };

    // Save a named snapshot and the active settings together. Canceling the name keeps editing.
    private void Save()
    {
        previewTimer.Stop();
        string? name = null;
        if (session.NeedsProfileName)
        {
            if (session.ProfileLimitReached)
            {
                status.Text = Copy("This theme already has 32 custom profiles.", "此主题已保存 32 个自定义方案。");
                return;
            }
            if (!PreviewNow()) return;
            name = PromptProfileName();
            if (name == null) return;
        }
        try
        {
            var (entry, library) = session.PrepareSave(name);
            saveAppearance(entry, library);
            DialogResult = DialogResult.OK;
        }
        catch (Exception ex) { status.Text = errorText(ex); }
    }

    // Ask for a unique name without closing the appearance editor or discarding its preview.
    private string? PromptProfileName()
    {
        using var prompt = new Form
        {
            Text = Copy("Save custom profile", "保存自定义方案"),
            AutoScaleMode = AutoScaleMode.Dpi, FormBorderStyle = FormBorderStyle.FixedDialog,
            StartPosition = FormStartPosition.CenterParent, MinimizeBox = false, MaximizeBox = false,
            ShowInTaskbar = false, ClientSize = new Size(380, 145),
        };
        var label = Copy("Profile name", "方案名称");
        var name = new TextBox { Text = session.SuggestName(), MaxLength = AppearanceProfileSession.MaxNameLength,
            AccessibleName = label, Dock = DockStyle.Top };
        var feedback = new Label { AutoSize = true, ForeColor = SystemColors.ControlText };
        var save = new Button { Text = Copy("Save", "保存"), AutoSize = true };
        var cancel = new Button { Text = Copy("Cancel", "取消"), AutoSize = true, DialogResult = DialogResult.Cancel };
        var actions = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill,
            FlowDirection = FlowDirection.RightToLeft, WrapContents = false };
        actions.Controls.Add(cancel);
        actions.Controls.Add(save);
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 4, Padding = new Padding(12) };
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.Controls.Add(new Label { Text = label, AutoSize = true }, 0, 0);
        layout.Controls.Add(name, 0, 1);
        layout.Controls.Add(feedback, 0, 2);
        layout.Controls.Add(actions, 0, 3);
        prompt.Controls.Add(layout);
        prompt.AcceptButton = save;
        prompt.CancelButton = cancel;
        prompt.Shown += (_, _) => { name.Focus(); name.SelectAll(); };
        save.Click += (_, _) =>
        {
            var value = name.Text.Trim();
            if (!AppearanceProfileSession.IsValidName(value))
                feedback.Text = Copy("Enter a valid profile name.", "请输入有效的方案名称。");
            else if (session.NameExists(value))
                feedback.Text = Copy("A custom profile already uses this name.", "已有自定义方案使用此名称。");
            else prompt.DialogResult = DialogResult.OK;
        };
        return prompt.ShowDialog(this) == DialogResult.OK ? name.Text.Trim() : null;
    }

    // Allow an explicit appearance or let the installed theme select it.
    private void AddShell(TableLayoutPanel table)
    {
        var labels = new[] { Copy("Theme default", "跟随主题"), Copy("Auto", "跟随 Codex"), Copy("Light", "浅色"), Copy("Dark", "深色") };
        var values = new[] { null, "auto", "light", "dark" };
        var label = Copy("Interface appearance", "界面明暗");
        var choices = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 170, AccessibleName = label };
        choices.Items.AddRange(labels);
        AddRow(table, new Label { Text = label, AutoSize = true, Anchor = AnchorStyles.Left }, choices);
        refreshControls.Add(() => choices.SelectedIndex = Array.IndexOf(values, ReadAppearance("shell")?.GetValue<string>()));
        choices.SelectedIndexChanged += (_, _) =>
        {
            if (refreshing || choices.SelectedIndex < 0) return;
            SetAppearance("shell", JsonValue.Create(values[choices.SelectedIndex]));
            QueuePreview();
        };
    }

    // Apply a native RGB color choice; resetting clears only this field.
    private void AddColor(TableLayoutPanel table, string key, string label, string suggested)
    {
        var picker = new Button { AutoSize = true, AccessibleName = label };
        var reset = new Button { AutoSize = true, Text = Copy("Reset", "恢复默认"),
            AccessibleName = Copy($"Reset {label}", $"恢复默认 · {label}") };
        refreshControls.Add(() =>
        {
            var color = ReadAppearance(key)?.GetValue<string>();
            picker.Text = color ?? Copy("Choose color…", "选颜色…");
            reset.Enabled = color != null;
        });
        picker.Click += (_, _) =>
        {
            var prior = ReadAppearance(key)?.GetValue<string>() ?? suggested;
            using var dialog = new ColorDialog { FullOpen = true, Color = ColorTranslator.FromHtml(prior) };
            if (dialog.ShowDialog(this) != DialogResult.OK) return;
            var hex = $"#{dialog.Color.R:X2}{dialog.Color.G:X2}{dialog.Color.B:X2}";
            var saved = ReadAppearance(key)?.GetValue<string>();
            SetAppearance(key, string.Equals(hex, saved, StringComparison.OrdinalIgnoreCase) ? saved : hex);
            RefreshDraft();
            PreviewNow();
        };
        reset.Click += (_, _) => { SetAppearance(key, null); RefreshDraft(); PreviewNow(); };
        AddRow(table, new Label { Text = label, AutoSize = true, Anchor = AnchorStyles.Left }, picker, reset);
    }

    // Allow 0 explicitly; an unchecked control restores the theme default for this field.
    private void AddAppearanceNumber(TableLayoutPanel table, string key, string label, int maximum, int suggested) =>
        AddNumber(table, label, maximum, suggested, () => ReadAppearance(key),
            value => SetAppearance(key, value.HasValue ? JsonValue.Create(value.Value) : null));

    // Edit saved area transparency without changing the ongoing preset or other areas.
    private void AddSurface(TableLayoutPanel table, string? key, string label, int authored) =>
        AddNumber(table, label, 100, authored,
            () => key == null ? draft["transparency"] : draft["surfaceTransparency"]?[key],
            value =>
            {
                if (key == null)
                {
                    if (value == null) draft.Remove("transparency");
                    else draft["transparency"] = value.Value;
                }
                else UpdateObject("surfaceTransparency", key, value.HasValue ? JsonValue.Create(value.Value) : null);
                draft.Remove("transparencyEnabled");
                draft.Remove("followTheme");
                RefreshTransparencyModes();
            }, slider: true);

    // Sync direct entry and slider without producing extra writes when loading values.
    private void AddNumber(TableLayoutPanel table, string label, int maximum, int suggested,
        Func<JsonNode?> read, Action<double?> write, bool slider = false)
    {
        var custom = new CheckBox
        {
            Text = Copy("Custom", "自定义"), AutoSize = true, Anchor = AnchorStyles.Left,
            AccessibleName = Copy($"Customize {label}", $"自定义 · {label}"),
        };
        var number = new NumericUpDown { Maximum = maximum, AccessibleName = label, Width = 68 };
        var inputs = new FlowLayoutPanel { AutoSize = true, WrapContents = false };
        inputs.Controls.Add(number);
        var bar = slider ? new TrackBar
        {
            Minimum = 0, Maximum = maximum, TickFrequency = 10, LargeChange = 10,
            Width = 132, AutoSize = false, Height = 30, AccessibleName = label,
        } : null;
        if (bar != null) inputs.Controls.Add(bar);

        refreshControls.Add(() =>
        {
            var current = read()?.GetValue<double>();
            custom.Checked = current.HasValue;
            number.Value = (decimal)(current ?? suggested);
            number.Enabled = custom.Checked;
            if (bar != null)
            {
                bar.Value = (int)Math.Round(number.Value);
                bar.Enabled = custom.Checked;
            }
        });
        custom.CheckedChanged += (_, _) =>
        {
            if (refreshing) return;
            number.Enabled = custom.Checked;
            if (bar != null) bar.Enabled = custom.Checked;
            write(custom.Checked ? (double)number.Value : null);
            QueuePreview();
        };
        number.ValueChanged += (_, _) =>
        {
            if (refreshing || !custom.Checked) return;
            if (bar != null && bar.Value != (int)Math.Round(number.Value)) bar.Value = (int)Math.Round(number.Value);
            write((double)number.Value);
            QueuePreview();
        };
        if (bar != null) bar.ValueChanged += (_, _) =>
        {
            if (!refreshing && (int)Math.Round(number.Value) != bar.Value) number.Value = bar.Value;
        };
        AddRow(table, new Label { Text = label, AutoSize = true, Anchor = AnchorStyles.Left }, inputs, custom);
    }

    // Keep the previous transparency mode switches available in the editor.
    private void AddTransparencyModes(TableLayoutPanel table)
    {
        enabled = new CheckBox { AutoSize = true, Text = Copy("Enable area transparency", "启用区域透明度") };
        followTheme = new CheckBox { AutoSize = true, Text = Copy("Follow theme for all areas", "全部跟随主题") };
        table.SetColumnSpan(AddRow(table, enabled), 3);
        table.SetColumnSpan(AddRow(table, followTheme), 3);
        enabled.CheckedChanged += (_, _) =>
        {
            if (refreshing) return;
            if (enabled.Checked) draft.Remove("transparencyEnabled");
            else draft["transparencyEnabled"] = false;
            QueuePreview();
        };
        followTheme.CheckedChanged += (_, _) =>
        {
            if (refreshing) return;
            if (followTheme.Checked) draft["followTheme"] = true;
            else draft.Remove("followTheme");
            QueuePreview();
        };
        refreshControls.Add(RefreshTransparencyModes);
    }

    private void RefreshTransparencyModes()
    {
        var wasRefreshing = refreshing;
        refreshing = true;
        enabled.Checked = draft["transparencyEnabled"]?.GetValue<bool>() ?? true;
        followTheme.Checked = draft["followTheme"]?.GetValue<bool>() ?? false;
        refreshing = wasRefreshing;
    }

    private JsonNode? ReadAppearance(string key) => draft["appearanceOverrides"]?[key];
    private void SetAppearance(string key, JsonNode? value) => UpdateObject("appearanceOverrides", key, value);

    // Omit an empty group so its fields follow the installed theme.
    private void UpdateObject(string name, string key, JsonNode? value)
    {
        var fields = draft[name] as JsonObject ?? new JsonObject();
        if (value == null) fields.Remove(key);
        else fields[key] = value;
        if (fields.Count == 0) draft.Remove(name);
        else if (fields.Parent == null) draft[name] = fields;
    }

    private void RefreshDraft()
    {
        refreshing = true;
        try { foreach (var refresh in refreshControls) refresh(); }
        finally { refreshing = false; }
    }

    // Coalesce rapid numeric adjustments into a single atomic preview.
    private void QueuePreview()
    {
        previewTimer.Stop();
        previewTimer.Start();
    }

    // Flush the latest draft; leave it visible for retry if the store is busy.
    private bool PreviewNow()
    {
        previewTimer.Stop();
        try
        {
            preview(draft);
            status.Text = "";
            return true;
        }
        catch (Exception ex)
        {
            status.Text = errorText(ex);
            return false;
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            previewTimer.Dispose();
            help.Dispose();
        }
        base.Dispose(disposing);
    }
}
