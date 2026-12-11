import Foundation

@main
enum InMemoryAppearanceChecks {
  typealias Preferences = ThemeTransparencyPreferences

  static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try condition() == false { throw NSError(domain: "InMemoryAppearanceChecks", code: 1,
                                   userInfo: [NSLocalizedDescriptionKey: message]) }
  }

  static func withFile(_ body: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(directory.appendingPathComponent("theme-preferences.json"))
  }

  static func main() throws {
    for source in [#"{"transparency":50,"script":"x"}"#,
                   #"{"surfaceTransparency":{"sidebar":20,"unknown":0}}"#,
                   #"{"appearanceOverrides":{"imageFocusX":-1}}"#,
                   #"{"appearanceOverrides":{"imageFocusY":101}}"#,
                   #"{"appearanceOverrides":{"imageZoom":99}}"#,
                   #"{"appearanceOverrides":{"imageZoom":201}}"#,
                   #"{"appearanceOverrides":{"imageZoom":true}}"#,
                   #"{"appearanceOverrides":{"imageFocusX":null}}"#,
                   #"{"transparency":true}"#, #"{"appearanceOverrides":{"composerBlur":61}}"#] {
      var rejected = false
      do { _ = try Preferences.decodeAppearanceEntry(from: Data(source.utf8)) }
      catch { rejected = true }
      try require(rejected, "Reject unknown or invalid renderer fields")
    }
    let inherited = try Preferences.decodeAppearanceEntry(from: Data("{}".utf8))
    try require(inherited.isEmpty, "An empty draft must preserve inheritance")
    try withFile { url in
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room")
      try require(edit.initialDraft.isEmpty, "Missing preferences must inherit authored settings")
      try require(!FileManager.default.fileExists(atPath: url.path), "Opening must not create preferences")
      try edit.save(edit.initialDraft)
      try require(!FileManager.default.fileExists(atPath: url.path), "No-op save must not create preferences")
    }

    try withFile { url in
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "composition")
      let entry = Preferences.Entry(appearanceOverrides: .init(imageFocusX: 0, imageFocusY: 100, imageZoom: 150))
      try edit.save(entry)
      let reopened = try InMemoryAppearanceEdit(url: url, themeID: "composition")
      try require(reopened.initialDraft == entry, "Wallpaper composition must persist per theme")
      try edit.save(.init())
      try require(try Preferences.read(from: url).themes["composition"] == nil,
                  "Clearing composition must restore inheritance")
    }

    // Historical v1 files predate named profiles and may contain only a single opacity.
    try withFile { url in
      let legacy = Data(#"{"schemaVersion":1,"themes":{"old-theme":{"transparency":37.5},"other":{"followTheme":true}}}"#.utf8)
      try legacy.write(to: url)
      let decoded = try Preferences.read(from: url)
      try require(decoded.appearanceProfiles == nil, "Old files need no synthetic profile library")
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "old-theme")
      try require(edit.initialDraft.transparency == 37.5, "Preserve historical fractional opacity")
      try edit.save(edit.initialDraft)
      try require(try Data(contentsOf: url) == legacy, "Viewing/no-op saving historical settings must preserve exact bytes")
      try edit.save(.init(transparency: 42.5))
      let after = try Preferences.read(from: url)
      try require(after.themes["other"] == decoded.themes["other"], "Editing an old theme preserves other historical entries")
      try require(after.appearanceProfiles == nil, "Editing without profiles must not manufacture them")
    }

    try withFile { url in
      var preferences = Preferences()
      preferences.themes["room"] = .init(appearancePreset: .heavyFrost)
      try preferences.write(to: url)
      let before = try Data(contentsOf: url)
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room", presets: [
        .heavyFrost: .init(transparency: 25, appearanceOverrides: .init(composerBlur: 36.5))
      ])
      try require(edit.initialDraft.appearanceOverrides?.composerBlur == 36.5, "Resolve the existing preset for editing")
      try require(try Data(contentsOf: url) == before, "Preset expansion must stay in memory")
      try edit.save(edit.initialDraft)
      try require(try Data(contentsOf: url) == before, "No-op must preserve exact stored bytes")
    }

    try withFile { url in
      var preferences = Preferences()
      let profile = Preferences.Entry(transparency: 24)
      preferences.themes["room"] = profile
      preferences.themes["other"] = .init(transparency: 77)
      var library = Preferences.AppearanceProfiles()
      library.profiles = ["Reading": profile]
      library.selected = "Reading"
      preferences.appearanceProfiles = ["room": library]
      try preferences.write(to: url)
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room")
      preferences.themes["other"] = .init(transparency: 81)
      try preferences.write(to: url)
      try edit.save(.init(transparency: 55, surfaceTransparency: .init(composerFocused: 25.5)))
      let after = try Preferences.read(from: url)
      try require(after.themes["other"]?.transparency == 81, "Save must preserve unrelated newer preferences")
      try require(after.themes["room"]?.surfaceTransparency?.composerFocused == 25.5, "Preserve fractional settings")
      try require(after.appearanceProfiles?["room"]?.profiles["Reading"] == profile, "Keep named profiles unchanged")
      try require(after.appearanceProfiles?["room"]?.selected == nil, "Edited values must not falsely claim a selected profile")
    }

    try withFile { url in
      var preferences = Preferences()
      preferences.themes["room"] = .init(transparency: 20)
      try preferences.write(to: url)
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room")
      preferences.themes["room"] = .init(transparency: 40)
      try preferences.write(to: url)
      let before = try Data(contentsOf: url)
      var rejected = false
      do { try edit.save(.init(transparency: 60)) }
      catch { rejected = true }
      try require(rejected, "Reject conflicting external edits")
      try require(try Data(contentsOf: url) == before, "A conflict must preserve external bytes")
    }

    try withFile { url in
      var preferences = Preferences()
      preferences.themes["room"] = .init(transparency: 20)
      try preferences.write(to: url)
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room")
      let before = try Data(contentsOf: url)
      var rejected = false
      do { try edit.save(.init(appearanceOverrides: .init(composerBlur: 61))) }
      catch { rejected = true }
      try require(rejected, "Reject an out-of-range renderer proposal")
      try require(try Data(contentsOf: url) == before, "Invalid proposals must not write")
    }
    try withFile { url in
      var preferences = Preferences()
      preferences.themes["room"] = .init(transparency: 20)
      try preferences.write(to: url)
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room")
      var library = Preferences.AppearanceProfiles()
      library.profiles["External"] = .init(transparency: 35)
      preferences.appearanceProfiles = ["room": library]
      try preferences.write(to: url)
      let external = try Data(contentsOf: url)
      var rejected = false
      do { try edit.save(.init(transparency: 60)) }
      catch Preferences.AppearancePreview.Conflict.preferencesChanged { rejected = true }
      try require(rejected, "Reject externally changed profile libraries")
      try require(try Data(contentsOf: url) == external, "Profile conflict must preserve exact external bytes")
    }
    try withFile { url in
      var preferences = Preferences()
      preferences.themes["room"] = .init(transparency: 20)
      try preferences.write(to: url)
      var edit = try InMemoryAppearanceEdit(url: url, themeID: "room")
      var profiles = Preferences.AppearanceProfiles()
      profiles.profiles["Work"] = .init(transparency: 44)
      profiles.selected = "Work"
      try edit.save(.init(transparency: 44), profiles: profiles)
      try require(edit.initialProfiles == profiles, "Successful save advances profile baseline")
      profiles.profiles["Work"] = .init(transparency: 48)
      try edit.save(.init(transparency: 48), profiles: profiles)
      try require(try Preferences.read(from: url).appearanceProfiles?["room"] == profiles,
                  "Repeated saves preserve named profile selection")
      var external = try Preferences.read(from: url)
      external.appearanceProfiles?["room"]?.profiles["Work"] = .init(transparency: 66)
      try external.write(to: url)
      let bytes = try Data(contentsOf: url)
      var conflict = false
      do { try edit.save(.init(transparency: 50), profiles: profiles) }
      catch Preferences.AppearancePreview.Conflict.preferencesChanged { conflict = true }
      try require(conflict, "Repeated save still rejects external profile edits")
      try require(try Data(contentsOf: url) == bytes, "Conflict preserves external profile bytes")
    }
    print("PASS: in-memory opening, no-op, preset expansion, native save/profile preservation, conflict and validation")
  }
}
