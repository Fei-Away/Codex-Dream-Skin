import Foundation
import DreamSkinCore

@main enum LegacyRecoveryChecks {
  static func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try !condition() { throw NSError(domain: message, code: 1) }
  }
  static func main() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let active = root.appendingPathComponent("theme")
    try fm.createDirectory(at: active, withIntermediateDirectories: false)
    let config = Data(#"{"schemaVersion":1,"id":"legacy-room","name":"My old theme","image":"background.jpg"}"#.utf8)
    try config.write(to: active.appendingPathComponent("theme.json"))
    let image = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
    try image.write(to: active.appendingPathComponent("background.jpg"))
    let preferences = Data(#"{"schemaVersion":1,"themes":{"legacy-room":{"transparency":37.5}}}"#.utf8)
    let prefsURL = root.appendingPathComponent("theme-preferences.json")
    try preferences.write(to: prefsURL)
    try check(try SavedThemeOperations.recoverCurrentTheme(stateRoot: root) == "legacy-room", "Preserve old ID")
    let recovered = root.appendingPathComponent("themes/legacy-room")
    try check(try Data(contentsOf: recovered.appendingPathComponent("theme.json")) == config, "Preserve configuration bytes")
    try check(try Data(contentsOf: recovered.appendingPathComponent("background.jpg")) == image, "Preserve artwork")
    try check(!fm.fileExists(atPath: recovered.appendingPathComponent("theme.css").path), "Legacy CSS absence preserved")
    try check(try Data(contentsOf: prefsURL) == preferences, "Preferences untouched")
    try check(try Data(contentsOf: active.appendingPathComponent("theme.json")) == config, "Active theme untouched")
    // Export explicit wallpaper composition as authored art, without changing the library.
    let archive = root.appendingPathComponent("composition.zip")
    try SavedThemeOperations.exportZIP(id: "legacy-room", themesRoot: root.appendingPathComponent("themes"),
      destination: archive, appearanceEntry: .init(appearanceOverrides: .init(imageFocusX: 20, imageFocusY: 80, imageZoom: 150)))
    let unzip = Process()
    let pipe = Pipe()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    unzip.arguments = ["-p", archive.path, "theme.json"]
    unzip.standardOutput = pipe
    try unzip.run()
    let exported = pipe.fileHandleForReading.readDataToEndOfFile()
    unzip.waitUntilExit()
    try check(unzip.terminationStatus == 0, "Export contains theme.json")
    let object = try JSONSerialization.jsonObject(with: exported) as! [String: Any]
    let art = object["art"] as! [String: Double]
    try check(art["focusX"] == 0.2 && art["focusY"] == 0.8 && art["zoom"] == 1.5,
              "Export must preserve wallpaper composition")
    try check(try Data(contentsOf: recovered.appendingPathComponent("theme.json")) == config,
              "Export must not modify saved theme")
    var rejected = false
    do { _ = try SavedThemeOperations.recoverCurrentTheme(stateRoot: root) } catch { rejected = true }
    try check(rejected, "Never overwrite an existing theme")
    try fm.removeItem(at: recovered)
    try fm.removeItem(at: active.appendingPathComponent("background.jpg"))
    try fm.createSymbolicLink(at: active.appendingPathComponent("background.jpg"), withDestinationURL: URL(fileURLWithPath: CommandLine.arguments[1]))
    rejected = false
    do { _ = try SavedThemeOperations.recoverCurrentTheme(stateRoot: root) } catch { rejected = true }
    try check(rejected && !fm.fileExists(atPath: recovered.path), "Reject linked artwork without publishing")
    try fm.removeItem(at: active.appendingPathComponent("background.jpg"))
    try Data([0xff, 0xd8, 0xff, 0x00]).write(to: active.appendingPathComponent("background.jpg"))
    rejected = false
    do { _ = try SavedThemeOperations.recoverCurrentTheme(stateRoot: root) } catch { rejected = true }
    try check(rejected && !fm.fileExists(atPath: recovered.path), "Reject undecodable artwork without publishing")
    try check(try Data(contentsOf: prefsURL) == preferences, "Failures preserve old preferences")
    print("PASS: legacy recovery preserves active data and preferences, refuses overwrite and invalid artwork")
  }
}
