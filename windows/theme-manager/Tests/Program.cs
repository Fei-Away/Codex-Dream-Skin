using DreamSkin.ThemeManager;
using System.Text.Json.Nodes;

int passed = 0;
void Check(bool condition, string name) { if (!condition) throw new Exception(name); passed++; Console.WriteLine($"PASS {name}"); }
void Refuses(Action action, string name)
{
    try { action(); }
    catch (Exception ex) when (ex is StoreException or System.Text.Json.JsonException or InvalidOperationException or IOException) { passed++; Console.WriteLine($"PASS {name}"); return; }
    throw new Exception($"Did not reject: {name}");
}
string root = Path.Combine(Directory.GetCurrentDirectory(), "windows", "theme-manager", ".test-data-" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(root);
void Theme(string directory, string id, string name = "Theme", int? general = null)
{
    Directory.CreateDirectory(directory);
    var surfaces = new JsonObject { ["sidebar"] = 26 };
    if (general.HasValue) surfaces["general"] = general.Value;
    File.WriteAllText(Path.Combine(directory, "theme.json"), new JsonObject { ["id"] = id, ["name"] = name,
        ["colors"] = new JsonObject { ["panel"] = "rgba(10,20,30,0.65)" },
        ["surfaceTransparency"] = surfaces }.ToJsonString());
}
try
{
    var store = new ThemeStore(root);
    string active = Path.Combine(root, "active-theme"), saved = Path.Combine(store.SavedRoot, "saved");
    Theme(active, "active"); Theme(saved, "saved", "中文主题", 35);
    Check(store.Active()?.AuthoredTransparency == 37 && store.List().Any(theme => theme.Id == "saved" && theme.AuthoredTransparency == 35),
        "general background defaults to 37 unless the theme declares it");
    Check(store.Active()?.AuthoredSurfaces["composer"] == 37 && store.Active()?.AuthoredSurfaces["sidebar"] == 26 &&
        store.Active()?.AuthoredSurfaces["message"] == 37 && store.Active()?.AuthoredSurfaces["messageFocused"] == 37 &&
        store.Active()?.AuthoredSurfaces["composerFocused"] == 37, "authored surface and independent defaults");
    Check(store.Override("active") == null, "missing preference follows theme");
    Check(ThemeStore.AuthoredTransparency("#fff8") == 47 && ThemeStore.AuthoredTransparency("#ffffff00") == 100, "hex alpha");
    Check(ThemeStore.AuthoredTransparency("rgba(1 2 3 / 70%)") == 30 && ThemeStore.AuthoredTransparency("rgb(1 2 3 / .4)") == 60, "slash and percentage alpha");
    Check(ThemeStore.AuthoredTransparency("rgb(1, 2, 3)") == 37 && ThemeStore.AuthoredTransparency(null) == 37, "opaque or absent authored color defaults to 37");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"custom\":true,\"themes\":{\"other\":{\"transparency\":24.5,\"extra\":\"keep\"}}}");
    store.SetTransparency("active", 0);
    Check(store.Override("active") == 0 && store.Override("other") == 24.5, "zero override and other themes preserved");
    Check(store.ReadPreferences()["custom"]!.GetValue<bool>() && store.ReadPreferences()["themes"]!["other"]!["extra"]!.GetValue<string>() == "keep", "unknown fields preserved");
    store.SetTransparency("active", 100); Check(store.Override("active") == 100, "full transparency override");
    store.SetSurfaceTransparency("active", "composer", 45);
    store.SetSurfaceTransparency("active", "sidebar", 0);
    store.SetSurfaceTransparency("active", "messageFocused", 73);
    store.SetSurfaceTransparency("active", "composerFocused", 12);
    Check(store.SurfaceOverride("active", "composer") == 45 && store.SurfaceOverride("active", "sidebar") == 0 &&
        store.SurfaceOverride("active", "message") == null && store.SurfaceOverride("active", "messageFocused") == 73 &&
        store.SurfaceOverride("active", "composerFocused") == 12, "independent focus surface overrides");
    store.SetTransparencyEnabled("active", false);
    store.SetFollowTheme("active", true);
    Check(!store.TransparencyEnabled("active") && store.FollowTheme("active") &&
        store.Override("active") == 100 && store.SurfaceOverride("active", "composer") == 45 &&
        store.SurfaceOverride("active", "messageFocused") == 73,
        "modes mask without erasing slider overrides");
    store.SetFollowTheme("active", false);
    store.SetTransparencyEnabled("active", true);
    Check(store.TransparencyEnabled("active") && !store.FollowTheme("active") &&
        store.SurfaceOverride("active", "composer") == 45, "mode exit restores slider overrides");
    store.SetTransparency("active", null); Check(store.Override("active") == null && store.Override("other") == 24.5, "follow removes only selected override");
    Check(store.SurfaceOverride("active", "composer") == 45, "overall follow retains surface overrides");
    store.SetSurfaceTransparency("active", "composer", null);
    Check(store.SurfaceOverride("active", "composer") == null && store.SurfaceOverride("active", "sidebar") == 0,
        "surface follow retains other surface");
    store.SetSurfaceTransparency("active", "sidebar", null);
    store.SetSurfaceTransparency("active", "messageFocused", null);
    store.SetSurfaceTransparency("active", "composerFocused", null);
    Check(store.ReadPreferences()["themes"]?["active"] == null, "last follow removes empty theme entry");
    Check(store.AppearanceOverrides("active").Count == 0, "missing appearance uses theme defaults");
    store.SetAppearanceOverrides("active", new JsonObject
    {
        ["overlayColor"] = "#17191F", ["overlayOpacity"] = 35, ["textColor"] = "#F3F4F6",
        ["mutedColor"] = "#CFD3DA", ["composerBlur"] = 0, ["menuBlur"] = 16,
    });
    store.SetTransparency("active", 50);
    var appearance = store.AppearanceOverrides("active");
    Check(appearance["overlayColor"]?.GetValue<string>() == "#17191F" &&
        appearance["composerBlur"]?.GetValue<double>() == 0 && appearance["menuBlur"]?.GetValue<double>() == 16 &&
        store.AppearanceOverrides("other").Count == 0, "appearance overrides retain explicit zero and are per theme");
    Refuses(() => store.SetAppearanceOverrides("active", new JsonObject { ["textColor"] = "#1234" }), "invalid appearance color refused");
    Refuses(() => store.SetAppearanceOverrides("active", new JsonObject { ["menuBlur"] = 61 }), "out of range blur refused");
    Refuses(() => store.SetAppearanceOverrides("active", new JsonObject { ["overlayOpacity"] = "35" }), "non-numeric opacity refused");
    Refuses(() => store.SetAppearanceOverrides("old-active", appearance), "appearance edit for a changed theme refused");
    appearance.Remove("textColor");
    store.SetAppearanceOverrides("active", appearance);
    Check(store.AppearanceOverrides("active")["textColor"] == null && store.Override("active") == 50 &&
        store.AppearanceOverrides("active")["overlayOpacity"]?.GetValue<double>() == 35, "appearance reset preserves other overrides");
    store.SetTransparency("active", null);
    Check(store.AppearanceOverrides("active").Count == 5, "clearing transparency retains appearance-only theme entry");
    store.SetAppearanceOverrides("active", new JsonObject());
    Check(store.ReadPreferences()["themes"]?["active"] == null, "appearance reset removes empty theme entry");
    var presets = new[] { "author", "hacker-green", "heavy-frost", "night-glaze", "readability-first", "true-color", "purple-mood" };
    foreach (var preset in presets)
    {
        store.SetAppearance("active", new JsonObject(), preset);
        Check(store.AppearancePreset("active") == preset && store.AppearancePreset("other") == null &&
            store.AppearanceOverrides("active").Count == 0, $"appearance preset {preset} persists per theme by itself");
    }
    store.SetSurfaceTransparency("active", "composer", 68);
    store.SetTransparencyEnabled("active", false);
    store.SetFollowTheme("active", true);
    store.SetAppearance("active", appearance, "author");
    Check(store.AppearancePreset("active") == "author" && store.AppearanceOverrides("active").Count == 5 &&
        store.SurfaceOverride("active", "composer") == 68 && !store.TransparencyEnabled("active") &&
        store.FollowTheme("active"), "switching presets retains manual appearance and transparency settings");
    store.SetAppearanceOverrides("active", appearance);
    Check(store.AppearancePreset("active") == "author", "manual appearance write preserves preset selection");
    Refuses(() => store.SetAppearance("active", appearance, "unknown"), "unknown preset ID refused");
    Refuses(() => store.SetAppearance("old-active", appearance, "true-color"), "preset update for a changed theme refused");
    store.SetAppearance("active", appearance, null);
    Check(store.AppearancePreset("active") == null && store.AppearanceOverrides("active").Count == 5 &&
        store.SurfaceOverride("active", "composer") == 68 && !store.TransparencyEnabled("active") &&
        store.FollowTheme("active"), "returning to custom retains appearance and transparency settings");
    store.SetSurfaceTransparency("active", "composer", null);
    store.SetAppearance("active", new JsonObject(), "true-color");
    store.SetAppearance("active", new JsonObject(), null);
    Check(store.ReadPreferences()["themes"]?["active"] == null, "clearing last preset removes empty theme entry");
    var catalog = ThemeStore.ReadAppearancePresets(Path.Combine("windows", "assets", "appearance-presets.json"));
    store.SetAppearance("active", appearance, "author");
    var original = store.ReadThemeEntry("active");
    var draft = (JsonObject)catalog["heavy-frost"]!.DeepClone();
    draft["appearancePreset"] = "heavy-frost";
    draft["appearancePresetEditable"] = true;
    var preview = store.ReplaceAppearancePreview("active", original, draft);
    Check(JsonNode.DeepEquals(preview, store.ReadThemeEntry("active")) &&
        store.AppearancePreset("active") == "heavy-frost" && preview["appearancePresetEditable"]?.GetValue<bool>() == true &&
        preview["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 36, "live preset preview writes editable settings");
    draft["appearanceOverrides"]!.AsObject().Remove("overlayColor");
    preview = store.ReplaceAppearancePreview("active", preview, draft);
    Check(store.AppearanceOverrides("active")["overlayColor"] == null, "clearing a preset value stays cleared");
    var invalid = (JsonObject)draft.DeepClone();
    invalid["appearanceOverrides"]!["shell"] = "surprise";
    Refuses(() => store.ReplaceAppearancePreview("active", preview, invalid), "invalid shell override refused");
    Theme(active, "new-active");
    Refuses(() => store.ReplaceAppearancePreview("active", preview, draft), "live preview refuses an inactive theme");
    store.SetTransparency("new-active", 44);
    store.ReplaceAppearancePreview("active", preview, original, restoring: true);
    Check(JsonNode.DeepEquals(store.ReadThemeEntry("active"), original) && store.Override("new-active") == 44,
        "cancel rolls back the previous theme without changing the newly active theme");
    Theme(active, "active");
    preview = store.ReplaceAppearancePreview("active", original, draft);
    store.SetTransparency("active", 70);
    Refuses(() => store.ReplaceAppearancePreview("active", preview, original, restoring: true),
        "cancel cannot overwrite a newer edit to the same entry");
    Check(store.Override("active") == 70 && store.AppearancePreset("active") == "heavy-frost", "newer edit survives cancel");
    var profileRoot = Path.Combine(root, "profiles");
    var profileStore = new ThemeStore(profileRoot);
    Theme(Path.Combine(profileRoot, "active-theme"), "active");
    var otherLibrary = new JsonObject { ["profiles"] = new JsonObject { ["Other profile"] = new JsonObject() } };
    var missing = profileStore.ReadAppearanceState("active");
    Check(missing.Entry.Count == 0 && missing.Library == null, "older or missing preferences have no profile library");

    var profileEditor = new AppearanceProfileSession(missing.Entry, missing.Library, catalog, _ => "True color Profile");
    profileEditor.SelectPreset("true-color");
    Check(!profileEditor.NeedsProfileName && profileEditor.PrepareSave(null).Entry.Count == 1,
        "selecting an untouched preset saves its immutable catalog ID");
    profileEditor.Draft["appearanceOverrides"]!["composerBlur"] = 6d;
    Check(profileEditor.NeedsProfileName && profileEditor.SuggestName() == "True color Profile", "edited preset suggests a name");
    var previewedProfile = profileStore.ReplaceAppearancePreview("active", missing.Entry, profileEditor.Draft);
    Check(profileStore.ReadAppearanceState("active").Library == null, "live preview never writes a profile");
    var firstProfile = profileEditor.PrepareSave(profileEditor.SuggestName());
    profileStore.SaveAppearanceState("active", previewedProfile, missing.Library, firstProfile.Entry, firstProfile.Library);
    var savedProfile = profileStore.ReadAppearanceState("active");
    Check(savedProfile.Entry["appearancePreset"] == null &&
        savedProfile.Library?["selected"]?.GetValue<string>() == "True color Profile" &&
        savedProfile.Library?["profiles"]?["True color Profile"]?["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 6,
        "Save As materializes customized values and selects the custom profile atomically");
    Refuses(() => profileStore.SaveAppearanceState("active", savedProfile.Entry, missing.Library,
        firstProfile.Entry, firstProfile.Library), "a newer profile library survives a stale save");
    var mismatched = (JsonObject)savedProfile.Entry.DeepClone();
    mismatched["appearanceOverrides"]!["composerBlur"] = 11d;
    Refuses(() => profileStore.SaveAppearanceState("active", savedProfile.Entry, savedProfile.Library,
        mismatched, savedProfile.Library), "Save cannot select a profile whose values differ from the active entry");

    profileEditor = new AppearanceProfileSession(savedProfile.Entry, savedProfile.Library, catalog, _ => "True color Profile");
    profileEditor.SelectPreset("purple-mood");
    var purple = profileEditor.PrepareSave(null);
    profileStore.SaveAppearanceState("active", savedProfile.Entry, savedProfile.Library, purple.Entry, purple.Library);
    var purpleState = profileStore.ReadAppearanceState("active");
    profileEditor = new AppearanceProfileSession(purpleState.Entry, purpleState.Library, catalog, _ => "True color Profile");
    profileEditor.SelectPreset("true-color");
    Check(profileEditor.Draft["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 18,
        "selecting True color loads the original preset instead of overwriting it");
    profileEditor.Draft["appearanceOverrides"]!["composerBlur"] = 8d;
    Check(profileEditor.SuggestName() == "True color Profile 2" && profileEditor.NameExists("TRUE COLOR PROFILE"),
        "existing names are case-insensitive and the suggested suffix increments");
    Refuses(() => profileEditor.PrepareSave("TRUE COLOR PROFILE"), "Save As does not overwrite an existing profile name");
    profileEditor.SelectProfile("True color Profile");
    Check(profileEditor.Draft["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 6 &&
        !profileEditor.NeedsProfileName, "returning from Purple Mood restores the named settings");
    profileEditor.Draft["appearanceOverrides"]!["composerBlur"] = 9d;
    var edited = profileEditor.PrepareSave(null);
    Check(edited.Library?["profiles"]?["True color Profile"]?["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 9 &&
        purpleState.Library?["profiles"]?["True color Profile"]?["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 6,
        "editing a custom profile updates its snapshot only on save");
    profileEditor.Detach();
    var detached = profileEditor.PrepareSave(null);
    Check(detached.Library?["selected"] == null &&
        detached.Library?["profiles"]?["True color Profile"]?["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 6,
        "detaching a custom profile retains its saved values");
    previewedProfile = profileStore.ReplaceAppearancePreview("active", purpleState.Entry, profileEditor.Draft);
    profileStore.ReplaceAppearancePreview("active", previewedProfile, purpleState.Entry, restoring: true);
    Check(JsonNode.DeepEquals(profileStore.ReadAppearanceState("active").Library, purpleState.Library),
        "canceling keeps the profile snapshot and selection unchanged");

    var legacy = (JsonObject)catalog["true-color"]!.DeepClone();
    legacy["appearancePreset"] = "true-color";
    legacy["appearancePresetEditable"] = true;
    legacy["appearanceOverrides"]!["composerBlur"] = 12d;
    profileEditor = new AppearanceProfileSession(legacy, purpleState.Library, catalog, _ => "True color Profile");
    Check(profileEditor.SelectedProfile == "True color Profile 2", "legacy customized preset gets its own profile");
    profileEditor.SelectPreset("purple-mood");
    var migrated = profileEditor.PrepareSave(null);
    Check(migrated.Library?["profiles"]?["True color Profile 2"]?["appearanceOverrides"]?["composerBlur"]?.GetValue<double>() == 12 &&
        migrated.Library?["selected"] == null, "switching away preserves the migrated legacy profile");
    profileStore.SaveAppearanceState("active", purpleState.Entry, purpleState.Library, migrated.Entry, migrated.Library);
    var newState = profileStore.ReadAppearanceState("active");
    var invalidLibrary = (JsonObject)otherLibrary.DeepClone();
    invalidLibrary["selected"] = "missing";
    Refuses(() => profileStore.SaveAppearanceState("active", newState.Entry, newState.Library, newState.Entry, invalidLibrary),
        "a profile selection must reference an exact saved name");
    invalidLibrary = (JsonObject)otherLibrary.DeepClone();
    invalidLibrary["profiles"]!["other profile"] = new JsonObject();
    Refuses(() => profileStore.SaveAppearanceState("active", newState.Entry, newState.Library, newState.Entry, invalidLibrary),
        "stored profile names cannot differ only by case");
    invalidLibrary = (JsonObject)otherLibrary.DeepClone();
    invalidLibrary["profiles"]!["Wrong format"] = new JsonObject { ["appearancePreset"] = "author" };
    Refuses(() => profileStore.SaveAppearanceState("active", newState.Entry, newState.Library, newState.Entry, invalidLibrary),
        "stored profiles cannot contain a built-in preset reference");
    Check(JsonNode.DeepEquals(profileStore.ReadAppearanceState("active").Library, newState.Library) &&
        profileStore.ReadAppearanceState("another").Library == null, "invalid saves and other themes leave the profile library intact");
    Check(AppearanceProfileSession.IsValidName(new string('a', 64)) &&
        !AppearanceProfileSession.IsValidName(new string('a', 65)) &&
        !AppearanceProfileSession.IsValidName(" Name") && !AppearanceProfileSession.IsValidName("Name\u202E"),
        "profile names are bounded and reject edge whitespace and invisible format controls");
    Refuses(() => store.SetTransparency("active", 101), "out of range override");
    Refuses(() => store.SetSurfaceTransparency("active", "message", 101), "out of range surface override");
    Refuses(() => store.SetSurfaceTransparency("active", "messageFocused", 101), "out of range focused override");
    Refuses(() => store.SetSurfaceTransparency("active", "unknown", 20), "unknown surface refused");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"followTheme\":1}}}");
    Refuses(() => store.SetTransparency("active", 40), "invalid follow mode refused");
    Refuses(() => store.SetTransparency("old-active", 50), "changed active theme is not written");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":2,\"themes\":{}}");
    var before = File.ReadAllText(store.PreferencesPath);
    Refuses(() => store.SetTransparency("active", 40), "unknown schema refused");
    Check(File.ReadAllText(store.PreferencesPath) == before, "invalid preferences not overwritten");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"transparency\":-1}}}");
    Refuses(() => store.SetTransparency("active", 40), "invalid other theme preference refused");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"surfaceTransparency\":{\"message\":101}}}}");
    Refuses(() => store.SetTransparency("active", 40), "invalid other theme surface preference refused");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"surfaceTransparency\":{\"unknown\":20}}}}");
    Refuses(() => store.SetTransparency("active", 40), "unknown surface preference refused");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"appearanceOverrides\":{\"unknown\":20}}}}");
    Refuses(() => store.SetTransparency("active", 40), "unknown appearance preference refused");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"appearancePreset\":\"none\"}}}");
    Refuses(() => store.SetTransparency("active", 40), "unknown stored appearance preset refused");
    File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1,\"themes\":{\"bad\":{\"appearancePreset\":42}}}");
    Refuses(() => store.SetTransparency("active", 40), "wrong type of stored appearance preset refused");
    File.WriteAllText(store.PreferencesPath, new string(' ', 262145));
    Refuses(() => store.ReadPreferences(), "oversized preference file");
    File.Delete(store.PreferencesPath);
    var selection = store.List().Single();
    Check(selection.Name == "中文主题", "saved theme unicode name");
    store.ValidateDeletion(selection); Check(Directory.Exists(saved), "inactive deletion validates without mutation");
    Refuses(() => store.ValidateDeletion(selection with { Directory = active }), "outside library deletion");
    Refuses(() => store.ValidateDeletion(selection with { Directory = Path.Combine(saved, "..", "..", "active-theme") }), "path traversal deletion");
    Theme(saved, "active"); Refuses(() => store.ValidateDeletion(ThemeStore.ReadTheme(saved)), "active theme deletion");
    Theme(saved, "ACTIVE"); Refuses(() => store.ValidateDeletion(ThemeStore.ReadTheme(saved)), "active theme ID ignores case");
    Theme(active, "preset-gothic-void-crusade"); Theme(saved, "GOTHIC-VOID-CRUSADE");
    Refuses(() => store.ValidateDeletion(ThemeStore.ReadTheme(saved)), "active Gothic preset alias");
    Theme(active, "active");
    Theme(saved, "replacement"); Refuses(() => store.ValidateDeletion(selection), "replaced selected theme");
    Theme(saved, "saved");
    File.WriteAllText(Path.Combine(active, "theme.json"), "{"); Refuses(() => store.ValidateDeletion(selection), "invalid active state deletion");
    File.Delete(Path.Combine(active, "theme.json")); store.ValidateDeletion(selection); Check(Directory.Exists(saved), "never-applied saved theme may be deleted");
    Theme(active, "active");
    var hidden = Path.Combine(store.SavedRoot, ".backup"); Theme(hidden, "backup");
    Refuses(() => store.ValidateDeletion(ThemeStore.ReadTheme(hidden)), "transaction backup deletion");
    Check(store.List().Count == 1, "hidden transaction directories not listed");
    var journal = Path.Combine(store.SavedRoot, ".theme-replace-" + new string('a', 32) + ".json");
    File.WriteAllText(journal, "{}");
    Refuses(() => store.ValidateDeletion(selection), "unfinished import recovery blocks deletion");
    File.Delete(journal);
    // Symlink creation on Windows requires Developer Mode or elevation; junction tests run separately on Windows.
    if (!OperatingSystem.IsWindows())
    {
        string link = Path.Combine(saved, "redirect");
        Directory.CreateSymbolicLink(link, active);
        Refuses(() => store.ValidateDeletion(selection), "nested redirected deletion");
        Directory.Delete(link);
        string alias = Path.Combine(store.SavedRoot, "alias");
        Directory.CreateSymbolicLink(alias, active);
        Refuses(() => store.ValidateDeletion(selection with { Directory = alias }), "saved directory symlink");
        Directory.Delete(alias);
        File.CreateSymbolicLink(store.PreferencesPath, Path.Combine(active, "theme.json"));
        Refuses(() => store.SetTransparency("active", 40), "redirected preferences write");
        File.Delete(store.PreferencesPath);
    }
    Check(!Directory.EnumerateFiles(root, ".theme-preferences-*.tmp").Any(), "atomic write leaves no temporary files");
    Console.WriteLine($"{passed} checks passed.");
}
finally { Directory.Delete(root, recursive: true); }
