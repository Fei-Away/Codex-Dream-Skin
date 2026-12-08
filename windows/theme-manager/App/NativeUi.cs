namespace DreamSkin.ThemeManager;

internal static class NativeUi
{
    internal static Button ActionButton(string text) => new()
    {
        Text = text, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
        MinimumSize = new Size(88, 32), Padding = new Padding(10, 3, 10, 3),
        Margin = new Padding(0), UseVisualStyleBackColor = true,
    };

    internal static Label Label(string text) => new()
    {
        Text = text, AutoSize = true, UseMnemonic = false,
        ForeColor = SystemColors.ControlText, Margin = new Padding(0, 0, 0, 8),
    };

    internal static FlowLayoutPanel DialogActions(Button save, Button cancel)
    {
        save.TabIndex = 0;
        cancel.TabIndex = 1;
        cancel.Margin = new Padding(8, 0, 0, 0);
        var actions = new FlowLayoutPanel
        {
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Dock = DockStyle.Fill,
            FlowDirection = FlowDirection.RightToLeft, WrapContents = false, Margin = new Padding(0, 12, 0, 0),
        };
        actions.Controls.Add(cancel);
        actions.Controls.Add(save);
        return actions;
    }

    internal static void WrapInCell(TableLayoutPanel table, Label label)
    {
        label.MaximumSize = new Size(360, 0);
        var updating = false;
        table.Layout += (_, _) =>
        {
            if (updating) return;
            var column = table.GetColumn(label);
            if (column < 0) return;
            var width = table.GetColumnWidths().Skip(column).Take(table.GetColumnSpan(label)).Sum();
            if (width <= label.Margin.Horizontal) return;
            var maximum = new Size(Math.Max(1, width - label.Margin.Horizontal), 0);
            if (label.MaximumSize == maximum) return;
            updating = true;
            try { label.MaximumSize = maximum; }
            finally { updating = false; }
        };
    }

    internal static void FitOnLoad(Form form)
    {
        form.Load += (_, _) =>
        {
            var area = Screen.FromControl(form).WorkingArea;
            form.MinimumSize = new Size(Math.Min(form.MinimumSize.Width, area.Width), Math.Min(form.MinimumSize.Height, area.Height));
            form.Size = new Size(Math.Min(form.Width, area.Width), Math.Min(form.Height, area.Height));
            form.Location = new Point(Math.Clamp(form.Left, area.Left, area.Right - form.Width),
                                      Math.Clamp(form.Top, area.Top, area.Bottom - form.Height));
        };
    }
}
