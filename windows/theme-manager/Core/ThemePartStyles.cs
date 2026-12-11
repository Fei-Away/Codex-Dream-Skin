using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace DreamSkin.ThemeManager;

public sealed record SafeCSSPart(string Id, string English, string Chinese)
{
    public string Title(bool chinese) => chinese ? Chinese : English;
    public static IReadOnlyList<SafeCSSPart> All { get; } = Array.AsReadOnly(new SafeCSSPart[]
    {
        new SafeCSSPart("root", "Root", "根页面"), new("nav-rail", "Navigation Rail", "图标导航栏"),
        new("sidebar", "Sidebar", "左侧栏"), new("sidebar-item", "Sidebar Item", "侧栏会话项"),
        new("header", "Header", "顶栏"), new("main", "Main Area", "主内容区"), new("home", "Home", "首页容器"),
        new("home-hero", "Home Hero", "首页主视觉"), new("project-list", "Project List", "项目列表"),
        new("thread", "Thread", "会话容器"), new("message", "Message", "消息卡片"), new("code-block", "Code Block", "代码块"),
        new("tool-card", "Tool Card", "工具卡片"), new("composer", "Composer", "输入框"),
        new("composer-context", "Composer Context", "输入上下文栏"), new("composer-toolbar", "Composer Toolbar", "输入工具栏"),
        new("button", "Button / Pill", "按钮／胶囊"), new("popover", "Popover / Menu", "弹出菜单／浮层"), new("dialog", "Dialog", "弹窗浮层")
    });
    public static bool IsRegistered(string part) => All.Any(item => item.Id == part);
}

public enum SafeCSSState { Normal, Hover, FocusVisible }
public sealed record CSSDeclaration(string Property, string Value);
public sealed record CSSRule(string Part, SafeCSSState State, IReadOnlyList<CSSDeclaration> Declarations);

// This is an editing model, not a security validator. Every preview and save also
// passes through the deployed shared safe-css-validator.mjs policy.
public sealed class SafeCSSDocument
{
    public const string FallbackCSS = "[data-ds-part=\"root\"] {\n  background-color: var(--ds-theme-color-background);\n}\n";
    private readonly List<CSSRule> rules;
    public IReadOnlyList<CSSRule> Rules => rules.AsReadOnly();
    private SafeCSSDocument(List<CSSRule> rules) => this.rules = rules;
    public static string Selector(string part, SafeCSSState state) =>
        $"[data-ds-part=\"{part}\"]" + (state == SafeCSSState.Normal ? "" : state == SafeCSSState.Hover ? ":hover" : ":focus-visible");

    public static SafeCSSDocument? Parse(string source)
    {
        if (Encoding.UTF8.GetByteCount(source) > ThemeSafeCSSStore.MaxBytes) return null;
        // Retain author comments and every unedited declaration verbatim by
        // retaining the original source; editing replaces only the target rule.
        var stripped = MaskComments(source);
        if (stripped.Contains("/*", StringComparison.Ordinal)) return null;
        var list = new List<CSSRule>();
        int position = 0;
        foreach (Match match in Regex.Matches(stripped, "\\[data-ds-part=\"([a-z-]+)\"\\](:hover|:focus-visible)?\\s*\\{([^{}]*)\\}"))
        {
            if (!string.IsNullOrWhiteSpace(stripped[position..match.Index])) return null;
            var part = match.Groups[1].Value;
            if (!SafeCSSPart.IsRegistered(part)) return null;
            var state = match.Groups[2].Value switch { ":hover" => SafeCSSState.Hover, ":focus-visible" => SafeCSSState.FocusVisible, _ => SafeCSSState.Normal };
            var declarations = new List<CSSDeclaration>();
            foreach (var raw in match.Groups[3].Value.Split(';'))
            {
                if (string.IsNullOrWhiteSpace(raw)) continue;
                int colon = raw.IndexOf(':');
                if (colon <= 0 || string.IsNullOrWhiteSpace(raw[(colon + 1)..])) return null;
                declarations.Add(new(raw[..colon].Trim().ToLowerInvariant(), raw[(colon + 1)..].Trim()));
            }
            list.Add(new(part, state, declarations.AsReadOnly()));
            position = match.Index + match.Length;
        }
        if (!string.IsNullOrWhiteSpace(stripped[position..])) return null;
        return new(list) { original = source };
    }

    private string original = "";
    public string Serialize() => original;
    public string? Value(string part, SafeCSSState state, string property) => rules
        .Where(rule => rule.Part == part && rule.State == state).SelectMany(rule => rule.Declarations)
        .LastOrDefault(declaration => declaration.Property == property)?.Value;
    public string PartSignature(string part) => string.Join("|", rules.Where(rule => rule.Part == part && rule.Declarations.Count > 0 && !IsBoilerplate(rule))
        .Select(rule => Selector(part, rule.State) + string.Join(";", rule.Declarations.Select(item => item.Property + ":" + item.Value))));
    public bool IsCustomized(string part) => PartSignature(part).Length != 0;
    private static bool IsBoilerplate(CSSRule rule) => rule.Part == "root" && rule.State == SafeCSSState.Normal &&
        rule.Declarations.Count == 1 && rule.Declarations[0] == new CSSDeclaration("background-color", "var(--ds-theme-color-background)");

