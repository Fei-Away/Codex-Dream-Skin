using DreamSkin.ThemeManager;
using System.Drawing;
using System.Windows.Forms;

internal static class FluentControlsTests
{
    internal static void Run()
    {
        foreach (var mode in new[] { "light", "dark" })
        {
            ClientPalette.Set(mode);
            using var gallery = new ThemeGallery();
            using var host = new Form { ClientSize = new Size(920, 600), AutoScaleMode = AutoScaleMode.Dpi };
            host.Controls.Add(gallery); gallery.Dock = DockStyle.Fill;
            var rows = Enumerable.Range(0, 7).Select(index => new ThemeLibraryRow(new SavedTheme("unused", "fixture-" + index, "Theme " + index, 30), null, "Saved")).ToArray();
            gallery.SetRows(rows, "fixture-3");
            if (gallery.Selected?.Theme.Id != "fixture-3") throw new Exception("Gallery selection was not preserved.");
            ClientPalette.Apply(host); host.CreateControl(); gallery.CreateControl();
            foreach (var width in new[] { 680, 960 })
            {
                host.ClientSize = new Size(width, 600); host.PerformLayout();
                using var bitmap = new Bitmap(gallery.Width, gallery.Height);
                gallery.DrawToBitmap(bitmap, gallery.ClientRectangle);
                if (gallery.AutoScrollMinSize.Height <= 0 || gallery.Selected?.Theme.Id != "fixture-3") throw new Exception("Responsive gallery lost layout or selection.");
            }
            gallery.SetRows([], null);
            if (gallery.Selected != null) throw new Exception("Empty search retained a stale selection.");
            using var empty = new Bitmap(gallery.Width, gallery.Height); gallery.DrawToBitmap(empty, gallery.ClientRectangle);
        }
        ClientPalette.Set("system");
        Console.WriteLine("PASS native light/dark gallery paints at two widths; empty and selected states remain valid");
    }
}
