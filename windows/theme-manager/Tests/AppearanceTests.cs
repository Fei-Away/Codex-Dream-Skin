using DreamSkin.ThemeManager;
using System.Text.Json.Nodes;

internal static class AppearanceTests
{
    private static JsonObject Object(string json) => (JsonObject)JsonNode.Parse(json)!;

    public static void Run(ThemeStore store, Action<bool, string> check, Action<Action, string> refuses)
    {
        void Write(JsonObject themes, JsonObject? library = null)
        {
            var data = new JsonObject { ["schemaVersion"] = 1, ["themes"] = themes.DeepClone() };
            if (library != null) data["appearanceProfiles"] = new JsonObject { ["active"] = library.DeepClone() };
            File.WriteAllText(store.PreferencesPath, data.ToJsonString());
        }
        void InvalidDocument(string json, string label)
        {
            File.WriteAllText(store.PreferencesPath, json);
            refuses(() => store.ReadPreferences(), label);
            check(File.ReadAllText(store.PreferencesPath) == json, label + " leaves file intact");
        }
        void InvalidEntry(string json, string label) =>
            InvalidDocument("{\"schemaVersion\":1,\"themes\":{\"active\":" + json + "}}", label);
        void InvalidLibrary(JsonObject library, string label)
        {
            Write(new JsonObject(), library);
            refuses(() => store.ReadPreferences(), label);
        }
        JsonObject Library(params string[] names)
        {
            var profiles = new JsonObject();
            foreach (var name in names) profiles[name] = new JsonObject();
            return new JsonObject { ["profiles"] = profiles };
        }

        foreach (var invalid in new[]
        {
            "{}", "{\"schemaVersion\":true,\"themes\":{}}", "{\"schemaVersion\":null,\"themes\":{}}",
            "{\"schemaVersion\":\"1\",\"themes\":{}}", "{\"schemaVersion\":1,\"themes\":[]}",
            "{\"schemaVersion\":1,\"themes\":{},\"unknown\":true}",
            "{\"schemaVersion\":1,\"themes\":{},\"appearanceProfiles\":null}",
        }) InvalidDocument(invalid, "strict document " + invalid);

        foreach (var invalid in new[]
        {
            "null", "[]", "{}", "{\"appearancePresetEditable\":true}", "{\"unknown\":20}",
            "{\"transparency\":60,\"unknown\":20}", "{\"transparency\":null}",
            "{\"transparency\":true}", "{\"transparency\":\"60\"}", "{\"transparency\":1e400}",
            "{\"transparencyEnabled\":null}", "{\"followTheme\":0}",
            "{\"appearancePreset\":null}", "{\"appearancePreset\":\"unknown\"}",
            "{\"appearancePresetEditable\":1,\"transparency\":60}",
            "{\"surfaceTransparency\":null}", "{\"surfaceTransparency\":{}}",
            "{\"surfaceTransparency\":{\"general\":60}}", "{\"surfaceTransparency\":{\"composer\":true}}",
            "{\"surfaceTransparency\":{\"sidebar\":null}}", "{\"surfaceTransparency\":{\"message\":101}}",
            "{\"appearanceOverrides\":null}", "{\"appearanceOverrides\":{}}",
            "{\"appearanceOverrides\":{\"unknown\":30}}", "{\"appearanceOverrides\":{\"shell\":null}}",
            "{\"appearanceOverrides\":{\"shell\":\"system\"}}", "{\"appearanceOverrides\":{\"composerBlur\":61}}",
            "{\"appearanceOverrides\":{\"menuBlur\":true}}", "{\"appearanceOverrides\":{\"menuTransparency\":-1}}",
            "{\"appearanceOverrides\":{\"overlayOpacity\":null}}", "{\"appearanceOverrides\":{\"borderOpacity\":\"50\"}}",
            "{\"appearanceOverrides\":{\"textColor\":\"#fff\"}}", "{\"appearanceOverrides\":{\"caretColor\":null}}",
            "{\"appearanceOverrides\":{\"accentColor\":\"red\"}}",
        }) InvalidEntry(invalid, "strict entry " + invalid);

        foreach (var invalidComposition in new[] { "{\"imageZoom\":99}", "{\"imageZoom\":201}", "{\"imageFocusX\":-1}", "{\"imageFocusY\":101}", "{\"imageZoom\":\"150\"}" })
            InvalidEntry("{\"appearanceOverrides\":" + invalidComposition + "}", "invalid wallpaper composition");

        var valid = Object("""
            {"active":{"transparency":60,"surfaceTransparency":{"sidebar":0,"message":100,"messageFocused":24.5,"composer":60,"composerFocused":0},
            "transparencyEnabled":false,"followTheme":true,"appearancePreset":"author","appearancePresetEditable":true,
            "appearanceOverrides":{"overlayColor":"#Aa00ff","textColor":"#ffffff","mutedColor":"#c5cbd7","composerColor":"#0d1524",
            "menuColor":"#0d1524","accentColor":"#67DCE7","caretColor":"#96ff00","shell":"auto",
            "overlayOpacity":0,"composerBlur":60,"menuBlur":0,"menuTransparency":100,"borderOpacity":35.5,"imageFocusX":0,"imageFocusY":100,"imageZoom":150.5}}}
            """);
        Write(valid);
        check(JsonNode.DeepEquals(store.ReadPreferences()["themes"], valid), "all local appearance fields round-trip");
        File.WriteAllText(store.PreferencesPath, "{\"schemaVersion\":1.0,\"themes\":{}}");
        check(store.ReadPreferences()["themes"] is JsonObject { Count: 0 }, "numeric schema version matches shared model");

        InvalidLibrary(Object("{}"), "profile map required");
        InvalidLibrary(Object("{\"profiles\":null}"), "null profile map rejected");
        InvalidLibrary(Object("{\"profiles\":{},\"extra\":true}"), "unknown library field rejected");
        InvalidLibrary(Object("{\"profiles\":{\"Name\":null}}"), "null snapshot rejected");
        InvalidLibrary(Object("{\"profiles\":{\"Name\":{\"appearancePreset\":\"author\"}}}"), "preset IDs excluded from snapshots");
        InvalidLibrary(Object("{\"profiles\":{\"Name\":{\"appearancePresetEditable\":true}}}"), "editable marker excluded from snapshots");
        InvalidLibrary(Object("{\"profiles\":{\"Name\":{\"followTheme\":null}}}"), "snapshot null boolean rejected");
        InvalidLibrary(Object("{\"profiles\":{\"Name\":{\"surfaceTransparency\":{}}}}"), "snapshot empty group rejected");
        InvalidLibrary(Object("{\"profiles\":{\"Name\":{}},\"selected\":\"name\"}"), "selection requires exact existing key");
        InvalidLibrary(Object("{\"profiles\":{},\"selected\":null}"), "null selection rejected");
        InvalidLibrary(Library("Name", "name"), "ASCII folded duplicate names rejected");
        foreach (var name in new[] { "", " Name", "Name ", "a\n", "a\u200b", "e\u0301", new string('a', 65), string.Concat(Enumerable.Repeat("😀", 33)) })
            InvalidLibrary(Library(name), "invalid stored profile name " + name);
        InvalidLibrary(Library(Enumerable.Range(0, 33).Select(index => "Profile " + index).ToArray()), "33rd profile rejected");
        var names = Library("ı", "I", "ß", "ẞ", "SS", "é", "É", "中文", string.Concat(Enumerable.Repeat("😀", 32)));
        names["selected"] = "é";
        Write(new JsonObject(), names);
        check(store.ReadAppearanceState("active").Library?["profiles"] is JsonObject { Count: 9 },
            "non-ASCII case variants and 64 UTF16 names stay distinct; empty snapshots allowed");
        Write(new JsonObject(), Library(Enumerable.Range(0, 32).Select(index => "Profile " + index).ToArray()));
        check(store.ReadAppearanceState("active").Library?["profiles"] is JsonObject { Count: 32 }, "32 profiles allowed");
        check(AppearanceProfileSession.NormalizeName("e\u0301") == "é" &&
            !AppearanceProfileSession.IsValidName("e\u0301") && AppearanceProfileSession.IsValidName("é"),
            "UI input normalization and stored NFC validation use built-in Unicode support");
        check(!AppearanceProfileSession.IsValidName(AppearanceProfileSession.NormalizeName(" é ")),
            "normalizing UI input does not silently trim it");

        var catalog = new JsonObject();
        foreach (var id in new[] { "author", "hacker-green", "heavy-frost", "night-glaze", "readability-first", "true-color", "purple-mood" })
            catalog[id] = Object("""
                {"transparency":100,"surfaceTransparency":{"sidebar":90,"message":100,"messageFocused":100,"composer":40,"composerFocused":40},
                "appearanceOverrides":{"overlayColor":"#000000","overlayOpacity":50,"textColor":"#ffffff","mutedColor":"#c5cbd7",
                "accentColor":"#67DCE7","borderOpacity":35,"shell":"dark","composerColor":"#0d1524","menuColor":"#0d1524",
                "composerBlur":9,"menuBlur":9,"menuTransparency":40}}
                """);
        var catalogPath = Path.Combine(store.Root, "appearance-presets.json");
        File.WriteAllText(catalogPath, catalog.ToJsonString());
        catalog = ThemeStore.ReadAppearancePresets(catalogPath);
        check(catalog.Count == 7, "seven complete built-in templates accepted");
        var catalogText = catalog.ToJsonString();
        File.WriteAllText(catalogPath, catalogText.PadRight(64 * 1024));
        check(ThemeStore.ReadAppearancePresets(catalogPath).Count == 7, "64 KiB catalog boundary matches shared reader");
        File.AppendAllText(catalogPath, " ");
        refuses(() => ThemeStore.ReadAppearancePresets(catalogPath), "catalog above 64 KiB rejected");
        var damaged = (JsonObject)catalog.DeepClone();
        damaged["author"]!["surfaceTransparency"]!.AsObject().Remove("sidebar");
        File.WriteAllText(catalogPath, damaged.ToJsonString());
        refuses(() => ThemeStore.ReadAppearancePresets(catalogPath), "incomplete catalog rejected");
        damaged = (JsonObject)catalog.DeepClone();
        damaged["author"]!["appearanceOverrides"]!["menuBlur"] = true;
        File.WriteAllText(catalogPath, damaged.ToJsonString());
        refuses(() => ThemeStore.ReadAppearancePresets(catalogPath), "invalid catalog values rejected");

        AppearanceProfileSession Session(JsonObject? entry = null, JsonObject? library = null) =>
            new(entry ?? new JsonObject(), library, catalog, id => id + " Profile");
        var plain = Object("{\"transparency\":60}");
        var session = Session(plain);
        check(!session.HasChanges && !session.NeedsProfileName && JsonNode.DeepEquals(session.PrepareSave(null).Entry, plain),
            "opening and saving old global 60 preserves its shape");
        check(!Session().PrepareSave(null).Entry.Any(), "opening an empty theme does not choose a preset");
        foreach (var id in catalog.Select(pair => pair.Key))
        {
            session = Session();
            session.SelectPreset(id);
            var saved = session.PrepareSave(null);
            check(saved.Entry.Count == 1 && saved.Entry["appearancePreset"]!.GetValue<string>() == id && saved.Library == null,
                "unedited built-in saves only ID " + id);
            var reopened = Session(saved.Entry);
            check(!reopened.HasChanges && JsonNode.DeepEquals(reopened.PrepareSave(null).Entry, saved.Entry) &&
                reopened.Draft["appearancePresetEditable"]!.GetValue<bool>(), "ID-only preset reopens editable " + id);
        }
        session = Session();
        session.SelectPreset("author");
        session.Draft["surfaceTransparency"]!["composer"] = 42.5;
        check(session.NeedsProfileName, "editing a built-in requires a profile name");
        refuses(() => session.PrepareSave(null), "edited built-in cannot save without name");
        refuses(() => session.PrepareSave(" Name "), "save rejects trim differences");
        var custom = session.PrepareSave("e\u0301");
        check(custom.Library is JsonObject customLibrary && customLibrary["selected"]?.GetValue<string>() == "é" && customLibrary["profiles"]?["é"] != null &&
            custom.Entry["appearancePreset"] == null && custom.Entry["appearancePresetEditable"] == null,
            "native writer normalizes a new profile name to NFC and stores a snapshot");
        session = Session(custom.Entry, custom.Library);
        session.Draft["transparency"] = 55d;
        var updated = session.PrepareSave(null);
        check(updated.Library?["profiles"]?["é"]?["transparency"]?.GetValue<double>() == 55 &&
            custom.Library?["profiles"]?["é"]?["transparency"]?.GetValue<double>() == 100,
            "existing profile saves in place without mutating its input library");
        session.SelectPreset("author");
        var restored = session.PrepareSave(null);
        check(restored.Entry.Count == 1 && restored.Library?["selected"] == null && restored.Library?["profiles"]?["é"] != null,
            "selecting built-in restores catalog without deleting custom profiles");
        session.SelectProfile("é");
        check(session.SelectedPreset == null && session.SelectedProfile == "é", "saved profile can be selected again");
        session = Session(null, Library("Name", "ı", "ß", "é"));
        check(session.NameExists("name") && !session.NameExists("I") && !session.NameExists("SS") && !session.NameExists("É"),
            "profile session shares ASCII-only duplicate comparison");
        session.SelectPreset("author");
        session.Draft["transparency"] = 50d;
        refuses(() => session.PrepareSave("name"), "save cannot create folded duplicate");
        session = Session(null, Library(Enumerable.Range(0, 32).Select(index => "Profile " + index).ToArray()));
        session.SelectPreset("author");
        session.Draft["transparency"] = 50d;
        refuses(() => session.PrepareSave("New"), "new profile cannot exceed limit");
        session.SelectProfile("Profile 0");
        session.Draft["transparency"] = 60d;
        check(session.PrepareSave(null).Library?["profiles"] is JsonObject { Count: 32 }, "existing profile remains editable at limit");

        var inheritance = Object("{\"transparency\":60,\"surfaceTransparency\":{\"composer\":40,\"message\":20}}");
        check(ThemeStore.ResolveTransparency(inheritance, "composerFocused", 35) == (40d, "composer") &&
            ThemeStore.ResolveTransparency(inheritance, "messageFocused", 35) == (20d, "message") &&
            ThemeStore.ResolveTransparency(inheritance, "sidebar", 35) == (60d, "global"), "focused regions inherit normal region before old global");
        inheritance["surfaceTransparency"]!["composerFocused"] = 0;
        check(ThemeStore.ResolveTransparency(inheritance, "composerFocused", 35) == (0d, "composerFocused"), "focused zero is explicit");
        inheritance["followTheme"] = true;
        check(ThemeStore.ResolveTransparency(inheritance, "composer", 35).Source == "theme", "follow mode presents authored shading as inherited");
        inheritance["transparencyEnabled"] = false;
        check(ThemeStore.ResolveTransparency(inheritance, "composer", 35) == (0d, "disabled") &&
            inheritance["surfaceTransparency"]?["composer"]?.GetValue<int>() == 40, "mode masking preserves saved values");
        check(ThemeStore.ResolveTransparency(new JsonObject(), "message", 30).Source == "theme", "no regional override retains theme fallback without materializing a value");

        Write(Object("{\"active\":{\"transparency\":60},\"other\":{\"transparency\":24.5}}"));
        var original = store.ReadAppearanceState("active");
        var latest = store.ReplaceAppearancePreview("active", original.Entry, original.Library, Object("{\"transparency\":40}"));
        check(store.Override("active") == 40 && store.Override("other") == 24.5, "preview updates only its own theme");
        var external = store.ReadPreferences();
        external["themes"]!["other"]!["transparency"] = 70;
        File.WriteAllText(store.PreferencesPath, external.ToJsonString());
        store.ReplaceAppearancePreview("active", latest, original.Library, original.Entry, restoring: true);
        check(store.Override("active") == 60 && store.Override("other") == 70, "cancel preserves unrelated concurrent theme changes");
        latest = store.ReplaceAppearancePreview("active", original.Entry, null, Object("{\"transparency\":40}"));
        store.SetTransparency("active", 80);
        refuses(() => store.ReplaceAppearancePreview("active", latest, null, original.Entry, restoring: true), "cancel refuses changed theme entry");
        check(store.Override("active") == 80, "cancel leaves concurrent same-theme write intact");

        var libraryBefore = Library("Name");
        libraryBefore["selected"] = "Name";
        Write(Object("{\"active\":{\"transparency\":60}}"), libraryBefore);
        original = store.ReadAppearanceState("active");
        var untouched = File.ReadAllText(store.PreferencesPath);
        store.SaveAppearanceState("active", original.Entry, original.Library, original.Entry, original.Library);
        check(File.ReadAllText(store.PreferencesPath) == untouched, "no-op save retains valid library selection without rewriting");
        latest = store.ReplaceAppearancePreview("active", original.Entry, original.Library, Object("{\"transparency\":40}"));
        external = store.ReadPreferences();
        external["appearanceProfiles"]!["active"]!["profiles"]!["Name"]!["transparency"] = 75;
        File.WriteAllText(store.PreferencesPath, external.ToJsonString());
        refuses(() => store.ReplaceAppearancePreview("active", latest, original.Library, original.Entry, restoring: true),
            "cancel compares entire profile library even when selected name stays the same");
        refuses(() => store.SaveAppearanceState("active", latest, original.Library, latest, original.Library), "save refuses changed library");
        refuses(() => store.ReplaceAppearancePreview("active", latest, original.Library, original.Entry), "preview refuses changed library");
        check(store.Override("active") == 40 && store.ReadAppearanceState("active").Library?["profiles"]?["Name"]?["transparency"]?.GetValue<double>() == 75,
            "all editor writes preserve external library ownership");

        Write(new JsonObject());
        original = store.ReadAppearanceState("active");
        latest = store.ReplaceAppearancePreview("active", original.Entry, null, Object("{\"transparency\":0}"));
        store.ReplaceAppearancePreview("active", latest, null, original.Entry, restoring: true);
        check(store.ReadPreferences()["themes"] is JsonObject { Count: 0 }, "cancel removes previously absent entry");
        var themePath = Path.Combine(store.Root, "active-theme", "theme.json");
        var oldTheme = File.ReadAllText(themePath);
        Write(Object("{\"active\":{\"transparency\":60},\"new-active\":{\"transparency\":25}}"));
        original = store.ReadAppearanceState("active");
        latest = store.ReplaceAppearancePreview("active", original.Entry, null, Object("{\"transparency\":40}"));
        File.WriteAllText(themePath, "{\"id\":\"new-active\",\"name\":\"New theme\"}");
        refuses(() => store.ReplaceAppearancePreview("active", latest, null, original.Entry), "preview checks changed active identity");
        refuses(() => store.SaveAppearanceState("active", latest, null, original.Entry, null), "save checks changed active identity");
        store.ReplaceAppearancePreview("active", latest, null, original.Entry, restoring: true);
        check(store.Override("active") == 60 && store.Override("new-active") == 25, "cancel may restore owned inactive preview without changing new active theme");
        File.WriteAllText(themePath, oldTheme);
        Write(new JsonObject());
        refuses(() => store.SaveAppearanceState("active", new JsonObject(), null, Object("{\"transparency\":true}"), null),
            "in-memory boolean cannot masquerade as numeric override");
        store.SaveAppearanceState("active", new JsonObject(), null, custom.Entry, custom.Library);
        var committed = store.ReadAppearanceState("active");
        check(JsonNode.DeepEquals(committed.Entry, custom.Entry) && JsonNode.DeepEquals(committed.Library, custom.Library), "entry and library commit atomically");
        refuses(() => store.SaveAppearanceState("old-active", committed.Entry, committed.Library, committed.Entry, committed.Library), "save checks current active identity");
        store.SaveAppearanceState("active", committed.Entry, committed.Library, new JsonObject(), Library("Empty"));
        check(store.ReadPreferences()["themes"] is JsonObject { Count: 0 } && store.ReadAppearanceState("active").Library?["profiles"]?["Empty"] is JsonObject { Count: 0 },
            "empty theme entries are removed while empty profile snapshots persist");
        Write(new JsonObject());
        store.SetSurfaceTransparency("active", "composer", 0);
        store.SetSurfaceTransparency("active", "message", 100);
        store.SetSurfaceTransparency("active", "composer", null);
        check(store.ReadThemeEntry("active")["surfaceTransparency"] is JsonObject { Count: 1 }, "regional reset preserves sibling override");
        store.SetSurfaceTransparency("active", "message", null);
        check(store.ReadPreferences()["themes"] is JsonObject { Count: 0 }, "last regional reset removes empty group and entry");
        check(!Directory.EnumerateFiles(store.Root, ".theme-preferences-*.tmp").Any(), "appearance writes leave no temporary files");
    }
}
