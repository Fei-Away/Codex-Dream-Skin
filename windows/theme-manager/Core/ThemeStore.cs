using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace DreamSkin.ThemeManager;

public sealed class StoreException(string code) : Exception(code);
public sealed record SavedTheme(string Directory, string Id, string Name, int AuthoredTransparency)
{
    public IReadOnlyDictionary<string, int> AuthoredSurfaces { get; init; } = ThemeStore.SurfaceDefaults;
}

public static class SafeFiles
{
    public static void CheckPath(string path)
    {
        for (string? current = Path.GetFullPath(path); current != null; current = Path.GetDirectoryName(current))
        {
            try
            {
                if ((File.GetAttributes(current) & FileAttributes.ReparsePoint) != 0)
                    throw new StoreException("unsafePath");
            }
            catch (FileNotFoundException) { }
            catch (DirectoryNotFoundException) { }
        }
    }

    public static JsonObject ReadObject(string path, int limit = 262144)
    {
        CheckPath(path);
        using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        if (stream.Length > limit) throw new StoreException("invalidData");
        var bytes = new byte[limit + 1];
        int length = 0;
        while (length < bytes.Length)
        {
            int count = stream.Read(bytes, length, bytes.Length - length);
            if (count == 0) break;
            length += count;
        }
        if (length > limit) throw new StoreException("invalidData");
        return JsonNode.Parse(bytes.AsSpan(0, length)) as JsonObject ?? throw new StoreException("invalidData");
    }

    public static void CheckTree(string directory)
    {
        CheckPath(directory);
        var pending = new Stack<string>();
        pending.Push(directory);
        int count = 0;
        while (pending.Count != 0)
            foreach (var entry in Directory.EnumerateFileSystemEntries(pending.Pop()))
            {
                if (++count > 4096) throw new StoreException("unsafePath");
                var attributes = File.GetAttributes(entry);
                if ((attributes & FileAttributes.ReparsePoint) != 0) throw new StoreException("unsafePath");
                if ((attributes & FileAttributes.Directory) != 0) pending.Push(entry);
            }
    }
}

public sealed class ThemeStore(string root)
{
    public static readonly IReadOnlyDictionary<string, int> SurfaceDefaults = new Dictionary<string, int>
    {
        ["sidebar"] = 37, ["message"] = 37, ["messageFocused"] = 37,
        ["composer"] = 37, ["composerFocused"] = 37
    };
    private static readonly IReadOnlyDictionary<string, int?> AppearanceLimits = new Dictionary<string, int?>
    {
        ["overlayColor"] = null, ["textColor"] = null, ["mutedColor"] = null, ["caretColor"] = null,
        ["composerColor"] = null, ["menuColor"] = null, ["accentColor"] = null,
        ["overlayOpacity"] = 100, ["composerBlur"] = 60, ["menuBlur"] = 60,
        ["menuTransparency"] = 100, ["borderOpacity"] = 100,
    };
    private static readonly HashSet<string> AppearancePresets = new(StringComparer.Ordinal)
    {
        "author", "hacker-green", "heavy-frost", "night-glaze",
        "readability-first", "true-color", "purple-mood",
    };
    private static readonly HashSet<string> AppearanceSettings = new(StringComparer.Ordinal)
    {
        "transparency", "surfaceTransparency", "transparencyEnabled", "followTheme", "appearanceOverrides",
    };
    public string Root { get; } = Path.GetFullPath(root);
    public string SavedRoot => Path.Combine(Root, "themes");
    public string PreferencesPath => Path.Combine(Root, "theme-preferences.json");
    public SavedTheme? Active()
    {
        var directory = Path.Combine(Root, "active-theme");
        SafeFiles.CheckPath(Path.Combine(directory, "theme.json"));
        return File.Exists(Path.Combine(directory, "theme.json")) ? ReadTheme(directory) : null;
    }

    public IReadOnlyList<SavedTheme> List()
    {
        SafeFiles.CheckPath(SavedRoot);
        if (!Directory.Exists(SavedRoot)) return [];
        var result = new List<SavedTheme>();
        foreach (var directory in Directory.EnumerateDirectories(SavedRoot))
        {
            if (Path.GetFileName(directory).StartsWith('.')) continue;
            try { result.Add(ReadTheme(directory)); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidOperationException or StoreException) { }
        }
        return result.OrderBy(t => t.Name, StringComparer.CurrentCultureIgnoreCase).ToList();
    }

