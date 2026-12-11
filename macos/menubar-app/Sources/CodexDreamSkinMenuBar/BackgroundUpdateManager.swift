import AppKit
import DreamSkinCore
import Foundation

enum BackgroundUpdateState: Equatable {
  case idle
  case downloading(version: String, progress: Double)
  case verifying(version: String)
  case ready(version: String, dmgURL: URL, sha256: String)
  case installing(version: String)
  case failed(version: String, message: String)

  var readyVersion: String? {
    if case .ready(let v, _, _) = self { return v }
    return nil
  }

  var activeVersion: String? {
    switch self {
    case .idle: return nil
    case .downloading(let v, _), .verifying(let v), .ready(let v, _, _), .installing(let v), .failed(let v, _):
      return v
    }
  }
}

enum UpdateInstallLaunchResult {
  case relaunching
  case openVerifiedDMG(URL, reason: String)
}

/// HTTPS-only URLSession delegate enforcing GitHub Release host allowlist and bounded downloads.
private final class StrictUpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate, URLSessionTaskDelegate, @unchecked Sendable {
  private let lock = NSLock()
  private let onProgress: (Double) -> Void
  private var continuation: CheckedContinuation<URL, Error>?
  private var lastReportedPercent = -1

  init(onProgress: @escaping (Double) -> Void) {
    self.onProgress = onProgress
  }

  func startDownload(session: URLSession, url: URL) async throws -> URL {
    try await withCheckedThrowingContinuation { cont in
      lock.lock()
      self.continuation = cont
      lock.unlock()
      let task = session.downloadTask(with: url)
      task.resume()
    }
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard let url = request.url, AppReleaseAssetPlan.isAllowedDownloadURL(url) else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64,
    totalBytesExpectedToWrite: Int64
  ) {
    if totalBytesWritten > AppReleaseAssetPlan.maxDMGBytes {
      downloadTask.cancel()
      return
    }
    guard totalBytesExpectedToWrite > 0 else { return }
    let ratio = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
    let pct = Int((ratio * 100).rounded())
    if pct != lastReportedPercent {
      lastReportedPercent = pct
      onProgress(ratio)
    }
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
    if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      finish(with: .failure(AppUpdateError.installFailed("HTTP \(http.statusCode)")))
      return
    }
    // Move temp file out before URLSession deletes it when this callback returns
    let copy = FileManager.default.temporaryDirectory.appendingPathComponent("dreamskin-dl-\(UUID().uuidString).dmg")
    do {
      try FileManager.default.moveItem(at: location, to: copy)
      finish(with: .success(copy))
    } catch {
      finish(with: .failure(error))
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if let error {
      finish(with: .failure(error))
    }
  }

  private func finish(with result: Result<URL, Error>) {
    lock.lock()
    let cont = continuation
    continuation = nil
    lock.unlock()
    cont?.resume(with: result)
  }
}

/// Manages silent background update download, SHA-256 + DMG bundle verification, and atomic install-and-relaunch.
@MainActor
final class BackgroundUpdateManager {
  var onStateChanged: ((BackgroundUpdateState) -> Void)?
  private(set) var state: BackgroundUpdateState = .idle {
    didSet {
      if oldValue != state { onStateChanged?(state) }
    }
  }

  private let updatesRoot: URL
  private var activeTask: Task<Void, Never>?

  init(stateRoot: URL) {
    self.updatesRoot = stateRoot.appendingPathComponent("updates", isDirectory: true)
  }

  func reset() {
    activeTask?.cancel()
    activeTask = nil
    state = .idle
  }

