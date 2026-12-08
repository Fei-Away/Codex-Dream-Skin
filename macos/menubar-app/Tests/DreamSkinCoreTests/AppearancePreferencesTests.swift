import Foundation
import XCTest
@testable import DreamSkinCore

final class AppearancePreferencesTests: XCTestCase {
  typealias Preferences = ThemeTransparencyPreferences
  typealias Entry = Preferences.Entry
  typealias Profiles = Preferences.AppearanceProfiles

  private func withPreferences(_ body: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(directory.appendingPathComponent("theme-preferences.json"))
  }

  private func read(_ source: String, at url: URL) throws -> Preferences {
    try Data(source.utf8).write(to: url)
    return try Preferences.read(from: url)
  }

  func testAllSettingsRoundTripAndLegacySixtySurvives() throws {
    try withPreferences { url in
      var preferences = Preferences()
      preferences.themes["legacy"] = .init(transparency: 60)
      preferences.themes["room"] = .init(
        transparency: 0,
        surfaceTransparency: .init(composer: 45, composerFocused: 51, sidebar: 100, message: 0, messageFocused: 37),
        transparencyEnabled: false, followTheme: true,
        appearanceOverrides: .init(overlayColor: "#aabbcc", textColor: "#FFFFFF", mutedColor: "#dadada",
          composerColor: "#111111", menuColor: "#222222", overlayOpacity: 0, composerBlur: 0, menuBlur: 60,
          accentColor: "#67DCE7", menuTransparency: 100, borderOpacity: 0, shell: .dark, caretColor: "#9CFFC4"),
        appearancePreset: .hackerGreen, appearancePresetEditable: true)
      try preferences.write(to: url)
      XCTAssertEqual(try Preferences.read(from: url), preferences)
      XCTAssertEqual(try Preferences.read(from: url).themes["legacy"]?.transparency, 60)
      XCTAssertEqual(Entry(), .init())
      XCTAssertTrue(Entry().isEmpty)
      XCTAssertFalse(Entry(appearancePresetEditable: true).isEmpty)
      XCTAssertFalse(Entry(appearancePresetEditable: true).isValid)
      XCTAssertFalse(Entry(surfaceTransparency: .init()).isValid)
      XCTAssertFalse(Entry(appearanceOverrides: .init()).isValid)
    }
  }

  func testFocusedValuesInheritNormalThenLegacyGlobalWithoutMaterializing() {
    var entry = Entry(transparency: 60, surfaceTransparency: .init(composer: 0, message: 81))
    XCTAssertEqual(entry.effectiveSurfaceTransparency(\.composerFocused, inheriting: \.composer), 0)
    XCTAssertEqual(entry.effectiveSurfaceTransparency(\.messageFocused, inheriting: \.message), 81)
    XCTAssertEqual(entry.effectiveSurfaceTransparency(\.sidebar), 60)
    XCTAssertNil(entry.surfaceTransparency?.composerFocused)
    entry.surfaceTransparency?.composerFocused = 100
    XCTAssertEqual(entry.effectiveSurfaceTransparency(\.composerFocused, inheriting: \.composer), 100)
    entry.followTheme = true
    XCTAssertNil(entry.effectiveSurfaceTransparency(\.composerFocused, inheriting: \.composer))
    XCTAssertEqual(entry.surfaceTransparency?.composer, 0)
    entry.followTheme = nil
    entry.transparencyEnabled = false
    XCTAssertNil(entry.effectiveSurfaceTransparency(\.composer))
    XCTAssertNil(Entry().effectiveSurfaceTransparency(\.sidebar))
    XCTAssertEqual(authoredThemeTransparency(panel: nil), 30)
  }

