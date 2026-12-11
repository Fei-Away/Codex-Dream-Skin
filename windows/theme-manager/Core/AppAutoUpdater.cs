using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace DreamSkin.ThemeManager;

public sealed record AppReleaseVersion(int Major, int Minor, int Patch, string? PreKind, int? PreNumber) : IComparable<AppReleaseVersion>
{
    private static int PreRank(string? kind) => kind switch
    {
        "alpha" => 0,
        "beta" => 1,
        "rc" => 2,
        null => 3,
        _ => throw new StoreException("invalidVersion"),
    };
    public static AppReleaseVersion Parse(string value)
    {
        var match = Regex.Match(value, @"\Av(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-(alpha|beta|rc)\.(0|[1-9][0-9]*))?\z", RegexOptions.CultureInvariant);
        if (!match.Success) throw new StoreException("invalidVersion");
        int Read(int group) => int.TryParse(match.Groups[group].Value, NumberStyles.None, CultureInfo.InvariantCulture, out var number)
            ? number : throw new StoreException("invalidVersion");
        var preKind = match.Groups[4].Success ? match.Groups[4].Value : null;
        int? preNumber = match.Groups[5].Success ? Read(5) : null;
        return new(Read(1), Read(2), Read(3), preKind, preNumber);
    }
    public int CompareTo(AppReleaseVersion? other)
    {
        if (other == null) return 1;
        var result = Major.CompareTo(other.Major);
        if (result == 0) result = Minor.CompareTo(other.Minor);
        if (result == 0) result = Patch.CompareTo(other.Patch);
        if (result != 0) return result;
        result = PreRank(PreKind).CompareTo(PreRank(other.PreKind));
        if (result != 0) return result;
        return (PreNumber ?? 0).CompareTo(other.PreNumber ?? 0);
    }
    public override string ToString() => $"v{Major}.{Minor}.{Patch}" + (PreKind != null && PreNumber is int n ? $"-{PreKind}.{n}" : "");
}

public sealed class AppReleaseAssetPlan
{
    public const string Repository = "Fei-Away/Codex-Dream-Skin";
    public const int MaxChecksumsBytes = 64 * 1024;
    public const long MinInstallerBytes = 64 * 1024;
    public const long MaxInstallerBytes = 128 * 1024 * 1024;
    public AppReleaseVersion Version { get; }
    public string Tag => Version.ToString();
    public string InstallerFilename => $"CodexDreamSkin-Setup-{Tag}.exe";
    public Uri InstallerURL => new($"https://github.com/{Repository}/releases/download/{Tag}/{InstallerFilename}");
    public Uri ChecksumsURL => new($"https://github.com/{Repository}/releases/download/{Tag}/SHA256SUMS.txt");
    public AppReleaseAssetPlan(string tag) => Version = AppReleaseVersion.Parse(tag);
    public static bool IsAllowedDownloadURL(Uri url) => url.IsAbsoluteUri && url.Scheme == Uri.UriSchemeHttps &&
        url.IsDefaultPort && string.IsNullOrEmpty(url.UserInfo) && string.IsNullOrEmpty(url.Fragment) &&
        url.Host.ToLowerInvariant() is "github.com" or "objects.githubusercontent.com" or "release-assets.githubusercontent.com";
    public static bool IsNewer(string candidate, string current)
    {
        try { return AppReleaseVersion.Parse(candidate).CompareTo(AppReleaseVersion.Parse(current)) > 0; }
        catch (StoreException) { return false; }
    }
}

