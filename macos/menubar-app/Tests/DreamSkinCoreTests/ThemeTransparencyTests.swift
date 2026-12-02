import Foundation
import XCTest
@testable import DreamSkinCore

final class ThemeTransparencyTests: XCTestCase {
  func testNamedAppearanceSurvivesPresetSwitchAndSavesEditsInPlace() throws {
    typealias Preferences = ThemeTransparencyPreferences
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    let trueColor = Preferences.Entry(transparency: 100,
      appearanceOverrides: .init(composerBlur: 18), appearancePreset: .trueColor, appearancePresetEditable: true)
    var custom = trueColor
    custom.appearanceOverrides?.composerBlur = 6
    let name = "True color Profile"
    var library = Preferences.AppearanceProfiles()
    XCTAssertEqual(library.suggestedName(name), name)
    library.profiles[name] = custom.profileSettings
    library.selected = name
    XCTAssertEqual(library.suggestedName(name), "True color Profile 2")
    library.profiles["true color profile 2"] = .init()
    XCTAssertEqual(library.suggestedName(name), "True color Profile 3")

    var session = Preferences.AppearancePreview(url: url, themeID: "room", original: nil)
    try session.update(custom)
    XCTAssertNil(try Preferences.read(from: url).appearanceProfiles)
    try session.save(custom.profileSettings, profiles: library)
    var saved = try Preferences.read(from: url)
    XCTAssertEqual(saved.appearanceProfiles?["room"], library)
    XCTAssertEqual(saved.themes["room"]?.appearanceOverrides?.composerBlur, 6)
    XCTAssertNil(saved.themes["room"]?.appearancePreset)

    session = .init(url: url, themeID: "room", original: saved.themes["room"], originalProfiles: library)
    let purple = Preferences.Entry(appearanceOverrides: .init(composerBlur: 36), appearancePreset: .purpleMood,
                                   appearancePresetEditable: true)
    try session.update(purple)
    library.selected = nil
    let purpleSelection = Preferences.Entry(appearancePreset: .purpleMood)
    try session.save(purpleSelection, profiles: library)
    saved = try Preferences.read(from: url)
    XCTAssertEqual(saved.themes["room"], purpleSelection)
    XCTAssertEqual(saved.appearanceProfiles?["room"]?.profiles[name]?.appearanceOverrides?.composerBlur, 6)

    session = .init(url: url, themeID: "room", original: purpleSelection, originalProfiles: library)
    try session.update(try XCTUnwrap(library.profiles[name]))
    library.selected = name
    custom.appearanceOverrides?.composerBlur = 9
    library.profiles[name] = custom.profileSettings
    try session.save(custom.profileSettings, profiles: library)
    saved = try Preferences.read(from: url)
    XCTAssertEqual(saved.appearanceProfiles?["room"]?.profiles.count, 2)
    XCTAssertEqual(saved.appearanceProfiles?["room"]?.profiles[name]?.appearanceOverrides?.composerBlur, 9)
    XCTAssertEqual(saved.themes["room"], custom.profileSettings)
    XCTAssertEqual(trueColor.appearanceOverrides?.composerBlur, 18)
  }

  func testCanceledProfilePreviewDoesNotOverwriteConcurrentProfileChanges() throws {
    typealias Preferences = ThemeTransparencyPreferences
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    var old = Preferences.AppearanceProfiles()
    old.profiles["Demo"] = .init(transparency: 42)
    var preferences = Preferences()
    preferences.appearanceProfiles = ["room": old]
    try preferences.write(to: url)
    var session = Preferences.AppearancePreview(url: url, themeID: "room", original: nil, originalProfiles: old)
    let draft = Preferences.Entry(transparency: 20)
    try session.update(draft)
    var intervening = try Preferences.read(from: url)
    intervening.appearanceProfiles?["room"]?.profiles["Parallel edit"] = .init(transparency: 21)
    try intervening.write(to: url)
    XCTAssertThrowsError(try session.update(.init(transparency: 99)))
    XCTAssertThrowsError(try session.save(draft, profiles: old))
    try session.cancel()
    let saved = try Preferences.read(from: url)
    XCTAssertNil(saved.themes["room"])
    XCTAssertEqual(saved.appearanceProfiles, intervening.appearanceProfiles)

    session = .init(url: url, themeID: "room", original: nil, originalProfiles: saved.appearanceProfiles?["room"])
    try session.update(draft)
    intervening = try Preferences.read(from: url)
    intervening.appearanceProfiles?["room"]?.profiles["External selection"] = draft
    intervening.appearanceProfiles?["room"]?.selected = "External selection"
    try intervening.write(to: url)
    try session.cancel()
    XCTAssertEqual(try Preferences.read(from: url), intervening)
  }