  func prepareUpdateInBackground(rawVersion: String) {
    guard let plan = try? AppReleaseAssetPlan(rawVersion: rawVersion) else { return }
    switch state {
    case .downloading(let v, _) where v == plan.tag,
         .verifying(let v) where v == plan.tag,
         .ready(let v, _, _) where v == plan.tag,
         .installing(let v) where v == plan.tag:
      return
    default:
      break
    }

    // Fast path: reuse verified DMG already cached on disk
    if let cached = AppUpdateVerifier.cachedVerifiedDMG(in: updatesRoot, plan: plan) {
      state = .ready(version: plan.tag, dmgURL: cached.dmgURL, sha256: cached.sha256)
      return
    }

    activeTask?.cancel()
    state = .downloading(version: plan.tag, progress: 0)
    let root = updatesRoot
    activeTask = Task { [weak self] in
      guard let self else { return }
      do {
        let (dmgURL, digest) = try await Self.downloadAndVerify(plan: plan, updatesRoot: root) { [weak self] progress in
          Task { @MainActor [weak self] in
            guard let self, case .downloading(let v, _) = self.state, v == plan.tag else { return }
            self.state = .downloading(version: plan.tag, progress: progress)
          }
        } onVerifying: { [weak self] in
          Task { @MainActor [weak self] in
            guard let self else { return }
            self.state = .verifying(version: plan.tag)
          }
        }
        guard !Task.isCancelled else { return }
        self.state = .ready(version: plan.tag, dmgURL: dmgURL, sha256: digest)
      } catch {
        guard !Task.isCancelled else { return }
        self.state = .failed(version: plan.tag, message: error.localizedDescription)
      }
    }
  }

  /// Stages the verified `.app` from the ready DMG and spawns a detached atomic replacer + relauncher.
  func installReadyUpdateAndRelaunch(chinese: Bool) throws -> UpdateInstallLaunchResult {
    guard case .ready(let versionTag, let dmgURL, let expectedSHA) = state else {
      throw AppUpdateError.installFailed("No verified update is ready to install.")
    }
    let plan = try AppReleaseAssetPlan(rawVersion: versionTag)

    // Never overwrite a local development build — open the verified DMG instead.
    if Bundle.main.object(forInfoDictionaryKey: "DreamSkinDevelopmentBuild") as? Bool == true {
      return .openVerifiedDMG(
        dmgURL,
        reason: chinese
          ? "当前运行的是开发版，为避免覆盖本地开发环境，已为你打开校验通过的新版 DMG 安装包。"
          : "You are running a development build. Opened the verified DMG instead of overwriting your dev bundle."
      )
    }

    let targetApp = Bundle.main.bundleURL
    let parentDir = targetApp.deletingLastPathComponent()
    if !FileManager.default.isWritableFile(atPath: parentDir.path) || targetApp.pathExtension != "app" {
      return .openVerifiedDMG(
        dmgURL,
        reason: chinese
          ? "当前安装目录需要管理员权限，已为你打开校验通过的新版 DMG，请拖入「应用程序」完成替换。"
          : "The current install location requires administrator permission. Opened the verified DMG to drag into Applications."
      )
    }

    state = .installing(version: versionTag)

    // Re-verify cached DMG checksum before staging
    _ = try AppUpdateVerifier.verifyDownloadedDMG(at: dmgURL, expectedSHA256: expectedSHA)

    // Stage verified .app into a private 0700 temp directory
    let stageRoot = FileManager.default.temporaryDirectory
      .appendingPathComponent("dreamskin-stage-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(
      at: stageRoot,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700]
    )
    let stagedApp = stageRoot.appendingPathComponent(AppReleaseAssetPlan.expectedAppName, isDirectory: true)
    do {
      try Self.extractAndVerifyApp(from: dmgURL, to: stagedApp, expectedVersion: plan.version)
    } catch {
      try? FileManager.default.removeItem(at: stageRoot)
      state = .ready(version: versionTag, dmgURL: dmgURL, sha256: expectedSHA)
      throw error
    }

