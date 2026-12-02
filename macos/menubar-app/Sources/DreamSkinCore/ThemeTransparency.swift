import Foundation
import CoreFoundation

public struct ThemeTransparencyPreferences: Codable, Equatable {
  /// A built-in appearance selected independently of the saved custom settings.
  public enum AppearancePreset: String, Codable, CaseIterable {
    case author
    case hackerGreen = "hacker-green"
    case heavyFrost = "heavy-frost"
    case nightGlaze = "night-glaze"
    case readabilityFirst = "readability-first"
    case trueColor = "true-color"
    case purpleMood = "purple-mood"
  }

  /// Optional shell palette selection. A nil override uses the theme's setting.
  public enum AppearanceShell: String, Codable, CaseIterable {
    case auto, light, dark
  }

  /// Optional local changes layered over an active theme. Missing fields keep the theme's appearance.
  public struct AppearanceOverrides: Codable, Equatable {
    enum CodingKeys: String, CodingKey {
      case overlayColor, textColor, mutedColor, composerColor, menuColor, accentColor, caretColor
      case overlayOpacity, composerBlur, menuBlur, menuTransparency, borderOpacity, shell
    }

    public var overlayColor: String?
    public var textColor: String?
    public var mutedColor: String?
    public var composerColor: String?
    public var menuColor: String?
    public var accentColor: String?
    public var caretColor: String?
    public var overlayOpacity: Double?
    public var composerBlur: Double?
    public var menuBlur: Double?
    public var menuTransparency: Double?
    public var borderOpacity: Double?
    public var shell: AppearanceShell?

    public init(overlayColor: String? = nil, textColor: String? = nil, mutedColor: String? = nil,
                composerColor: String? = nil, menuColor: String? = nil, overlayOpacity: Double? = nil,
                composerBlur: Double? = nil, menuBlur: Double? = nil, accentColor: String? = nil,
                menuTransparency: Double? = nil, borderOpacity: Double? = nil, shell: AppearanceShell? = nil,
                caretColor: String? = nil) {
      self.overlayColor = overlayColor
      self.textColor = textColor
      self.mutedColor = mutedColor
      self.composerColor = composerColor
      self.menuColor = menuColor
      self.accentColor = accentColor
      self.caretColor = caretColor
      self.overlayOpacity = overlayOpacity
      self.composerBlur = composerBlur
      self.menuBlur = menuBlur
      self.menuTransparency = menuTransparency
      self.borderOpacity = borderOpacity
      self.shell = shell
    }

    public var isEmpty: Bool {
      self == Self()
    }

