using System.Text;
using System.Text.Json;

namespace DreamSkin.ThemeManager;

public sealed record ClientSettings
{
    public string Appearance { get; init; } = "system";
    public string Language { get; init; } = "system";
    public bool BackgroundUpdates { get; init; } = true;
    public bool AutoThemeSwitch { get; init; }
    public string? LightThemeID { get; init; }
    public string? DarkThemeID { get; init; }
    private static readonly JsonSerializerOptions Options = new() { UnmappedMemberHandling = System.Text.Json.Serialization.JsonUnmappedMemberHandling.Disallow };
    public static ClientSettings Read(string root)
    {
        var path = Path.Combine(root, "client-settings.json"); SafeFiles.CheckPath(path);
        if (!File.Exists(path)) return new();
        var settings = JsonSerializer.Deserialize<ClientSettings>(SafeFiles.ReadObject(path, 8192).ToJsonString(), Options) ?? throw new StoreException("invalidData");
        settings.Validate(); return settings;
    }
    public void Save(string root)
    {
        Validate(); SafeFiles.CheckPath(root); Directory.CreateDirectory(root);
        ThemeSafeCSSStore.AtomicWrite(Path.Combine(root, "client-settings.json"), Encoding.UTF8.GetBytes(JsonSerializer.Serialize(this, Options)));
    }
    private void Validate()
    {
        if (Appearance is not ("system" or "light" or "dark") || Language is not ("system" or "en" or "zh") ||
            new[] { LightThemeID, DarkThemeID }.Any(id => id != null && (id.Length is < 1 or > 256 || id.Any(char.IsControl)))) throw new StoreException("invalidData");
    }
}
