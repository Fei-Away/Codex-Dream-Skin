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
  }
  public var schemaVersion = 1
  public var themes: [String: Entry] = [:]
  public init() {}

  /// Reads bounded preferences, ignoring retired diagnostics without rewriting the source file.
  public static func read(from url: URL) throws -> Self {
    guard FileManager.default.fileExists(atPath: url.path) else { return Self() }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let data = try handle.read(upToCount: 262_145) ?? Data()
    guard data.count <= 262_144 else { throw CocoaError(.fileReadTooLarge) }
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
    let allowedSurfaces: Set<String> = ["composer", "composerFocused", "sidebar", "message", "messageFocused"]
    guard result.schemaVersion == 1,
          rawThemes.values.allSatisfy({ entry in
            for key in ["transparencyEnabled", "followTheme", "appearancePresetEditable"] where entry.keys.contains(key) {
              guard let value = entry[key] as? NSNumber,
                    CFGetTypeID(value) == CFBooleanGetTypeID() else { return false }
            }
            if let appearance = entry["appearanceOverrides"], !AppearanceOverrides.hasValidKeys(appearance) {
              return false
            }
            if entry["appearancePreset"] is NSNull { return false }
            guard let surfaces = entry["surfaceTransparency"] as? [String: Any] else { return true }
            return Set(surfaces.keys).isSubset(of: allowedSurfaces)
          }),
          result.themes.values.allSatisfy(\.isValid) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return result
  }

  public func write(to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(self).write(to: url, options: .atomic)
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
    private var lastPreview: Entry?

    public init(url: URL, themeID: String, original: Entry?) {
      self.url = url
      self.themeID = themeID
      self.original = original
      self.lastPreview = original
    }

    /// Applies a valid draft only while the entry still matches this session's last write.
    public mutating func update(_ draft: Entry) throws {
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview else { throw Conflict.preferencesChanged }
      let updated = draft.isEmpty ? nil : draft
      guard updated != lastPreview else { return }
      guard updated?.isValid != false else { throw CocoaError(.fileWriteUnknown) }
      preferences.themes[themeID] = updated
      try preferences.write(to: url)
      lastPreview = updated
    }

    /// Restores the original per-theme entry if the current file still contains this preview.
    public func cancel() throws {
      guard original != lastPreview else { return }
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview else { return }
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
