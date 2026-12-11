using DreamSkin.ThemeManager;
using System.Drawing;
using System.Drawing.Imaging;
using System.Text.Json.Nodes;

internal static class ArtworkTests
{
    internal static void Run()
    {
        var directory = Path.Combine(Path.GetTempPath(), "DreamSkin.ArtworkTest-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(directory);
        try
        {
            var imagePath = Path.Combine(directory, "background.png");
            using (var fixture = new Bitmap(320, 180)) fixture.Save(imagePath, ImageFormat.Png);
            File.WriteAllText(Path.Combine(directory, "theme.json"), new JsonObject { ["image"] = "background.png" }.ToJsonString());
            var source = ThemeArtwork.ReadSource(new SavedTheme(directory, "artwork-test", "壁纸", 30));
            using (var thumbnail = WallpaperImage.Load(source, new Size(160, 100)))
            {
                if (thumbnail == null || thumbnail.Image.Size != new Size(160, 90) || thumbnail.Metadata.Width != 320)
                    throw new Exception("Wallpaper thumbnail did not preserve its aspect ratio or metadata.");
                File.Move(imagePath, imagePath + ".moved");
                File.Move(imagePath + ".moved", imagePath);
            }
            using (var preview = new WallpaperPreview())
            {
                preview.SetSource(source, "Wallpaper");
                if (preview.Metadata?.Height != 180 || preview.TabStop) throw new Exception("Wallpaper detail preview or keyboard behavior failed.");
                preview.SetSource(null, "No wallpaper");
                if (preview.Metadata != null) throw new Exception("Cleared wallpaper detail retained its image.");
            }
            File.WriteAllBytes(imagePath, [1, 2, 3]);
            if (WallpaperImage.Load(ThemeArtwork.ReadSource(new SavedTheme(directory, "artwork-test", "壁纸", 30)), new Size(160, 100)) != null)
                throw new Exception("Invalid wallpaper did not produce an unavailable preview.");
            Console.WriteLine("PASS wallpaper decode, aspect ratio, detached handles, preview clearing and invalid-image fallback");
        }
        finally { Directory.Delete(directory, recursive: true); }
    }
}
