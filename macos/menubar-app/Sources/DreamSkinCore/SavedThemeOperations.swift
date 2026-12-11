import Foundation
import Darwin

public enum SavedThemeOperationError: Error, Equatable {
  case invalidTheme
  case invalidName
  case busy
  case missingArtwork
  case exportFailed
}

public enum SavedThemeOperations {
  private static let themeIDPattern = #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#
  private static let maximumJSONBytes = 1_048_576
  private static let maximumCSSBytes = 262_144
  private static let maximumImageBytes = 10 * 1024 * 1024

  /// Preserve a pre-library installation's current theme without switching or rewriting it.
  /// This accepts only the existing local theme directory, never an imported package.
  public static func recoverCurrentTheme(stateRoot: URL) throws -> String {
    let fm = FileManager.default
    try assertRegularDirectory(stateRoot)
    let source = stateRoot.appendingPathComponent("theme", isDirectory: true)
    try assertRegularDirectory(source)
    let library = stateRoot.appendingPathComponent("themes", isDirectory: true)
    if !fm.fileExists(atPath: library.path) {
      try fm.createDirectory(at: library, withIntermediateDirectories: false,
                             attributes: [.posixPermissions: 0o700])
    }
    try assertRegularDirectory(library)

    let switchLock = stateRoot.appendingPathComponent(".theme-switch.lock", isDirectory: true)
    guard mkdir(switchLock.path, 0o700) == 0 else { throw SavedThemeOperationError.busy }
    defer { try? fm.removeItem(at: switchLock) }
    try Data("\(ProcessInfo.processInfo.processIdentifier)\n".utf8)
      .write(to: switchLock.appendingPathComponent("owner"))
    try Data(UUID().uuidString.utf8).write(to: switchLock.appendingPathComponent("token"))
    let importLock = library.appendingPathComponent(".theme-import.lock", isDirectory: true)
    guard mkdir(importLock.path, 0o700) == 0 else { throw SavedThemeOperationError.busy }
    defer { try? fm.removeItem(at: importLock) }
    try JSONSerialization.data(withJSONObject: [
      "pid": ProcessInfo.processInfo.processIdentifier,
      "token": UUID().uuidString.lowercased(),
      "createdAt": ISO8601DateFormatter().string(from: Date())
    ]).write(to: importLock.appendingPathComponent("owner.json"))
    guard try !fm.contentsOfDirectory(atPath: library.path).contains(where: { $0.hasPrefix(".theme-replace-") }) else {
      throw SavedThemeOperationError.busy
    }

    let configBytes = try readBoundedFile(source.appendingPathComponent("theme.json"), limit: maximumJSONBytes)
    guard let config = try JSONSerialization.jsonObject(with: configBytes) as? [String: Any],
          config["schemaVersion"] as? Int == 1,
          let id = config["id"] as? String, isValidThemeID(id),
          let imageName = config["image"] as? String, isSafeSingleFilename(imageName) else {
      throw SavedThemeOperationError.invalidTheme
    }
    // Keep the original ID so per-theme preferences and named profiles still match.
    // Do not replace any existing entry, even if its content differs from the active copy.
    let destination = library.appendingPathComponent(id, isDirectory: true)
    guard !fm.fileExists(atPath: destination.path),
          (try? destination.resourceValues(forKeys: [.isSymbolicLinkKey])) == nil else {
      throw SavedThemeOperationError.invalidTheme
    }
    let imageBytes = try readBoundedFile(source.appendingPathComponent(imageName), limit: maximumImageBytes)
    guard supportedImageMagic(imageBytes, filename: imageName) else { throw SavedThemeOperationError.missingArtwork }
    let stageRoot = library.appendingPathComponent(".legacy-recovery-\(UUID().uuidString)", isDirectory: true)
    let stage = stageRoot.appendingPathComponent(id, isDirectory: true)
    try fm.createDirectory(at: stage, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: stageRoot) }
    try configBytes.write(to: stage.appendingPathComponent("theme.json"), options: .atomic)
    try imageBytes.write(to: stage.appendingPathComponent(imageName), options: .atomic)
    // Previously saved themes may predate CSS. Preserve it when present; the existing
    // application path still validates Safe CSS before applying any recovered theme.
    for (name, limit) in [("theme.css", maximumCSSBytes), ("LICENSE.txt", 65_536)] {
      let file = source.appendingPathComponent(name)
      if fm.fileExists(atPath: file.path) || (try? file.resourceValues(forKeys: [.isSymbolicLinkKey])) != nil {
        try readBoundedFile(file, limit: limit).write(to: stage.appendingPathComponent(name), options: .atomic)
      }
    }
    guard let canonicalStage = realpath(stageRoot.path, nil) else { throw SavedThemeOperationError.invalidTheme }
    defer { free(canonicalStage) }
    guard ThemeArtworkLoader(themesRoot: URL(fileURLWithPath: String(cString: canonicalStage))).artwork(for: id) != nil else {
      throw SavedThemeOperationError.missingArtwork
    }
    guard renamex_np(stage.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
      throw SavedThemeOperationError.invalidTheme
    }
    return id
  }

  public static func rename(id: String, to rawName: String, stateRoot: URL) throws {
    let fm = FileManager.default
    guard isValidThemeID(id) else { throw SavedThemeOperationError.invalidTheme }
    guard let newName = SavedThemeOption.validatedDisplayText(rawName, maximum: 80) else {
      throw SavedThemeOperationError.invalidName
    }
    try assertRegularDirectory(stateRoot)

    let switchLock = stateRoot.appendingPathComponent(".theme-switch.lock", isDirectory: true)
    guard mkdir(switchLock.path, 0o700) == 0 else { throw SavedThemeOperationError.busy }
    defer { try? fm.removeItem(at: switchLock) }
    try Data("\(ProcessInfo.processInfo.processIdentifier)\n".utf8)
      .write(to: switchLock.appendingPathComponent("owner"))
    try Data(UUID().uuidString.utf8).write(to: switchLock.appendingPathComponent("token"))

    let library = stateRoot.appendingPathComponent("themes", isDirectory: true)
    let candidate = library.appendingPathComponent(id, isDirectory: true)
    try assertRegularDirectory(library)
    try assertRegularDirectory(candidate)

    let importLock = library.appendingPathComponent(".theme-import.lock", isDirectory: true)
    guard mkdir(importLock.path, 0o700) == 0 else { throw SavedThemeOperationError.busy }
    defer { try? fm.removeItem(at: importLock) }
    let owner: [String: Any] = [
      "pid": ProcessInfo.processInfo.processIdentifier,
      "token": UUID().uuidString.lowercased(),
      "createdAt": ISO8601DateFormatter().string(from: Date())
    ]
    try JSONSerialization.data(withJSONObject: owner)
      .write(to: importLock.appendingPathComponent("owner.json"))

    guard try !fm.contentsOfDirectory(atPath: library.path).contains(where: { $0.hasPrefix(".theme-replace-") }) else {
      throw SavedThemeOperationError.busy
    }
    guard candidate.resolvingSymlinksInPath().deletingLastPathComponent() == library.resolvingSymlinksInPath() else {
      throw SavedThemeOperationError.invalidTheme
    }

    let configURL = candidate.appendingPathComponent("theme.json")
    var config = try readJSONObject(configURL)
    let selectedID = config["id"] as? String ?? id
    config["name"] = newName
    try writeJSONObjectAtomically(config, to: configURL)

    let activeURL = stateRoot.appendingPathComponent("theme/theme.json")
    if fm.fileExists(atPath: activeURL.path), var activeConfig = try? readJSONObject(activeURL) {
      let activeID = activeConfig["id"] as? String ?? ""
      if matches(activeID, id) || matches(activeID, selectedID) {
        activeConfig["name"] = newName
        try? writeJSONObjectAtomically(activeConfig, to: activeURL)
      }
    }
  }

  public static func exportZIP(
    id: String,
    themesRoot: URL,
    destination: URL,
    appearanceEntry: ThemeTransparencyPreferences.Entry? = nil
  ) throws {
    let fm = FileManager.default
    guard isValidThemeID(id), destination.isFileURL,
          destination.pathExtension.lowercased() == "zip" else {
      throw SavedThemeOperationError.invalidTheme
    }
    try assertRegularDirectory(themesRoot)
    let sourceDir = themesRoot.appendingPathComponent(id, isDirectory: true)
    try assertRegularDirectory(sourceDir)
    guard sourceDir.resolvingSymlinksInPath().deletingLastPathComponent() == themesRoot.resolvingSymlinksInPath() else {
      throw SavedThemeOperationError.invalidTheme
    }

    var config = try readJSONObject(sourceDir.appendingPathComponent("theme.json"))
    guard let imageName = config["image"] as? String,
          isSafeSingleFilename(imageName) else {
      throw SavedThemeOperationError.missingArtwork
    }
    let imageURL = sourceDir.appendingPathComponent(imageName)
    let imageData = try readBoundedFile(imageURL, limit: maximumImageBytes)
    guard supportedImageMagic(imageData, filename: imageName) else { throw SavedThemeOperationError.missingArtwork }

    let cssURL = sourceDir.appendingPathComponent("theme.css")
    var cssData: Data?
    if fm.fileExists(atPath: cssURL.path) {
      let rawCSS = try readBoundedFile(cssURL, limit: maximumCSSBytes)
      if let text = String(data: rawCSS, encoding: .utf8),
         !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        cssData = rawCSS
      }
    }

    if (config["schemaVersion"] as? Int) != 1 {
      config["schemaVersion"] = 1
    }
    if let entry = appearanceEntry {
      applyAppearance(entry, to: &config)
    }

    let finalCSS = cssData ?? Data(defaultSafeCSS().utf8)
    let tempRoot = URL(fileURLWithPath: "/private/tmp/dreamskin-export-\(UUID().uuidString)", isDirectory: true)
    let stageDir = tempRoot.appendingPathComponent("pack", isDirectory: true)
    let tempZip = tempRoot.appendingPathComponent("theme.zip")
    try fm.createDirectory(at: stageDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: tempRoot) }

    try writeJSONObjectAtomically(config, to: stageDir.appendingPathComponent("theme.json"))
    try finalCSS.write(to: stageDir.appendingPathComponent("theme.css"), options: .atomic)
    try imageData.write(to: stageDir.appendingPathComponent(imageName), options: .atomic)

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
    process.currentDirectoryURL = stageDir
    process.arguments = ["-q", "-X", "-r", tempZip.path, "theme.json", "theme.css", imageName]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0, fm.fileExists(atPath: tempZip.path) else {
      throw SavedThemeOperationError.exportFailed
    }

    if fm.fileExists(atPath: destination.path) {
      let destValues = try destination.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard destValues.isRegularFile == true, destValues.isSymbolicLink != true else {
        throw SavedThemeOperationError.exportFailed
      }
      _ = try fm.replaceItemAt(destination, withItemAt: tempZip)
    } else {
      try fm.moveItem(at: tempZip, to: destination)
    }
  }

  private static func applyAppearance(
    _ entry: ThemeTransparencyPreferences.Entry,
    to config: inout [String: Any]
  ) {
    if let overrides = entry.appearanceOverrides {
      if let shell = overrides.shell {
        config["appearance"] = shell.rawValue
      }
      var art = config["art"] as? [String: Any] ?? [:]
      if let x = overrides.imageFocusX { art["focusX"] = x / 100 }
      if let y = overrides.imageFocusY { art["focusY"] = y / 100 }
      if let zoom = overrides.imageZoom { art["zoom"] = zoom / 100 }
      if !art.isEmpty { config["art"] = art }
      var colors = config["colors"] as? [String: Any] ?? [:]
      if let text = overrides.textColor { colors["text"] = text }
      if let muted = overrides.mutedColor { colors["muted"] = muted }
      if let accent = overrides.accentColor { colors["accent"] = accent }
      if let overlay = overrides.overlayColor { colors["background"] = overlay }
      if !colors.isEmpty { config["colors"] = colors }
    }
  }

  private static func defaultSafeCSS() -> String {
    """
    [data-ds-part="root"] {
      color: var(--ds-theme-color-text);
    }
    """
  }

  private static func isValidThemeID(_ id: String) -> Bool {
    id.range(of: themeIDPattern, options: .regularExpression) != nil
  }

  private static func isSafeSingleFilename(_ name: String) -> Bool {
    guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), !name.contains("\0"),
          name != ".", name != ".." else { return false }
    let lower = name.lowercased()
    return lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".png") || lower.hasSuffix(".webp")
  }

  private static func assertRegularDirectory(_ url: URL) throws {
    let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard values.isDirectory == true, values.isSymbolicLink != true else {
      throw SavedThemeOperationError.invalidTheme
    }
  }

  private static func readBoundedFile(_ url: URL, limit: Int) throws -> Data {
    let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { throw SavedThemeOperationError.invalidTheme }
    defer { close(fd) }
    var st = stat()
    guard fstat(fd, &st) == 0, st.st_mode & S_IFMT == S_IFREG,
          st.st_size > 0, st.st_size <= limit else {
      throw SavedThemeOperationError.invalidTheme
    }
    var data = Data()
    data.reserveCapacity(Int(st.st_size))
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    while data.count <= limit {
      let count = read(fd, &buffer, min(buffer.count, limit + 1 - data.count))
      if count < 0 {
        if errno == EINTR { continue }
        throw SavedThemeOperationError.invalidTheme
      }
      if count == 0 { return data }
      data.append(contentsOf: buffer.prefix(count))
    }
    throw SavedThemeOperationError.invalidTheme
  }

  private static func readJSONObject(_ url: URL) throws -> [String: Any] {
    let data = try readBoundedFile(url, limit: maximumJSONBytes)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw SavedThemeOperationError.invalidTheme
    }
    return object
  }

  private static func writeJSONObjectAtomically(_ object: [String: Any], to url: URL) throws {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    let tempURL = url.deletingLastPathComponent()
      .appendingPathComponent(".\(url.lastPathComponent).\(ProcessInfo.processInfo.processIdentifier).\(UUID().uuidString).tmp")
    let fd = open(tempURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { throw SavedThemeOperationError.exportFailed }
    defer {
      close(fd)
      try? FileManager.default.removeItem(at: tempURL)
    }
    try data.withUnsafeBytes { raw in
      guard let base = raw.baseAddress else { return }
      var written = 0
      while written < raw.count {
        let count = write(fd, base.advanced(by: written), raw.count - written)
        if count < 0 {
          if errno == EINTR { continue }
          throw SavedThemeOperationError.exportFailed
        }
        written += count
      }
    }
    fsync(fd)
    guard Darwin.rename(tempURL.path, url.path) == 0 else {
      throw SavedThemeOperationError.exportFailed
    }
  }

  private static func supportedImageMagic(_ data: Data, filename: String) -> Bool {
    let bytes = Array(data.prefix(12))
    let lower = filename.lowercased()
    if lower.hasSuffix(".png") {
      return bytes.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
    }
    if lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") {
      return bytes.starts(with: [255, 216, 255])
    }
    if lower.hasSuffix(".webp") {
      return bytes.count == 12 && Array(bytes[0..<4]) == Array("RIFF".utf8)
        && Array(bytes[8..<12]) == Array("WEBP".utf8)
    }
    return false
  }

  private static func matches(_ left: String, _ right: String) -> Bool {
    let aliases = ["preset-gothic-void-crusade", "gothic-void-crusade"]
    let a = left.lowercased(), b = right.lowercased()
    return a == b || (aliases.contains(a) && aliases.contains(b))
  }
}