    public static SavedTheme ReadTheme(string directory)
    {
        var data = SafeFiles.ReadObject(Path.Combine(directory, "theme.json"));
        var id = data["id"]?.GetValue<string>();
        if (string.IsNullOrWhiteSpace(id) || id.Length > 256) throw new StoreException("invalidData");
        var name = data["name"]?.GetValue<string>();
        var surfaces = SurfaceDefaults.ToDictionary(entry => entry.Key, entry => entry.Value);
        if (data["surfaceTransparency"] is JsonObject authored)
        {
            foreach (var key in SurfaceDefaults.Keys)
                if (authored[key] is JsonValue number && number.TryGetValue<double>(out var value) &&
                    double.IsFinite(value) && value is >= 0 and <= 100)
                    surfaces[key] = (int)Math.Round(value, MidpointRounding.AwayFromZero);
            if (!authored.ContainsKey("composerFocused")) surfaces["composerFocused"] = surfaces["composer"];
            if (!authored.ContainsKey("messageFocused")) surfaces["messageFocused"] = surfaces["message"];
        }
        var general = data["surfaceTransparency"] is JsonObject generalSurfaces &&
            generalSurfaces["general"] is JsonValue generalNode &&
            generalNode.TryGetValue<double>(out var authoredGeneral) &&
            double.IsFinite(authoredGeneral) && authoredGeneral is >= 0 and <= 100
            ? authoredGeneral : 37;
        return new(directory, id, string.IsNullOrWhiteSpace(name) ? Path.GetFileName(directory) : name,
            (int)Math.Round(general, MidpointRounding.AwayFromZero)) { AuthoredSurfaces = surfaces };
    }

    // Read bounded preferences, validating profile libraries before the editor can use them.
    public JsonObject ReadPreferences()
    {
        SafeFiles.CheckPath(PreferencesPath);
        if (!File.Exists(PreferencesPath)) return new JsonObject { ["schemaVersion"] = 1, ["themes"] = new JsonObject() };
        var data = SafeFiles.ReadObject(PreferencesPath);
        if (data["schemaVersion"]?.GetValue<int>() != 1 || data["themes"] is not JsonObject themes)
            throw new StoreException("invalidData");
        foreach (var entry in themes)
        {
            if (entry.Value is not JsonObject value) throw new StoreException("invalidData");
            ValidateThemeEntry(value);
        }
        if (data.ContainsKey("appearanceProfiles"))
        {
            if (data["appearanceProfiles"] is not JsonObject libraries) throw new StoreException("invalidData");
            foreach (var library in libraries)
            {
                if (library.Value is not JsonObject value) throw new StoreException("invalidData");
                ValidateProfileLibrary(value);
            }
        }
        return data;
    }

    // Profile snapshots contain only renderer settings. An empty snapshot follows the theme.
    internal static JsonObject AppearanceSettingsSnapshot(JsonObject entry)
    {
        var snapshot = new JsonObject();
        CopyAppearanceSettings(entry, snapshot);
        return snapshot;
    }

    // Replace only supported appearance settings, preserving other entry metadata.
    internal static void CopyAppearanceSettings(JsonObject source, JsonObject destination)
    {
        foreach (var key in AppearanceSettings)
        {
            if (source.TryGetPropertyValue(key, out var value)) destination[key] = value?.DeepClone();
            else destination.Remove(key);
        }
    }

