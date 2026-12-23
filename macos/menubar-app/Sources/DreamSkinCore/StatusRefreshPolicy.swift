import Foundation

public struct StatusRefreshCadence: Equatable, Sendable {
  public let intervalSeconds: TimeInterval
  public let toleranceSeconds: TimeInterval
  public let deep: Bool

  public init(intervalSeconds: TimeInterval, toleranceSeconds: TimeInterval, deep: Bool) {
    self.intervalSeconds = intervalSeconds
    self.toleranceSeconds = toleranceSeconds
    self.deep = deep
  }
}

public enum StatusRefreshPolicy {
  public static let activeInterval: TimeInterval = 10
  public static let activeTolerance: TimeInterval = 2
  public static let idleCodexRunningInterval: TimeInterval = 120
  public static let idleCodexRunningTolerance: TimeInterval = 30
  public static let idleCodexStoppedInterval: TimeInterval = 300
  public static let idleCodexStoppedTolerance: TimeInterval = 60

  /// Event-driven status observers handle state transitions immediately; the
  /// timer is only a bounded reconciliation fallback. Stay responsive while
  /// the user is actively viewing or editing, and back off sharply in the
  /// background so the menu bar app does not fork shell probes every 10s.
  public static func cadence(
    appActive: Bool,
    libraryWindowVisible: Bool,
    appearanceEditorOpen: Bool,
    busy: Bool,
    codexRunning: Bool,
    hasTransientOperation: Bool = false
  ) -> StatusRefreshCadence {
    if busy || hasTransientOperation || appearanceEditorOpen || (appActive && libraryWindowVisible) {
      return StatusRefreshCadence(
        intervalSeconds: activeInterval,
        toleranceSeconds: activeTolerance,
        deep: true
      )
    }
    if codexRunning {
      return StatusRefreshCadence(
        intervalSeconds: idleCodexRunningInterval,
        toleranceSeconds: idleCodexRunningTolerance,
        deep: true
      )
    }
    return StatusRefreshCadence(
      intervalSeconds: idleCodexStoppedInterval,
      toleranceSeconds: idleCodexStoppedTolerance,
      deep: false
    )
  }
}

public struct StateDirectoryStamp: Equatable, Sendable {
  public static let watchedRelativePaths = [
    "state.json",
    "operation-state.plist",
    "theme/theme.json",
  ]

  public let entries: [String]

  public init(entries: [String]) {
    self.entries = entries
  }

  /// Captures metadata only for the runtime state files that affect status.
  /// Log files in the same state directory are ignored so log appends do not
  /// trigger status refreshes.
  public static func capture(
    stateRoot: URL,
    fileManager: FileManager = .default
  ) -> StateDirectoryStamp {
    let entries = watchedRelativePaths.map { relativePath -> String in
      let path = stateRoot.appendingPathComponent(relativePath).path
      guard let attrs = try? fileManager.attributesOfItem(atPath: path) else {
        return "\(relativePath):missing"
      }
      let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSinceReferenceDate ?? 0
      let size = (attrs[.size] as? NSNumber)?.int64Value ?? -1
      let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
      return "\(relativePath):\(mtime):\(size):\(inode)"
    }
    return StateDirectoryStamp(entries: entries)
  }
}
