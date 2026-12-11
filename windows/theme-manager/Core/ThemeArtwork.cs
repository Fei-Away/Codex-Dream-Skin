using System.Buffers.Binary;

namespace DreamSkin.ThemeManager;

public sealed record ArtworkSource(string Path, long Length, long LastWriteTicks);
public sealed record ArtworkMetadata(int Width, int Height, string Format);
public sealed record ArtworkData(byte[] Bytes, ArtworkMetadata Metadata);

public static class ThemeArtwork
{
    public const int MaximumBytes = 10 * 1024 * 1024;
    public const int MaximumDimension = 16384;
    public const long MaximumPixels = 50_000_000;

    public static ArtworkSource ReadSource(SavedTheme theme)
    {
        var directory = Path.GetFullPath(theme.Directory);
        var data = SafeFiles.ReadObject(Path.Combine(directory, "theme.json"));
        var image = data["image"]?.GetValue<string>();
        if (string.IsNullOrWhiteSpace(image) || image.Length > 1024 || Path.IsPathRooted(image) ||
            image.Contains(':') || image.Replace('\\', '/').Split('/').Any(part => part is "" or "." or ".."))
            throw new StoreException("unsafePath");
        var path = Path.GetFullPath(Path.Combine(directory, image.Replace('\\', Path.DirectorySeparatorChar)));
        var comparison = OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        if (!path.StartsWith(Path.TrimEndingDirectorySeparator(directory) + Path.DirectorySeparatorChar, comparison))
            throw new StoreException("unsafePath");
        if (Path.GetExtension(path).ToLowerInvariant() is not (".png" or ".jpg" or ".jpeg" or ".webp"))
            throw new StoreException("invalidData");
        SafeFiles.CheckPath(path);
        var info = new FileInfo(path);
        if ((info.Attributes & (FileAttributes.Directory | FileAttributes.ReparsePoint)) != 0 ||
            info.Length is < 1 or > MaximumBytes)
            throw new StoreException("invalidData");
        return new(path, info.Length, info.LastWriteTimeUtc.Ticks);
    }

    public static ArtworkData Read(ArtworkSource source)
    {
        SafeFiles.CheckPath(source.Path);
        using var stream = new FileStream(source.Path, FileMode.Open, FileAccess.Read, FileShare.Read);
        if (stream.Length is < 1 or > MaximumBytes || stream.Length != source.Length)
            throw new StoreException("invalidData");
        var bytes = new byte[(int)stream.Length];
        stream.ReadExactly(bytes);
        if (stream.ReadByte() != -1) throw new StoreException("invalidData");
        SafeFiles.CheckPath(source.Path);
        var metadata = ReadMetadata(bytes);
        var extension = Path.GetExtension(source.Path).ToLowerInvariant();
        if (metadata.Format switch
            {
                "PNG" => extension != ".png",
                "JPEG" => extension is not (".jpg" or ".jpeg"),
                "WebP" => extension != ".webp",
                _ => true
            }) throw new StoreException("invalidData");
        return new(bytes, metadata);
    }

    public static ArtworkMetadata ReadMetadata(ReadOnlySpan<byte> bytes)
    {
        if (bytes.Length is < 1 or > MaximumBytes) throw new StoreException("invalidData");
        if (bytes.Length >= 33 && bytes[..8].SequenceEqual(new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 }) &&
            BinaryPrimitives.ReadUInt32BigEndian(bytes[8..]) == 13 && bytes.Slice(12, 4).SequenceEqual("IHDR"u8))
            return Dimensions(BinaryPrimitives.ReadUInt32BigEndian(bytes[16..]), BinaryPrimitives.ReadUInt32BigEndian(bytes[20..]), "PNG");
        if (bytes.Length >= 4 && bytes[0] == 255 && bytes[1] == 216)
        {
            var offset = 2;
            while (offset + 4 <= bytes.Length)
            {
                if (bytes[offset++] != 255) break;
                while (offset < bytes.Length && bytes[offset] == 255) offset++;
                if (offset >= bytes.Length) break;
                var marker = bytes[offset++];
                if (marker is 0 or 216 or 217 or 218) break;
                if (marker is 1 or >= 208 and <= 215) continue;
                if (offset + 2 > bytes.Length) break;
                var length = BinaryPrimitives.ReadUInt16BigEndian(bytes[offset..]);
                if (length < 2 || offset + length > bytes.Length) break;
                if (marker is 192 or 193 or 194 or 195 or 197 or 198 or 199 or 201 or 202 or 203 or 205 or 206 or 207)
                {
                    if (length < 8) break;
                    return Dimensions(BinaryPrimitives.ReadUInt16BigEndian(bytes[(offset + 5)..]),
                        BinaryPrimitives.ReadUInt16BigEndian(bytes[(offset + 3)..]), "JPEG");
                }
                offset += length;
            }
        }
        if (bytes.Length >= 25 && bytes[..4].SequenceEqual("RIFF"u8) && bytes.Slice(8, 4).SequenceEqual("WEBP"u8) &&
            BinaryPrimitives.ReadUInt32LittleEndian(bytes[4..]) == bytes.Length - 8)
        {
            var chunk = bytes.Slice(12, 4);
            var length = BinaryPrimitives.ReadUInt32LittleEndian(bytes[16..]);
            if (length > bytes.Length - 20) throw new StoreException("invalidData");
            if (chunk.SequenceEqual("VP8X"u8) && length >= 10)
                return Dimensions(1 + UInt24(bytes[24..]), 1 + UInt24(bytes[27..]), "WebP");
            if (chunk.SequenceEqual("VP8 "u8) && length >= 10 && bytes.Slice(23, 3).SequenceEqual(new byte[] { 157, 1, 42 }))
                return Dimensions((uint)(BinaryPrimitives.ReadUInt16LittleEndian(bytes[26..]) & 16383),
                    (uint)(BinaryPrimitives.ReadUInt16LittleEndian(bytes[28..]) & 16383), "WebP");
            if (chunk.SequenceEqual("VP8L"u8) && length >= 5 && bytes[20] == 47)
            {
                var bits = BinaryPrimitives.ReadUInt32LittleEndian(bytes[21..]);
                return Dimensions((bits & 16383) + 1, ((bits >> 14) & 16383) + 1, "WebP");
            }
        }
        throw new StoreException("invalidData");
    }

    private static uint UInt24(ReadOnlySpan<byte> bytes) => (uint)(bytes[0] | bytes[1] << 8 | bytes[2] << 16);

    private static ArtworkMetadata Dimensions(uint width, uint height, string format)
    {
        if (width is < 1 or > MaximumDimension || height is < 1 or > MaximumDimension || (long)width * height > MaximumPixels)
            throw new StoreException("invalidData");
        return new((int)width, (int)height, format);
    }
}
