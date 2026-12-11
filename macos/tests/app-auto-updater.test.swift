import Foundation

private func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
  if try !condition() {
    throw NSError(domain: "AppAutoUpdaterChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }
}

private func makeMockSignedApp(at appURL: URL, bundleID: String, version: String, sign: Bool = true) throws {
  let fm = FileManager.default
  let macOSDir = appURL.appendingPathComponent("Contents/MacOS", isDirectory: true)
  try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
  let plist: [String: Any] = [
    "CFBundleIdentifier": bundleID,
    "CFBundleShortVersionString": version,
    "CFBundleVersion": version,
    "CFBundleExecutable": AppReleaseAssetPlan.executableName,
    "CFBundlePackageType": "APPL",
  ]
  let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
  try plistData.write(to: appURL.appendingPathComponent("Contents/Info.plist"))
  let execURL = macOSDir.appendingPathComponent(AppReleaseAssetPlan.executableName)
  try "#!/bin/sh\necho \(version)\n".write(to: execURL, atomically: true, encoding: .utf8)
  try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execURL.path)
  if sign {
    let cs = Process()
    cs.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    cs.arguments = ["--force", "--sign", "-", appURL.path]
    cs.standardOutput = FileHandle.nullDevice
    cs.standardError = FileHandle.nullDevice
    try cs.run()
    cs.waitUntilExit()
    try require(cs.terminationStatus == 0, "Ad-hoc codesign failed for test app")
  }
}

