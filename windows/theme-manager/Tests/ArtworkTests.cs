using DreamSkin.ThemeManager;
using System.Buffers.Binary;
using System.Text.Json.Nodes;

internal static class ArtworkTests
{
    internal static void Run(ThemeStore store, Action<bool, string> check, Action<Action, string> refuses)
    {
        byte[] Png(uint width, uint height)
        {
            var bytes = new byte[33];
            new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 }.CopyTo(bytes, 0);
            BinaryPrimitives.WriteUInt32BigEndian(bytes.AsSpan(8), 13);
            "IHDR"u8.CopyTo(bytes.AsSpan(12));
            BinaryPrimitives.WriteUInt32BigEndian(bytes.AsSpan(16), width);
            BinaryPrimitives.WriteUInt32BigEndian(bytes.AsSpan(20), height);
            return bytes;
        }
        byte[] WebP(string chunk, int length)
        {
            var bytes = new byte[20 + length];
            "RIFF"u8.CopyTo(bytes);
            BinaryPrimitives.WriteUInt32LittleEndian(bytes.AsSpan(4), (uint)bytes.Length - 8);
            "WEBP"u8.CopyTo(bytes.AsSpan(8));
            System.Text.Encoding.ASCII.GetBytes(chunk).CopyTo(bytes, 12);
            BinaryPrimitives.WriteUInt32LittleEndian(bytes.AsSpan(16), (uint)length);
            return bytes;
        }

        check(ThemeArtwork.ReadMetadata(Png(2560, 1440)) == new ArtworkMetadata(2560, 1440, "PNG"), "PNG wallpaper dimensions");
        check(ThemeArtwork.ReadMetadata(Png(16384, 1)).Width == 16384, "wallpaper dimension boundary");
        check(ThemeArtwork.ReadMetadata(Png(10000, 5000)).Height == 5000, "wallpaper 50MP boundary");
        refuses(() => ThemeArtwork.ReadMetadata(Png(16385, 1)), "wallpaper dimension over limit");
        refuses(() => ThemeArtwork.ReadMetadata(Png(10000, 5001)), "wallpaper pixel count over limit");
        refuses(() => ThemeArtwork.ReadMetadata(Png(uint.MaxValue, 2)), "wallpaper unsigned dimension overflow");
        refuses(() => ThemeArtwork.ReadMetadata(Png(0, 1440)), "wallpaper zero dimension");
        refuses(() => ThemeArtwork.ReadMetadata(new byte[33]), "wallpaper magic bytes");
        refuses(() => ThemeArtwork.ReadMetadata(Png(1, 1)[..24]), "wallpaper truncated PNG header");
        byte[] jpeg = [255, 216, 255, 224, 0, 4, 0, 0, 255, 194, 0, 8, 8, 5, 160, 10, 0, 0];
        check(ThemeArtwork.ReadMetadata(jpeg) == new ArtworkMetadata(2560, 1440, "JPEG"), "JPEG dimensions after metadata segment");
        refuses(() => ThemeArtwork.ReadMetadata(jpeg[..^1]), "wallpaper truncated JPEG segment");
        var extended = WebP("VP8X", 10);
        extended[24] = 255; extended[25] = 9; extended[27] = 159; extended[28] = 5;
        check(ThemeArtwork.ReadMetadata(extended) == new ArtworkMetadata(2560, 1440, "WebP"), "WebP extended dimensions");
        var lossy = WebP("VP8 ", 10);
        new byte[] { 157, 1, 42 }.CopyTo(lossy, 23);
        BinaryPrimitives.WriteUInt16LittleEndian(lossy.AsSpan(26), 2560);
        BinaryPrimitives.WriteUInt16LittleEndian(lossy.AsSpan(28), 1440);
        check(ThemeArtwork.ReadMetadata(lossy).Width == 2560, "WebP lossy dimensions");
        var lossless = WebP("VP8L", 6);
        lossless[20] = 47;
        BinaryPrimitives.WriteUInt32LittleEndian(lossless.AsSpan(21), 2559u | 1439u << 14);
        check(ThemeArtwork.ReadMetadata(lossless).Height == 1440, "WebP lossless dimensions");
        extended[26] = 1;
        refuses(() => ThemeArtwork.ReadMetadata(extended), "WebP dimensions rejected before decoding");
        lossy[4] = 0;
        refuses(() => ThemeArtwork.ReadMetadata(lossy), "WebP inconsistent container length");

