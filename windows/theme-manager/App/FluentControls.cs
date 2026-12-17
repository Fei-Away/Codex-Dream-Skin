using System.Drawing.Drawing2D;
using Microsoft.Win32;

namespace DreamSkin.ThemeManager;

internal sealed record ClientPalette(Color Canvas, Color Sidebar, Color Card, Color Text, Color Muted, Color Border, Color Accent, Color Selected)
{
    internal static ClientPalette Current { get; private set; } = Light;
    internal static ClientPalette Light => new(Color.FromArgb(248, 249, 252), Color.FromArgb(240, 242, 247), Color.White,
        Color.FromArgb(28, 31, 39), Color.FromArgb(105, 112, 126), Color.FromArgb(224, 228, 235), Color.FromArgb(0, 102, 223), Color.FromArgb(226, 237, 255));
    internal static ClientPalette Dark => new(Color.FromArgb(27, 29, 34), Color.FromArgb(23, 25, 30), Color.FromArgb(36, 39, 46),
        Color.FromArgb(241, 243, 248), Color.FromArgb(159, 167, 182), Color.FromArgb(57, 62, 73), Color.FromArgb(103, 168, 255), Color.FromArgb(42, 62, 91));
    internal static bool SystemDark
    {
        get { using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"); return key?.GetValue("AppsUseLightTheme") is int value && value == 0; }
    }
    internal static void Set(string mode) => Current = mode == "dark" || mode == "system" && SystemDark ? Dark : Light;
    internal static void Apply(Control control) => Apply(control, Current.Canvas);
    private static void Apply(Control control, Color background)
    {
        var palette = Current;
        control.BackColor = control is TextBoxBase or ComboBox or NumericUpDown ? palette.Card : background;
        control.ForeColor = palette.Text;
        if (control is Button button)
        {
            button.FlatStyle = FlatStyle.Flat;
            button.FlatAppearance.BorderSize = 0;
            button.FlatAppearance.MouseOverBackColor = palette.Selected;
            button.BackColor = palette.Card;
            button.Cursor = Cursors.Hand;
        }
        foreach (Control child in control.Controls) Apply(child, control is RoundedPanel ? palette.Card : control.BackColor);
        control.Invalidate();
    }
}

internal static class FluentDrawing
{
    internal static GraphicsPath Rounded(RectangleF bounds, float radius)
    {
        var path = new GraphicsPath(); float diameter = Math.Min(radius * 2, Math.Min(bounds.Width, bounds.Height));
        if (diameter <= 0) { path.AddRectangle(bounds); return path; }
        path.AddArc(bounds.X, bounds.Y, diameter, diameter, 180, 90);
        path.AddArc(bounds.Right - diameter, bounds.Y, diameter, diameter, 270, 90);
        path.AddArc(bounds.Right - diameter, bounds.Bottom - diameter, diameter, diameter, 0, 90);
        path.AddArc(bounds.X, bounds.Bottom - diameter, diameter, diameter, 90, 90); path.CloseFigure(); return path;
    }
    internal static void Card(Graphics graphics, Rectangle bounds, Color fill, Color border, int radius, float line = 1)
    {
        graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using var shape = Rounded(new RectangleF(bounds.X + line / 2, bounds.Y + line / 2, bounds.Width - line, bounds.Height - line), radius);
        using var brush = new SolidBrush(fill); using var pen = new Pen(border, line);
        graphics.FillPath(brush, shape); graphics.DrawPath(pen, shape);
    }
}

internal sealed class RoundedPanel : Panel
{
    internal RoundedPanel() { DoubleBuffered = true; Padding = new Padding(18); }
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        FluentDrawing.Card(e.Graphics, ClientRectangle, ClientPalette.Current.Card, ClientPalette.Current.Border, (int)(12 * DeviceDpi / 96d));
    }
    protected override void OnResize(EventArgs eventargs) { base.OnResize(eventargs); Invalidate(); }
}