public static class AppUpdateVerifier
{
    public static string ParseDigest(string text, string expectedFilename)
    {
        if (Encoding.UTF8.GetByteCount(text) > AppReleaseAssetPlan.MaxChecksumsBytes) throw new StoreException("invalidChecksums");
        var matches = new List<string>();
        foreach (var line in text.Split('\n'))
        {
            var match = Regex.Match(line.TrimEnd('\r'), @"\A([0-9a-fA-F]{64})[ \t]+\*?([^\r\n]+)\z");
            if (match.Success && match.Groups[2].Value == expectedFilename) matches.Add(match.Groups[1].Value.ToLowerInvariant());
        }
        return matches.Count == 1 ? matches[0] : throw new StoreException("invalidChecksums");
    }
    public static string VerifyInstaller(string path, string expectedSHA256,
        long minBytes = AppReleaseAssetPlan.MinInstallerBytes, long maxBytes = AppReleaseAssetPlan.MaxInstallerBytes)
    {
        SafeFiles.CheckPath(path);
        if (!Regex.IsMatch(expectedSHA256, @"\A[0-9a-fA-F]{64}\z")) throw new StoreException("invalidChecksums");
        using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        if (file.Length < minBytes || file.Length > maxBytes) throw new StoreException("updateSize");
        using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        byte[] buffer = new byte[256 * 1024];
        long total = 0; int count;
        while ((count = file.Read(buffer)) > 0)
        {
            total += count;
            if (total > maxBytes) throw new StoreException("updateSize");
            hash.AppendData(buffer, 0, count);
        }
        var actual = Convert.ToHexString(hash.GetHashAndReset()).ToLowerInvariant();
        if (total < minBytes || !CryptographicOperations.FixedTimeEquals(Convert.FromHexString(actual), Convert.FromHexString(expectedSHA256)))
            throw new StoreException("checksumMismatch");
        return actual;
    }
}