    public var isValid: Bool {
      !isEmpty && [overlayColor, textColor, mutedColor, composerColor, menuColor, accentColor, caretColor].compactMap { $0 }
        .allSatisfy { $0.range(of: #"\A#[0-9A-Fa-f]{6}\z"#, options: .regularExpression) != nil }
        && [overlayOpacity, menuTransparency, borderOpacity].compactMap { $0 }.allSatisfy { (0...100).contains($0) }
        && [composerBlur, menuBlur].compactMap { $0 }.allSatisfy { (0...60).contains($0) }
    }

    /// Checks shape before decoding optional fields, which otherwise ignore unknown keys and nulls.
    fileprivate static func hasValidKeys(_ value: Any) -> Bool {
      guard let object = value as? [String: Any] else { return false }
      return !object.isEmpty && object.allSatisfy {
        CodingKeys(rawValue: $0.key) != nil && !($0.value is NSNull)
      }
    }
  }

  public struct Surfaces: Codable, Equatable {
    public var composer: Double?
    public var composerFocused: Double?
    public var sidebar: Double?
    public var message: Double?
    public var messageFocused: Double?

    public init(composer: Double? = nil, composerFocused: Double? = nil,
                sidebar: Double? = nil, message: Double? = nil, messageFocused: Double? = nil) {
      self.composer = composer
      self.composerFocused = composerFocused
      self.sidebar = sidebar
      self.message = message
      self.messageFocused = messageFocused
    }

    public var isEmpty: Bool {
      composer == nil && composerFocused == nil && sidebar == nil
        && message == nil && messageFocused == nil
    }
    public var isValid: Bool {
      !isEmpty && [composer, composerFocused, sidebar, message, messageFocused].compactMap { $0 }
        .allSatisfy { $0.isFinite && (0...100).contains($0) }
    }
  }

  public struct Entry: Codable, Equatable {
    public var transparency: Double?
    public var surfaceTransparency: Surfaces?
    public var transparencyEnabled: Bool?
    public var followTheme: Bool?
    public var appearanceOverrides: AppearanceOverrides?
    public var appearancePreset: AppearancePreset?
    public var appearancePresetEditable: Bool?

    public init(transparency: Double? = nil, surfaceTransparency: Surfaces? = nil,
                transparencyEnabled: Bool? = nil, followTheme: Bool? = nil,
                appearanceOverrides: AppearanceOverrides? = nil, appearancePreset: AppearancePreset? = nil,
                appearancePresetEditable: Bool? = nil) {
      self.transparency = transparency
      self.surfaceTransparency = surfaceTransparency
      self.transparencyEnabled = transparencyEnabled
      self.followTheme = followTheme
      self.appearanceOverrides = appearanceOverrides
      self.appearancePreset = appearancePreset
      self.appearancePresetEditable = appearancePresetEditable
    }

    public var isEmpty: Bool {
      transparency == nil && surfaceTransparency?.isEmpty != false
        && transparencyEnabled == nil && followTheme == nil && appearanceOverrides?.isEmpty != false
        && appearancePreset == nil
    }
    public var isValid: Bool {
      !isEmpty && transparency.map { $0.isFinite && (0...100).contains($0) } != false
        && surfaceTransparency.map(\.isValid) != false
        && appearanceOverrides.map(\.isValid) != false
    }

    /// Copies the effective local settings into a profile without retaining its built-in preset identity.
    public var profileSettings: Self {
      var settings = self
      settings.appearancePreset = nil
      settings.appearancePresetEditable = nil
      return settings
    }
  }

  /// Per-theme named snapshots and optional selected name. The renderer reads only the active entry in themes.
  public struct AppearanceProfiles: Codable, Equatable {
    public static let limit = 32
    public var profiles: [String: Entry] = [:]
    public var selected: String?

    public init() {}

    /// Accepts display names up to 64 UTF-16 units, without edge whitespace or control characters.
    public static func isValidName(_ name: String) -> Bool {
      !name.isEmpty && name.utf16.count <= 64
        && name == name.trimmingCharacters(in: .whitespacesAndNewlines)
        && name.rangeOfCharacter(from: .controlCharacters) == nil
    }

    /// Tests whether a name is already used in this theme, ignoring case.
    public func containsName(_ name: String) -> Bool {
      profiles.keys.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// Returns the first available proposal, such as "True color Profile 2" when the base name is taken.
    public func suggestedName(_ base: String) -> String {
      if !containsName(base) { return base }
      return (2...Self.limit + 2).lazy.map { "\(base) \($0)" }.first { !containsName($0) } ?? base
    }

    /// Rejects dangling selections, conflicting names and profile values carrying built-in metadata.
    fileprivate var isValid: Bool {
      guard profiles.count <= Self.limit, selected.map({ profiles[$0] != nil }) != false else { return false }
      var names: [String] = []
      for (name, settings) in profiles {
        guard Self.isValidName(name), !names.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }),
              settings == settings.profileSettings, settings.isValid || settings == Entry() else { return false }
        names.append(name)
      }
      return true
    }
  }

  public var schemaVersion = 1
  public var themes: [String: Entry] = [:]
  public var appearanceProfiles: [String: AppearanceProfiles]?
  public init() {}

  private static let maximumBytes = 262_144
  private static let allowedSurfaces: Set<String> = ["composer", "composerFocused", "sidebar", "message", "messageFocused"]
  private static let profileFields: Set<String> = [
    "transparency", "surfaceTransparency", "transparencyEnabled", "followTheme", "appearanceOverrides",
  ]