internal sealed class LibraryButton : Button
{
    internal bool Primary { get; init; }
    internal LibraryButton()
    {
        AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink; Anchor = AnchorStyles.None;
        Padding = new Padding(12, 4, 12, 4); Margin = new Padding(8, 0, 0, 0);
        MinimumSize = new Size(40, 36); FlatStyle = FlatStyle.Flat; FlatAppearance.BorderSize = 0;
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        if (SystemInformation.HighContrast) { base.OnPaint(e); return; }
        var palette = ClientPalette.Current;
        var hover = Enabled && ClientRectangle.Contains(PointToClient(MousePosition));
        var fill = Primary && Enabled ? palette.Accent : hover ? palette.Selected : palette.Card;
        if (hover && (Capture || Primary)) fill = ControlPaint.Dark(fill, 0.08f);
        var ink = !Enabled ? palette.Muted : !Primary ? palette.Text : palette == ClientPalette.Dark ? Color.Black : Color.White;
        e.Graphics.Clear(Parent?.BackColor ?? palette.Canvas);
        FluentDrawing.Card(e.Graphics, ClientRectangle, fill, Primary && Enabled ? fill : palette.Border, 8 * DeviceDpi / 96);
        TextRenderer.DrawText(e.Graphics, Text, Font, ClientRectangle, ink,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
        if (Focused && ShowFocusCues) ControlPaint.DrawFocusRectangle(e.Graphics, Rectangle.Inflate(ClientRectangle, -4, -4), ink, fill);
    }
}

internal sealed class ThemeGallery : ScrollableControl
{
    private IReadOnlyList<ThemeLibraryRow> rows = [];
    private readonly Dictionary<ArtworkSource, WallpaperImage?> images = [];
    private int selection = -1;
    internal string? ActiveID { get; set; }
    internal string EmptyText { get; set; } = "Import a theme ZIP or create a theme from an image.";
    internal event Action? SelectionChanged;
    internal event Action? OpenPreview;
    internal event Action? ApplySelection;
    internal ThemeLibraryRow? Selected => selection >= 0 && selection < rows.Count ? rows[selection] : null;
    private int S(int value) => (int)Math.Round(value * DeviceDpi / 96d);
    private int Columns => ClientSize.Width >= S(820) ? 3 : 2;
    private int CardWidth => Math.Max(S(140), (ClientSize.Width - S(20) * (Columns + 1)) / Columns);
    private int CardHeight => (int)(CardWidth * (rows.Count <= Columns ? .76 : .57)) + S(66);
    internal ThemeGallery()
    {
        DoubleBuffered = true; AutoScroll = true; TabStop = true;
        SetStyle(ControlStyles.Selectable | ControlStyles.ResizeRedraw, true);
        AccessibleRole = AccessibleRole.List; AccessibleName = "Saved themes";
    }
    internal void SetRows(IReadOnlyList<ThemeLibraryRow> next, string? selectedID)
    {
        rows = next;
        selection = rows.ToList().FindIndex(row => row.Theme.Id == selectedID);
        if (selection < 0 && rows.Count > 0) selection = 0;
        AutoScrollMinSize = new Size(0, S(20) + ((rows.Count + Columns - 1) / Columns) * (CardHeight + S(20)));
        SelectionChanged?.Invoke(); Invalidate();
    }
    internal void ClearImages() { foreach (var item in images.Values) item?.Dispose(); images.Clear(); Invalidate(); }
    protected override void OnResize(EventArgs e) { base.OnResize(e); AutoScrollMinSize = new Size(0, S(20) + ((rows.Count + Columns - 1) / Columns) * (CardHeight + S(20))); Invalidate(); }
    protected override void OnDpiChangedAfterParent(EventArgs e) { base.OnDpiChangedAfterParent(e); ClearImages(); }
    private Rectangle BoundsFor(int index) => new(S(20) + index % Columns * (CardWidth + S(20)), S(20) + index / Columns * (CardHeight + S(20)) + AutoScrollPosition.Y, CardWidth, CardHeight);
    internal WallpaperImage? Thumbnail(ArtworkSource? source)
    {
        if (source == null) return null;
        if (images.TryGetValue(source, out var image)) return image;
        if (images.Count >= 96) { var oldest = images.First(); oldest.Value?.Dispose(); images.Remove(oldest.Key); }
        return images[source] = WallpaperImage.Load(source, new Size(S(600), S(400)));
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e); var p = ClientPalette.Current;
        using var nameFont = new Font(Font, FontStyle.Bold);
        if (rows.Count == 0) { TextRenderer.DrawText(e.Graphics, EmptyText, Font, ClientRectangle, p.Muted, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.WordBreak); return; }
        for (int index = 0; index < rows.Count; index++)
        {
            var bounds = BoundsFor(index); if (!e.ClipRectangle.IntersectsWith(bounds)) continue;
            var row = rows[index]; var selected = index == selection;
            FluentDrawing.Card(e.Graphics, bounds, p.Card, selected ? p.Accent : p.Border, S(13), selected ? S(2) : 1);
            var artBounds = new Rectangle(bounds.X + S(7), bounds.Y + S(7), bounds.Width - S(14), bounds.Height - S(70));
            if (Thumbnail(row.Artwork) is { } image)
            {
                var saved = e.Graphics.Save();
                using var clip = FluentDrawing.Rounded(artBounds, S(8)); e.Graphics.SetClip(clip);
                var ratio = Math.Max((double)artBounds.Width / image.Image.Width, (double)artBounds.Height / image.Image.Height);
                var size = new Size((int)(image.Image.Width * ratio), (int)(image.Image.Height * ratio));
                e.Graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                e.Graphics.DrawImage(image.Image, artBounds.X + (artBounds.Width - size.Width) / 2, artBounds.Y + (artBounds.Height - size.Height) / 2, size.Width, size.Height);
                e.Graphics.Restore(saved);
            }
            TextRenderer.DrawText(e.Graphics, row.Theme.Name, nameFont, new Rectangle(bounds.X + S(14), artBounds.Bottom + S(10), bounds.Width - S(28), Font.Height + S(3)), p.Text, TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
            TextRenderer.DrawText(e.Graphics, row.State, Font, new Rectangle(bounds.X + S(14), artBounds.Bottom + S(32), bounds.Width - S(28), Font.Height + S(3)), row.Theme.Id == ActiveID ? p == ClientPalette.Dark ? Color.FromArgb(109, 221, 166) : Color.FromArgb(16, 123, 79) : p.Muted, TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
        }
    }
    protected override void OnMouseDown(MouseEventArgs e)
    {
        base.OnMouseDown(e); Focus();
        for (int i = 0; i < rows.Count; i++) if (BoundsFor(i).Contains(e.Location)) { selection = i; SelectionChanged?.Invoke(); Invalidate(); break; }
    }
    protected override void OnDoubleClick(EventArgs e) { base.OnDoubleClick(e); OpenPreview?.Invoke(); }
    protected override bool IsInputKey(Keys keyData) => keyData is Keys.Left or Keys.Right or Keys.Up or Keys.Down || base.IsInputKey(keyData);
    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (rows.Count == 0) return;
        var delta = e.KeyCode switch { Keys.Left => -1, Keys.Right => 1, Keys.Up => -Columns, Keys.Down => Columns, _ => 0 };
        if (delta != 0)
        {
            selection = Math.Clamp(selection + delta, 0, rows.Count - 1);
            var bounds = BoundsFor(selection);
            if (bounds.Top < 0 || bounds.Bottom > ClientSize.Height) AutoScrollPosition = new Point(0, selection / Columns * (CardHeight + S(20)));
            SelectionChanged?.Invoke(); Invalidate(); e.Handled = true;
        }
        else if (e.KeyCode == Keys.Space) { OpenPreview?.Invoke(); e.Handled = true; }
        else if (e.KeyCode == Keys.Enter) { ApplySelection?.Invoke(); e.Handled = true; }
    }
    protected override void Dispose(bool disposing) { if (disposing) ClearImages(); base.Dispose(disposing); }
}
