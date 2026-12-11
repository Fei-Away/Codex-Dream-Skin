using DreamSkin.ThemeManager;
using System.Security.Cryptography;

internal static class AppAutoUpdaterTests
{
    internal static void Run(string root, Action<bool, string> check, Action<Action, string> refuses)
    {
        foreach (var host in new[] { "github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com" })
            check(AppReleaseAssetPlan.IsAllowedDownloadURL(new Uri($"https://{host}/release")), "update HTTPS host allowed: " + host);
        foreach (var url in new[] { "http://github.com/a", "https://github.com.evil.test/a", "https://evil.test/github.com/a", "https://user@github.com/a", "https://github.com:8443/a", "https://github.com/a#fragment", "file:///tmp/update.exe" })
            check(!AppReleaseAssetPlan.IsAllowedDownloadURL(new Uri(url)), "untrusted update URL rejected");
        check(!AppReleaseAssetPlan.IsAllowedDownloadURL(new Uri("/relative", UriKind.Relative)), "relative update URL rejected");
        foreach (var version in new[] { "1.2.3", "v01.2.3", "V1.2.3", "v1.2", " v1.2.3", "v1.2.3-beta.x", "v1.2.3-beta.01", "v1.2.3/other", "v999999999999.1.1", "v1.2.3\n" })
            refuses(() => AppReleaseVersion.Parse(version), "strict release tag rejected: " + version.Trim());
        check(AppReleaseAssetPlan.IsNewer("v1.2.3", "v1.2.3-beta.2") && AppReleaseAssetPlan.IsNewer("v1.2.3-beta.10", "v1.2.3-beta.2") && !AppReleaseAssetPlan.IsNewer("v1.2.3-beta.2", "v1.2.3"), "beta ordering precedes stable and compares numerically");
        check(AppReleaseAssetPlan.IsNewer("v2.0.0", "v1.99.99") && !AppReleaseAssetPlan.IsNewer("v1.2.3", "v1.2.3") && !AppReleaseAssetPlan.IsNewer("bad", "v1.2.3"), "stable version ordering");
        var plan = new AppReleaseAssetPlan("v1.2.3");
        check(plan.InstallerFilename == "CodexDreamSkin-Setup-v1.2.3.exe" && plan.InstallerURL.AbsoluteUri == "https://github.com/Fei-Away/Codex-Dream-Skin/releases/download/v1.2.3/CodexDreamSkin-Setup-v1.2.3.exe" && plan.ChecksumsURL.AbsoluteUri.EndsWith("/v1.2.3/SHA256SUMS.txt", StringComparison.Ordinal), "deterministic release assets");
        var bytes = new byte[(int)AppReleaseAssetPlan.MinInstallerBytes]; Random.Shared.NextBytes(bytes);
        var digest = Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();
        var line = digest + "  " + plan.InstallerFilename + "\n";
        check(AppUpdateVerifier.ParseDigest(line, plan.InstallerFilename) == digest, "checksum file exact asset entry");
        refuses(() => AppUpdateVerifier.ParseDigest(line + line, plan.InstallerFilename), "duplicate checksum rejected");
        refuses(() => AppUpdateVerifier.ParseDigest(digest + "  ../" + plan.InstallerFilename, plan.InstallerFilename), "checksum traversal alias rejected");
        refuses(() => AppUpdateVerifier.ParseDigest(new string('x', AppReleaseAssetPlan.MaxChecksumsBytes + 1), plan.InstallerFilename), "oversized checksum file rejected");
        var directory = Path.Combine(root, "updates", plan.Tag); Directory.CreateDirectory(directory);
        var path = Path.Combine(directory, plan.InstallerFilename); File.WriteAllBytes(path, bytes);
        check(AppUpdateVerifier.VerifyInstaller(path, digest) == digest, "streamed SHA-256 verifies installer");
        refuses(() => AppUpdateVerifier.VerifyInstaller(path, new string('0', 64)), "installer hash mismatch rejected");
        refuses(() => AppUpdateVerifier.VerifyInstaller(path, "not-a-hash"), "malformed expected digest rejected");
        refuses(() => AppUpdateVerifier.VerifyInstaller(path, digest, maxBytes: bytes.Length - 1), "installer maximum bound");
        refuses(() => AppUpdateVerifier.VerifyInstaller(path, digest, minBytes: bytes.Length + 1), "installer minimum bound");
        using var updater = new AppAutoUpdater(Path.Combine(root, "updates"));
        check(updater.CachedVerifiedInstaller(plan) == null, "unverified cached executable is not ready");
        File.WriteAllText(Path.Combine(directory, "SHA256SUMS.txt"), line);
        check(updater.CachedVerifiedInstaller(plan) == path, "cached installer is rehashed before use");
        bytes[0] ^= 1; File.WriteAllBytes(path, bytes);
        refuses(() => updater.CachedVerifiedInstaller(plan), "tampered cache refuses launch");
        if (!OperatingSystem.IsWindows())
        {
            File.Delete(path); var target = Path.Combine(directory, "other.exe"); File.WriteAllBytes(target, bytes); File.CreateSymbolicLink(path, target);
            refuses(() => AppUpdateVerifier.VerifyInstaller(path, digest), "linked installer refused"); File.Delete(path);
        }
        Directory.Delete(Path.Combine(root, "updates"), recursive: true);
    }
}
