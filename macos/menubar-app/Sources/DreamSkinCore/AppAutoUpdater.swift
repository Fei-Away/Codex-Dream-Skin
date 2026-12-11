import CryptoKit
import Foundation

public enum AppUpdateError: LocalizedError, Equatable {
  case invalidVersion(String)
  case disallowedURL(String)
  case invalidChecksums(String)
  case sizeOutOfBounds(Int64)
  case checksumMismatch(expected: String, actual: String)
  case symlinkNotAllowed(String)
  case invalidBundle(String)
  case signatureInvalid(String)
  case targetNotWritable(String)
  case installFailed(String)

  public var errorDescription: String? {
    switch self {
    case .invalidVersion(let v): return "Invalid release version: \(v)"
    case .disallowedURL(let u): return "Refused untrusted update URL: \(u)"
    case .invalidChecksums(let detail): return "Invalid SHA256SUMS.txt: \(detail)"
    case .sizeOutOfBounds(let bytes): return "Downloaded update size is out of bounds (\(bytes) bytes)."
    case .checksumMismatch: return "Update checksum verification failed. File was discarded."
    case .symlinkNotAllowed(let path): return "Refused symlink path during update: \(path)"
    case .invalidBundle(let detail): return "Downloaded app bundle failed verification: \(detail)"
    case .signatureInvalid(let detail): return "Downloaded app signature verification failed: \(detail)"
    case .targetNotWritable(let detail): return "Install location is not writable without administrator permission: \(detail)"
    case .installFailed(let detail): return "Update installation failed (previous version preserved): \(detail)"
    }
  }
}

/// Deterministic release asset contract pinned to this repository's GitHub Releases.
public struct AppReleaseAssetPlan: Equatable, Sendable {
  public static let repository = "Fei-Away/Codex-Dream-Skin"
  public static let productionBundleID = "cc.dreamskin.menubar"
  public static let executableName = "CodexDreamSkinMenuBar"
  public static let expectedAppName = "Codex Dream Skin.app"
  public static let maxChecksumsBytes: Int64 = 64 * 1024
  public static let minDMGBytes: Int64 = 64 * 1024
  public static let maxDMGBytes: Int64 = 128 * 1024 * 1024

  public static let allowedDownloadHosts: Set<String> = [
    "github.com",
    "objects.githubusercontent.com",
    "release-assets.githubusercontent.com"
  ]

  public let version: String       // e.g. "1.5.27" or "1.6.0-beta.1"
  public let tag: String           // e.g. "v1.5.27" or "v1.6.0-beta.1"
  public let dmgFilename: String   // e.g. "CodexDreamSkin-v1.5.27.dmg"
  public let dmgURL: URL
  public let checksumsURL: URL
  public let releasePageURL: URL
  public let isPrerelease: Bool

  private static func parseSemanticTuple(_ rawVersion: String) -> (bare: String, major: Int, minor: Int, patch: Int, preRank: Int, preNumber: Int)? {
    let trimmed = rawVersion.trimmingCharacters(in: .whitespacesAndNewlines)
    let bare = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
    let split = bare.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
    let coreParts = split[0].split(separator: ".", omittingEmptySubsequences: false)
    guard coreParts.count == 3,
          coreParts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) && ($0.count == 1 || !$0.hasPrefix("0")) }),
          let major = Int(coreParts[0]),
          let minor = Int(coreParts[1]),
          let patch = Int(coreParts[2]) else {
      return nil
    }
    if split.count == 1 {
      return (bare, major, minor, patch, 3, 0)
    }
    let preParts = split[1].split(separator: ".", omittingEmptySubsequences: false)
    guard preParts.count == 2 else { return nil }
    let rank: Int
    switch preParts[0] {
    case "alpha": rank = 0
    case "beta": rank = 1
    case "rc": rank = 2
    default: return nil
    }
    let numStr = preParts[1]
    guard !numStr.isEmpty,
          numStr.allSatisfy(\.isNumber),
          (numStr.count == 1 || !numStr.hasPrefix("0")),
          let preNumber = Int(numStr) else {
      return nil
    }
    return (bare, major, minor, patch, rank, preNumber)
  }

  public init(rawVersion: String) throws {
    guard let parsed = Self.parseSemanticTuple(rawVersion) else {
      throw AppUpdateError.invalidVersion(rawVersion)
    }
    self.version = parsed.bare
    self.tag = "v\(parsed.bare)"
    self.isPrerelease = parsed.preRank < 3
    self.dmgFilename = "CodexDreamSkin-v\(parsed.bare).dmg"
    self.dmgURL = URL(string: "https://github.com/\(Self.repository)/releases/download/v\(parsed.bare)/CodexDreamSkin-v\(parsed.bare).dmg")!
    self.checksumsURL = URL(string: "https://github.com/\(Self.repository)/releases/download/v\(parsed.bare)/SHA256SUMS.txt")!
    self.releasePageURL = URL(string: "https://github.com/\(Self.repository)/releases/tag/v\(parsed.bare)")!
  }

  public static func isAllowedDownloadURL(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https",
          let host = url.host?.lowercased(),
          allowedDownloadHosts.contains(host) else {
      return false
    }
    return true
  }

  public static func isNewer(_ candidate: String, than current: String) -> Bool {
    guard let a = parseSemanticTuple(candidate),
          let b = parseSemanticTuple(current) else {
      return false
    }
    if a.major != b.major { return a.major > b.major }
    if a.minor != b.minor { return a.minor > b.minor }
    if a.patch != b.patch { return a.patch > b.patch }
    if a.preRank != b.preRank { return a.preRank > b.preRank }
    return a.preNumber > b.preNumber
  }
}