  func testMalformedAppearanceProfilesFailClosed() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    for invalid in [
      "null", "[]", #"{"room":{"profiles":{" ":{}}}}"#,
      #"{"room":{"profiles":{"Demo":{},"demo":{}}}}"#,
      #"{"room":{"profiles":{"Demo":{"appearancePreset":"true-color"}}}}"#,
      #"{"room":{"profiles":{"Demo":{"appearanceOverrides":{"composerBlur":61}}}}}"#,
      #"{"room":{"profiles":{"Demo":{"transparency":null}}}}"#,
      #"{"room":{"profiles":{"Demo":{}},"selected":"Missing"}}"#,
      #"{"room":{"profiles":{},"selected":null}}"#,
    ] {
      let json = #"{"schemaVersion":1,"themes":{},"appearanceProfiles":"# + invalid + "}"
      try Data(json.utf8).write(to: url)
      XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url), invalid)
    }
  }

  func testAuthoredAlphaAndLegacyFallback() {
    XCTAssertEqual(authoredThemeTransparency(panel: nil), 37)
    XCTAssertEqual(authoredThemeTransparency(panel: "#112233"), 37)
    XCTAssertEqual(authoredThemeTransparency(panel: "#1e1e1e55"), 67)
    XCTAssertEqual(authoredThemeTransparency(panel: "#1230"), 100)
    XCTAssertEqual(authoredThemeTransparency(panel: "#123f"), 0)
    XCTAssertEqual(authoredThemeTransparency(panel: "rgba(1, 2, 3, 0.25)"), 75)
    XCTAssertEqual(authoredThemeTransparency(panel: "rgba(1 2 3 / 40%)"), 60)
    XCTAssertEqual(authoredThemeTransparency(panel: "rgba(1, 2, 3, 2)"), 37)
  }

  func testThemeOverridesPersistIndependentlyAndReset() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    var preferences = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertTrue(preferences.themes.isEmpty)
    preferences.themes["room"] = .init(transparency: 0)
    preferences.themes["mist"] = .init(transparency: 66.7)
    try preferences.write(to: url)
    XCTAssertEqual(try ThemeTransparencyPreferences.read(from: url), preferences)
    preferences.themes["room"]?.surfaceTransparency = .init(
      composer: 45, composerFocused: 51, sidebar: 10, message: 0, messageFocused: 37
    )
    preferences.themes["room"]?.transparency = nil
    try preferences.write(to: url)
    let reset = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertNil(reset.themes["room"]?.transparency)
    XCTAssertEqual(reset.themes["room"]?.surfaceTransparency?.composer, 45)
    XCTAssertEqual(reset.themes["room"]?.surfaceTransparency?.composerFocused, 51)
    XCTAssertEqual(reset.themes["room"]?.surfaceTransparency?.messageFocused, 37)
    XCTAssertEqual(reset.themes["mist"]?.transparency, 66.7)
    preferences.themes["room"]?.surfaceTransparency?.composer = nil
    try preferences.write(to: url)
    XCTAssertNil(try ThemeTransparencyPreferences.read(from: url).themes["room"]?.surfaceTransparency?.composer)
    preferences.themes["room"]?.transparencyEnabled = false
    preferences.themes["room"]?.followTheme = true
    try preferences.write(to: url)
    let mode = try ThemeTransparencyPreferences.read(from: url).themes["room"]
    XCTAssertEqual(mode?.transparencyEnabled, false)
    XCTAssertEqual(mode?.followTheme, true)
    XCTAssertEqual(mode?.surfaceTransparency?.sidebar, 10)
    for invalid in [
      #"{"schemaVersion":2,"themes":{}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"transparency":101}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"surfaceTransparency":{"sidebar":101}}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"surfaceTransparency":{"composerFocused":-1}}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"surfaceTransparency":{}}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"surfaceTransparency":{"composer":20,"toolbar":30}}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"transparencyEnabled":0}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"transparency":10,"transparencyEnabled":null}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"followTheme":"true"}}}"#,
    ] {
      try Data(invalid.utf8).write(to: url)
      XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url))
    }
  }

  func testRetiredDiagnosticsMigrateInMemoryAndPreserveOtherThemes() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    let source = Data(#"{"schemaVersion":1,"themes":{"diagnosticOnly":{"renderDiagnostics":{"disabledBlurParts":["progress","tool-results"]}},"room":{"transparency":42,"surfaceTransparency":{"composer":10,"sidebar":25},"followTheme":true,"renderDiagnostics":{"disableBlur":true}},"mist":{"transparencyEnabled":false,"transparency":67}}}"#.utf8)
    try source.write(to: url)

    var preferences = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertNil(preferences.themes["diagnosticOnly"])
    XCTAssertEqual(preferences.themes["room"]?.transparency, 42)
    XCTAssertEqual(preferences.themes["room"]?.surfaceTransparency?.composer, 10)
    XCTAssertEqual(preferences.themes["room"]?.surfaceTransparency?.sidebar, 25)
    XCTAssertEqual(preferences.themes["room"]?.followTheme, true)
    XCTAssertEqual(preferences.themes["mist"]?.transparencyEnabled, false)
    XCTAssertEqual(preferences.themes["mist"]?.transparency, 67)
    XCTAssertEqual(try Data(contentsOf: url), source, "A read must not migrate or rewrite the file on disk")

    preferences.themes["diagnosticOnly"] = .init(surfaceTransparency: .init(message: 31))
    try preferences.write(to: url)
    XCTAssertEqual(try ThemeTransparencyPreferences.read(from: url), preferences)
    let written = try String(contentsOf: url, encoding: .utf8)
    XCTAssertFalse(written.contains("renderDiagnostics"), "The next normal save removes retired switches")
    XCTAssertEqual(try ThemeTransparencyPreferences.read(from: url).themes["mist"]?.transparency, 67)
  }

  func testAppearanceOverridesRoundTripWithoutChangingTransparency() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    var preferences = ThemeTransparencyPreferences()
    preferences.themes["room"] = .init(
      surfaceTransparency: .init(composer: 67),
      appearanceOverrides: .init(overlayColor: "#aabbcc", textColor: "#FFFFFF", mutedColor: "#dadada",
                                 composerColor: "#111111", menuColor: "#222222",
                                 overlayOpacity: 0, composerBlur: 0, menuBlur: 60, accentColor: "#67DCE7",
                                 menuTransparency: 100, borderOpacity: 0, shell: .dark, caretColor: "#9CFFC4"),
      appearancePreset: .hackerGreen, appearancePresetEditable: true
    )
    preferences.themes["mist"] = .init(appearanceOverrides: .init(overlayOpacity: 100))
    try preferences.write(to: url)
    XCTAssertEqual(try ThemeTransparencyPreferences.read(from: url), preferences)
    preferences.themes["room"]?.appearanceOverrides = nil
    try preferences.write(to: url)
    let reset = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertNil(reset.themes["room"]?.appearanceOverrides)
    XCTAssertEqual(reset.themes["room"]?.surfaceTransparency?.composer, 67)
    XCTAssertEqual(reset.themes["mist"]?.appearanceOverrides?.overlayOpacity, 100)

    for invalidAppearance in [
      "null", "{}", "[]", #"{"textColor":"red"}"#, ##"{"textColor":"#00000000"}"##,
      #"{"textColor":null,"composerBlur":0}"#, #"{"unknown":1,"composerBlur":0}"#,
      #"{"menuBlur":61}"#, #"{"composerBlur":-1}"#, #"{"overlayOpacity":101}"#,
      #"{"overlayOpacity":true}"#, #"{"menuBlur":"2"}"#, #"{"menuTransparency":101}"#,
      #"{"borderOpacity":-1}"#, #"{"shell":"system"}"#, #"{"accentColor":"red"}"#,
      #"{"caretColor":"lime"}"#
    ] {
      let source = #"{"schemaVersion":1,"themes":{"room":{"transparency":37,"appearanceOverrides":"#
        + invalidAppearance + "}}}"
      try Data(source.utf8).write(to: url)
      XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url), invalidAppearance)
    }
  }

  func testLiveAppearancePreviewRestoresLegacySelectionAndPreservesOtherChanges() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    let legacy = ThemeTransparencyPreferences.Entry(transparency: 17,
      appearanceOverrides: .init(textColor: "#fefefe"), appearancePreset: .author)
    var preferences = ThemeTransparencyPreferences()
    preferences.themes["room"] = legacy
    try preferences.write(to: url)
    var session = ThemeTransparencyPreferences.AppearancePreview(url: url, themeID: "room", original: legacy)
    let preset = ThemeTransparencyPreferences.Entry(transparency: 100,
      surfaceTransparency: .init(composer: 70), appearanceOverrides: .init(composerBlur: 35, shell: .dark),
      appearancePreset: .heavyFrost, appearancePresetEditable: true)
    try session.update(preset)
    var adjusted = preset
    adjusted.appearanceOverrides?.composerBlur = 5
    try session.update(adjusted)
    preferences = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertEqual(preferences.themes["room"], adjusted)
    preferences.themes["other"] = .init(transparency: 30)
    try preferences.write(to: url)
    try session.cancel()
    preferences = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertEqual(preferences.themes["room"], legacy)
    XCTAssertEqual(preferences.themes["other"]?.transparency, 30)

    session = .init(url: url, themeID: "room", original: legacy)
    try session.update(preset)
    preferences.themes["room"] = .init(transparency: 19)
    try preferences.write(to: url)
    XCTAssertThrowsError(try session.update(adjusted))
    try session.cancel()
    XCTAssertEqual(try ThemeTransparencyPreferences.read(from: url).themes["room"]?.transparency, 19)
  }

  func testLivePreviewCanRestoreOrRemoveAnEmptyEntry() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    var session = ThemeTransparencyPreferences.AppearancePreview(url: url, themeID: "room", original: nil)
    try session.update(.init(transparency: 0))
    try session.cancel()
    XCTAssertNil(try ThemeTransparencyPreferences.read(from: url).themes["room"])

    var preferences = ThemeTransparencyPreferences()
    preferences.themes["room"] = .init(appearanceOverrides: .init(textColor: "#ffffff"))
    try preferences.write(to: url)
    session = .init(url: url, themeID: "room", original: preferences.themes["room"])
    try session.update(.init())
    XCTAssertNil(try ThemeTransparencyPreferences.read(from: url).themes["room"])
    try session.cancel()
    XCTAssertEqual(try ThemeTransparencyPreferences.read(from: url), preferences)
  }

  func testAppearancePresetRoundTripAndClearPreservesManualSettings() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    let presetIDs = ["author", "hacker-green", "heavy-frost", "night-glaze", "readability-first", "true-color", "purple-mood"]
    XCTAssertEqual(ThemeTransparencyPreferences.AppearancePreset.allCases.map(\.rawValue), presetIDs)
    for presetID in presetIDs {
      let source = """
        {"schemaVersion":1,"themes":{"room":{"appearancePreset":"\(presetID)"}}}
        """
      try Data(source.utf8).write(to: url)
      let preferences = try ThemeTransparencyPreferences.read(from: url)
      XCTAssertEqual(preferences.themes["room"]?.appearancePreset?.rawValue, presetID)
      XCTAssertFalse(try XCTUnwrap(preferences.themes["room"]).isEmpty)
    }

    let manual = ThemeTransparencyPreferences.Entry(transparency: 25,
      surfaceTransparency: .init(composer: 56), transparencyEnabled: false, followTheme: true,
      appearanceOverrides: .init(textColor: "#fefefe", menuBlur: 8))
    var preferences = ThemeTransparencyPreferences()
    preferences.themes["room"] = manual
    preferences.themes["room"]?.appearancePreset = .heavyFrost
    preferences.themes["other"] = .init(appearancePreset: .author)
    try preferences.write(to: url)
    preferences = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertEqual(preferences.themes["room"]?.appearancePreset, .heavyFrost)
    preferences.themes["room"]?.appearancePreset = nil
    try preferences.write(to: url)
    let restored = try ThemeTransparencyPreferences.read(from: url)
    XCTAssertEqual(restored.themes["room"], manual)
    XCTAssertEqual(restored.themes["other"]?.appearancePreset, .author)

    for invalidValue in ["null", "true", "5", "{}", #""""#, #""unknown""#] {
      let source = """
        {"schemaVersion":1,"themes":{"room":{"transparency":37,"appearancePreset":\(invalidValue)}}}
        """
      try Data(source.utf8).write(to: url)
      XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url), invalidValue)
    }
    for invalidMarker in ["null", "0", #""true""#] {
      let source = """
        {"schemaVersion":1,"themes":{"room":{"appearancePreset":"author","appearancePresetEditable":\(invalidMarker)}}}
        """
      try Data(source.utf8).write(to: url)
      XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url), invalidMarker)
    }
  }

  func testRetiredDiagnosticsDoNotRelaxPreferenceValidation() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("theme-preferences.json")
    for invalid in [
      #"{"schemaVersion":1,"themes":{"room":{}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"unknown":true}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"renderDiagnostics":{},"unknown":true}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"renderDiagnostics":{},"transparency":101}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"renderDiagnostics":{},"surfaceTransparency":{"sidebar":-1}}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"renderDiagnostics":{},"surfaceTransparency":{"sidebar":30,"unknown":20}}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"renderDiagnostics":{},"transparencyEnabled":0}}}"#,
      #"{"schemaVersion":1,"themes":{"room":{"renderDiagnostics":{},"followTheme":"true"}}}"#,
      #"{"schemaVersion":1,"themes":{"room":"not-an-entry"}}"#,
    ] {
      let source = Data(invalid.utf8)
      try source.write(to: url)
      XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url))
      XCTAssertEqual(try Data(contentsOf: url), source)
    }
    let oversized = Data(repeating: 32, count: 262_145)
    try oversized.write(to: url)
    XCTAssertThrowsError(try ThemeTransparencyPreferences.read(from: url))
  }
}