@main
enum AppAutoUpdaterChecks {
  static func main() throws {
    // 1. Version plan & HTTPS allowlist
    let plan = try AppReleaseAssetPlan(rawVersion: "v1.5.27")
    try require(plan.version == "1.5.27" && plan.tag == "v1.5.27", "Version normalized")
    try require(plan.dmgFilename == "CodexDreamSkin-v1.5.27.dmg", "Deterministic DMG filename")
    try require(AppReleaseAssetPlan.isAllowedDownloadURL(plan.dmgURL), "GitHub HTTPS allowed")
    try require(AppReleaseAssetPlan.isAllowedDownloadURL(URL(string: "https://objects.githubusercontent.com/abc")!), "GitHub CDN allowed")
    try require(!AppReleaseAssetPlan.isAllowedDownloadURL(URL(string: "http://github.com/a/b")!), "HTTP rejected")
    try require(!AppReleaseAssetPlan.isAllowedDownloadURL(URL(string: "https://evil.example.com/a.dmg")!), "Foreign host rejected")
    try require(AppReleaseAssetPlan.isNewer("v1.5.27", than: "1.5.26") && !AppReleaseAssetPlan.isNewer("1.5.26", than: "v1.5.26"), "Semver comparison")
    let betaPlan = try AppReleaseAssetPlan(rawVersion: "v1.6.0-beta.1")
    try require(betaPlan.isPrerelease && !plan.isPrerelease, "Prerelease flag matches version")
    try require(betaPlan.dmgFilename == "CodexDreamSkin-v1.6.0-beta.1.dmg", "Prerelease DMG filename")
    try require(AppReleaseAssetPlan.isNewer("v1.6.0-beta.1", than: "1.5.26"), "Beta newer than previous stable")
    try require(AppReleaseAssetPlan.isNewer("v1.6.0-beta.2", than: "1.6.0-beta.1"), "Beta numeric increment")
    try require(AppReleaseAssetPlan.isNewer("v1.6.0-rc.1", than: "1.6.0-beta.9"), "RC newer than beta")
    try require(AppReleaseAssetPlan.isNewer("v1.6.0", than: "1.6.0-rc.1") && !AppReleaseAssetPlan.isNewer("1.6.0-beta.1", than: "1.6.0"), "Stable newer than prerelease")

    var rejectedBadVer = false
    do { _ = try AppReleaseAssetPlan(rawVersion: "../1.5.27") } catch AppUpdateError.invalidVersion { rejectedBadVer = true }
    try require(rejectedBadVer, "Path traversal version rejected")

    // 2. SHA256SUMS.txt strict parsing
    let goodHash = String(repeating: "a", count: 64)
    let otherHash = String(repeating: "b", count: 64)
    let sums = "\(goodHash)  CodexDreamSkin-v1.5.27.dmg\n\(otherHash)  CodexDreamSkin-Setup-v1.5.27.exe\n"
    try require(try AppUpdateChecksums.parseDigest(from: sums, expectedFilename: plan.dmgFilename) == goodHash, "Parses exact SHA256SUMS entry")

    var rejectedDup = false
    do {
      _ = try AppUpdateChecksums.parseDigest(from: "\(goodHash)  \(plan.dmgFilename)\n\(otherHash)  \(plan.dmgFilename)\n", expectedFilename: plan.dmgFilename)
    } catch AppUpdateError.invalidChecksums { rejectedDup = true }
    try require(rejectedDup, "Duplicate filename entries rejected")

    // 3. DMG SHA-256 + bounds + symlink + cache purge
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("dreamskin-updater-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }

    let dmg = temp.appendingPathComponent(plan.dmgFilename)
    let payload = Data(repeating: 0x42, count: 80 * 1024)
    try payload.write(to: dmg)
    let actualHash = try AppUpdateVerifier.sha256Hex(of: dmg)
    try require(try AppUpdateVerifier.verifyDownloadedDMG(at: dmg, expectedSHA256: actualHash) == actualHash, "Valid DMG verified")

    var rejectedMismatch = false
    do { _ = try AppUpdateVerifier.verifyDownloadedDMG(at: dmg, expectedSHA256: otherHash) } catch AppUpdateError.checksumMismatch { rejectedMismatch = true }
    try require(rejectedMismatch, "Mismatched SHA-256 rejected")

    let tiny = temp.appendingPathComponent("tiny.dmg")
    try Data("tiny".utf8).write(to: tiny)
    var rejectedTiny = false
    do { _ = try AppUpdateVerifier.verifyDownloadedDMG(at: tiny, expectedSHA256: try AppUpdateVerifier.sha256Hex(of: tiny)) } catch AppUpdateError.sizeOutOfBounds { rejectedTiny = true }
    try require(rejectedTiny, "Undersized DMG rejected")

    let sym = temp.appendingPathComponent("sym.dmg")
    try FileManager.default.createSymbolicLink(at: sym, withDestinationURL: dmg)
    var rejectedSym = false
    do { _ = try AppUpdateVerifier.verifyDownloadedDMG(at: sym, expectedSHA256: actualHash) } catch AppUpdateError.symlinkNotAllowed { rejectedSym = true }
    try require(rejectedSym, "Symlink DMG rejected")

    // Cached DMG hit + corrupted cache auto-purge
    let updatesRoot = temp.appendingPathComponent("updates", isDirectory: true)
    let cacheDir = updatesRoot.appendingPathComponent(plan.tag, isDirectory: true)
    try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    let cachedDMG = cacheDir.appendingPathComponent(plan.dmgFilename)
    try payload.write(to: cachedDMG)
    try (actualHash + "\n").write(to: cacheDir.appendingPathComponent("SHA256.verified"), atomically: true, encoding: .utf8)
    try require(AppUpdateVerifier.cachedVerifiedDMG(in: updatesRoot, plan: plan)?.sha256 == actualHash, "Valid cached DMG reused")
    try Data(repeating: 0x99, count: 80 * 1024).write(to: cachedDMG)
    try require(AppUpdateVerifier.cachedVerifiedDMG(in: updatesRoot, plan: plan) == nil && !FileManager.default.fileExists(atPath: cachedDMG.path),
                "Tampered cached DMG must fail closed and be purged")

    // 4. Atomic app replace + non-Dream-Skin target refusal + failure preservation
    let appsDir = temp.appendingPathComponent("Apps", isDirectory: true)
    let targetApp = appsDir.appendingPathComponent("Codex Dream Skin.app", isDirectory: true)
    let stagedApp = temp.appendingPathComponent("Staged.app", isDirectory: true)
    try makeMockSignedApp(at: targetApp, bundleID: AppReleaseAssetPlan.productionBundleID, version: "1.5.26")
    try makeMockSignedApp(at: stagedApp, bundleID: AppReleaseAssetPlan.productionBundleID, version: "1.5.27")

    // Wrong version in staged app must fail closed and preserve 1.5.26 target
    var rejectedWrongVer = false
    do {
      try AppUpdateVerifier.performAtomicAppReplace(stagedApp: stagedApp, targetApp: targetApp, expectedVersion: "1.5.99")
    } catch AppUpdateError.invalidBundle { rejectedWrongVer = true }
    try require(rejectedWrongVer, "Staged app version mismatch rejected")
    let targetPlistAfterFail = try String(contentsOf: targetApp.appendingPathComponent("Contents/Info.plist"), encoding: .utf8)
    try require(targetPlistAfterFail.contains("1.5.26"), "Failed update must keep previous 1.5.26 app intact")

    // Non-Dream-Skin target (e.g. ChatGPT) must NEVER be overwritten
    let foreignApp = appsDir.appendingPathComponent("ChatGPT.app", isDirectory: true)
    try makeMockSignedApp(at: foreignApp, bundleID: "com.openai.chat", version: "1.0.0")
    var rejectedForeign = false
    do {
      try AppUpdateVerifier.performAtomicAppReplace(stagedApp: stagedApp, targetApp: foreignApp, expectedVersion: "1.5.27")
    } catch AppUpdateError.invalidBundle { rejectedForeign = true }
    try require(rejectedForeign, "Refuses to overwrite non-Dream-Skin bundle")

    // Valid atomic upgrade succeeds cleanly and removes backup
    try AppUpdateVerifier.performAtomicAppReplace(stagedApp: stagedApp, targetApp: targetApp, expectedVersion: "1.5.27")
    let upgradedPlist = try String(contentsOf: targetApp.appendingPathComponent("Contents/Info.plist"), encoding: .utf8)
    try require(upgradedPlist.contains("1.5.27"), "Upgraded target must contain new 1.5.27 version")
    let leftBackups = try FileManager.default.contentsOfDirectory(at: appsDir, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.contains(".dreamskin-update-backup-") }
    try require(leftBackups.isEmpty, "Successful atomic swap cleans up backup directory")

    print("PASS: app auto updater URL allowlist, SHA-256 verification, cache integrity, codesign, and atomic replace/rollback checks")
  }
}