  func testMalformedShapesAndNullsFailClosed() throws {
    try withPreferences { url in
      for invalid in [
        #"{"themes":{}}"#, #"{"schemaVersion":true,"themes":{}}"#,
        #"{"schemaVersion":1,"themes":{},"unknown":{}}"#,
        #"{"schemaVersion":1,"themes":{},"appearanceProfiles":null}"#,
        #"{"schemaVersion":1,"themes":{"room":null}}"#,
      ] {
        XCTAssertThrowsError(try read(invalid, at: url), invalid)
      }
      for entry in [
        "{}", "null", "[]",
        #"{"transparency":true}"#, #"{"transparency":null}"#, #"{"transparency":"60"}"#,
        #"{"transparency":101}"#, #"{"transparency":-1}"#,
        #"{"transparency":60,"unknown":1}"#, #"{"renderDiagnostics":{}}"#,
        #"{"appearancePresetEditable":true}"#, #"{"appearancePreset":null}"#,
        #"{"appearancePreset":"unknown"}"#, #"{"transparencyEnabled":0}"#,
        #"{"followTheme":null}"#, #"{"followTheme":"true"}"#,
        #"{"surfaceTransparency":null}"#, #"{"surfaceTransparency":{}}"#,
        #"{"surfaceTransparency":{"composer":true}}"#,
        #"{"surfaceTransparency":{"sidebar":null}}"#,
        #"{"surfaceTransparency":{"message":100.1}}"#,
        #"{"surfaceTransparency":{"message":0,"unknown":0}}"#,
        #"{"appearanceOverrides":null}"#, #"{"appearanceOverrides":{}}"#,
        #"{"appearanceOverrides":{"menuBlur":true}}"#,
        #"{"appearanceOverrides":{"composerBlur":61}}"#,
        #"{"appearanceOverrides":{"overlayOpacity":-1}}"#,
        #"{"appearanceOverrides":{"overlayOpacity":null}}"#,
        #"{"appearanceOverrides":{"menuTransparency":101}}"#,
        #"{"appearanceOverrides":{"borderOpacity":"40"}}"#,
        #"{"appearanceOverrides":{"shell":"system"}}"#,
        #"{"appearanceOverrides":{"shell":null}}"#,
        #"{"appearanceOverrides":{"composerBlur":0,"unknown":0}}"#,
        #"{"appearanceOverrides":{"textColor":"red"}}"#,
        ##"{"appearanceOverrides":{"textColor":"#11223300"}}"##,
        #"{"appearanceOverrides":{"caretColor":null}}"#,
      ] {
        let source = #"{"schemaVersion":1,"themes":{"room":"# + entry + "}}"
        XCTAssertThrowsError(try read(source, at: url), entry)
      }
      for field in ["overlayOpacity", "composerBlur", "menuBlur", "menuTransparency", "borderOpacity"] {
        let source = #"{"schemaVersion":1,"themes":{"room":{"appearanceOverrides":{"#
          + "\"\(field)\":true}}}}"
        XCTAssertThrowsError(try read(source, at: url), field)
      }
    }
  }

