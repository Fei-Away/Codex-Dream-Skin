import Foundation

@main
struct StatusRefreshPolicyChecks {
  static func expect(_ condition: Bool, _ message: String) {
    if !condition {
      fputs("FAIL: \(message)\n", stderr)
      exit(1)
    }
  }

  static func main() throws {
    let activeFocused = StatusRefreshPolicy.cadence(
      appActive: true,
      libraryWindowVisible: true,
      appearanceEditorOpen: false,
      busy: false,
      codexRunning: false
    )
    expect(activeFocused == StatusRefreshCadence(intervalSeconds: 10, toleranceSeconds: 2, deep: true),
           "focused library window must retain 10s deep cadence with 2s tolerance")

    let activeEditor = StatusRefreshPolicy.cadence(
      appActive: false,
      libraryWindowVisible: false,
      appearanceEditorOpen: true,
      busy: false,
      codexRunning: true
    )
    expect(activeEditor == StatusRefreshCadence(intervalSeconds: 10, toleranceSeconds: 2, deep: true),
           "open appearance editor must retain 10s deep cadence even when app is inactive")

    let activeBusy = StatusRefreshPolicy.cadence(
      appActive: false,
      libraryWindowVisible: false,
      appearanceEditorOpen: false,
      busy: true,
      codexRunning: false
    )
    expect(activeBusy == StatusRefreshCadence(intervalSeconds: 10, toleranceSeconds: 2, deep: true),
           "busy operation must retain 10s deep cadence")

    let transientOperation = StatusRefreshPolicy.cadence(
      appActive: false,
      libraryWindowVisible: false,
      appearanceEditorOpen: false,
      busy: false,
      codexRunning: true,
      hasTransientOperation: true
    )
    expect(transientOperation == StatusRefreshCadence(intervalSeconds: 10, toleranceSeconds: 2, deep: true),
           "non-empty terminal operation status must retain 10s cadence until its TTL expires")

    let idleCodexRunning = StatusRefreshPolicy.cadence(
      appActive: false,
      libraryWindowVisible: true,
      appearanceEditorOpen: false,
      busy: false,
      codexRunning: true
    )
    expect(idleCodexRunning == StatusRefreshCadence(intervalSeconds: 120, toleranceSeconds: 30, deep: true),
           "background idle with running Codex must back off to 120s deep cadence with 30s tolerance")

    let idleCodexStopped = StatusRefreshPolicy.cadence(
      appActive: false,
      libraryWindowVisible: false,
      appearanceEditorOpen: false,
      busy: false,
      codexRunning: false
    )
    expect(idleCodexStopped == StatusRefreshCadence(intervalSeconds: 300, toleranceSeconds: 60, deep: false),
           "background idle with closed Codex must back off to 300s shallow cadence with 60s tolerance")

    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("dreamskin-stamp-\(UUID().uuidString)", isDirectory: true)
    let themeDir = root.appendingPathComponent("theme", isDirectory: true)
    try fm.createDirectory(at: themeDir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }

    let initial = StateDirectoryStamp.capture(stateRoot: root, fileManager: fm)
    expect(initial.entries.allSatisfy { $0.hasSuffix(":missing") }, "missing files must yield missing stamps")

    // Log writes must not trigger a status refresh stamp change.
    try Data("log line 1\n".utf8).write(to: root.appendingPathComponent("injector.log"))
    try Data("err line 1\n".utf8).write(to: root.appendingPathComponent("injector-error.log"))
    let afterLogs = StateDirectoryStamp.capture(stateRoot: root, fileManager: fm)
    expect(afterLogs == initial, "log writes must not alter StateDirectoryStamp")

    // State file atomic update must change the stamp.
    let stateURL = root.appendingPathComponent("state.json")
    try Data("{\"session\":\"active\"}\n".utf8).write(to: stateURL, options: .atomic)
    let afterState = StateDirectoryStamp.capture(stateRoot: root, fileManager: fm)
    expect(afterState != initial, "writing state.json must alter StateDirectoryStamp")

    // Additional log appends still must not alter the stamp.
    try Data("more log bytes\n".utf8).write(to: root.appendingPathComponent("injector.log"))
    let afterMoreLogs = StateDirectoryStamp.capture(stateRoot: root, fileManager: fm)
    expect(afterMoreLogs == afterState, "subsequent log writes must not alter StateDirectoryStamp")

    // Operation state plist write must change the stamp.
    try Data("<plist/>".utf8).write(to: root.appendingPathComponent("operation-state.plist"), options: .atomic)
    let afterOp = StateDirectoryStamp.capture(stateRoot: root, fileManager: fm)
    expect(afterOp != afterState, "writing operation-state.plist must alter StateDirectoryStamp")

    // Theme metadata write must change the stamp.
    try Data("{\"id\":\"demo\"}".utf8).write(to: themeDir.appendingPathComponent("theme.json"), options: .atomic)
    let afterTheme = StateDirectoryStamp.capture(stateRoot: root, fileManager: fm)
    expect(afterTheme != afterOp, "writing theme/theme.json must alter StateDirectoryStamp")

    print("PASS: status refresh policy and state directory stamp")
  }
}
