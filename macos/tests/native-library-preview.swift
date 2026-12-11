import AppKit
import DreamSkinCore

@MainActor
private enum NeutralCoverRenderer {
  private struct Palette {
    let top: (CGFloat, CGFloat, CGFloat)
    let bottom: (CGFloat, CGFloat, CGFloat)
    let glow: (CGFloat, CGFloat, CGFloat)
    let accent: (CGFloat, CGFloat, CGFloat)
  }

  private static let palettes: [Palette] = [
    // Slate Mist
    Palette(top: (0.14, 0.17, 0.22), bottom: (0.24, 0.29, 0.36), glow: (0.56, 0.68, 0.82), accent: (0.76, 0.84, 0.94)),
    // Deep Nordic Indigo
    Palette(top: (0.11, 0.13, 0.21), bottom: (0.19, 0.22, 0.34), glow: (0.48, 0.56, 0.86), accent: (0.72, 0.78, 0.96)),
    // Sage Fog Studio
    Palette(top: (0.13, 0.18, 0.18), bottom: (0.22, 0.30, 0.29), glow: (0.50, 0.72, 0.66), accent: (0.74, 0.88, 0.84)),
    // Warm Architectural Stone
    Palette(top: (0.19, 0.17, 0.16), bottom: (0.31, 0.28, 0.26), glow: (0.76, 0.68, 0.58), accent: (0.90, 0.85, 0.78)),
    // Obsidian Graphite
    Palette(top: (0.10, 0.11, 0.14), bottom: (0.18, 0.20, 0.24), glow: (0.45, 0.52, 0.62), accent: (0.72, 0.76, 0.82)),
    // Dusk Teal Horizon
    Palette(top: (0.10, 0.16, 0.20), bottom: (0.17, 0.27, 0.33), glow: (0.42, 0.68, 0.78), accent: (0.70, 0.86, 0.92))
  ]

  static func writeNeutralCover(to url: URL, seed: String, width: Int = 1600, height: Int = 1000) throws {
    let hash = seed.unicodeScalars.reduce(UInt64(5381)) { (($0 << 5) &+ $0) &+ UInt64($1.value) }
    let p = palettes[Int(hash % UInt64(palettes.count))]

    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
      throw CocoaError(.fileWriteUnknown)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext
    let cs = CGColorSpaceCreateDeviceRGB()

    // Base studio vertical gradient (fill entire canvas smoothly)
    let bgColors = [
      CGColor(colorSpace: cs, components: [p.bottom.0, p.bottom.1, p.bottom.2, 1])!,
      CGColor(colorSpace: cs, components: [p.top.0, p.top.1, p.top.2, 1])!
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0, 1]) {
      cg.drawLinearGradient(
        grad,
        start: CGPoint(x: 0, y: 0),
        end: CGPoint(x: CGFloat(width) * 0.28, y: CGFloat(height)),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
      )
    }

    // Soft atmospheric radial light (workplace-safe abstract geometry, smooth center)
    let glowColors = [
      CGColor(colorSpace: cs, components: [p.glow.0, p.glow.1, p.glow.2, 0.36])!,
      CGColor(colorSpace: cs, components: [p.glow.0, p.glow.1, p.glow.2, 0.0])!
    ] as CFArray
    if let radial = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0, 1]) {
      let cx = CGFloat(width) * (0.28 + CGFloat(hash % 5) * 0.11)
      let cy = CGFloat(height) * 0.62
      cg.drawRadialGradient(
        radial,
        startCenter: CGPoint(x: cx, y: cy), startRadius: 0,
        endCenter: CGPoint(x: cx, y: cy), endRadius: CGFloat(width) * 0.52,
        options: [.drawsAfterEndLocation]
      )
    }

    // Subtle architectural horizon contours
    cg.setStrokeColor(CGColor(colorSpace: cs, components: [p.accent.0, p.accent.1, p.accent.2, 0.12])!)
    cg.setLineWidth(1.5)
    for step in 1...4 {
      let y = CGFloat(height) * (0.18 * CGFloat(step))
      cg.move(to: CGPoint(x: 0, y: y))
      cg.addCurve(to: CGPoint(x: CGFloat(width), y: y + CGFloat((step % 2 == 0) ? 28 : -24)),
                  control1: CGPoint(x: CGFloat(width) * 0.33, y: y + CGFloat(step * 18)),
                  control2: CGPoint(x: CGFloat(width) * 0.68, y: y - CGFloat(step * 14)))
      cg.strokePath()
    }

    // Subtle editorial architectural grid lines
    cg.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.045])!)
    cg.setLineWidth(1)
    let spacing: CGFloat = 80
    var x: CGFloat = spacing
    while x < CGFloat(width) {
      cg.move(to: CGPoint(x: x, y: 0)); cg.addLine(to: CGPoint(x: x, y: CGFloat(height))); x += spacing
    }
    var y: CGFloat = spacing
    while y < CGFloat(height) {
      cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: CGFloat(width), y: y)); y += spacing
    }
    cg.strokePath()

    // Calm geometric center emblem (minimal layered cards icon)
    let emblemW: CGFloat = 148
    let emblemH: CGFloat = 96
    let ex = (CGFloat(width) - emblemW) / 2
    let ey = (CGFloat(height) - emblemH) / 2
    let backCard = CGPath(roundedRect: CGRect(x: ex + 18, y: ey + 14, width: emblemW, height: emblemH),
                          cornerWidth: 16, cornerHeight: 16, transform: nil)
    cg.setFillColor(CGColor(colorSpace: cs, components: [p.accent.0, p.accent.1, p.accent.2, 0.07])!)
    cg.addPath(backCard); cg.fillPath()
    cg.setStrokeColor(CGColor(colorSpace: cs, components: [p.accent.0, p.accent.1, p.accent.2, 0.18])!)
    cg.setLineWidth(1.5); cg.addPath(backCard); cg.strokePath()

    let frontCard = CGPath(roundedRect: CGRect(x: ex - 10, y: ey - 8, width: emblemW, height: emblemH),
                           cornerWidth: 16, cornerHeight: 16, transform: nil)
    cg.setFillColor(CGColor(colorSpace: cs, components: [p.top.0, p.top.1, p.top.2, 0.42])!)
    cg.addPath(frontCard); cg.fillPath()
    cg.setStrokeColor(CGColor(colorSpace: cs, components: [p.accent.0, p.accent.1, p.accent.2, 0.30])!)
    cg.setLineWidth(1.5); cg.addPath(frontCard); cg.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
      throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: url, options: .atomic)
  }
}

@MainActor
final class NativeLibraryPreview: NSObject, NSApplicationDelegate, ThemeAppearanceHost {
  private enum SimulatedAppearanceFault {
    case none
    case previewFailed
    case saveFailed
    case saveConflict
  }

  private enum DataSourceMode {
    case localLibraryCopy(themeCount: Int, preservedOverrides: Int)
    case localLegacyOnly(themeID: String, themeName: String)
    case fallbackSamples
  }