  func testProfileNamesUseNFCUTF16AndOnlyASCIICaseFold() throws {
    XCTAssertTrue(Profiles.isValidName(String(repeating: "😀", count: 32)))
    XCTAssertFalse(Profiles.isValidName(String(repeating: "😀", count: 33)))
    XCTAssertFalse(Profiles.isValidName(String(repeating: "a", count: 65)))
    for invalid in ["", " Name", "Name ", "a\nb", "a\u{200D}b", "a\u{FEFF}b", "e\u{301}"] {
      XCTAssertFalse(Profiles.isValidName(invalid), invalid)
    }
    let normalized = Profiles.normalizedName("e\u{301}")
    XCTAssertEqual(Array(normalized.utf8), Array("é".utf8))
    XCTAssertTrue(Profiles.isValidName(normalized))
    var library = Profiles()
    library.profiles["Name"] = .init()
    XCTAssertTrue(library.containsName("name"))
    for (first, second) in [("ı", "I"), ("ß", "ẞ"), ("ß", "SS"), ("é", "É")] {
      library.profiles[first] = .init()
      XCTAssertFalse(library.containsName(second), "\(first)/\(second)")
    }
    try withPreferences { url in
      var preferences = Preferences()
      library.profiles["I"] = .init()
      library.profiles["ẞ"] = .init()
      library.profiles["SS"] = .init()
      library.profiles["É"] = .init()
      library.profiles["中文😀"] = .init()
      library.selected = "中文😀"
      preferences.appearanceProfiles = ["room": library]
      try preferences.write(to: url)
      XCTAssertEqual(try Preferences.read(from: url), preferences)
      library.profiles["name"] = .init()
      preferences.appearanceProfiles = ["room": library]
      XCTAssertThrowsError(try preferences.write(to: url))
      XCTAssertThrowsError(try read(#"{"schemaVersion":1,"themes":{},"appearanceProfiles":{"room":{"profiles":{"e\u0301":{}}}}}"#, at: url))
      XCTAssertThrowsError(try read(#"{"schemaVersion":1,"themes":{},"appearanceProfiles":{"room":{"profiles":{"é":{},"e\u0301":{}}}}}"#, at: url))
      XCTAssertThrowsError(try read(#"{"schemaVersion":1,"themes":{},"appearanceProfiles":{"room":{"profiles":{"é":{}},"selected":"e\u0301"}}}"#, at: url))
    }
  }

  func testProfileShapeSelectionAndLimits() throws {
    try withPreferences { url in
      for invalid in [
        "null", "[]", #"{"room":{}}"#, #"{"room":{"profiles":null}}"#,
        #"{"room":{"profiles":{},"unknown":0}}"#,
        #"{"room":{"profiles":{"Demo":{},"demo":{}}}}"#,
        #"{"room":{"profiles":{"Demo":{}},"selected":"demo"}}"#,
        #"{"room":{"profiles":{"Demo":{}},"selected":null}}"#,
        #"{"room":{"profiles":{"Demo":{"appearancePreset":"true-color"}}}}"#,
        #"{"room":{"profiles":{"Demo":{"appearancePresetEditable":false}}}}"#,
        #"{"room":{"profiles":{"Demo":{"transparency":null}}}}"#,
        #"{"room":{"profiles":{"Demo":{"surfaceTransparency":{}}}}}"#,
        #"{"room":{"profiles":{"Demo":{"appearanceOverrides":{"menuBlur":true}}}}}"#,
      ] {
        XCTAssertThrowsError(try read(#"{"schemaVersion":1,"themes":{},"appearanceProfiles":"# + invalid + "}", at: url), invalid)
      }
      var library = Profiles()
      for index in 0..<Profiles.limit { library.profiles["Profile \(index)"] = .init() }
      library.selected = "Profile 0"
      var preferences = Preferences()
      preferences.appearanceProfiles = ["room": library]
      try preferences.write(to: url)
      XCTAssertEqual(try Preferences.read(from: url), preferences)
      preferences.appearanceProfiles?["room"]?.profiles["Overflow"] = .init()
      XCTAssertThrowsError(try preferences.write(to: url))
      let source = #"{"schemaVersion":1,"themes":{},"appearanceProfiles":{"room":{"profiles":{"Empty":{}},"selected":"Empty"}}}"#
      XCTAssertEqual(try read(source, at: url).appearanceProfiles?["room"]?.profiles["Empty"], .init())
    }
  }

  func testPreviewCancelPreservesConcurrentEntriesAndWholeProfileLibrary() throws {
    try withPreferences { url in
      var preferences = Preferences()
      preferences.themes["room"] = .init(transparency: 60)
      var profiles = Profiles()
      profiles.profiles["Named"] = .init()
      preferences.appearanceProfiles = ["room": profiles]
      try preferences.write(to: url)
      var session = Preferences.AppearancePreview(url: url, themeID: "room",
        original: preferences.themes["room"], originalProfiles: profiles)
      try session.update(.init(transparency: 0))
      var concurrent = try Preferences.read(from: url)
      concurrent.themes["other"] = .init(transparency: 91)
      try concurrent.write(to: url)
      try session.cancel()
      let restored = try Preferences.read(from: url)
      XCTAssertEqual(restored.themes["room"]?.transparency, 60)
      XCTAssertEqual(restored.themes["other"]?.transparency, 91)

      session = .init(url: url, themeID: "room", original: restored.themes["room"], originalProfiles: profiles)
      try session.update(.init(transparency: 11))
      concurrent = try Preferences.read(from: url)
      concurrent.appearanceProfiles?["room"]?.profiles["External"] = .init(transparency: 92)
      try concurrent.write(to: url)
      XCTAssertThrowsError(try session.update(.init(transparency: 99)))
      XCTAssertThrowsError(try session.save(.init(transparency: 11), profiles: profiles))
      try session.cancel()
      XCTAssertEqual(try Preferences.read(from: url), concurrent)

      session = .init(url: url, themeID: "room", original: concurrent.themes["room"],
        originalProfiles: concurrent.appearanceProfiles?["room"])
      try session.update(.init(transparency: 12))
      concurrent = try Preferences.read(from: url)
      concurrent.themes["room"] = .init(transparency: 93)
      try concurrent.write(to: url)
      XCTAssertThrowsError(try session.update(.init(transparency: 99)))
      try session.cancel()
      XCTAssertEqual(try Preferences.read(from: url), concurrent)
    }
  }

  func testNamedProfileSaveEmptySnapshotAndBuiltInIdentity() throws {
    try withPreferences { url in
      var profiles = Profiles()
      profiles.profiles["My glass"] = .init(transparency: 0, appearanceOverrides: .init(composerBlur: 0))
      profiles.selected = "My glass"
      var session = Preferences.AppearancePreview(url: url, themeID: "room", original: nil)
      let named = try XCTUnwrap(profiles.profiles["My glass"])
      try session.update(named)
      try session.save(named, profiles: profiles)
      var preferences = try Preferences.read(from: url)
      XCTAssertEqual(preferences.themes["room"], named)
      session = .init(url: url, themeID: "room", original: named, originalProfiles: profiles)
      profiles.selected = nil
      let preset = Entry(appearancePreset: .trueColor, appearancePresetEditable: false)
      try session.update(preset)
      try session.save(preset, profiles: profiles)
      preferences = try Preferences.read(from: url)
      XCTAssertEqual(preferences.themes["room"], preset)
      XCTAssertEqual(preferences.appearanceProfiles?["room"]?.profiles["My glass"], named)

      session = .init(url: url, themeID: "room", original: preset, originalProfiles: profiles)
      profiles.profiles["Empty"] = .init()
      profiles.selected = "Empty"
      try session.update(.init())
      try session.save(.init(), profiles: profiles)
      preferences = try Preferences.read(from: url)
      XCTAssertNil(preferences.themes["room"])
      XCTAssertEqual(preferences.appearanceProfiles?["room"]?.selected, "Empty")
      XCTAssertEqual(preferences.appearanceProfiles?["room"]?.profiles["Empty"], .init())
    }
  }

  func testUnchangedSaveAndFailedSaveKeepOwnership() throws {
    try withPreferences { url in
      var preferences = Preferences()
      let original = Entry(transparency: 60)
      preferences.themes["room"] = original
      preferences.appearanceProfiles = ["room": .init()]
      try preferences.write(to: url)
      let bytes = try Data(contentsOf: url)
      var session = Preferences.AppearancePreview(url: url, themeID: "room",
        original: original, originalProfiles: .init())
      try session.update(original)
      try session.save(original, profiles: .init())
      XCTAssertEqual(try Data(contentsOf: url), bytes)
      try session.update(.init(transparency: 0))
      var invalid = Profiles()
      invalid.profiles[" "] = .init()
      XCTAssertThrowsError(try session.save(.init(transparency: 0), profiles: invalid))
      XCTAssertEqual(try Preferences.read(from: url).themes["room"]?.transparency, 0)
      try session.cancel()
      XCTAssertEqual(try Preferences.read(from: url), preferences)

      var detached = Profiles()
      detached.profiles["Stored"] = .init(transparency: 44)
      detached.selected = "Stored"
      preferences.appearanceProfiles = ["room": detached]
      try preferences.write(to: url)
      let detachedBytes = try Data(contentsOf: url)
      session = .init(url: url, themeID: "room", original: original, originalProfiles: detached)
      try session.save(original, profiles: detached)
      XCTAssertEqual(try Data(contentsOf: url), detachedBytes)
    }
  }

  func testBoundedReadWriteAndCatalogValidation() throws {
    try withPreferences { url in
      try Data(repeating: 32, count: 262_145).write(to: url)
      XCTAssertThrowsError(try Preferences.read(from: url))
      var preferences = Preferences()
      preferences.themes["room"] = .init(transparency: .nan)
      XCTAssertThrowsError(try preferences.write(to: url))
      preferences.themes = Dictionary(uniqueKeysWithValues: (0..<8_000).map { ("Theme \($0)", Entry(transparency: 60)) })
      XCTAssertThrowsError(try preferences.write(to: url))

      var records: [String: Any] = [:]
      for preset in Preferences.AppearancePreset.allCases {
        records[preset.rawValue] = [
          "transparency": 100,
          "surfaceTransparency": ["composer": 0, "composerFocused": 0, "sidebar": 100, "message": 100, "messageFocused": 100],
          "appearanceOverrides": ["composerBlur": 0]
        ]
      }
      try JSONSerialization.data(withJSONObject: records).write(to: url)
      XCTAssertEqual(try Preferences.readAppearancePresets(from: url).count, 7)
      records["extra"] = records["author"]
      try JSONSerialization.data(withJSONObject: records).write(to: url)
      XCTAssertThrowsError(try Preferences.readAppearancePresets(from: url))
      records["extra"] = nil
      records["author"] = ["transparency": true, "surfaceTransparency": [:], "appearanceOverrides": ["composerBlur": 0]]
      try JSONSerialization.data(withJSONObject: records).write(to: url)
      XCTAssertThrowsError(try Preferences.readAppearancePresets(from: url))
    }
  }
}