  /// Validates raw fields that optional Codable properties would otherwise silently ignore.
  private static func validEntryShape(_ entry: [String: Any]) -> Bool {
    for key in ["transparencyEnabled", "followTheme", "appearancePresetEditable"] where entry.keys.contains(key) {
      guard let value = entry[key] as? NSNumber,
            CFGetTypeID(value) == CFBooleanGetTypeID() else { return false }
    }
    if let appearance = entry["appearanceOverrides"], !AppearanceOverrides.hasValidKeys(appearance) { return false }
    if entry["appearancePreset"] is NSNull { return false }
    guard let surfaces = entry["surfaceTransparency"] as? [String: Any] else { return true }
    return Set(surfaces.keys).isSubset(of: allowedSurfaces)
  }

  /// Validates the optional profile catalog independently of the existing renderer entries.
  private static func validProfileShape(_ value: Any) -> Bool {
    guard let themes = value as? [String: [String: Any]] else { return false }
    return themes.values.allSatisfy { group in
      guard Set(group.keys).isSubset(of: ["profiles", "selected"]),
            let profiles = group["profiles"] as? [String: [String: Any]],
            profiles.count <= AppearanceProfiles.limit, !(group["selected"] is NSNull) else { return false }
      return profiles.values.allSatisfy { entry in
        Set(entry.keys).isSubset(of: profileFields) && entry.values.allSatisfy { !($0 is NSNull) }
          && validEntryShape(entry)
          && (entry["surfaceTransparency"] as? [String: Any])?.values.contains { $0 is NSNull } != true
      }
    }
  }

  /// Reads bounded preferences, ignoring retired diagnostics without rewriting the source file.
  public static func read(from url: URL) throws -> Self {
    guard FileManager.default.fileExists(atPath: url.path) else { return Self() }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let data = try handle.read(upToCount: maximumBytes + 1) ?? Data()
    guard data.count <= maximumBytes else { throw CocoaError(.fileReadTooLarge) }
    guard var raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          var rawThemes = raw["themes"] as? [String: [String: Any]] else {
      throw CocoaError(.fileReadCorruptFile)
    }
    // Diagnostic builds stored renderer switches in otherwise empty theme entries.
    // Retire only that known field; malformed or unknown-only entries must still fail.
    for themeID in Array(rawThemes.keys) {
      guard var entry = rawThemes[themeID], entry.keys.contains("renderDiagnostics") else { continue }
      entry.removeValue(forKey: "renderDiagnostics")
      rawThemes[themeID] = entry.isEmpty ? nil : entry
    }
    raw["themes"] = rawThemes
    let normalizedData = try JSONSerialization.data(withJSONObject: raw)
    let result = try JSONDecoder().decode(Self.self, from: normalizedData)
    guard result.schemaVersion == 1,
          rawThemes.values.allSatisfy(validEntryShape),
          result.themes.values.allSatisfy(\.isValid),
          raw["appearanceProfiles"].map(validProfileShape) != false,
          result.appearanceProfiles?.values.allSatisfy(\.isValid) != false else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return result
  }

  /// Atomically writes preferences and refuses to exceed either reader's size bound.
  public func write(to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let bytes = try encoder.encode(self)
    guard bytes.count <= Self.maximumBytes else { throw CocoaError(.fileWriteUnknown) }
    try bytes.write(to: url, options: .atomic)
  }

  /// Reads the complete preset catalog from a bundled or installed engine asset.
  public static func readAppearancePresets(from url: URL) throws -> [AppearancePreset: Entry] {
    let properties = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
    guard properties.isRegularFile == true, properties.isSymbolicLink != true else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let data = try handle.read(upToCount: 65_537) ?? Data()
    guard data.count <= 65_536 else { throw CocoaError(.fileReadTooLarge) }
    let expectedFields: Set<String> = ["appearanceOverrides", "transparency", "surfaceTransparency"]
    let expectedSurfaces: Set<String> = ["composer", "composerFocused", "sidebar", "message", "messageFocused"]
    guard let rawRecords = try JSONSerialization.jsonObject(with: data) as? [String: [String: Any]],
          rawRecords.values.allSatisfy({ record in
            guard Set(record.keys) == expectedFields, let appearance = record["appearanceOverrides"],
                  let surfaces = record["surfaceTransparency"] as? [String: Any] else { return false }
            return AppearanceOverrides.hasValidKeys(appearance) && Set(surfaces.keys) == expectedSurfaces
              && surfaces.values.allSatisfy { !($0 is NSNull) }
          }) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let records = try JSONDecoder().decode([String: Entry].self, from: data)
    guard Set(records.keys) == Set(AppearancePreset.allCases.map(\.rawValue)),
          records.values.allSatisfy({ $0.isValid && $0.transparency != nil }) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return Dictionary(uniqueKeysWithValues: AppearancePreset.allCases.compactMap { preset in
      records[preset.rawValue].map { (preset, $0) }
    })
  }

