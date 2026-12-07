using System.Globalization;
using System.Text;
using System.Text.Json.Nodes;

namespace DreamSkin.ThemeManager;

public sealed class AppearanceProfileSession
{
    public const int MaxProfiles = 32;
    public const int MaxNameLength = 64;

    private readonly JsonObject catalog;
    private readonly JsonObject profiles;
    private readonly Func<string, string> profileBaseName;
    private readonly JsonObject originalEntry;
    private readonly JsonObject? originalLibrary;
    private readonly JsonObject initialDraft;
    private readonly string? initialProfile;

    public JsonObject Draft { get; }
    public string? SelectedProfile { get; private set; }
    public string? SelectedPreset => Draft["appearancePreset"]?.GetValue<string>();
    public IEnumerable<string> ProfileNames => profiles.Select(profile => profile.Key);
    public bool ProfileLimitReached => profiles.Count >= MaxProfiles;

    public AppearanceProfileSession(JsonObject entry, JsonObject? library, JsonObject catalog,
        Func<string, string> profileBaseName)
    {
        this.catalog = (JsonObject)catalog.DeepClone();
        this.profileBaseName = profileBaseName;
        originalEntry = (JsonObject)entry.DeepClone();
        originalLibrary = (JsonObject?)library?.DeepClone();
        Draft = (JsonObject)entry.DeepClone();
        profiles = library?["profiles"]?.DeepClone() as JsonObject ?? new JsonObject();
        SelectedProfile = library?["selected"]?.GetValue<string>();
        if (SelectedPreset is string preset)
        {
            SelectedProfile = null;
            if (Draft["appearancePresetEditable"]?.GetValue<bool>() != true) SelectPreset(preset);
        }
        initialDraft = (JsonObject)Draft.DeepClone();
        initialProfile = SelectedProfile;
    }

    public bool HasChanges => !JsonNode.DeepEquals(Draft, initialDraft) || SelectedProfile != initialProfile;

    public bool NeedsProfileName => HasChanges && SelectedPreset is string preset &&
        !JsonNode.DeepEquals(ThemeStore.AppearanceSettingsSnapshot(Draft), catalog[preset]);

    public void SelectPreset(string id)
    {
        if (catalog[id] is not JsonObject preset) throw new StoreException("invalidData");
        ThemeStore.CopyAppearanceSettings(preset, Draft);
        SelectedProfile = null;
        Draft["appearancePreset"] = id;
        Draft["appearancePresetEditable"] = true;
    }

    public void SelectProfile(string name)
    {
        if (profiles[name] is not JsonObject profile) throw new StoreException("invalidData");
        ThemeStore.CopyAppearanceSettings(profile, Draft);
        Detach();
        SelectedProfile = name;
    }

    public void Detach()
    {
        SelectedProfile = null;
        Draft.Remove("appearancePreset");
        Draft.Remove("appearancePresetEditable");
    }

    public static bool IsValidName(string name) => name.Length is > 0 and <= MaxNameLength &&
        string.Equals(name, name.Trim(), StringComparison.Ordinal) && name.IsNormalized(NormalizationForm.FormC) && !name.EnumerateRunes()
            .Any(rune => Rune.GetUnicodeCategory(rune) is UnicodeCategory.Control or UnicodeCategory.Format);

    public static string FoldName(string name) => string.Concat(name.Select(character =>
        character is >= 'A' and <= 'Z' ? (char)(character + ('a' - 'A')) : character));

    public static string NormalizeName(string name) => name.Normalize(NormalizationForm.FormC);

    public bool NameExists(string name) => ProfileNames.Any(existing => FoldName(existing) == FoldName(name));

    public string SuggestName()
    {
        var stem = profileBaseName(SelectedPreset!);
        var candidate = stem;
        for (var number = 2; NameExists(candidate); number++)
            candidate = $"{stem} {number}";
        return candidate;
    }

    public (JsonObject Entry, JsonObject? Library) PrepareSave(string? newProfileName)
    {
        if (!HasChanges)
            return ((JsonObject)originalEntry.DeepClone(), (JsonObject?)originalLibrary?.DeepClone());
        if (newProfileName != null) newProfileName = NormalizeName(newProfileName);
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