// Redirects are handled explicitly so every hop, including GitHub's asset CDN,
// passes the same HTTPS origin policy before any request is made.
public sealed class AppAutoUpdater : IDisposable
{
    private readonly HttpClient client = new(new HttpClientHandler { AllowAutoRedirect = false }) { Timeout = TimeSpan.FromMinutes(10) };
    private readonly string root;
    public AppAutoUpdater(string updatesRoot)
    {
        root = Path.GetFullPath(updatesRoot);
        client.DefaultRequestHeaders.UserAgent.ParseAdd("CodexDreamSkin-ThemeManager");
    }
    private async Task<HttpResponseMessage> GetAsync(Uri uri, CancellationToken cancellation)
    {
        for (int redirects = 0; redirects <= 5; redirects++)
        {
            if (!AppReleaseAssetPlan.IsAllowedDownloadURL(uri)) throw new StoreException("untrustedUpdateURL");
            var response = await client.GetAsync(uri, HttpCompletionOption.ResponseHeadersRead, cancellation).ConfigureAwait(false);
            if (response.StatusCode is HttpStatusCode.MovedPermanently or HttpStatusCode.Redirect or HttpStatusCode.SeeOther or HttpStatusCode.TemporaryRedirect or HttpStatusCode.PermanentRedirect)
            {
                var next = response.Headers.Location;
                response.Dispose();
                uri = next == null ? throw new StoreException("untrustedUpdateURL") : new Uri(uri, next);
                continue;
            }
            try { response.EnsureSuccessStatusCode(); return response; }
            catch { response.Dispose(); throw; }
        }
        throw new StoreException("untrustedUpdateURL");
    }
    public async Task<AppReleaseAssetPlan> LatestAsync(CancellationToken cancellation)
    {
        // Read the canonical release redirect without downloading an HTML page.
        var uri = new Uri($"https://github.com/{AppReleaseAssetPlan.Repository}/releases/latest");
        using var response = await client.GetAsync(uri, HttpCompletionOption.ResponseHeadersRead, cancellation).ConfigureAwait(false);
        var location = response.Headers.Location;
        if (location == null) throw new StoreException("invalidVersion");
        var absolute = new Uri(uri, location);
        var prefix = $"/{AppReleaseAssetPlan.Repository}/releases/tag/";
        if (!AppReleaseAssetPlan.IsAllowedDownloadURL(absolute) || absolute.Host != "github.com" ||
            !absolute.AbsolutePath.StartsWith(prefix, StringComparison.Ordinal) || absolute.Query.Length != 0)
            throw new StoreException("untrustedUpdateURL");
        return new(absolute.AbsolutePath[prefix.Length..]);
    }
    private async Task<byte[]> ReadChecksumsAsync(AppReleaseAssetPlan plan, CancellationToken cancellation)
    {
        using var response = await GetAsync(plan.ChecksumsURL, cancellation).ConfigureAwait(false);
        if (response.Content.Headers.ContentLength > AppReleaseAssetPlan.MaxChecksumsBytes) throw new StoreException("updateSize");
        await using var source = await response.Content.ReadAsStreamAsync(cancellation).ConfigureAwait(false);
        using var target = new MemoryStream();
        var buffer = new byte[8192]; int count;
        while ((count = await source.ReadAsync(buffer, cancellation).ConfigureAwait(false)) > 0)
        {
            if (target.Length + count > AppReleaseAssetPlan.MaxChecksumsBytes) throw new StoreException("updateSize");
            target.Write(buffer, 0, count);
        }
        return target.ToArray();
    }
    public string? CachedVerifiedInstaller(AppReleaseAssetPlan plan)
    {
        var directory = Path.Combine(root, plan.Tag);
        var path = Path.Combine(directory, plan.InstallerFilename);
        var sums = Path.Combine(directory, "SHA256SUMS.txt");
        SafeFiles.CheckPath(path); SafeFiles.CheckPath(sums);
        if (!File.Exists(path) || !File.Exists(sums)) return null;
        using var stream = new FileStream(sums, FileMode.Open, FileAccess.Read, FileShare.Read);
        if (stream.Length > AppReleaseAssetPlan.MaxChecksumsBytes) throw new StoreException("invalidChecksums");
        byte[] bytes = new byte[AppReleaseAssetPlan.MaxChecksumsBytes + 1];
        int length = 0, count;
        while (length < bytes.Length && (count = stream.Read(bytes, length, bytes.Length - length)) > 0) length += count;
        if (length > AppReleaseAssetPlan.MaxChecksumsBytes) throw new StoreException("invalidChecksums");
        var digest = AppUpdateVerifier.ParseDigest(new UTF8Encoding(false, true).GetString(bytes, 0, length), plan.InstallerFilename);
        AppUpdateVerifier.VerifyInstaller(path, digest);
        return path;
    }
    public async Task<string> DownloadAsync(AppReleaseAssetPlan plan, IProgress<int>? progress, CancellationToken cancellation)
    {
        var sums = await ReadChecksumsAsync(plan, cancellation).ConfigureAwait(false);
        var expected = AppUpdateVerifier.ParseDigest(new UTF8Encoding(false, true).GetString(sums), plan.InstallerFilename);
        SafeFiles.CheckPath(root); Directory.CreateDirectory(root);
        var directory = Path.Combine(root, plan.Tag);
        SafeFiles.CheckPath(directory); Directory.CreateDirectory(directory);
        var target = Path.Combine(directory, plan.InstallerFilename);
        SafeFiles.CheckPath(target);
        var temporary = Path.Combine(directory, ".download-" + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            using var response = await GetAsync(plan.InstallerURL, cancellation).ConfigureAwait(false);
            var declared = response.Content.Headers.ContentLength;
            if (declared is long size && (size < AppReleaseAssetPlan.MinInstallerBytes || size > AppReleaseAssetPlan.MaxInstallerBytes)) throw new StoreException("updateSize");
            await using (var source = await response.Content.ReadAsStreamAsync(cancellation).ConfigureAwait(false))
            await using (var destination = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None, 256 * 1024, useAsync: true))
            {
                byte[] buffer = new byte[256 * 1024]; long total = 0; int count;
                while ((count = await source.ReadAsync(buffer, cancellation).ConfigureAwait(false)) > 0)
                {
                    total += count;
                    if (total > AppReleaseAssetPlan.MaxInstallerBytes) throw new StoreException("updateSize");
                    await destination.WriteAsync(buffer.AsMemory(0, count), cancellation).ConfigureAwait(false);
                    progress?.Report(declared is > 0 ? (int)(total * 100 / declared.Value) : 0);
                }
                if (total < AppReleaseAssetPlan.MinInstallerBytes || declared is long expectedLength && total != expectedLength) throw new StoreException("updateSize");
                await destination.FlushAsync(cancellation).ConfigureAwait(false);
            }
            AppUpdateVerifier.VerifyInstaller(temporary, expected);
            cancellation.ThrowIfCancellationRequested();
            SafeFiles.CheckPath(target); File.Move(temporary, target, overwrite: true);
            ThemeSafeCSSStore.AtomicWrite(Path.Combine(directory, "SHA256SUMS.txt"), sums);
            progress?.Report(100);
            return target;
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
    public void LaunchVerifiedInstaller(AppReleaseAssetPlan plan)
    {
        var path = Path.Combine(root, plan.Tag, plan.InstallerFilename);
        SafeFiles.CheckPath(path);
        // Acquire the no-write/no-delete lease before rehashing, and hold it
        // until Windows has opened the verified executable.
        using var lease = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        if (CachedVerifiedInstaller(plan) != path) throw new StoreException("updateMissing");
        using var process = Process.Start(new ProcessStartInfo(path) { UseShellExecute = true }) ?? throw new StoreException("updateLaunch");
    }
    public void Dispose() => client.Dispose();
}