    let backupApp = parentDir.appendingPathComponent(".dreamskin-backup-\(UUID().uuidString).app", isDirectory: true)
    let helperScript = Self.atomicReplaceHelperScript()
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/sh")
    proc.arguments = [
      "-c", helperScript, "dreamskin-updater",
      String(ProcessInfo.processInfo.processIdentifier),
      targetApp.path,
      backupApp.path,
      stagedApp.path,
      stageRoot.path
    ]
    proc.standardInput = FileHandle.nullDevice
    proc.standardOutput = FileHandle.nullDevice
    proc.standardError = FileHandle.nullDevice
    try proc.run()
    return .relaunching
  }

  // MARK: - Background Worker Primitives

  private nonisolated static func downloadAndVerify(
    plan: AppReleaseAssetPlan,
    updatesRoot: URL,
    onProgress: @escaping @Sendable (Double) -> Void,
    onVerifying: @escaping @Sendable () -> Void
  ) async throws -> (URL, String) {
    guard AppReleaseAssetPlan.isAllowedDownloadURL(plan.checksumsURL),
          AppReleaseAssetPlan.isAllowedDownloadURL(plan.dmgURL) else {
      throw AppUpdateError.disallowedURL(plan.dmgURL.absoluteString)
    }

    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 20
    config.timeoutIntervalForResource = 300
    config.waitsForConnectivity = false

    // 1. Download & parse SHA256SUMS.txt
    let sumDelegate = StrictUpdateDownloadDelegate(onProgress: { _ in })
    let sumSession = URLSession(configuration: config, delegate: sumDelegate, delegateQueue: nil)
    defer { sumSession.finishTasksAndInvalidate() }
    let sumFile = try await sumDelegate.startDownload(session: sumSession, url: plan.checksumsURL)
    defer { try? FileManager.default.removeItem(at: sumFile) }
    let sumData = try Data(contentsOf: sumFile)
    guard Int64(sumData.count) <= AppReleaseAssetPlan.maxChecksumsBytes,
          let sumText = String(data: sumData, encoding: .utf8) else {
      throw AppUpdateError.invalidChecksums("unreadable or oversized")
    }
    let expectedDigest = try AppUpdateChecksums.parseDigest(from: sumText, expectedFilename: plan.dmgFilename)

    // 2. Download DMG with progress
    let dmgDelegate = StrictUpdateDownloadDelegate(onProgress: onProgress)
    let dmgSession = URLSession(configuration: config, delegate: dmgDelegate, delegateQueue: nil)
    defer { dmgSession.finishTasksAndInvalidate() }
    let tempDMG = try await dmgDelegate.startDownload(session: dmgSession, url: plan.dmgURL)
    defer { try? FileManager.default.removeItem(at: tempDMG) }

    // 3. Verify size + SHA-256 + read-only mount + bundle/signature check
    onVerifying()
    let actualDigest = try AppUpdateVerifier.verifyDownloadedDMG(at: tempDMG, expectedSHA256: expectedDigest)
    try verifyDMGContentsReadOnly(dmgURL: tempDMG, expectedVersion: plan.version)

    // 4. Commit verified DMG into updatesRoot/vX.Y.Z/ and prune old cached versions
    let fm = FileManager.default
    try fm.createDirectory(at: updatesRoot, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try AppUpdateVerifier.rejectSymlink(at: updatesRoot)
    if let siblings = try? fm.contentsOfDirectory(at: updatesRoot, includingPropertiesForKeys: nil) {
      for item in siblings where item.lastPathComponent != plan.tag {
        try? fm.removeItem(at: item)
      }
    }
    let versionDir = updatesRoot.appendingPathComponent(plan.tag, isDirectory: true)
    try? fm.removeItem(at: versionDir)
    try fm.createDirectory(at: versionDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let finalDMG = versionDir.appendingPathComponent(plan.dmgFilename, isDirectory: false)
    let shaMarker = versionDir.appendingPathComponent("SHA256.verified", isDirectory: false)
    try fm.moveItem(at: tempDMG, to: finalDMG)
    try (actualDigest + "\n").write(to: shaMarker, atomically: true, encoding: .utf8)
    return (finalDMG, actualDigest)
  }

  private nonisolated static func verifyDMGContentsReadOnly(dmgURL: URL, expectedVersion: String) throws {
    let mountRoot = FileManager.default.temporaryDirectory
      .appendingPathComponent("dreamskin-mnt-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: mountRoot, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: mountRoot) }

    let mountPoint = try attachDMGReadOnly(dmgURL: dmgURL, mountRoot: mountRoot)
    defer { detachDMG(mountPoint: mountPoint) }
    let mountedApp = mountPoint.appendingPathComponent(AppReleaseAssetPlan.expectedAppName, isDirectory: true)
    try AppUpdateVerifier.verifyAppBundle(at: mountedApp, expectedVersion: expectedVersion)
  }

  private nonisolated static func extractAndVerifyApp(from dmgURL: URL, to destinationApp: URL, expectedVersion: String) throws {
    let mountRoot = FileManager.default.temporaryDirectory
      .appendingPathComponent("dreamskin-mnt-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: mountRoot, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: mountRoot) }

    let mountPoint = try attachDMGReadOnly(dmgURL: dmgURL, mountRoot: mountRoot)
    defer { detachDMG(mountPoint: mountPoint) }

    let mountedApp = mountPoint.appendingPathComponent(AppReleaseAssetPlan.expectedAppName, isDirectory: true)
    try AppUpdateVerifier.verifyAppBundle(at: mountedApp, expectedVersion: expectedVersion)

    let ditto = Process()
    ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    ditto.arguments = [mountedApp.path, destinationApp.path]
    try ditto.run()
    ditto.waitUntilExit()
    guard ditto.terminationStatus == 0 else {
      throw AppUpdateError.installFailed("ditto copy from DMG failed with status \(ditto.terminationStatus)")
    }
    try AppUpdateVerifier.verifyAppBundle(at: destinationApp, expectedVersion: expectedVersion)
  }

  private nonisolated static func attachDMGReadOnly(dmgURL: URL, mountRoot: URL) throws -> URL {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
    proc.arguments = ["attach", "-nobrowse", "-readonly", "-plist", "-mountrandom", mountRoot.path, dmgURL.path]
    let outPipe = Pipe()
    let errPipe = Pipe()
    proc.standardOutput = outPipe
    proc.standardError = errPipe
    try proc.run()
    proc.waitUntilExit()
    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
    guard proc.terminationStatus == 0,
          let plist = try? PropertyListSerialization.propertyList(from: outData, format: nil) as? [String: Any],
          let entities = plist["system-entities"] as? [[String: Any]],
          let mountPath = entities.compactMap({ $0["mount-point"] as? String }).first else {
      let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
      throw AppUpdateError.invalidBundle("failed to mount DMG: \(errText.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
    return URL(fileURLWithPath: mountPath, isDirectory: true)
  }

  private nonisolated static func detachDMG(mountPoint: URL) {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
    proc.arguments = ["detach", "-quiet", mountPoint.path]
    proc.standardOutput = FileHandle.nullDevice
    proc.standardError = FileHandle.nullDevice
    try? proc.run()
    proc.waitUntilExit()
  }

  /// POSIX helper script that waits for parent PID exit, atomically swaps target with backup+rollback, and relaunches.
  /// All arguments are passed via positional parameters ($1..$5) with zero string interpolation.
  nonisolated static func atomicReplaceHelperScript() -> String {
    """
    set -eu
    PARENT_PID="$1"
    TARGET_APP="$2"
    BACKUP_APP="$3"
    STAGED_APP="$4"
    STAGE_ROOT="$5"

    # Wait up to 15s for parent process to exit cleanly
    i=0
    while kill -0 "$PARENT_PID" 2>/dev/null; do
      i=$((i + 1))
      if [ "$i" -ge 150 ]; then
        rm -rf "$STAGE_ROOT"
        exit 1
      fi
      sleep 0.1
    done

    # Never follow symlinks
    if [ -L "$TARGET_APP" ] || [ -L "$STAGED_APP" ]; then
      rm -rf "$STAGE_ROOT"
      exit 1
    fi

    HAD_TARGET=0
    if [ -d "$TARGET_APP" ]; then
      HAD_TARGET=1
      mv "$TARGET_APP" "$BACKUP_APP"
    fi

    if mv "$STAGED_APP" "$TARGET_APP" && /usr/bin/codesign --verify --deep --strict "$TARGET_APP" >/dev/null 2>&1; then
      if [ "$HAD_TARGET" -eq 1 ]; then
        rm -rf "$BACKUP_APP"
      fi
      rm -rf "$STAGE_ROOT"
      /usr/bin/open -n "$TARGET_APP" >/dev/null 2>&1 || true
      exit 0
    fi

    # Rollback on any swap or verification failure
    rm -rf "$TARGET_APP"
    if [ "$HAD_TARGET" -eq 1 ] && [ -d "$BACKUP_APP" ]; then
      mv "$BACKUP_APP" "$TARGET_APP"
    fi
    rm -rf "$STAGE_ROOT"
    exit 1
    """
  }
}
