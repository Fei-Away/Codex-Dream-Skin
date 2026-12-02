using System.Globalization;
using System.Text;
using System.Text.Json.Nodes;

namespace DreamSkin.ThemeManager;

/// <summary>Edits one theme's profile selection and prepares a save without writing preview data into its library.</summary>
public sealed class AppearanceProfileSession
{
    public const int MaxProfiles = 32;
    public const int MaxNameLength = 64;

    private readonly JsonObject catalog;
    private readonly JsonObject profiles;
    private readonly Func<string, string> profileBaseName;

    public JsonObject Draft { get; }
    public string? SelectedProfile { get; private set; }
    public string? SelectedPreset => Draft["appearancePreset"]?.GetValue<string>();
    public IEnumerable<string> ProfileNames => profiles.Select(profile => profile.Key);
    public bool ProfileLimitReached => profiles.Count >= MaxProfiles;

    // Preserve older customized presets as named snapshots on the next successful save.
    public AppearanceProfileSession(JsonObject entry, JsonObject? library, JsonObject catalog,
        Func<string, string> profileBaseName)
    {
        this.catalog = catalog;
        this.profileBaseName = profileBaseName;
        Draft = (JsonObject)entry.DeepClone();
        profiles = library?["profiles"]?.DeepClone() as JsonObject ?? new JsonObject();
        SelectedProfile = library?["selected"]?.GetValue<string>();
        if (SelectedPreset is not string preset) return;
        SelectedProfile = null;
        if (Draft["appearancePresetEditable"]?.GetValue<bool>() != true)
        {
            SelectPreset(preset);
        }
        else if (NeedsProfileName && !ProfileLimitReached)
        {
            var name = SuggestName();
            profiles[name] = ThemeStore.AppearanceSettingsSnapshot(Draft);
            Detach();
            SelectedProfile = name;
        }
    }

    // Only an edited built-in template needs Save As. It remains editable during preview.
    public bool NeedsProfileName => SelectedPreset is string preset &&
        !JsonNode.DeepEquals(ThemeStore.AppearanceSettingsSnapshot(Draft), catalog[preset]);

    // Restore an immutable built-in template and use its editable values for preview.
    public void SelectPreset(string id)
    {
        ThemeStore.CopyAppearanceSettings((JsonObject)catalog[id]!, Draft);
        SelectedProfile = null;
        Draft["appearancePreset"] = id;
        Draft["appearancePresetEditable"] = true;
    }

    // Load a detached snapshot so preview edits cannot mutate the last saved profile.
    public void SelectProfile(string name)
    {
        ThemeStore.CopyAppearanceSettings((JsonObject)profiles[name]!, Draft);
        Detach();
        SelectedProfile = name;
    }

    // Clear the selection while retaining the current controls as unnamed settings.
    public void Detach()
    {
        SelectedProfile = null;
        Draft.Remove("appearancePreset");
        Draft.Remove("appearancePresetEditable");
    }

    // Check a profile name after the UI has trimmed leading and trailing whitespace.
    public static bool IsValidName(string name) => name.Length is > 0 and <= MaxNameLength &&
        string.Equals(name, name.Trim(), StringComparison.Ordinal) && !name.EnumerateRunes()
            .Any(rune => Rune.GetUnicodeCategory(rune) is UnicodeCategory.Control or UnicodeCategory.Format);

    // Prevent ambiguous choices without restricting names to any particular language.
    public bool NameExists(string name) => ProfileNames.Contains(name, StringComparer.OrdinalIgnoreCase);

    // Suggest the base name or the first unused numbered variant.
    public string SuggestName()
    {
        var stem = profileBaseName(SelectedPreset!);
        var candidate = stem;
        for (var number = 2; NameExists(candidate); number++)
            candidate = $"{stem} {number}";
        return candidate;
    }

    // Return the active settings and the profile library to save in one atomic transaction.
    public (JsonObject Entry, JsonObject? Library) PrepareSave(string? newProfileName)
    {
        var entry = (JsonObject)Draft.DeepClone();
        var savedProfiles = (JsonObject)profiles.DeepClone();
        var selected = SelectedProfile;
        if (NeedsProfileName)
        {
            if (newProfileName == null || !IsValidName(newProfileName) ||
                NameExists(newProfileName) || ProfileLimitReached) throw new StoreException("invalidData");
            selected = newProfileName;
            entry.Remove("appearancePreset");
            entry.Remove("appearancePresetEditable");
        }
        else if (SelectedPreset != null)
        {
            // Persist only the built-in ID. Future catalog updates still apply to this choice.
            ThemeStore.CopyAppearanceSettings(new JsonObject(), entry);
            entry.Remove("appearancePresetEditable");
        }
        if (selected != null) savedProfiles[selected] = ThemeStore.AppearanceSettingsSnapshot(entry);
        if (savedProfiles.Count == 0) return (entry, null);
        var library = new JsonObject { ["profiles"] = savedProfiles };
        if (selected != null) library["selected"] = selected;
        return (entry, library);
    }
}
