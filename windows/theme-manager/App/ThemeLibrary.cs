using System.Drawing.Drawing2D;

namespace DreamSkin.ThemeManager;

internal sealed record ThemeLibraryRow(SavedTheme Theme, ArtworkSource? Artwork, string State)
{
    public string Title => Theme.Name + " · " + State;
}

internal sealed record WallpaperImage(Bitmap Image, ArtworkMetadata Metadata) : IDisposable
{
    public void Dispose() => Image.Dispose();

    internal Bitmap CreateSwatch()
    {
        var scale = 160d / Math.Max(Image.Width, Image.Height);
        return new Bitmap(Image, Math.Max(1, (int)(Image.Width * scale)), Math.Max(1, (int)(Image.Height * scale)));
    }

    internal static WallpaperImage? Load(ArtworkSource? source, Size maximum)
    {
        if (source == null) return null;
        try
        {
            var artwork = ThemeArtwork.Read(source);
            using var stream = new MemoryStream(artwork.Bytes, writable: false);
            using var image = System.Drawing.Image.FromStream(stream, useEmbeddedColorManagement: false, validateImageData: true);
            if (image.Width != artwork.Metadata.Width || image.Height != artwork.Metadata.Height) return null;
            var ratio = Math.Min((double)maximum.Width / image.Width, (double)maximum.Height / image.Height);
            var bitmap = new Bitmap(Math.Max(1, (int)(image.Width * ratio)), Math.Max(1, (int)(image.Height * ratio)));
            try
            {
                using var graphics = Graphics.FromImage(bitmap);
                graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                graphics.DrawImage(image, new Rectangle(Point.Empty, bitmap.Size));
                return new(bitmap, artwork.Metadata);
            }
            catch { bitmap.Dispose(); throw; }
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or StoreException or
            System.Text.Json.JsonException or InvalidOperationException or ArgumentException or
            OutOfMemoryException or System.Runtime.InteropServices.ExternalException)
        { return null; }
    }
}

internal sealed class ThemeLibraryList : ListBox
{
    private readonly Dictionary<ArtworkSource, WallpaperImage?> thumbnails = [];
    private readonly ToolTip toolTip = new();
    private int hovered = -1;
    internal string UnavailableText { get; set; } = "No preview";

    internal ThemeLibraryList()
    {
        Dock = DockStyle.Fill;
        IntegralHeight = false;
        DrawMode = DrawMode.OwnerDrawFixed;
        DisplayMember = nameof(ThemeLibraryRow.Title);
        Margin = new Padding(0);
        BorderStyle = BorderStyle.FixedSingle;
        UpdateRowHeight();
    }

    private int Scale(int value) => (int)Math.Round(value * DeviceDpi / 96d);
    private void UpdateRowHeight() => ItemHeight = Math.Min(255, Math.Max(Scale(116), Font.Height * 2 + Scale(32)));

    internal void ClearThumbnails()
    {
        foreach (var thumbnail in thumbnails.Values) thumbnail?.Dispose();
        thumbnails.Clear();
        Invalidate();
    }

    protected override void OnDpiChangedAfterParent(EventArgs e)
    {
        base.OnDpiChangedAfterParent(e);
        UpdateRowHeight();
        ClearThumbnails();
    }

    protected override void OnFontChanged(EventArgs e)
    {
        base.OnFontChanged(e);
        UpdateRowHeight();
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        var index = IndexFromPoint(e.Location);
        if (index == hovered) return;
        hovered = index;
        var text = index >= 0 && Items[index] is ThemeLibraryRow row ? row.Title : "";
        toolTip.SetToolTip(this, text[..Math.Min(text.Length, 2048)]);
    }

