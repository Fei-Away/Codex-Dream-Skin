import Foundation
import CoreFoundation

public struct ThemeTransparencyPreferences: Codable, Equatable {
  public enum AppearancePreset: String, Codable, CaseIterable {
    case author
    case hackerGreen = "hacker-green"
    case heavyFrost = "heavy-frost"
    case nightGlaze = "night-glaze"
    case readabilityFirst = "readability-first"
    case trueColor = "true-color"
    case purpleMood = "purple-mood"
  }

  public enum AppearanceShell: String, Codable, CaseIterable {
    case auto, light, dark
  }

  public struct AppearanceOverrides: Codable, Equatable {
    enum CodingKeys: String, CodingKey {
      case overlayColor, textColor, mutedColor, composerColor, menuColor, accentColor, caretColor
      case overlayOpacity, composerBlur, menuBlur, menuTransparency, borderOpacity, shell
      case imageFocusX, imageFocusY, imageZoom
    }

    public var overlayColor: String?
    public var textColor: String?
    public var mutedColor: String?
    public var composerColor: String?
    public var menuColor: String?
    public var accentColor: String?
    public var caretColor: String?
    public var imageFocusX: Double?
    public var imageFocusY: Double?
    public var imageZoom: Double?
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
                caretColor: String? = nil, imageFocusX: Double? = nil,
                imageFocusY: Double? = nil, imageZoom: Double? = nil) {
      self.imageFocusX = imageFocusX
      self.imageFocusY = imageFocusY
      self.imageZoom = imageZoom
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
        && [overlayOpacity, menuTransparency, borderOpacity, imageFocusX, imageFocusY].compactMap { $0 }.allSatisfy { (0...100).contains($0) }
        && imageZoom.map { $0.isFinite && (100...200).contains($0) } != false
        && [composerBlur, menuBlur].compactMap { $0 }.allSatisfy { (0...60).contains($0) }
    }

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

    public var isEmpty: Bool { self == Self() }
    public var isValid: Bool {
      (transparency != nil || surfaceTransparency != nil || transparencyEnabled != nil
        || followTheme != nil || appearanceOverrides != nil || appearancePreset != nil) && transparency.map { $0.isFinite && (0...100).contains($0) } != false
        && surfaceTransparency.map(\.isValid) != false
        && appearanceOverrides.map(\.isValid) != false
    }

    public var profileSettings: Self {
      var settings = self
      settings.appearancePreset = nil
      settings.appearancePresetEditable = nil
      return settings
    }

