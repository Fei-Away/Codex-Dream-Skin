import Foundation

public struct InMemoryAppearanceEdit {
  public private(set) var initialDraft: ThemeTransparencyPreferences.Entry
  public private(set) var initialProfiles: ThemeTransparencyPreferences.AppearanceProfiles
  private var original: ThemeTransparencyPreferences.Entry?
  private var originalProfiles: ThemeTransparencyPreferences.AppearanceProfiles?
  private let url: URL
  private let themeID: String
  private var persistence: ThemeTransparencyPreferences.AppearancePreview

  public init(url: URL, themeID: String,
              presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry] = [:]) throws {
    let preferences = try ThemeTransparencyPreferences.read(from: url)
    self.url = url
    self.themeID = themeID
    original = preferences.themes[themeID]
    originalProfiles = preferences.appearanceProfiles?[themeID]
    initialProfiles = originalProfiles ?? .init()
    var draft = original ?? .init()
    if let preset = draft.appearancePreset, draft.appearancePresetEditable != true,
       let template = presets[preset] {
      draft = template
      draft.appearancePreset = preset
      draft.appearancePresetEditable = true
    }
    initialDraft = draft
    persistence = .init(url: url, themeID: themeID, original: original, originalProfiles: originalProfiles)
  }

  public mutating func save(_ entry: ThemeTransparencyPreferences.Entry) throws {
    var profiles = initialProfiles
    if entry != initialDraft { profiles.selected = nil }
    try save(entry, profiles: profiles)
  }

  public mutating func save(_ entry: ThemeTransparencyPreferences.Entry,
                            profiles: ThemeTransparencyPreferences.AppearanceProfiles) throws {
    let storedEntry = entry == initialDraft ? original ?? .init() : entry
    try persistence.save(storedEntry, profiles: profiles)
    // Advance only to our successful write, never to a later external disk snapshot.
    // This permits repeated Save actions while retaining conflict detection.
    original = storedEntry.isEmpty ? nil : storedEntry
    originalProfiles = profiles == originalProfiles ? originalProfiles : (profiles.profiles.isEmpty ? nil : profiles)
    initialDraft = entry
    initialProfiles = profiles
    persistence = .init(url: url, themeID: themeID, original: original, originalProfiles: originalProfiles)
  }
}