    protected override void OnDrawItem(DrawItemEventArgs e)
    {
        e.DrawBackground();
        if (e.Index < 0 || e.Index >= Items.Count || Items[e.Index] is not ThemeLibraryRow row) return;
        var selected = (e.State & DrawItemState.Selected) != 0;
        var foreground = selected ? SystemColors.HighlightText : SystemColors.WindowText;
        var secondary = selected ? SystemColors.HighlightText : SystemColors.GrayText;
        var bounds = new Rectangle(e.Bounds.Left + Scale(12), e.Bounds.Top + Scale(12), Scale(148), e.Bounds.Height - Scale(24));
        using (var brush = new SolidBrush(SystemColors.Control)) e.Graphics.FillRectangle(brush, bounds);
        WallpaperImage? thumbnail = null;
        if (row.Artwork != null && !thumbnails.TryGetValue(row.Artwork, out thumbnail))
        {
            if (thumbnails.Count >= 64)
            {
                var oldest = thumbnails.First();
                oldest.Value?.Dispose();
                thumbnails.Remove(oldest.Key);
            }
            thumbnail = WallpaperImage.Load(row.Artwork, bounds.Size);
            thumbnails[row.Artwork] = thumbnail;
        }
        if (thumbnail != null)
            e.Graphics.DrawImage(thumbnail.Image, bounds.Left + (bounds.Width - thumbnail.Image.Width) / 2,
                bounds.Top + (bounds.Height - thumbnail.Image.Height) / 2, thumbnail.Image.Width, thumbnail.Image.Height);
        else
            TextRenderer.DrawText(e.Graphics, UnavailableText, Font, bounds, SystemColors.ControlText,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
        var textTop = e.Bounds.Top + Math.Max(Scale(12), (e.Bounds.Height - Font.Height * 2 - Scale(8)) / 2);
        var textBounds = new Rectangle(bounds.Right + Scale(16), textTop,
            Math.Max(1, e.Bounds.Right - bounds.Right - Scale(28)), Font.Height + Scale(4));
        var flags = TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
        TextRenderer.DrawText(e.Graphics, row.Theme.Name, Font, textBounds, foreground, flags);
        textBounds.Y += Font.Height + Scale(8);
        TextRenderer.DrawText(e.Graphics, row.State, Font, textBounds, secondary, flags);
        e.DrawFocusRectangle();
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) { ClearThumbnails(); toolTip.Dispose(); }
        base.Dispose(disposing);
    }
}

internal sealed class WallpaperPreview : Control
{
    private WallpaperImage? wallpaper;
    private ArtworkSource? source;
    private bool attempted;
    internal ArtworkMetadata? Metadata => wallpaper?.Metadata;

    internal WallpaperPreview()
    {
        DoubleBuffered = true;
        SetStyle(ControlStyles.ResizeRedraw, true);
        Dock = DockStyle.Fill;
        BackColor = SystemColors.Control;
        ForeColor = SystemColors.WindowText;
        TabStop = false;
        Margin = new Padding(0, 8, 0, 0);
        AccessibleRole = AccessibleRole.Graphic;
    }

    internal void SetSource(ArtworkSource? next, string description)
    {
        if (next != source || !attempted)
        {
            wallpaper?.Dispose();
            wallpaper = WallpaperImage.Load(next, new Size(1280, 720));
            source = next;
            attempted = true;
        }
        Text = description;
        AccessibleName = description;
        Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        if (ClientSize.Width <= 0 || ClientSize.Height <= 0) return;
        if (wallpaper == null)
        {
            var inset = (int)Math.Round(12 * DeviceDpi / 96d);
            var bounds = new Rectangle(inset, inset, Math.Max(0, ClientSize.Width - inset * 2), Math.Max(0, ClientSize.Height - inset * 2));
            TextRenderer.DrawText(e.Graphics, Text, Font, bounds, ForeColor,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
            return;
        }
        var image = wallpaper.Image;
        var ratio = Math.Min((double)ClientSize.Width / image.Width, (double)ClientSize.Height / image.Height);
        var width = Math.Max(1, (int)(image.Width * ratio));
        var height = Math.Max(1, (int)(image.Height * ratio));
        e.Graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
        e.Graphics.DrawImage(image, (ClientSize.Width - width) / 2, (ClientSize.Height - height) / 2, width, height);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) wallpaper?.Dispose();
        base.Dispose(disposing);
    }
}