  /// Tracks the exact entry written by a live preview so cancel preserves intervening writes.
  public struct AppearancePreview {
    public enum Conflict: Error { case preferencesChanged }

    private let url: URL
    private let themeID: String
    private let original: Entry?
    private let originalProfiles: AppearanceProfiles?
    private var lastPreview: Entry?

    public init(url: URL, themeID: String, original: Entry?, originalProfiles: AppearanceProfiles? = nil) {
      self.url = url
      self.themeID = themeID
      self.original = original
      self.originalProfiles = originalProfiles
      self.lastPreview = original
    }

    /// Applies a valid draft only while the entry and profile library still belong to this session.
    public mutating func update(_ draft: Entry) throws {
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview,
            preferences.appearanceProfiles?[themeID] == originalProfiles else { throw Conflict.preferencesChanged }
      let updated = draft.isEmpty ? nil : draft
      guard updated != lastPreview else { return }
      guard updated?.isValid != false else { throw CocoaError(.fileWriteUnknown) }
      preferences.themes[themeID] = updated
      try preferences.write(to: url)
      lastPreview = updated
    }

    /// Saves the active entry and edited profile library together if this session still owns the preview.
    public mutating func save(_ draft: Entry, profiles: AppearanceProfiles) throws {
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview,
            preferences.appearanceProfiles?[themeID] == originalProfiles else { throw Conflict.preferencesChanged }
      let updated = draft.isEmpty ? nil : draft
      guard updated?.isValid != false, profiles.isValid,
            profiles.selected.map({ draft == profiles.profiles[$0] }) != false else {
        throw CocoaError(.fileWriteUnknown)
      }
      let updatedProfiles = profiles.profiles.isEmpty ? nil : profiles
      guard updated != lastPreview || updatedProfiles != originalProfiles else { return }
      var savedProfiles = preferences.appearanceProfiles ?? [:]
      savedProfiles[themeID] = updatedProfiles
      preferences.themes[themeID] = updated
      preferences.appearanceProfiles = savedProfiles.isEmpty ? nil : savedProfiles
      try preferences.write(to: url)
      lastPreview = updated
    }

    /// Restores the entry if its preview and the original profile selection still belong to this session.
    public func cancel() throws {
      guard original != lastPreview else { return }
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview,
            preferences.appearanceProfiles?[themeID]?.selected == originalProfiles?.selected else { return }
      preferences.themes[themeID] = original
      try preferences.write(to: url)
    }
  }
}

/// Transparency is the inverse of the author's background alpha.
public func authoredThemeTransparency(panel: String?) -> Int {
  guard let panel else { return 37 }
  let value = panel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  var alpha: Double?
  if value.hasPrefix("#"), value.count == 5 || value.count == 9 {
    let digits = String(value.dropFirst())
    if digits.allSatisfy({ $0.isHexDigit }) {
      let suffix = digits.count == 4 ? String(repeating: String(digits.suffix(1)), count: 2) : String(digits.suffix(2))
      alpha = UInt8(suffix, radix: 16).map { Double($0) / 255 }
    }
  } else if value.hasPrefix("rgba("), value.hasSuffix(")") {
    let body = value.dropFirst(5).dropLast()
    let components = body.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    let token = components.count == 4 ? components.last : body.split(separator: "/").count == 2 ? body.split(separator: "/").last.map { $0.trimmingCharacters(in: .whitespaces) } : nil
    if let token {
      alpha = token.hasSuffix("%") ? Double(token.dropLast()).map { $0 / 100 } : Double(token)
    }
  }
  guard let alpha, alpha.isFinite, (0...1).contains(alpha) else { return 37 }
  return Int(((1 - alpha) * 100).rounded())
}