    // Validate names, settings and the exact selected key before persisting a library.
    private static void ValidateProfileLibrary(JsonObject library)
    {
        if (library.Any(pair => pair.Key is not ("selected" or "profiles")) ||
            library["profiles"] is not JsonObject profiles || profiles.Count > AppearanceProfileSession.MaxProfiles)
            throw new StoreException("invalidData");
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var (name, value) in profiles)
        {
            if (!AppearanceProfileSession.IsValidName(name) || !names.Add(name) ||
                value is not JsonObject profile || profile.Any(pair => !AppearanceSettings.Contains(pair.Key)))
                throw new StoreException("invalidData");
            if (profile.Count != 0) ValidateThemeEntry(profile);
        }
        if (library.ContainsKey("selected") &&
            (library["selected"] is not JsonValue selection || !selection.TryGetValue<string>(out var nameSelected) ||
             nameSelected == null || !profiles.ContainsKey(nameSelected)))
            throw new StoreException("invalidData");
    }

    // Validate known preference fields and preserve unrelated metadata.
    private static void ValidateThemeEntry(JsonObject value)
    {
        if (value.ContainsKey("transparency")) ValidatePercent(value["transparency"]);
        if (value.ContainsKey("surfaceTransparency"))
        {
            if (value["surfaceTransparency"] is not JsonObject surfaces || surfaces.Count == 0)
                throw new StoreException("invalidData");
            foreach (var surface in surfaces)
            {
                if (!SurfaceDefaults.ContainsKey(surface.Key)) throw new StoreException("invalidData");
                ValidatePercent(surface.Value);
            }
        }
        if (value.ContainsKey("appearanceOverrides"))
        {
            if (value["appearanceOverrides"] is not JsonObject appearance || appearance.Count == 0)
                throw new StoreException("invalidData");
            ValidateAppearance(appearance);
        }
        if (value.ContainsKey("appearancePreset") &&
            (value["appearancePreset"] is not JsonValue selection ||
                !selection.TryGetValue<string>(out var preset) || preset == null || !AppearancePresets.Contains(preset)))
            throw new StoreException("invalidData");
        foreach (var mode in new[] { "transparencyEnabled", "followTheme", "appearancePresetEditable" })
            if (value.ContainsKey(mode) && (value[mode] is not JsonValue flag || !flag.TryGetValue<bool>(out _)))
                throw new StoreException("invalidData");
        if (!HasThemeSettings(value)) throw new StoreException("invalidData");
    }

    // Return whether an entry contains any supported, persistent preference.
    private static bool HasThemeSettings(JsonObject entry) =>
        entry.ContainsKey("transparency") || entry.ContainsKey("surfaceTransparency") ||
        entry.ContainsKey("transparencyEnabled") || entry.ContainsKey("followTheme") ||
        entry.ContainsKey("appearanceOverrides") || entry.ContainsKey("appearancePreset");

    private static void ValidatePercent(JsonNode? node)
    {
        if (node is not JsonValue number || !number.TryGetValue<double>(out var value) ||
            !double.IsFinite(value) || value is < 0 or > 100)
            throw new StoreException("invalidData");
    }

    // Only local RGB hex colors and bounded numeric settings cross into the renderer.
    private static void ValidateAppearance(JsonObject appearance)
    {
        foreach (var (key, node) in appearance)
        {
            if (key == "shell")
            {
                if (node is not JsonValue shell || !shell.TryGetValue<string>(out var mode) ||
                    mode is not ("auto" or "light" or "dark")) throw new StoreException("invalidData");
                continue;
            }
            if (!AppearanceLimits.TryGetValue(key, out var limit) || node is not JsonValue value)
                throw new StoreException("invalidData");
            var valid = limit is int maximum
                ? value.GetValueKind() == JsonValueKind.Number &&
                    double.TryParse(value.ToJsonString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var amount) &&
                    double.IsFinite(amount) && amount >= 0 && amount <= maximum
                : value.TryGetValue<string>(out var color) && color != null &&
                    Regex.IsMatch(color, @"\A#[0-9a-fA-F]{6}\z", RegexOptions.CultureInvariant);
            if (!valid) throw new StoreException("invalidData");
        }
    }

    // Capture a detached entry for editing and comparison against future external writes.
    public JsonObject ReadThemeEntry(string id) =>
        ReadPreferences()["themes"]?[id]?.DeepClone() as JsonObject ?? new JsonObject();

    // Capture the renderer entry and its profile library from the same preference revision.
    public (JsonObject Entry, JsonObject? Library) ReadAppearanceState(string id)
    {
        var preferences = ReadPreferences();
        return (preferences["themes"]?[id]?.DeepClone() as JsonObject ?? new JsonObject(),
            preferences["appearanceProfiles"]?[id]?.DeepClone() as JsonObject);
    }

    // Validate the shipped catalog before copying any of its fields into local settings.
    public static JsonObject ReadAppearancePresets(string path)
    {
        var presets = SafeFiles.ReadObject(path, 32 * 1024);
        if (presets.Count != AppearancePresets.Count) throw new StoreException("invalidData");
        foreach (var id in AppearancePresets)
        {
            if (presets[id] is not JsonObject template || template.Count != 3 ||
                template["appearanceOverrides"] is not JsonObject ||
                template["surfaceTransparency"] is not JsonObject surfaces || surfaces.Count != SurfaceDefaults.Count ||
                !template.ContainsKey("transparency")) throw new StoreException("invalidData");
            ValidateThemeEntry(template);
        }
        return presets;
    }

    // Compare and replace one entry under the caller's operation locks.
    // Restoring a canceled preview may edit an inactive theme if its last preview still matches.
    // Returns the persisted entry for the next comparison, or an empty object if removed.
    public JsonObject ReplaceAppearancePreview(string id, JsonObject expected, JsonObject desired, bool restoring = false)
    {
        if (!restoring && Active()?.Id != id) throw new StoreException("activeChanged");
        var preferences = ReadPreferences();
        var themes = (JsonObject)preferences["themes"]!;
        var current = themes[id] as JsonObject ?? new JsonObject();
        if (!JsonNode.DeepEquals(current, expected)) throw new StoreException("preferencesChanged");
        if (HasThemeSettings(desired) || desired.ContainsKey("appearancePresetEditable")) ValidateThemeEntry(desired);
        if (JsonNode.DeepEquals(current, desired)) return current;
        if (!HasThemeSettings(desired)) themes.Remove(id);
        else themes[id] = desired.DeepClone();
        WritePreferences(preferences);
        return themes[id] is JsonObject written
            ? (JsonObject)JsonNode.Parse(written.ToJsonString())! : new JsonObject();
    }

    // Commit the selected entry and profiles together under the caller's operation locks.
    public void SaveAppearanceState(string id, JsonObject expected, JsonObject? expectedLibrary,
        JsonObject desired, JsonObject? desiredLibrary)
    {
        if (Active()?.Id != id) throw new StoreException("activeChanged");
        var preferences = ReadPreferences();
        var themes = (JsonObject)preferences["themes"]!;
        var libraries = preferences["appearanceProfiles"] as JsonObject;
        var current = themes[id] as JsonObject ?? new JsonObject();
        if (!JsonNode.DeepEquals(current, expected) || !JsonNode.DeepEquals(libraries?[id], expectedLibrary))
            throw new StoreException("preferencesChanged");
        if (HasThemeSettings(desired) || desired.ContainsKey("appearancePresetEditable")) ValidateThemeEntry(desired);
        if (desiredLibrary != null)
        {
            ValidateProfileLibrary(desiredLibrary);
            if (desiredLibrary["selected"]?.GetValue<string>() is string selected &&
                (desired.ContainsKey("appearancePreset") || desired.ContainsKey("appearancePresetEditable") ||
                 !JsonNode.DeepEquals(AppearanceSettingsSnapshot(desired), desiredLibrary["profiles"]?[selected])))
                throw new StoreException("invalidData");
        }
        if (JsonNode.DeepEquals(current, desired) && JsonNode.DeepEquals(libraries?[id], desiredLibrary)) return;

        if (HasThemeSettings(desired)) themes[id] = desired.DeepClone();
        else themes.Remove(id);
        if (desiredLibrary != null)
        {
            if (libraries == null) preferences["appearanceProfiles"] = libraries = new JsonObject();
            libraries[id] = desiredLibrary.DeepClone();
        }
        else if (libraries != null)
        {
            libraries.Remove(id);
            if (libraries.Count == 0) preferences.Remove("appearanceProfiles");
        }
        WritePreferences(preferences);
    }

    // Get an editable copy of the theme's overrides. An empty object follows the theme.
    public JsonObject AppearanceOverrides(string id) =>
        ReadPreferences()["themes"]?[id]?["appearanceOverrides"]?.DeepClone() as JsonObject ?? new JsonObject();

    // Read the active preset selection for a theme. An absent selection uses its custom values.
    public string? AppearancePreset(string id) =>
        ReadPreferences()["themes"]?[id]?["appearancePreset"]?.GetValue<string>();

    // Replace custom appearance settings under the caller's operation locks.
    public void SetAppearanceOverrides(string expectedActiveId, JsonObject appearance) =>
        WriteAppearance(expectedActiveId, appearance, updatePreset: false, null);

    // Save custom settings and the preset in one atomic write. A null preset restores custom mode.
    public void SetAppearance(string expectedActiveId, JsonObject appearance, string? preset)
    {
        if (preset != null && !AppearancePresets.Contains(preset)) throw new StoreException("invalidData");
        WriteAppearance(expectedActiveId, appearance, updatePreset: true, preset);
    }

    // Keep the selected theme guard and retain transparency fields for both save paths.
    private void WriteAppearance(string expectedActiveId, JsonObject appearance, bool updatePreset, string? preset)
    {
        ValidateAppearance(appearance);
        if (Active()?.Id != expectedActiveId) throw new StoreException("activeChanged");
        var preferences = ReadPreferences();
        var themes = (JsonObject)preferences["themes"]!;
        var entry = themes[expectedActiveId] as JsonObject ?? new JsonObject();
        if (appearance.Count == 0) entry.Remove("appearanceOverrides");
        else entry["appearanceOverrides"] = appearance.DeepClone();
        if (updatePreset)
        {
            if (preset == null)
            {
                entry.Remove("appearancePreset");
                entry.Remove("appearancePresetEditable");
            }
            else entry["appearancePreset"] = preset;
        }
        WriteEntry(preferences, themes, entry, expectedActiveId);
    }

    public double? Override(string id) => ReadPreferences()["themes"]?[id]?["transparency"]?.GetValue<double>();

    public double? SurfaceOverride(string id, string surface)
    {
        if (!SurfaceDefaults.ContainsKey(surface)) throw new StoreException("invalidData");
        return ReadPreferences()["themes"]?[id]?["surfaceTransparency"]?[surface]?.GetValue<double>();
    }

    public bool TransparencyEnabled(string id) =>
        ReadPreferences()["themes"]?[id]?["transparencyEnabled"]?.GetValue<bool>() ?? true;

    public bool FollowTheme(string id) =>
        ReadPreferences()["themes"]?[id]?["followTheme"]?.GetValue<bool>() ?? false;

    // Mode switches mask saved slider values; turning a mode off restores them.
    public void SetTransparencyEnabled(string expectedActiveId, bool enabled) =>
        SetMode(expectedActiveId, "transparencyEnabled", enabled ? null : false);

    public void SetFollowTheme(string expectedActiveId, bool follow) =>
        SetMode(expectedActiveId, "followTheme", follow ? true : null);

    private void SetMode(string expectedActiveId, string key, bool? value)
    {
        if (Active()?.Id != expectedActiveId) throw new StoreException("activeChanged");
        var preferences = ReadPreferences();
        var themes = (JsonObject)preferences["themes"]!;
        var entry = themes[expectedActiveId] as JsonObject ?? new JsonObject();
        if (value == null) entry.Remove(key);
        else entry[key] = value.Value;
        WriteEntry(preferences, themes, entry, expectedActiveId);
    }

    // Caller holds the existing per-user Operation and ThemeImport mutexes.
    public void SetTransparency(string expectedActiveId, int? value)
    {
        SetPreference(expectedActiveId, null, value);
    }

    // A null value removes only the named override and keeps the other sliders.
    public void SetSurfaceTransparency(string expectedActiveId, string surface, int? value)
    {
        if (!SurfaceDefaults.ContainsKey(surface)) throw new StoreException("invalidData");
        SetPreference(expectedActiveId, surface, value);
    }

    private void SetPreference(string expectedActiveId, string? surface, int? value)
    {
        if (value is < 0 or > 100) throw new StoreException("invalidData");
        if (Active()?.Id != expectedActiveId) throw new StoreException("activeChanged");
        var preferences = ReadPreferences();
        var themes = (JsonObject)preferences["themes"]!;
        var entry = themes[expectedActiveId] as JsonObject ?? new JsonObject();
        if (surface == null)
        {
            if (value == null) entry.Remove("transparency");
            else entry["transparency"] = value;
        }
        else
        {
            var surfaces = entry["surfaceTransparency"] as JsonObject ?? new JsonObject();
            if (value == null) surfaces.Remove(surface);
            else surfaces[surface] = value;
            if (surfaces.Count == 0) entry.Remove("surfaceTransparency");
            else if (surfaces.Parent == null) entry["surfaceTransparency"] = surfaces;
        }
        // Direct area edits make their result visible immediately.
        entry.Remove("transparencyEnabled");
        entry.Remove("followTheme");
        WriteEntry(preferences, themes, entry, expectedActiveId);
    }

    private void WriteEntry(JsonObject preferences, JsonObject themes, JsonObject entry, string expectedActiveId)
    {
        if (!HasThemeSettings(entry)) themes.Remove(expectedActiveId);
        else if (entry.Parent == null) themes[expectedActiveId] = entry;
        WritePreferences(preferences);
    }

    // Atomically replace the preference file after it passes the size and path checks.
    private void WritePreferences(JsonObject preferences)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(preferences);
        if (bytes.Length > 262144) throw new StoreException("invalidData");
        SafeFiles.CheckPath(Root);
        Directory.CreateDirectory(Root);
        var temporary = Path.Combine(Root, ".theme-preferences-" + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                stream.Write(bytes);
                stream.Flush(true);
            }
            SafeFiles.CheckPath(PreferencesPath);
            File.Move(temporary, PreferencesPath, overwrite: true);
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }

    public void ValidateDeletion(SavedTheme selected)
    {
        var full = Path.GetFullPath(selected.Directory);
        var comparison = OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        if (!string.Equals(Path.GetDirectoryName(full), SavedRoot, comparison) || Path.GetFileName(full).StartsWith('.'))
            throw new StoreException("unsafePath");
        SafeFiles.CheckPath(SavedRoot);
        if (Directory.EnumerateFileSystemEntries(SavedRoot).Any(path =>
            Regex.IsMatch(Path.GetFileName(path), @"^\.theme-replace-[a-f0-9]{32}\.json$")))
            throw new StoreException("recoveryPending");
        SafeFiles.CheckTree(full);
        var current = ReadTheme(full);
        if (current.Id != selected.Id) throw new StoreException("themeChanged");
        var active = Active();
        if (active != null && SameThemeId(active.Id, current.Id)) throw new StoreException("activeTheme");
    }

    public static bool SameThemeId(string first, string second)
    {
        static string Canonical(string id) => id.Equals("preset-gothic-void-crusade", StringComparison.OrdinalIgnoreCase) ? "gothic-void-crusade" : id;
        return string.Equals(Canonical(first), Canonical(second), StringComparison.OrdinalIgnoreCase);
    }

    public static int AuthoredTransparency(string? panel)
    {
        if (panel == null) return 37;
        var value = panel.Trim().ToLowerInvariant();
        double alpha;
        if (Regex.IsMatch(value, "^#(?:[0-9a-f]{4}|[0-9a-f]{8})$", RegexOptions.CultureInvariant))
        {
            var hex = value.Length == 5 ? new string(value[^1], 2) : value[^2..];
            alpha = int.Parse(hex, NumberStyles.HexNumber, CultureInfo.InvariantCulture) / 255d;
        }
        else
        {
            var match = Regex.Match(value, @"^rgba?\([^()]*[,/]\s*([0-9]*\.?[0-9]+%?)\s*\)$", RegexOptions.CultureInvariant);
            if (!match.Success) return 37;
            // A comma rgb() without a fourth component has no authored alpha.
            if (!value.Contains('/') && value.Count(c => c == ',') != 3) return 37;
            var token = match.Groups[1].Value;
            if (!double.TryParse(token.TrimEnd('%'), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out alpha)) return 37;
            if (token.EndsWith('%')) alpha /= 100;
        }
        return alpha is >= 0 and <= 1 ? (int)Math.Round((1 - alpha) * 100, MidpointRounding.AwayFromZero) : 37;
    }
}