  private var library: ThemeLibraryWindowController!
  private var settings: ClientSettingsWindowController?
  private var appearanceTool: AppearanceSettings?
  private var initialThemes: [SavedThemeOption] = []
  private var themes: [SavedThemeOption] = []
  private var snapshot = StatusSnapshot(session: "paused", themeID: "preset-gothic-void-crusade",
                                        themeName: "Gothic Void Crusade")
  private var settingsState = ClientSettingsWindowController.State(version: "UI Preview")
  private var draft = ThemeTransparencyPreferences.Entry()
  private var profiles = ThemeTransparencyPreferences.AppearanceProfiles()
  private var presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry] = [:]
  private var perThemeAppearance: [String: ThemeAppearanceWorkspaceData] = [:]
  private var sourceMode: DataSourceMode = .fallbackSamples
  private var simulatedBusy = false
  private var simulatedConnecting = false
  private var simulatedRecoveryFailure = false
  private var simulatedFault: SimulatedAppearanceFault = .none
  private var windowCloseObserver: NSObjectProtocol?
  private let temporary = URL(fileURLWithPath: "/private/tmp/dreamskin-library-preview-\(UUID().uuidString)", isDirectory: true)

  private var realStateRoot: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/CodexDreamSkinStudio", isDirectory: true)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    do {
      guard let resources = Bundle.main.resourceURL else { throw CocoaError(.fileReadNoSuchFile) }
      presets = try ThemeTransparencyPreferences.readAppearancePresets(
        from: resources.appendingPathComponent("appearance-presets.json")
      )
      try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)

      let smokeMode = CommandLine.arguments.contains("--smoke")
      let captureLocalIndex = CommandLine.arguments.firstIndex(of: "--capture-local")
      let captureLocalPath = captureLocalIndex.flatMap { idx in
        CommandLine.arguments.indices.contains(idx + 1) ? CommandLine.arguments[idx + 1] : nil
      }

      if !smokeMode && (Locale.preferredLanguages.first?.hasPrefix("zh") == true) {
        settingsState.chinese = true
        settingsState.language = "chinese"
      }

      if !smokeMode, try loadIsolatedLocalLibraryCopy() {
        // Loaded strictly read-only from ~/Library/Application Support/CodexDreamSkinStudio into temp copy
      } else {
        try loadWorkplaceSafeFallbackSamples(resources: resources)
      }

      initialThemes = themes
      settingsState.lightThemeID = themes.last?.id ?? ""
      settingsState.darkThemeID = themes.first?.id ?? ""

      library = ThemeLibraryWindowController(themesRoot: temporary) { [weak self] in self?.perform($0) }
      library.appearanceHost = self
      library.window?.setFrameAutosaveName("")
      if let window = library.window {
        windowCloseObserver = NotificationCenter.default.addObserver(
          forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in
          MainActor.assumeIsolated { NSApp.terminate(nil) }
        }
      }
      makeMenu()
      refresh(selectID: snapshot.themeID.isEmpty ? themes.first?.id : snapshot.themeID)

      if let captureLocalPath, !captureLocalPath.isEmpty {
        library.window?.setContentSize(NSSize(width: 1040, height: 700))
        library.window?.appearance = NSAppearance(named: .aqua)
        library.window?.alphaValue = 0
        library.window?.orderBack(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
          do {
            try self.captureWindow(to: URL(fileURLWithPath: captureLocalPath))
            print("CAPTURED: \(captureLocalPath)")
          } catch {
            fputs("Capture failed: \(error)\n", stderr)
            exit(1)
          }
          NSApp.terminate(nil)
        }
        return
      }

      library.showWindow(nil)
      library.window?.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)

      if smokeMode {
        settingsState.chinese = true
        showSettings()
        settingsState.chinese = false
        settings?.update(settingsState)
        DispatchQueue.main.async {
          do { try self.checkAppearanceWindows() }
          catch { fputs("Appearance preview check failed: \(error)\n", stderr); exit(1) }
          print("PASS: isolated native library preview, settings and appearance save/cancel/conflict")
          NSApp.terminate(nil)
        }
      }
    } catch {
      fputs("Could not open isolated preview: \(error)\n", stderr)
      NSApp.terminate(nil)
    }
  }

  /// Safely enumerates real local saved themes using the same validation/deduplication rules as AppDelegate.savedThemes
  /// and ThemeTransparencyPreferences.read(from:), copying ONLY sanitized metadata into `temporary` with workplace-safe
  /// neutral covers. Never modifies a single byte of `realStateRoot`.
  private func loadIsolatedLocalLibraryCopy() throws -> Bool {
    let fm = FileManager.default
    let themesURL = realStateRoot.appendingPathComponent("themes", isDirectory: true)
    let legacyThemeURL = realStateRoot.appendingPathComponent("theme/theme.json")
    let prefsURL = realStateRoot.appendingPathComponent("theme-preferences.json")

    // Read legacy/active theme/theme.json strictly read-only
    var activeID = ""
    var activeName = ""
    if let legacyObj = readValidatedJSON(at: legacyThemeURL) {
      if let rawID = legacyObj["id"] as? String,
         rawID.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil {
        activeID = rawID
      }
      let rawName = (legacyObj["name"] as? String) ?? activeID
      activeName = cleanDisplayName(rawName, fallback: activeID)
    }

    // Reuse existing ThemeTransparencyPreferences parser without inventing any migration
    let prefs = (try? ThemeTransparencyPreferences.read(from: prefsURL)) ?? .init()
    let presetValues = Dictionary(uniqueKeysWithValues: presets.map { ($0.key.rawValue, Self.values(from: $0.value)) })

    var discovered: [(option: SavedThemeOption, json: [String: Any], cssURL: URL?)] = []
    if let entries = try? fm.contentsOfDirectory(
      at: themesURL,
      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
      options: [.skipsHiddenFiles]
    ) {
      let canonicalRoot =
        (((try? themesURL.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath)
          ?? themesURL.standardizedFileURL.path) + "/"

      for directory in entries {
        let id = directory.lastPathComponent
        guard id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil else { continue }
        guard let values = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory == true, values.isSymbolicLink != true else { continue }
        let entryPath =
          ((try? directory.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath)
            ?? directory.standardizedFileURL.path
        guard entryPath.hasPrefix(canonicalRoot) else { continue }
        guard let config = readValidatedJSON(at: directory.appendingPathComponent("theme.json")) else { continue }

        let rawName = config["name"] as? String ?? id
        let rawAuthor = config["author"] as? String ?? config["authorDisplayName"] as? String
        let rawVersion = config["version"] as? String
        let rawSource = config["sourceUrl"] as? String ?? config["promoUrl"] as? String
        let rawTagline = config["tagline"] as? String

        let option = SavedThemeOption(
          id: id,
          name: cleanDisplayName(rawName, fallback: id),
          author: SavedThemeOption.validatedDisplayText(rawAuthor, maximum: 60),
          version: SavedThemeOption.validatedDisplayText(rawVersion, maximum: 32),
          sourceURL: SavedThemeOption.validatedCommunityURL(rawSource),
          tagline: SavedThemeOption.validatedDisplayText(rawTagline, maximum: 120)
        )
        let cssURL = directory.appendingPathComponent("theme.css")
        let validCSS = fm.fileExists(atPath: cssURL.path) ? cssURL : nil
        discovered.append((option, config, validCSS))
      }
    }

    // Legacy-only install: theme/theme.json exists, but themes/ has 0 saved entries
    if discovered.isEmpty {
      guard !activeID.isEmpty else { return false }
      themes = []
      snapshot = StatusSnapshot(session: "paused", themeID: activeID, themeName: activeName)
      sourceMode = .localLegacyOnly(themeID: activeID, themeName: activeName)
      return true
    }

    // Deduplicate using existing SavedThemeLibrary.deduplicatedSavedThemes (prevents duplicate cards)
    let dedupedOptions = deduplicatedSavedThemes(discovered.map(\.option), currentThemeID: activeID).sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
    let metadataByID = Dictionary(uniqueKeysWithValues: discovered.map { ($0.option.id, ($0.json, $0.cssURL)) })

    var preservedOverrideCount = 0
    for option in dedupedOptions {
      let destDir = temporary.appendingPathComponent(option.id, isDirectory: true)
      try fm.createDirectory(at: destDir, withIntermediateDirectories: true)

      // Workplace safety: ALWAYS generate a unified neutral abstract cover in the isolated temp copy
      // instead of copying or displaying potentially personal/portrait images from local user storage.
      let neutralCoverName = "neutral-cover.png"
      try NeutralCoverRenderer.writeNeutralCover(
        to: destDir.appendingPathComponent(neutralCoverName),
        seed: option.id
      )

      var copiedConfig = metadataByID[option.id]?.0 ?? ["id": option.id, "name": option.name]
      copiedConfig["id"] = option.id
      copiedConfig["name"] = option.name
      copiedConfig["image"] = neutralCoverName
      let jsonBytes = try JSONSerialization.data(withJSONObject: copiedConfig, options: [.prettyPrinted, .sortedKeys])
      try jsonBytes.write(to: destDir.appendingPathComponent("theme.json"), options: .atomic)

      if let cssURL = metadataByID[option.id]?.1,
         let cssData = try? Data(contentsOf: cssURL, options: [.mappedIfSafe]),
         cssData.count <= 262_144 {
        try cssData.write(to: destDir.appendingPathComponent("theme.css"), options: .atomic)
      }

      // Preserve stored per-theme appearance overrides & named profiles from real theme-preferences.json
      let colors = copiedConfig["colors"] as? [String: Any]
      let authored = Double(authoredThemeTransparency(panel: colors?["panel"] as? String))
      var entry = prefs.themes[option.id] ?? .init()
      if let preset = entry.appearancePreset, entry.appearancePresetEditable != true, let tpl = presets[preset] {
        entry = tpl
        entry.appearancePreset = preset
        entry.appearancePresetEditable = true
      }
      let storedProfiles = prefs.appearanceProfiles?[option.id] ?? .init()
      let mappedProfiles = storedProfiles.profiles.mapValues(Self.values(from:))
      if !entry.isEmpty || !storedProfiles.profiles.isEmpty {
        preservedOverrideCount += 1
      }
      perThemeAppearance[option.id] = ThemeAppearanceWorkspaceData(
        themeID: option.id,
        current: Self.values(from: entry),
        authoredTransparency: authored,
        selectedProfile: storedProfiles.selected,
        profiles: mappedProfiles,
        presets: presetValues,
        isLiveTarget: false,
        canEditInCodex: false,
        connectionState: .disconnected
      )
    }

    themes = dedupedOptions
    let resolvedActive = dedupedOptions.first { $0.id.lowercased() == activeID.lowercased() }
      ?? dedupedOptions.first
    snapshot = StatusSnapshot(
      session: "paused",
      themeID: !activeID.isEmpty ? activeID : (resolvedActive?.id ?? ""),
      themeName: !activeName.isEmpty ? activeName : (resolvedActive?.name ?? "")
    )
    sourceMode = .localLibraryCopy(themeCount: dedupedOptions.count, preservedOverrides: preservedOverrideCount)
    return true
  }

  private func loadWorkplaceSafeFallbackSamples(resources: URL) throws {
    let fm = FileManager.default
    let gothicSrc = resources.appendingPathComponent("themes/preset-gothic-void-crusade", isDirectory: true)
    let gothicDst = temporary.appendingPathComponent("preset-gothic-void-crusade", isDirectory: true)
    try fm.copyItem(at: gothicSrc, to: gothicDst)

    let mistDst = temporary.appendingPathComponent("sample-morning-mist", isDirectory: true)
    try fm.createDirectory(at: mistDst, withIntermediateDirectories: true)
    try NeutralCoverRenderer.writeNeutralCover(
      to: mistDst.appendingPathComponent("neutral-cover.png"),
      seed: "sample-morning-mist"
    )
    let mistConfig: [String: Any] = [
      "schemaVersion": 1,
      "id": "sample-morning-mist",
      "name": "Morning Mist Studio",
      "author": "DreamSkin",
      "version": "1.0.0",
      "image": "neutral-cover.png"
    ]
    let mistData = try JSONSerialization.data(withJSONObject: mistConfig, options: [.prettyPrinted, .sortedKeys])
    try mistData.write(to: mistDst.appendingPathComponent("theme.json"), options: .atomic)

    themes = [
      SavedThemeOption(
        id: "preset-gothic-void-crusade",
        name: "Gothic Void Crusade",
        author: "DreamSkin",
        version: "1.0.0",
        sourceURL: URL(string: "https://dreamskin.cc/gallery")
      ),
      SavedThemeOption(
        id: "sample-morning-mist",
        name: "Morning Mist Studio",
        author: "DreamSkin",
        version: "1.0.0",
        sourceURL: URL(string: "https://dreamskin.cc/gallery")
      )
    ]
    snapshot = StatusSnapshot(
      session: "paused",
      themeID: "preset-gothic-void-crusade",
      themeName: "Gothic Void Crusade"
    )
    sourceMode = .fallbackSamples
  }

  private func readValidatedJSON(at url: URL) -> [String: Any]? {
    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
          values.isRegularFile == true, values.isSymbolicLink != true,
          let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
          data.count <= 1_048_576,
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    return obj
  }

  private func cleanDisplayName(_ source: String, fallback: String) -> String {
    let filtered = source.unicodeScalars.map { scalar -> Character in
      CharacterSet.controlCharacters.contains(scalar) || scalar == "|" ? " " : Character(scalar)
    }
    let trimmed = String(filtered).trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? fallback : String(trimmed.prefix(80))
  }

  private func captureWindow(to url: URL) throws {
    guard let root = library.window?.contentView else { throw CocoaError(.fileWriteUnknown) }
    let view = root.superview ?? root
    view.layoutSubtreeIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
      throw CocoaError(.fileWriteUnknown)
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let composite = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: bitmap.pixelsWide, pixelsHigh: bitmap.pixelsHigh,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let ctx = NSGraphicsContext(bitmapImageRep: composite) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let rect = NSRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
    ctx.cgContext.setFillColor(NSColor.windowBackgroundColor.usingColorSpace(.deviceRGB)!.cgColor)
    ctx.cgContext.fill(rect)
    if let cg = bitmap.cgImage { ctx.cgContext.draw(cg, in: rect) }
    NSGraphicsContext.restoreGraphicsState()
    guard let data = composite.representation(using: .png, properties: [:]) else {
      throw CocoaError(.fileWriteUnknown)
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url)
  }

  private func connectionState(for themeID: String) -> ThemeAppearanceConnectionState {
    if simulatedConnecting { return .connecting }
    if simulatedFault == .previewFailed {
      return .previewFailed(settingsState.chinese
        ? "模拟实时预览失败：未能连接到 Codex。"
        : "Simulated preview failure: could not reach Codex.")
    }
    let isVerified = snapshot.session == "active" && snapshot.operation != "failed"
      && snapshot.injectorAlive && snapshot.cdpOK && snapshot.codexRunning
      && themeID == snapshot.appliedThemeID
    return isVerified ? .verifiedLive : .disconnected
  }

  func loadAppearance(for themeID: String) -> ThemeAppearanceWorkspaceData {
    let presetValues = Dictionary(uniqueKeysWithValues: presets.map { ($0.key.rawValue, Self.values(from: $0.value)) })
    let conn = connectionState(for: themeID)
    let isVerified = conn == .verifiedLive
    if var existing = perThemeAppearance[themeID] {
      existing.presets = presetValues
      existing.isLiveTarget = isVerified
      existing.canEditInCodex = isVerified
      existing.connectionState = conn
      return existing
    }
    let fresh = ThemeAppearanceWorkspaceData(
      themeID: themeID,
      current: ThemeAppearanceValues(),
      authoredTransparency: 30,
      selectedProfile: nil,
      profiles: [:],
      presets: presetValues,
      isLiveTarget: isVerified,
      canEditInCodex: isVerified,
      connectionState: conn
    )
    perThemeAppearance[themeID] = fresh
    return fresh
  }

  func previewAppearance(for themeID: String, values: ThemeAppearanceValues) throws {
    if simulatedFault == .previewFailed {
      throw ThemeAppearanceSaveError.failed(settingsState.chinese
        ? "模拟实时预览失败：Codex 窗口未响应。"
        : "Simulated preview failure: Codex window did not respond.")
    }
    var data = loadAppearance(for: themeID)
    data.current = values
    perThemeAppearance[themeID] = data
  }

  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues]) throws {
    switch simulatedFault {
    case .saveConflict:
      throw ThemeAppearanceSaveError.conflict(settingsState.chinese
        ? "模拟外部冲突：本主题设置已被其他位置修改。当前草稿已保留，可重新载入或重试。"
        : "Simulated external conflict: settings changed elsewhere. Your draft is preserved.")
    case .saveFailed:
      throw ThemeAppearanceSaveError.failed(settingsState.chinese
        ? "模拟保存失败：写入偏好设置未成功。当前草稿已保留，可重试保存。"
        : "Simulated save failure: could not write preferences. Your draft is preserved.")
    case .none, .previewFailed:
      var data = loadAppearance(for: themeID)
      data.current = values
      data.selectedProfile = selectedProfile
      data.profiles = profiles
      perThemeAppearance[themeID] = data
    }
  }

  func copyAppearance(from sourceThemeID: String, values: ThemeAppearanceValues, to targetThemeID: String) throws {
    var target = loadAppearance(for: targetThemeID)
    target.current = values
    target.selectedProfile = nil
    perThemeAppearance[targetThemeID] = target
  }

  private static func values(from entry: ThemeTransparencyPreferences.Entry) -> ThemeAppearanceValues {
    var v = ThemeAppearanceValues()
    v.shell = entry.appearanceOverrides?.shell?.rawValue
    v.overlayColor = entry.appearanceOverrides?.overlayColor
    v.imageFocusX = entry.appearanceOverrides?.imageFocusX
    v.imageFocusY = entry.appearanceOverrides?.imageFocusY
    v.imageZoom = entry.appearanceOverrides?.imageZoom
    v.overlayOpacity = entry.appearanceOverrides?.overlayOpacity
    v.textColor = entry.appearanceOverrides?.textColor
    v.mutedColor = entry.appearanceOverrides?.mutedColor
    v.accentColor = entry.appearanceOverrides?.accentColor
    v.caretColor = entry.appearanceOverrides?.caretColor
    v.composerColor = entry.appearanceOverrides?.composerColor
    v.composerBlur = entry.appearanceOverrides?.composerBlur
    v.menuColor = entry.appearanceOverrides?.menuColor
    v.menuTransparency = entry.appearanceOverrides?.menuTransparency
    v.menuBlur = entry.appearanceOverrides?.menuBlur
    v.borderOpacity = entry.appearanceOverrides?.borderOpacity
    v.transparencyEnabled = entry.transparencyEnabled ?? true
    v.followTheme = entry.followTheme ?? false
    v.globalTransparency = entry.transparency
    v.sidebar = entry.surfaceTransparency?.sidebar
    v.message = entry.surfaceTransparency?.message
    v.messageFocused = entry.surfaceTransparency?.messageFocused
    v.composer = entry.surfaceTransparency?.composer
    v.composerFocused = entry.surfaceTransparency?.composerFocused
    v.presetKey = entry.appearancePreset?.rawValue
    return v
  }

  private func checkAppearanceWindows() throws {
    let captures = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("captures")
    try FileManager.default.createDirectory(at: captures, withIntermediateDirectories: true)
    for (name, chinese, dark, shouldSave, conflict) in [
      ("appearance-en", false, false, false, false),
      ("appearance-zh-dark", true, true, true, false),
      ("appearance-conflict", false, false, true, true)
    ] {
      var previewCalls = 0
      var saveCalls = 0
      var failure: Error?
      let editor = AppearanceSettings(draft: .init(), authored: .init(transparency: 30), presets: presets,
        profiles: .init(), chinese: chinese, preview: { _ in previewCalls += 1 }, save: { _, _ in
          saveCalls += 1
          if conflict { throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged }
        })
      let timer = Timer(timeInterval: 0.2, repeats: false) { _ in
        MainActor.assumeIsolated {
          do {
            guard let window = NSApp.modalWindow, let root = window.contentView else { throw CocoaError(.validationMissingMandatoryProperty) }
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let controls = self.descendants(root)
            guard let slider = controls.compactMap({ $0 as? NSSlider }).first,
                  let button = controls.compactMap({ $0 as? NSButton }).first(where: {
                    $0.title == (shouldSave ? (chinese ? "保存" : "Save") : (chinese ? "取消" : "Cancel"))
                  }) else { throw CocoaError(.validationMissingMandatoryProperty) }
            slider.doubleValue = 21.5
            _ = slider.sendAction(slider.action!, to: slider.target)
            root.layoutSubtreeIfNeeded()
            guard let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { throw CocoaError(.fileWriteUnknown) }
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: captures.appendingPathComponent(name + ".png"))
            button.performClick(nil)
            if conflict {
              guard NSApp.modalWindow === window,
                    controls.compactMap({ $0 as? NSTextField }).contains(where: { $0.stringValue.contains("Settings changed elsewhere") }),
                    let cancel = controls.compactMap({ $0 as? NSButton }).first(where: { $0.title == "Cancel" })
              else { throw CocoaError(.validationMissingMandatoryProperty) }
              cancel.performClick(nil)
            }
          } catch {
            failure = error
            NSApp.stopModal(withCode: .cancel)
          }
        }
      }
      RunLoop.main.add(timer, forMode: .modalPanel)
      let saved = editor.edit()
      if let failure { throw failure }
      guard previewCalls > 0, saveCalls == (shouldSave ? 1 : 0), saved == (shouldSave && !conflict) else {
        throw CocoaError(.validationMissingMandatoryProperty)
      }
    }
    // Also smoke-test the standalone non-modal Appearance Tool Window path
    do {
      var toolPreviews = 0
      var toolSaves = 0
      var toolClosed = false
      let tool = AppearanceSettings(draft: .init(), authored: .init(transparency: 30), presets: presets,
                                    profiles: .init(), chinese: true,
                                    preview: { _ in toolPreviews += 1 },
                                    save: { _, _ in toolSaves += 1 })
      let w = tool.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: false,
                                        onClose: { _ in toolClosed = true }))
      guard NSApp.modalWindow == nil, tool.isOpen, !tool.isLiveConnected, let root = w.contentView else {
        throw CocoaError(.validationMissingMandatoryProperty)
      }
      let controls = self.descendants(root)
      guard let slider = controls.compactMap({ $0 as? NSSlider }).first,
            let saveBtn = controls.compactMap({ $0 as? NSButton }).first(where: { $0.accessibilityIdentifier() == "appearance-tool.save" }) else {
        throw CocoaError(.validationMissingMandatoryProperty)
      }
      slider.doubleValue = 44
      _ = slider.sendAction(slider.action!, to: slider.target)
      saveBtn.performClick(nil)
      guard toolPreviews > 0, toolSaves == 1, tool.isOpen, !tool.hasUnsavedChanges else {
        throw CocoaError(.validationMissingMandatoryProperty)
      }
      tool.closeImmediately(revertPreview: false)
      guard !tool.isOpen, toolClosed else { throw CocoaError(.validationMissingMandatoryProperty) }
    }
  }

  private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

  private func previewBannerExplanation() -> String {
    let zh = settingsState.chinese
    switch sourceMode {
    case .localLibraryCopy(let count, let overrides):
      if zh {
        let ovText = overrides > 0 ? "（含 \(overrides) 套已存外观参数）" : ""
        return "独立预览 · 本地库安全副本（共 \(count) 套主题\(ovText)）：所有操作仅改动隔离副本，原目录与 Codex 均未修改；上班保护已统一采用中性封面。"
      }
      let ovText = overrides > 0 ? " (\(overrides) with saved appearance overrides)" : ""
      return "Isolated preview · safe copy of \(count) local themes\(ovText): edits stay in temp copy only; original data & Codex are untouched. Neutral workplace-safe covers active."
    case .localLegacyOnly(_, let name):
      return zh
        ? "独立预览 · 旧版目录只读快照：检测到旧版 theme/ 中存在「\(name)」，仅模拟展示，未修改原目录与 Codex。"
        : "Isolated preview · read-only legacy snapshot: detected “\(name)” in legacy theme/. Original files & Codex are untouched."
    case .fallbackSamples:
      return zh
        ? "独立预览：使用非人物安全示例与模拟状态，不连接 Codex、不修改本机设置。"
        : "Isolated preview: workplace-safe samples and simulated status. Codex and your settings are untouched."
    }
  }

  private func refresh(_ message: String = "", selectID: String? = nil) {
    settingsState.themes = themes.map { ClientSettingsWindowController.ThemeChoice(id: $0.id, name: $0.name) }
    settings?.update(settingsState)
    let notice: String?
    if snapshot.operation == "failed" && message.isEmpty {
      notice = nil
    } else {
      let explanation = previewBannerExplanation()
      notice = message.isEmpty ? explanation : explanation + "\n" + message
    }
    library.update(themes: themes, snapshot: snapshot, busy: simulatedBusy, chinese: settingsState.chinese,
                   notice: notice, selectID: selectID)
  }

  private func perform(_ action: ThemeLibraryWindowController.Action) {
    switch action {
    case .apply(let id):
      snapshot.themeID = id
      snapshot.themeName = themes.first { $0.id == id }?.name ?? id
      snapshot.session = "active"
      snapshot.operation = ""
      snapshot.operationMessage = ""
      snapshot.injectorAlive = true
      snapshot.cdpOK = true
      snapshot.codexRunning = true
      snapshot.appliedThemeID = id
      snapshot.appliedThemeName = snapshot.themeName
      simulatedConnecting = false
      refresh(settingsState.chinese ? "已模拟应用主题（仅改动预览内存态，未连接真实 Codex）。" : "Simulated applied state (in-memory only; Codex untouched).")
    case .pause:
      snapshot.session = "paused"
      refresh()
    case .appearance:
      if let existing = appearanceTool, existing.isOpen {
        existing.toolWindow?.makeKeyAndOrderFront(nil)
        return
      }
      let themeName = themes.first { $0.id == snapshot.themeID }?.name ?? snapshot.themeName
      let editor = AppearanceSettings(
        draft: draft,
        authored: .init(transparency: 30),
        presets: presets,
        profiles: profiles,
        chinese: settingsState.chinese,
        preview: { [weak self] in self?.draft = $0 },
        save: { [weak self] entry, profiles in
          self?.draft = entry
          self?.profiles = profiles
          self?.refresh(self?.settingsState.chinese == true
            ? "独立外观工具窗已保存至预览内存状态（未修改本机文件）。"
            : "Saved in isolated preview memory (local files untouched).")
        }
      )
      appearanceTool = editor
      let toolWindow = editor.showToolWindow(.init(
        themeName: themeName,
        isLiveConnected: false,
        onReload: { [weak self] in
          guard let self else { throw CocoaError(.userCancelled) }
          return .init(draft: self.draft, profiles: self.profiles, connectionStatus: .offline)
        },
        onClose: { [weak self] _ in
          self?.appearanceTool = nil
        }
      ))
      if let mainFrame = library.window?.frame, let screen = library.window?.screen?.visibleFrame {
        let proposedX = min(screen.maxX - toolWindow.frame.width - 12, mainFrame.maxX + 14)
        let origin = NSPoint(x: max(screen.minX + 12, proposedX),
                             y: max(screen.minY + 12, mainFrame.maxY - toolWindow.frame.height))
        toolWindow.setFrameOrigin(origin)
      }
      refresh(settingsState.chinese
        ? "已打开独立非模态外观工具窗（预览模式：离线内存态，未连接 Codex）。"
        : "Opened standalone non-modal Appearance Tool Window (isolated offline preview).")
    case .editInCodex:
      refresh(settingsState.chinese
        ? "实机客户端中此处会启动 Codex 窗口内点选调试会话（预览环境未连接 Codex）。"
        : "In the full client, this launches live in-window picking inside Codex (disabled in isolated preview).")
    case .settings: showSettings()
    case .delete(let id):
      let alert = NSAlert()
      alert.messageText = settingsState.chinese ? "从预览副本中移除此主题？" : "Remove this theme from the preview copy?"
      alert.informativeText = settingsState.chinese
        ? "仅改动本次隔离临时副本，不会影响本机真实主题库。"
        : "Only this isolated preview copy changes. Your real local themes are untouched."
      alert.addButton(withTitle: settingsState.chinese ? "取消" : "Cancel")
      alert.addButton(withTitle: settingsState.chinese ? "移除副本" : "Remove copy")
      alert.buttons[1].hasDestructiveAction = true
      alert.beginSheetModal(for: library.window!) { [weak self] response in
        guard let self, response == .alertSecondButtonReturn else { return }
        self.themes.removeAll { $0.id == id }
        self.refresh()
      }
    case .rename(let id, let newName):
      if let idx = themes.firstIndex(where: { $0.id == id }) {
        let old = themes[idx]
        themes[idx] = SavedThemeOption(id: old.id, name: newName, author: old.author,
                                       version: old.version, sourceURL: old.sourceURL, tagline: old.tagline)
        if snapshot.themeID == id { snapshot.themeName = newName }
        if snapshot.appliedThemeID == id { snapshot.appliedThemeName = newName }
        refresh(settingsState.chinese ? "预览副本已重命名为「\(newName)」（原目录未改动）。" : "Renamed preview copy to “\(newName)” (original untouched).", selectID: id)
      }
    case .exportZIP(let id), .exportAndSubmitToStudio(let id):
      let panel = NSSavePanel()
      panel.nameFieldStringValue = "\(id).zip"
      panel.allowedContentTypes = [.zip]
      panel.beginSheetModal(for: library.window!) { [weak self] result in
        guard let self, result == .OK, let dest = panel.url else { return }
        do {
          try SavedThemeOperations.exportZIP(id: id, themesRoot: self.temporary, destination: dest)
          self.refresh(self.settingsState.chinese
            ? "已从预览副本导出合规主题包：\(dest.lastPathComponent)"
            : "Exported compliant preview ZIP: \(dest.lastPathComponent)")
        } catch {
          self.refresh("Export failed in preview: \(error)")
        }
      }
    case .importZIP, .chooseBackground:
      let panel = NSOpenPanel()
      panel.canChooseDirectories = false
      panel.allowsMultipleSelection = false
      panel.message = settingsState.chinese
        ? "仅预览文件选择流程，不会写入真实主题库或应用到 Codex。"
        : "Preview only. The selected file will not be imported or applied."
      panel.beginSheetModal(for: library.window!) { [weak self] result in
        guard result == .OK else { return }
        self?.refresh(self?.settingsState.chinese == true
          ? "文件选择器预览完成（未导入或修改本机数据）。"
          : "File picker preview completed. No files were imported.")
      }
    case .importZIPFile(let url), .importImageFile(let url):
      refresh(settingsState.chinese
        ? "已接收拖放文件：\(url.lastPathComponent)（预览模式下不会改动本机库，也不会自动应用）。"
        : "Received dropped file: \(url.lastPathComponent) (preview only — no disk write, never auto-applies).")
    case .revealInFinder(let id):
      NSWorkspace.shared.activateFileViewerSelecting([temporary.appendingPathComponent(id)])
    case .openThemesFolder:
      NSWorkspace.shared.open(temporary)
    case .recoverCurrentTheme:
      guard !snapshot.themeID.isEmpty else { return }
      let targetID = snapshot.themeID
      let targetName = snapshot.themeName.isEmpty ? targetID : snapshot.themeName
      if simulatedRecoveryFailure {
        snapshot.operation = "failed"
        snapshot.operationMessage = settingsState.chinese
          ? "模拟恢复失败：未能校验旧版 theme/ 文件。原配置与主题库均未改动。"
          : "Simulated recovery failure: could not validate legacy theme/ files. Existing configuration is untouched."
        refresh()
        return
      }
      do {
        let destDir = temporary.appendingPathComponent(targetID, isDirectory: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        try NeutralCoverRenderer.writeNeutralCover(
          to: destDir.appendingPathComponent("neutral-cover.png"),
          seed: targetID
        )
        let recoveredConfig: [String: Any] = [
          "schemaVersion": 1,
          "id": targetID,
          "name": targetName,
          "image": "neutral-cover.png"
        ]
        let bytes = try JSONSerialization.data(withJSONObject: recoveredConfig, options: [.prettyPrinted, .sortedKeys])
        try bytes.write(to: destDir.appendingPathComponent("theme.json"), options: .atomic)
        if !themes.contains(where: { $0.id.lowercased() == targetID.lowercased() }) {
          themes.append(SavedThemeOption(id: targetID, name: targetName))
          themes.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        snapshot.operation = ""
        snapshot.operationMessage = ""
        refresh(settingsState.chinese
          ? "已模拟将「\(targetName)」保存到预览主题库副本（未重新应用，原目录未改动）。"
          : "Simulated saving “\(targetName)” into the preview library copy (not reapplied; original files untouched).",
          selectID: targetID)
      } catch {
        refresh("Simulated recovery failed in preview temp copy: \(error)")
      }
    case .openGallery, .openGalleryPopular, .openGalleryRecent, .openStudio, .openThemeSource, .openCodex:
      refresh(settingsState.chinese
        ? "外部跳转与 Codex 启动在独立预览中已禁用。"
        : "External links and Codex launch are disabled in this isolated preview.")
    }
  }

  @objc private func showSettings() {
    if settings == nil {
      settings = ClientSettingsWindowController { [weak self] action in
        guard let self else { return }
        switch action {
        case .language(let value):
          self.settingsState.language = value
          self.settingsState.chinese = value == "chinese"
          self.makeMenu()
        case .loginAtStartup: self.settingsState.loginEnabled.toggle()
        case .toggleAutoSwitchAppearance: self.settingsState.autoSwitchAppearance.toggle()
        case .setLightTheme(let id): self.settingsState.lightThemeID = id
        case .setDarkTheme(let id): self.settingsState.darkThemeID = id
        default:
          let alert = NSAlert()
          alert.messageText = self.settingsState.chinese ? "仅独立预览" : "Preview only"
          alert.informativeText = self.settingsState.chinese
            ? "该操作在正式客户端中生效；独立预览不会更新、安装、卸载或改动你的系统。"
            : "This action is connected to the existing client in the product. This preview does not update, install, uninstall or change your system."
          alert.beginSheetModal(for: self.settings!.window!)
        }
        self.settings?.update(self.settingsState)
        self.refresh()
      }
    }
    settingsState.themes = themes.map { ClientSettingsWindowController.ThemeChoice(id: $0.id, name: $0.name) }
    settings?.update(settingsState)
    settings?.showWindow(nil)
    settings?.window?.makeKeyAndOrderFront(nil)
  }

  @objc private func menuImportZIP() { perform(.importZIP) }
  @objc private func menuImportImage() { perform(.chooseBackground) }
  @objc private func menuSaveAppearance() { library.saveAppearanceFromMenu() }
  @objc private func menuExportSelected() { library.exportSelectedFromMenu() }
  @objc private func menuOpenFolder() { perform(.openThemesFolder) }
  @objc private func menuApplySelected() { library.applySelectedFromMenu() }
  @objc private func menuAppearance() { library.openAppearanceForSelectedOrConfigured() }
  @objc private func menuEditInCodex() { library.openEditInCodexFromMenu() }
  @objc private func menuRenameSelected() { library.renameSelectedFromMenu() }
  @objc private func menuRevealSelected() { library.revealSelectedFromMenu() }
  @objc private func menuDeleteSelected() { library.deleteSelectedFromMenu() }
  @objc private func menuShowThemes() { library.showMyThemesSection() }
  @objc private func menuOpenGallery() { perform(.openGallery) }
  @objc private func menuOpenStudio() { perform(.openStudio) }
  @objc private func menuSearch() { library.focusSearch() }
  @objc private func menuQuickLook() { library.openQuickLookForSelected() }

  // MARK: - Isolated Preview Simulation Helpers (in-memory only)

  @objc private func simAppliedLive() {
    simulatedBusy = false; simulatedConnecting = false; simulatedFault = .none
    if themes.isEmpty { themes = initialThemes }
    let target = themes.first { $0.id == snapshot.themeID } ?? themes.first
    let id = target?.id ?? "preset-gothic-void-crusade"
    let name = target?.name ?? "Gothic Void Crusade"
    snapshot = StatusSnapshot(session: "active", injectorAlive: true, cdpOK: true, codexRunning: true,
                              themeID: id, themeName: name, appliedThemeID: id, appliedThemeName: name)
    refresh()
  }

  @objc private func simPaused() {
    simulatedBusy = false; simulatedConnecting = false; simulatedFault = .none
    if themes.isEmpty { themes = initialThemes }
    snapshot.session = "paused"; snapshot.operation = ""; snapshot.operationMessage = ""
    snapshot.appliedThemeID = ""; snapshot.appliedThemeName = ""
    refresh()
  }

  @objc private func simConnecting() {
    simulatedBusy = false; simulatedConnecting = true; simulatedFault = .none
    snapshot.session = "active"; snapshot.operation = ""; snapshot.cdpOK = false
    refresh(settingsState.chinese ? "已模拟「连接中…」状态（内存态）。" : "Simulating Connecting… state (in-memory).")
  }

  @objc private func simDisconnected() {
    simulatedBusy = false; simulatedConnecting = false; simulatedFault = .none
    snapshot = StatusSnapshot(session: "off", themeID: snapshot.themeID, themeName: snapshot.themeName)
    refresh()
  }

  @objc private func simApplyFailed() {
    simulatedBusy = false; simulatedConnecting = false
    snapshot.operation = "failed"
    snapshot.operationMessage = settingsState.chinese
      ? "无法连接到 Codex。请打开 Codex 后重试应用主题。"
      : "Could not connect to Codex. Open Codex and try applying again."
    refresh()
  }

  @objc private func simToggleBusy() {
    simulatedBusy.toggle()
    refresh()
  }

  @objc private func simFaultNone() { simulatedFault = .none; refresh() }
  @objc private func simFaultPreview() {
    simulatedConnecting = false; simulatedFault = .previewFailed
    refresh(settingsState.chinese ? "已开启模拟：实时预览失败。" : "Simulation active: live preview failure.")
  }
  @objc private func simFaultSave() {
    simulatedFault = .saveFailed
    refresh(settingsState.chinese ? "已开启模拟：外观保存失败（草稿保留）。" : "Simulation active: save failure (draft preserved).")
  }
  @objc private func simFaultConflict() {
    simulatedFault = .saveConflict
    refresh(settingsState.chinese ? "已开启模拟：外部修改冲突（草稿保留）。" : "Simulation active: external save conflict (draft preserved).")
  }

  @objc private func simLegacyOnly() {
    simulatedBusy = false; simulatedConnecting = false; simulatedFault = .none
    themes = []
    snapshot = StatusSnapshot(session: "paused", themeID: "legacy-active-theme", themeName: "旧版当前主题示例")
    refresh()
  }

  @objc private func simUnlistedConfiguredInNonEmpty() {
    simulatedBusy = false; simulatedConnecting = false; simulatedFault = .none
    if themes.isEmpty { themes = initialThemes }
    snapshot = StatusSnapshot(session: "paused", themeID: "legacy-unlisted-theme", themeName: "未收录旧版主题")
    refresh()
  }

  @objc private func simToggleRecoveryFailure() {
    simulatedRecoveryFailure.toggle()
    refresh(settingsState.chinese
      ? (simulatedRecoveryFailure ? "已开启模拟：保存当前主题到主题库将失败（不改动原配置）。" : "已恢复模拟：保存当前主题到主题库将成功写入临时副本。")
      : (simulatedRecoveryFailure ? "Simulation: Save Current Theme to Library will fail safely." : "Simulation: Save Current Theme to Library will succeed in temp copy."))
  }

  @objc private func simToggleEmpty() {
    if themes.isEmpty {
      themes = initialThemes
      if let first = themes.first {
        snapshot.themeID = first.id
        snapshot.themeName = first.name
      }
    } else {
      themes = []
      snapshot = StatusSnapshot()
    }
    refresh()
  }

  @objc private func simToggleDark() {
    let isDark = library.window?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let next = NSAppearance(named: isDark ? .aqua : .darkAqua)
    library.window?.appearance = next
    settings?.window?.appearance = next
  }

  @objc private func simToggleLanguage() {
    settingsState.chinese.toggle()
    settingsState.language = settingsState.chinese ? "chinese" : "english"
    makeMenu()
    refresh()
  }

  private func makeMenu() {
    let zh = settingsState.chinese
    let main = NSMenu()

    let appItem = NSMenuItem()
    let app = NSMenu(title: "Dream Skin Preview")
    app.addItem(NSMenuItem(title: zh ? "关于 Dream Skin 预览" : "About Dream Skin Preview",
                           action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
    app.addItem(.separator())
    let settingsItem = NSMenuItem(title: zh ? "设置与维护…" : "Settings…", action: #selector(showSettings), keyEquivalent: ",")
    settingsItem.target = self
    app.addItem(settingsItem)
    app.addItem(.separator())
    app.addItem(NSMenuItem(title: zh ? "隐藏预览" : "Hide Preview", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
    app.addItem(.separator())
    app.addItem(NSMenuItem(title: zh ? "退出预览" : "Quit Preview", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    appItem.submenu = app
    main.addItem(appItem)

    let fileItem = NSMenuItem()
    let file = NSMenu(title: zh ? "文件" : "File")
    let importZip = NSMenuItem(title: zh ? "导入主题包 (.zip)…" : "Import Theme ZIP…", action: #selector(menuImportZIP), keyEquivalent: "o")
    importZip.target = self
    file.addItem(importZip)
    let importImg = NSMenuItem(title: zh ? "从图片新建主题…" : "New Theme from Image…", action: #selector(menuImportImage), keyEquivalent: "n")
    importImg.keyEquivalentModifierMask = [.command, .shift]
    importImg.target = self
    file.addItem(importImg)
    file.addItem(.separator())
    let saveApp = NSMenuItem(title: zh ? "保存外观修改" : "Save Appearance", action: #selector(menuSaveAppearance), keyEquivalent: "s")
    saveApp.target = self
    file.addItem(saveApp)
    file.addItem(.separator())
    let exportZip = NSMenuItem(title: zh ? "导出所选主题 (.zip)…" : "Export Selected Theme…", action: #selector(menuExportSelected), keyEquivalent: "e")
    exportZip.keyEquivalentModifierMask = [.command, .shift]
    exportZip.target = self
    file.addItem(exportZip)
    let openFolder = NSMenuItem(title: zh ? "打开预览临时文件夹" : "Open Preview Temp Folder", action: #selector(menuOpenFolder), keyEquivalent: "")
    openFolder.target = self
    file.addItem(openFolder)
    file.addItem(.separator())
    file.addItem(NSMenuItem(title: zh ? "关闭窗口" : "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
    fileItem.submenu = file
    main.addItem(fileItem)

    let editItem = NSMenuItem()
    let edit = NSMenu(title: zh ? "编辑" : "Edit")
    for (en, cn, sel, key) in [
      ("Undo", "撤销", "undo:", "z"), ("Cut", "剪切", "cut:", "x"),
      ("Copy", "复制", "copy:", "c"), ("Paste", "粘贴", "paste:", "v"),
      ("Select All", "全选", "selectAll:", "a")
    ] {
      edit.addItem(NSMenuItem(title: zh ? cn : en, action: Selector(sel), keyEquivalent: key))
    }
    editItem.submenu = edit
    main.addItem(editItem)

    let themeItem = NSMenuItem()
    let themeMenu = NSMenu(title: zh ? "主题" : "Theme")
    let applyItem = NSMenuItem(title: zh ? "应用所选主题" : "Apply Selected Theme", action: #selector(menuApplySelected), keyEquivalent: "\r")
    applyItem.target = self
    themeMenu.addItem(applyItem)
    let appItemMenu = NSMenuItem(title: zh ? "自定义外观" : "Customize Appearance", action: #selector(menuAppearance), keyEquivalent: "e")
    appItemMenu.target = self
    themeMenu.addItem(appItemMenu)
    let codexEdit = NSMenuItem(title: zh ? "在 Codex 中点选调试…" : "Edit in Codex…", action: #selector(menuEditInCodex), keyEquivalent: "")
    codexEdit.target = self
    themeMenu.addItem(codexEdit)
    let ql = NSMenuItem(title: zh ? "放大预览壁纸" : "Quick Look Wallpaper", action: #selector(menuQuickLook), keyEquivalent: "")
    ql.target = self
    themeMenu.addItem(ql)
    themeMenu.addItem(.separator())
    let renameItem = NSMenuItem(title: zh ? "重命名主题…" : "Rename Theme…", action: #selector(menuRenameSelected), keyEquivalent: "")
    renameItem.target = self
    themeMenu.addItem(renameItem)
    let revealItem = NSMenuItem(title: zh ? "在访达中显示" : "Show in Finder", action: #selector(menuRevealSelected), keyEquivalent: "r")
    revealItem.keyEquivalentModifierMask = [.command, .shift]
    revealItem.target = self
    themeMenu.addItem(revealItem)
    themeMenu.addItem(.separator())
    let delItem = NSMenuItem(title: zh ? "移到废纸篓…" : "Move to Trash…", action: #selector(menuDeleteSelected), keyEquivalent: "\u{08}")
    delItem.target = self
    themeMenu.addItem(delItem)
    themeItem.submenu = themeMenu
    main.addItem(themeItem)

    let viewItem = NSMenuItem()
    let view = NSMenu(title: zh ? "显示" : "View")
    let myThemes = NSMenuItem(title: zh ? "我的主题" : "My Themes", action: #selector(menuShowThemes), keyEquivalent: "1")
    myThemes.target = self
    view.addItem(myThemes)
    view.addItem(.separator())
    let gallery = NSMenuItem(title: zh ? "主题广场 ↗" : "Theme Gallery ↗", action: #selector(menuOpenGallery), keyEquivalent: "")
    gallery.target = self
    view.addItem(gallery)
    let studio = NSMenuItem(title: zh ? "在线 Studio ↗" : "Online Studio ↗", action: #selector(menuOpenStudio), keyEquivalent: "")
    studio.target = self
    view.addItem(studio)
    view.addItem(.separator())
    let find = NSMenuItem(title: zh ? "搜索主题…" : "Search Themes…", action: #selector(menuSearch), keyEquivalent: "f")
    find.target = self
    view.addItem(find)
    viewItem.submenu = view
    main.addItem(viewItem)

    let simItem = NSMenuItem()
    let sim = NSMenu(title: zh ? "预览模拟" : "Simulation")
    func addSim(_ en: String, _ cn: String, _ sel: Selector) {
      let item = NSMenuItem(title: zh ? cn : en, action: sel, keyEquivalent: "")
      item.target = self
      sim.addItem(item)
    }
    addSim("Applied & Live Preview", "已应用 · 实时预览", #selector(simAppliedLive))
    addSim("Theme Paused (Offline Edit)", "主题已暂停（离线编辑）", #selector(simPaused))
    addSim("Connecting to Codex…", "正在连接 Codex…", #selector(simConnecting))
    addSim("Codex Disconnected", "尚未连接 Codex", #selector(simDisconnected))
    addSim("Apply Failed (Inline Error)", "应用失败（内联报错）", #selector(simApplyFailed))
    addSim("Toggle Busy State", "切换繁忙状态", #selector(simToggleBusy))
    sim.addItem(.separator())
    addSim("Normal Preview & Save", "正常预览与保存", #selector(simFaultNone))
    addSim("Simulate Preview Failure", "模拟实时预览失败", #selector(simFaultPreview))
    addSim("Simulate Save Failure", "模拟保存失败（保留草稿）", #selector(simFaultSave))
    addSim("Simulate External Conflict", "模拟外部修改冲突（保留草稿）", #selector(simFaultConflict))
    sim.addItem(.separator())
    addSim("Legacy-Only (theme/ only)", "旧版仅 theme/ 待恢复态", #selector(simLegacyOnly))
    addSim("Non-Empty + Unlisted Current Theme", "非空库缺当前条目态", #selector(simUnlistedConfiguredInNonEmpty))
    addSim("Toggle Recovery Failure", "切换保存当前主题失败模拟", #selector(simToggleRecoveryFailure))
    addSim("Toggle Empty Library", "切换空主题库", #selector(simToggleEmpty))
    addSim("Toggle Light / Dark", "切换浅色 / 深色", #selector(simToggleDark))
    addSim("Switch English / 中文", "切换 English / 中文", #selector(simToggleLanguage))
    simItem.submenu = sim
    main.addItem(simItem)

    let windowItem = NSMenuItem()
    let window = NSMenu(title: zh ? "窗口" : "Window")
    window.addItem(NSMenuItem(title: zh ? "最小化" : "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
    windowItem.submenu = window
    main.addItem(windowItem)

    NSApp.mainMenu = main
    NSApp.windowsMenu = window
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let library, library.hasUnsavedAppearanceDraft else { return .terminateNow }
    library.confirmApplicationTermination { shouldTerminate in
      sender.reply(toApplicationShouldTerminate: shouldTerminate)
    }
    return .terminateLater
  }

  func applicationWillTerminate(_ notification: Notification) {
    if let observer = windowCloseObserver { NotificationCenter.default.removeObserver(observer) }
    try? FileManager.default.removeItem(at: temporary)
  }
}

@main
@MainActor
enum NativeLibraryPreviewMain {
  static func main() {
    let app = NSApplication.shared
    let delegate = NativeLibraryPreview()
    app.setActivationPolicy(.regular)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
}