/// Strict parser for GitHub Release `SHA256SUMS.txt`.
public enum AppUpdateChecksums {
  public static func parseDigest(from text: String, expectedFilename: String) throws -> String {
    guard text.utf8.count <= Int(AppReleaseAssetPlan.maxChecksumsBytes) else {
      throw AppUpdateError.invalidChecksums("exceeds 64 KiB")
    }
    var matches: [String] = []
    for rawLine in text.split(whereSeparator: \.isNewline) {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      if line.isEmpty { continue }
      // Standard sha256sum format: "<64-hex>  <filename>" or "<64-hex> *<filename>"
      let parts = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
      guard parts.count == 2 else { continue }
      let digest = String(parts[0]).lowercased()
      var filename = String(parts[1]).trimmingCharacters(in: .whitespaces)
      if filename.hasPrefix("*") { filename = String(filename.dropFirst()) }
      if filename.hasPrefix("./") { filename = String(filename.dropFirst(2)) }
      guard digest.count == 64, digest.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) }) else {
        continue
      }
      if filename == expectedFilename {
        matches.append(digest)
      }
    }
    guard matches.count == 1 else {
      throw AppUpdateError.invalidChecksums(
        matches.isEmpty
          ? "missing entry for \(expectedFilename)"
          : "ambiguous duplicate entries for \(expectedFilename)"
      )
    }
    return matches[0]
  }
}

/// Fail-closed verification & atomic app replacement primitives used by the background updater.
public enum AppUpdateVerifier {
  public static func sha256Hex(of fileURL: URL) throws -> String {
    try rejectSymlink(at: fileURL)
    let handle = try FileHandle(forReadingFrom: fileURL)
    defer { try? handle.close() }
    var hasher = SHA256()
    while true {
      let chunk = try handle.read(upToCount: 256 * 1024) ?? Data()
      if chunk.isEmpty { break }
      hasher.update(data: chunk)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }

  public static func verifyDownloadedDMG(
    at dmgURL: URL,
    expectedSHA256: String,
    minBytes: Int64 = AppReleaseAssetPlan.minDMGBytes,
    maxBytes: Int64 = AppReleaseAssetPlan.maxDMGBytes
  ) throws -> String {
    try rejectSymlink(at: dmgURL)
    let attrs = try FileManager.default.attributesOfItem(atPath: dmgURL.path)
    let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
    guard size >= minBytes, size <= maxBytes else {
      throw AppUpdateError.sizeOutOfBounds(size)
    }
    let actual = try sha256Hex(of: dmgURL)
    guard actual == expectedSHA256.lowercased() else {
      throw AppUpdateError.checksumMismatch(expected: expectedSHA256.lowercased(), actual: actual)
    }
    return actual
  }

  /// Verifies an extracted or mounted `.app` bundle's identity, version, executable, and codesign integrity.
  public static func verifyAppBundle(
    at appURL: URL,
    expectedVersion: String,
    expectedBundleID: String = AppReleaseAssetPlan.productionBundleID,
    verifyCodeSignature: Bool = true
  ) throws {
    try rejectSymlink(at: appURL)
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: appURL.path, isDirectory: &isDir), isDir.boolValue else {
      throw AppUpdateError.invalidBundle("bundle directory missing")
    }
    let plistURL = appURL.appendingPathComponent("Contents/Info.plist", isDirectory: false)
    try rejectSymlink(at: plistURL)
    guard let plistData = try? Data(contentsOf: plistURL),
          let raw = try? PropertyListSerialization.propertyList(from: plistData, format: nil),
          let dict = raw as? [String: Any] else {
      throw AppUpdateError.invalidBundle("unreadable Info.plist")
    }
    guard let bundleID = dict["CFBundleIdentifier"] as? String, bundleID == expectedBundleID else {
      throw AppUpdateError.invalidBundle("unexpected bundle identifier")
    }
    guard let shortVersion = dict["CFBundleShortVersionString"] as? String,
          shortVersion == expectedVersion else {
      throw AppUpdateError.invalidBundle("version mismatch (expected \(expectedVersion))")
    }
    guard let execName = dict["CFBundleExecutable"] as? String,
          execName == AppReleaseAssetPlan.executableName else {
      throw AppUpdateError.invalidBundle("unexpected executable name")
    }
    let execURL = appURL
      .appendingPathComponent("Contents/MacOS", isDirectory: true)
      .appendingPathComponent(execName, isDirectory: false)
    try rejectSymlink(at: execURL)
    guard FileManager.default.isExecutableFile(atPath: execURL.path) else {
      throw AppUpdateError.invalidBundle("main executable is missing or not executable")
    }
    if verifyCodeSignature {
      let proc = Process()
      proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
      proc.arguments = ["--verify", "--deep", "--strict", appURL.path]
      let pipe = Pipe()
      proc.standardError = pipe
      proc.standardOutput = pipe
      try proc.run()
      proc.waitUntilExit()
      guard proc.terminationStatus == 0 else {
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        throw AppUpdateError.signatureInvalid(output.trimmingCharacters(in: .whitespacesAndNewlines))
      }
    }
  }

