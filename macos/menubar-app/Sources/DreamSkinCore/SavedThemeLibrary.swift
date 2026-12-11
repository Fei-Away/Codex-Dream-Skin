import Foundation

public struct SavedThemeOption: Equatable, Sendable {
  public let id: String
  public let name: String
  public let author: String?
  public let version: String?
  public let sourceURL: URL?
  public let tagline: String?

  public init(
    id: String,
    name: String,
    author: String? = nil,
    version: String? = nil,
    sourceURL: URL? = nil,
    tagline: String? = nil
  ) {
    self.id = id
    self.name = name
    self.author = author
    self.version = version
    self.sourceURL = sourceURL
    self.tagline = tagline
  }

  public static func validatedCommunityURL(_ raw: String?) -> URL? {
    guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
          !raw.isEmpty, raw.count <= 256,
          raw.rangeOfCharacter(from: .controlCharacters) == nil,
          let components = URLComponents(string: raw),
          components.scheme?.lowercased() == "https",
          components.user == nil, components.password == nil,
          let host = components.host?.lowercased(),
          host == "dreamskin.cc" || host == "www.dreamskin.cc" else {
      return nil
    }
    return components.url
  }

  public static func validatedDisplayText(_ raw: String?, maximum: Int = 80) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.utf16.count <= maximum,
          trimmed.rangeOfCharacter(from: .controlCharacters) == nil,
          !trimmed.unicodeScalars.contains(where: {
            switch $0.value {
            case 0x061C, 0x200E, 0x200F, 0x2028...0x202E, 0x2066...0x2069: return true
            default: return false
            }
          }) else {
      return nil
    }
    return trimmed
  }
}

public func deduplicatedSavedThemes(
  _ themes: [SavedThemeOption],
  currentThemeID: String
) -> [SavedThemeOption] {
  let currentID = currentThemeID.lowercased()
  var selected: [String: SavedThemeOption] = [:]

  for theme in themes {
    let key = logicalThemeID(theme.id)
    guard let existing = selected[key] else {
      selected[key] = theme
      continue
    }
    if themePriority(theme, currentID: currentID) < themePriority(existing, currentID: currentID) {
      selected[key] = theme
    }
  }
  return Array(selected.values)
}

private let bundledGothicAliases = Set([
  "gothic-void-crusade",
  "preset-gothic-void-crusade"
])

private func logicalThemeID(_ id: String) -> String {
  let normalized = id.lowercased()
  return bundledGothicAliases.contains(normalized) ? "gothic-void-crusade" : normalized
}

private func themePriority(_ theme: SavedThemeOption, currentID: String) -> Int {
  let id = theme.id.lowercased()
  if !currentID.isEmpty && id == currentID { return 0 }
  if id == "preset-gothic-void-crusade" { return 1 }
  return 2
}