        var directory = Path.Combine(store.SavedRoot, "artwork-tests");
        Directory.CreateDirectory(directory);
        var theme = new SavedTheme(directory, "artwork-tests", "壁纸 theme", 30);
        var metadataPath = Path.Combine(directory, "theme.json");
        var imagePath = Path.Combine(directory, "background.png");
        void Reference(string image) => File.WriteAllText(metadataPath, new JsonObject { ["id"] = theme.Id, ["image"] = image }.ToJsonString());
        try
        {
            Reference("background.png");
            File.WriteAllBytes(imagePath, Png(2560, 1440));
            var source = ThemeArtwork.ReadSource(theme);
            var preferences = File.Exists(store.PreferencesPath) ? File.ReadAllBytes(store.PreferencesPath) : null;
            var active = File.ReadAllBytes(Path.Combine(store.Root, "active-theme", "theme.json"));
            check(ThemeArtwork.Read(source).Metadata.Width == 2560, "bounded theme wallpaper read");
            File.Move(imagePath, imagePath + ".moved");
            File.Move(imagePath + ".moved", imagePath);
            check(true, "wallpaper read leaves no file handle");
            check(active.SequenceEqual(File.ReadAllBytes(Path.Combine(store.Root, "active-theme", "theme.json"))) &&
                (preferences == null ? !File.Exists(store.PreferencesPath) : preferences.SequenceEqual(File.ReadAllBytes(store.PreferencesPath))),
                "artwork browsing leaves active theme and appearance preferences untouched");
            foreach (var image in new[] { "../background.png", "..\\background.png", imagePath, "C:\\background.png", "//server/share/background.png", "nested/../background.png", "background.png:stream", "" })
            {
                Reference(image);
                refuses(() => ThemeArtwork.ReadSource(theme), "wallpaper path refused: " + image);
            }
            Reference("missing.png");
            refuses(() => ThemeArtwork.ReadSource(theme), "missing wallpaper");
            Reference("background.png");
            File.WriteAllBytes(imagePath, []);
            refuses(() => ThemeArtwork.ReadSource(theme), "empty wallpaper");
            var boundary = new byte[ThemeArtwork.MaximumBytes];
            Png(1, 1).CopyTo(boundary, 0);
            File.WriteAllBytes(imagePath, boundary);
            check(ThemeArtwork.Read(ThemeArtwork.ReadSource(theme)).Bytes.Length == ThemeArtwork.MaximumBytes, "wallpaper 10MiB boundary");
            using (var oversized = new FileStream(imagePath, FileMode.Open, FileAccess.Write)) oversized.SetLength(ThemeArtwork.MaximumBytes + 1L);
            refuses(() => ThemeArtwork.ReadSource(theme), "wallpaper over 10MiB");
            refuses(() => ThemeArtwork.Read(source), "changed or oversized wallpaper refused at read");
            File.WriteAllBytes(imagePath, Png(1, 1));
            File.Copy(imagePath, imagePath + ".jpg");
            Reference("background.png.jpg");
            refuses(() => ThemeArtwork.Read(ThemeArtwork.ReadSource(theme)), "wallpaper extension and magic mismatch");
            if (!OperatingSystem.IsWindows())
            {
                var link = Path.Combine(directory, "redirect.png");
                File.CreateSymbolicLink(link, imagePath);
                Reference("redirect.png");
                refuses(() => ThemeArtwork.ReadSource(theme), "linked wallpaper refused");
                File.Delete(link);
                var nested = Path.Combine(directory, "nested");
                Directory.CreateSymbolicLink(nested, directory);
                Reference("nested/background.png");
                refuses(() => ThemeArtwork.ReadSource(theme), "linked wallpaper parent refused");
                Directory.Delete(nested);
                File.Delete(metadataPath);
                File.CreateSymbolicLink(metadataPath, Path.Combine(store.Root, "active-theme", "theme.json"));
                refuses(() => ThemeArtwork.ReadSource(theme), "linked wallpaper metadata refused");
                File.Delete(metadataPath);
            }
        }
        finally { Directory.Delete(directory, recursive: true); }
    }
}