  /// Checks whether a verified cached DMG already exists for `plan` inside `updatesRoot`.
  public static func cachedVerifiedDMG(in updatesRoot: URL, plan: AppReleaseAssetPlan) -> (dmgURL: URL, sha256: String)? {
    let dir = updatesRoot.appendingPathComponent(plan.tag, isDirectory: true)
    let dmgURL = dir.appendingPathComponent(plan.dmgFilename, isDirectory: false)
    let shaURL = dir.appendingPathComponent("SHA256.verified", isDirectory: false)
    guard FileManager.default.fileExists(atPath: dmgURL.path),
          FileManager.default.fileExists(atPath: shaURL.path),
          let expected = try? String(contentsOf: shaURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
          expected.count == 64 else {
      return nil
    }
    guard let actual = try? verifyDownloadedDMG(at: dmgURL, expectedSHA256: expected) else {
      try? FileManager.default.removeItem(at: dmgURL)
      try? FileManager.default.removeItem(at: shaURL)
      return nil
    }
    return (dmgURL, actual)
  }

  /// Atomically replaces `targetApp` with verified `stagedApp`, preserving a backup and rolling back on any failure.
  public static func performAtomicAppReplace(
    stagedApp: URL,
    targetApp: URL,
    expectedVersion: String,
    expectedBundleID: String = AppReleaseAssetPlan.productionBundleID,
    verifyCodeSignature: Bool = true
  ) throws {
    try rejectSymlink(at: stagedApp)
    try rejectSymlink(at: targetApp)

    // Verify target is actually Dream Skin before replacing (never touch ChatGPT.app or other apps!)
    let targetPlist = targetApp.appendingPathComponent("Contents/Info.plist", isDirectory: false)
    if FileManager.default.fileExists(atPath: targetApp.path) {
      guard let data = try? Data(contentsOf: targetPlist),
            let raw = try? PropertyListSerialization.propertyList(from: data, format: nil),
            let dict = raw as? [String: Any],
            let currentID = dict["CFBundleIdentifier"] as? String,
            currentID == expectedBundleID else {
        throw AppUpdateError.invalidBundle("refused to overwrite non-Dream-Skin bundle at \(targetApp.path)")
      }
    }

    let parentDir = targetApp.deletingLastPathComponent()
    try rejectSymlink(at: parentDir)
    guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
      throw AppUpdateError.targetNotWritable(parentDir.path)
    }

    // Verify staged app before touching target
    try verifyAppBundle(
      at: stagedApp,
      expectedVersion: expectedVersion,
      expectedBundleID: expectedBundleID,
      verifyCodeSignature: verifyCodeSignature
    )

    let fm = FileManager.default
    let backupURL = parentDir.appendingPathComponent(".dreamskin-update-backup-\(UUID().uuidString).app", isDirectory: true)
    let hadTarget = fm.fileExists(atPath: targetApp.path)

    do {
      if hadTarget {
        try fm.moveItem(at: targetApp, to: backupURL)
      }
      do {
        try fm.moveItem(at: stagedApp, to: targetApp)
        try verifyAppBundle(
          at: targetApp,
          expectedVersion: expectedVersion,
          expectedBundleID: expectedBundleID,
          verifyCodeSignature: verifyCodeSignature
        )
      } catch {
        // Roll back atomically to preserve the working previous version
        try? fm.removeItem(at: targetApp)
        if hadTarget && fm.fileExists(atPath: backupURL.path) {
          try? fm.moveItem(at: backupURL, to: targetApp)
        }
        throw error
      }
      if hadTarget {
        try? fm.removeItem(at: backupURL)
      }
    } catch let err as AppUpdateError {
      throw err
    } catch {
      throw AppUpdateError.installFailed(error.localizedDescription)
    }
  }

  public static func rejectSymlink(at url: URL) throws {
    let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
    if values?.isSymbolicLink == true {
      throw AppUpdateError.symlinkNotAllowed(url.path)
    }
  }
}