    public void Set(string part, SafeCSSState state, string property, string? value)
    {
        if (!SafeCSSPart.IsRegistered(part) || !Enum.IsDefined(state) || !ManagedProperties.Contains(property)) throw new StoreException("invalidData");
        if (value != null) ValidateControlValue(property, value);
        // Match against a comment mask with identical offsets, then edit from
        // the end so author comments and unrelated rules retain their bytes.
        var selector = Regex.Escape(Selector(part, state));
        var matches = Regex.Matches(MaskComments(original), selector + @"\s*\{[^{}]*\}").Cast<Match>().ToArray();
        for (int index = matches.Length - 1; index >= 0; index--)
        {
            var match = matches[index];
            var block = original.Substring(match.Index, match.Length);
            var masked = MaskComments(block);
            var declarations = Regex.Matches(masked, @"(?<![\w-])" + Regex.Escape(property) + @"\s*:[^;{}]*(?:;|(?=\}))", RegexOptions.IgnoreCase).Cast<Match>().ToArray();
            for (int item = declarations.Length - 1; item >= 0; item--)
                block = block.Remove(declarations[item].Index, declarations[item].Length);
            if (index == 0 && value != null)
                block = block.Insert(block.LastIndexOf('}'), $"\n  {property}: {value};\n");
            var open = block.IndexOf('{'); var close = block.LastIndexOf('}');
            if (string.IsNullOrWhiteSpace(MaskComments(block[(open + 1)..close])))
                block = string.Join("\n", Regex.Matches(block, @"/\*[\s\S]*?\*/").Cast<Match>().Select(comment => comment.Value));
            original = original.Remove(match.Index, match.Length).Insert(match.Index, block);
        }
        if (matches.Length == 0 && value != null) original += $"\n{Selector(part, state)} {{\n  {property}: {value};\n}}\n";
        var parsed = Parse(original) ?? throw new StoreException("invalidCSS");
        rules.Clear(); rules.AddRange(parsed.rules);
    }

    private static string MaskComments(string source) => Regex.Replace(source, @"/\*[\s\S]*?\*/",
        match => new string(match.Value.Select(character => character is '\r' or '\n' ? character : ' ').ToArray()));

    private static readonly HashSet<string> ManagedProperties = new(StringComparer.Ordinal)
    { "background-color", "color", "opacity", "backdrop-filter", "border-radius", "border-width", "border-style", "border-color", "box-shadow", "font-size", "font-weight" };
    private static void ValidateControlValue(string property, string value)
    {
        bool Number(string text, double min, double max) => double.TryParse(text, NumberStyles.AllowDecimalPoint,
            CultureInfo.InvariantCulture, out var number) && double.IsFinite(number) && number >= min && number <= max;
        bool Pixels(double min, double max) => value.EndsWith("px", StringComparison.Ordinal) && Number(value[..^2], min, max);
        var valid = property switch
        {
            "opacity" => Number(value, .65, 1), "border-radius" => Pixels(0, 28), "border-width" => Pixels(0, 4),
            "font-size" => Pixels(12, 20), "font-weight" => value is "400" or "500" or "600" or "700",
            "backdrop-filter" => value.StartsWith("blur(", StringComparison.Ordinal) && value.EndsWith("px)", StringComparison.Ordinal) && Number(value[5..^3], 0, 30),
            "background-color" or "color" or "border-color" => Regex.IsMatch(value, @"\A#[0-9a-fA-F]{6}\z"),
            "border-style" => value is "solid" or "none", "box-shadow" => value is "none" or "0 4px 16px rgba(0, 0, 0, 0.18)" or "0 12px 32px rgba(0, 0, 0, 0.32)",
            _ => false
        };
        if (!valid) throw new StoreException("invalidCSS");
    }
}

public sealed class ThemeSafeCSSStore
{
    public const int MaxBytes = 256 * 1024;
    private readonly string path;
    private readonly Action<string> validate;
    private string digest;
    public string InitialCSS { get; private set; }
    public ThemeSafeCSSStore(SavedTheme theme, Action<string> validate)
    {
        path = Path.Combine(theme.Directory, "theme.css");
        this.validate = validate;
        InitialCSS = Read(path);
        digest = Digest(InitialCSS);
    }
    public static string Read(string path)
    {
        SafeFiles.CheckPath(path);
        using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        if (stream.Length is < 1 or > MaxBytes) throw new StoreException("invalidCSS");
        var bytes = new byte[MaxBytes + 1];
        int length = 0, count;
        while (length < bytes.Length && (count = stream.Read(bytes, length, bytes.Length - length)) > 0) length += count;
        if (length > MaxBytes) throw new StoreException("invalidCSS");
        return new UTF8Encoding(false, true).GetString(bytes, 0, length);
    }
    private static string Digest(string css) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(css)));
    public void CheckConflict()
    {
        if (Digest(Read(path)) != digest) throw new StoreException("cssChanged");
    }
    public void Save(string css)
    {
        css = string.IsNullOrWhiteSpace(css) ? SafeCSSDocument.FallbackCSS : css;
        if (Encoding.UTF8.GetByteCount(css) > MaxBytes) throw new StoreException("invalidCSS");
        validate(css);
        CheckConflict();
        AtomicWrite(path, Encoding.UTF8.GetBytes(css));
        InitialCSS = css; digest = Digest(css);
    }
    public static void AtomicWrite(string path, byte[] bytes)
    {
        SafeFiles.CheckPath(path);
        var temporary = Path.Combine(Path.GetDirectoryName(path)!, ".dreamskin-" + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            { stream.Write(bytes); stream.Flush(flushToDisk: true); }
            SafeFiles.CheckPath(path);
            File.Move(temporary, path, overwrite: true);
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
}
