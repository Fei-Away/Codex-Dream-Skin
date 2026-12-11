using DreamSkin.ThemeManager;
using System.Text;

internal static class ThemePartStylesTests
{
    internal static void Run(ThemeStore store, Action<bool, string> check, Action<Action, string> refuses)
    {
        check(SafeCSSPart.All.Count == 19 && SafeCSSPart.All.Select(part => part.Id).Distinct().Count() == 19, "19 unique public Safe CSS parts");
        const string css = "/* author comment */\n[data-ds-part=\"root\"] { background-color: var(--ds-theme-color-background); }\n[data-ds-part=\"sidebar\"]:hover { color: var(--ds-theme-color-text); border-radius: 12px; }\n";
        var doc = SafeCSSDocument.Parse(css) ?? throw new Exception("CSS parse failed");
        check(doc.Serialize() == css, "Safe CSS round trip preserves author bytes");
        check(!doc.IsCustomized("root") && doc.IsCustomized("sidebar"), "root boilerplate stays default");
        doc.Set("sidebar", SafeCSSState.Hover, "border-radius", "20px");
        check(doc.Serialize().Contains("/* author comment */", StringComparison.Ordinal) && doc.Value("sidebar", SafeCSSState.Hover, "color") == "var(--ds-theme-color-text)" && doc.Value("sidebar", SafeCSSState.Hover, "border-radius") == "20px", "part edit preserves authored tokens and comments");
        check(SafeCSSDocument.Parse(doc.Serialize())?.Serialize() == doc.Serialize(), "edited CSS round trip");
        foreach (var part in SafeCSSPart.All)
            foreach (var state in Enum.GetValues<SafeCSSState>()) doc.Set(part.Id, state, "border-radius", "8px");
        check(doc.Rules.Select(rule => (rule.Part, rule.State)).Distinct().Count() == 57, "all 19 parts and three states serialize");
        foreach (var (property, lower, upper, bad) in new[]
        {
            ("opacity", "0.65", "1", "0.64"), ("backdrop-filter", "blur(0px)", "blur(30px)", "blur(31px)"),
            ("border-radius", "0px", "28px", "29px"), ("border-width", "0px", "4px", "5px"), ("font-size", "12px", "20px", "11px")
        })
        {
            doc.Set("root", SafeCSSState.Normal, property, lower); doc.Set("root", SafeCSSState.Normal, property, upper);
            check(doc.Value("root", SafeCSSState.Normal, property) == upper, property + " accepts legal boundaries");
            refuses(() => doc.Set("root", SafeCSSState.Normal, property, bad), property + " rejects illegal boundary");
        }
        foreach (var invalid in new[] { "body { color: red; }", "[data-ds-part=\"unknown\"] { opacity: 1; }", "@import 'x';", "/* unfinished", "[data-ds-part=\"root\"] { broken }" })
            check(SafeCSSDocument.Parse(invalid) == null, "uneditable syntax remains raw");
        var comments = SafeCSSDocument.Parse("/* [data-ds-part=\"sidebar\"] { border-radius: 3px; } */\n[data-ds-part=\"sidebar\"] { color: #ffffff; }")!;
        comments.Set("sidebar", SafeCSSState.Normal, "border-radius", "16px");
        check(comments.Serialize().StartsWith("/* [data-ds-part=\"sidebar\"] { border-radius: 3px; } */", StringComparison.Ordinal) && comments.Value("sidebar", SafeCSSState.Normal, "border-radius") == "16px", "comments cannot intercept visual edits");
        var reset = SafeCSSDocument.Parse("[data-ds-part=\"sidebar\"] { border-radius: 4px; }")!;
        reset.Set("sidebar", SafeCSSState.Normal, "border-radius", null);
        check(!reset.IsCustomized("sidebar") && !reset.Serialize().Contains('{'), "reset removes empty rules so CSS remains valid");
        var directory = Path.Combine(store.SavedRoot, "css-fixture"); Directory.CreateDirectory(directory);
        var path = Path.Combine(directory, "theme.css"); File.WriteAllText(path, css, new UTF8Encoding(false));
        var theme = new SavedTheme(directory, "css-fixture", "CSS", 30); int validations = 0;
        var cssStore = new ThemeSafeCSSStore(theme, _ => validations++);
        check(cssStore.InitialCSS == css && File.ReadAllText(path) == css, "CSS session opens without writing");
        cssStore.Save(doc.Serialize()); check(validations == 1 && File.ReadAllText(path) == doc.Serialize(), "explicit CSS save validates before atomic persistence");
        File.WriteAllText(path, css); refuses(() => cssStore.Save(doc.Serialize()), "SHA-256 conflict refuses overwrite");
        check(File.ReadAllText(path) == css, "CSS conflict preserves external file");
        var invalidStore = new ThemeSafeCSSStore(theme, _ => throw new StoreException("invalidCSS"));
        refuses(() => invalidStore.Save(doc.Serialize()), "shared policy rejection prevents persistence");
        check(File.ReadAllText(path) == css, "invalid CSS leaves original file");
        File.WriteAllBytes(path, new byte[ThemeSafeCSSStore.MaxBytes]);
        check(ThemeSafeCSSStore.Read(path).Length == ThemeSafeCSSStore.MaxBytes, "CSS bounded reader accepts exact byte limit");
        File.WriteAllBytes(path, new byte[ThemeSafeCSSStore.MaxBytes + 1]); refuses(() => ThemeSafeCSSStore.Read(path), "oversized CSS rejected");
        File.WriteAllText(path, ""); refuses(() => ThemeSafeCSSStore.Read(path), "empty CSS rejected");
        File.WriteAllBytes(path, [255]); refuses(() => ThemeSafeCSSStore.Read(path), "invalid UTF-8 rejected");
        if (!OperatingSystem.IsWindows())
        {
            File.Delete(path); var target = Path.Combine(directory, "real.css"); File.WriteAllText(target, css); File.CreateSymbolicLink(path, target);
            refuses(() => new ThemeSafeCSSStore(theme, _ => { }), "symlink CSS rejected"); File.Delete(path);
            File.WriteAllText(path, css); var loaded = new ThemeSafeCSSStore(theme, _ => { }); File.Delete(path); File.CreateSymbolicLink(path, target);
            refuses(() => loaded.Save(doc.Serialize()), "save refuses replaced symlink"); check(File.ReadAllText(target) == css, "symlink target stays untouched"); File.Delete(path);
        }
        Directory.Delete(directory, recursive: true);
    }
}