    public func effectiveSurfaceTransparency(_ key: KeyPath<Surfaces, Double?>,
                                            inheriting normal: KeyPath<Surfaces, Double?>? = nil) -> Double? {
      guard transparencyEnabled != false, followTheme != true else { return nil }
      return surfaceTransparency?[keyPath: key]
        ?? normal.flatMap { surfaceTransparency?[keyPath: $0] }
        ?? transparency
    }
  }

  public struct AppearanceProfiles: Codable, Equatable {
    public static let limit = 32
    public var profiles: [String: Entry] = [:]
    public var selected: String?

    public init() {}

    public static func normalizedName(_ name: String) -> String {
      name.precomposedStringWithCanonicalMapping
    }

    public static func isValidName(_ name: String) -> Bool {
      !name.isEmpty && name.utf16.count <= 64
        && name.utf8.elementsEqual(normalizedName(name).utf8)
        && name == name.trimmingCharacters(in: .whitespacesAndNewlines)
        && !name.unicodeScalars.contains {
          $0.properties.generalCategory == .control || $0.properties.generalCategory == .format
        }
    }

    public static func foldedName(_ name: String) -> [UInt32] {
      name.unicodeScalars.map { scalar in
        let value = scalar.value
        return (65...90).contains(value) ? value + 32 : value
      }
    }

    public func containsName(_ name: String) -> Bool {
      profiles.keys.contains { Self.foldedName($0) == Self.foldedName(name) }
    }

    public func suggestedName(_ base: String) -> String {
      if !containsName(base) { return base }
      return (2...Self.limit + 2).lazy.map { "\(base) \($0)" }.first { !containsName($0) } ?? base
    }

    fileprivate var isValid: Bool {
      guard profiles.count <= Self.limit, selected.map({ profiles[$0] != nil }) != false else { return false }
      var names: [String] = []
      for (name, settings) in profiles {
        guard Self.isValidName(name), !names.contains(where: { Self.foldedName($0) == Self.foldedName(name) }),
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

  private static func validEntryShape(_ entry: [String: Any], profile: Bool = false) -> Bool {
    let allowed = profile ? profileFields : profileFields.union(["appearancePreset", "appearancePresetEditable"])
    guard Set(entry.keys).isSubset(of: allowed),
          entry.values.allSatisfy({ !($0 is NSNull) }) else { return false }
    for key in ["transparencyEnabled", "followTheme", "appearancePresetEditable"] where entry.keys.contains(key) {
      guard let value = entry[key] as? NSNumber,
            CFGetTypeID(value) == CFBooleanGetTypeID() else { return false }
    }
    if let value = entry["transparency"], !validNumber(value, maximum: 100) { return false }
    if let value = entry["surfaceTransparency"] {
      guard let surfaces = value as? [String: Any], !surfaces.isEmpty,
            Set(surfaces.keys).isSubset(of: allowedSurfaces),
            surfaces.values.allSatisfy({ validNumber($0, maximum: 100) }) else { return false }
    }
    if let value = entry["appearanceOverrides"] {
      guard let appearance = value as? [String: Any], AppearanceOverrides.hasValidKeys(appearance) else { return false }
      for (key, number) in appearance where ["overlayOpacity", "composerBlur", "menuBlur", "menuTransparency", "borderOpacity"].contains(key) {
        guard validNumber(number, maximum: key.hasSuffix("Blur") ? 60 : 100) else { return false }
      }
    }
    return true
  }

  private static func validNumber(_ value: Any, maximum: Double) -> Bool {
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return false }
    return number.doubleValue.isFinite && (0...maximum).contains(number.doubleValue)
  }

  private static func validProfileShape(_ value: Any) -> Bool {
    guard let themes = value as? [String: Any] else { return false }
    return themes.values.allSatisfy { value in
      guard let group = value as? [String: Any],
            Set(group.keys).isSubset(of: ["profiles", "selected"]),
            let profiles = group["profiles"] as? NSDictionary,
            profiles.count <= AppearanceProfiles.limit else { return false }
      if let selected = group["selected"] {
        guard let name = selected as? String,
              AppearanceProfiles.isValidName(name), profiles.object(forKey: name) != nil else { return false }
      }
      return profiles.allSatisfy { key, value in
        guard let name = key as? String, AppearanceProfiles.isValidName(name),
              let entry = value as? [String: Any] else { return false }
        return validEntryShape(entry, profile: true)
      }
    }
  }

  public static func decodeAppearanceEntry(from data: Data) throws -> Entry {
    guard data.count <= 16_384,
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          validEntryShape(object) else { throw CocoaError(.fileReadCorruptFile) }
    let entry = try JSONDecoder().decode(Entry.self, from: data)
    guard entry.isEmpty || entry.isValid else { throw CocoaError(.fileReadCorruptFile) }
    return entry
  }

  public static func read(from url: URL) throws -> Self {
    guard FileManager.default.fileExists(atPath: url.path) else { return Self() }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let data = try handle.read(upToCount: maximumBytes + 1) ?? Data()
    guard data.count <= maximumBytes else { throw CocoaError(.fileReadTooLarge) }
    guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          Set(raw.keys).isSubset(of: ["schemaVersion", "themes", "appearanceProfiles"]),
          let rawThemes = raw["themes"] as? [String: [String: Any]],
          rawThemes.values.allSatisfy({ validEntryShape($0) }),
          raw["appearanceProfiles"].map(validProfileShape) != false else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let result = try JSONDecoder().decode(Self.self, from: data)
    guard result.schemaVersion == 1,
          result.themes.values.allSatisfy(\.isValid),
          result.appearanceProfiles?.values.allSatisfy(\.isValid) != false else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return result
  }

  public func write(to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard schemaVersion == 1, themes.values.allSatisfy(\.isValid),
          appearanceProfiles?.values.allSatisfy(\.isValid) != false else {
      throw CocoaError(.fileWriteUnknown)
    }
    let bytes = try encoder.encode(self)
    guard bytes.count <= Self.maximumBytes else { throw CocoaError(.fileWriteUnknown) }
    try bytes.write(to: url, options: .atomic)
  }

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
            return validEntryShape(record) && AppearanceOverrides.hasValidKeys(appearance) && Set(surfaces.keys) == expectedSurfaces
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

    public mutating func save(_ draft: Entry, profiles: AppearanceProfiles) throws {
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview,
            preferences.appearanceProfiles?[themeID] == originalProfiles else { throw Conflict.preferencesChanged }
      let updated = draft.isEmpty ? nil : draft
      let updatedProfiles = profiles == originalProfiles ? originalProfiles : (profiles.profiles.isEmpty ? nil : profiles)
      guard updated != lastPreview || updatedProfiles != originalProfiles else { return }
      guard updated?.isValid != false, profiles.isValid,
            profiles.selected.map({ draft == profiles.profiles[$0] }) != false else {
        throw CocoaError(.fileWriteUnknown)
      }
      var savedProfiles = preferences.appearanceProfiles ?? [:]
      savedProfiles[themeID] = updatedProfiles
      preferences.themes[themeID] = updated
      preferences.appearanceProfiles = savedProfiles.isEmpty ? nil : savedProfiles
      try preferences.write(to: url)
      lastPreview = updated
    }

    public func cancel() throws {
      guard original != lastPreview else { return }
      var preferences = try ThemeTransparencyPreferences.read(from: url)
      guard preferences.themes[themeID] == lastPreview,
            preferences.appearanceProfiles?[themeID] == originalProfiles else { return }
      preferences.themes[themeID] = original
      try preferences.write(to: url)
    }
  }
}

public func authoredThemeTransparency(panel: String?) -> Int {
  guard let panel else { return 30 }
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
  guard let alpha, alpha.isFinite, (0...1).contains(alpha) else { return 30 }
  return Int(((1 - alpha) * 100).rounded())
}
