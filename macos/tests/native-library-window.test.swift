import AppKit
import DreamSkinCore

@MainActor
private final class MockAppearanceHost: ThemeAppearanceHost {
  var store: [String: ThemeAppearanceWorkspaceData] = [:]
  var connectionOverride: ThemeAppearanceConnectionState? = .verifiedLive
  var forceLiveTarget = false
  var deferredPreview: ((Result<Void, Error>) -> Void)?
  var deferPreview = false
  var previewError: Error?
  var saveError: Error?
  var previewCalls = 0
  var previewSafeCSSCalls: [String] = []
  var safeCSSPreviewError: Error?
  var pickModeCalls: [Bool] = []
  var highlightPartCalls: [String] = []
  var pickedPartHandler: ((String?) -> Void)?
  var savedSafeCSS: String?
  var saveCalls = 0
  var copyCalls = 0
  var beginEditingCalls: [String] = []
  var endEditingCalls = 0

  func beginAppearanceEditing(for themeID: String) throws {
    beginEditingCalls.append(themeID)
  }

  func endAppearanceEditing() throws {
    endEditingCalls += 1
  }

  func loadAppearance(for themeID: String) -> ThemeAppearanceWorkspaceData {
    var presetValues: [String: ThemeAppearanceValues] = [:]
    var nightGlaze = ThemeAppearanceValues()
    nightGlaze.presetKey = "night-glaze"
    nightGlaze.overlayOpacity = 42
    presetValues["night-glaze"] = nightGlaze
    var readability = ThemeAppearanceValues()
    readability.presetKey = "readability-first"
    readability.overlayOpacity = 58
    presetValues["readability-first"] = readability

    if var existing = store[themeID] {
      existing.presets = presetValues
      existing.connectionState = connectionOverride
      existing.isLiveTarget = forceLiveTarget || connectionOverride == .verifiedLive
      existing.canEditInCodex = forceLiveTarget || connectionOverride == .verifiedLive
      return existing
    }
    let fresh = ThemeAppearanceWorkspaceData(
      themeID: themeID,
      current: ThemeAppearanceValues(),
      authoredTransparency: 30,
      selectedProfile: nil,
      profiles: [:],
      presets: presetValues,
      isLiveTarget: forceLiveTarget || connectionOverride == .verifiedLive,
      canEditInCodex: forceLiveTarget || connectionOverride == .verifiedLive,
      connectionState: connectionOverride
    )
    store[themeID] = fresh
    return fresh
  }

  func previewAppearance(for themeID: String, values: ThemeAppearanceValues) throws {
    previewCalls += 1
    if let previewError { throw previewError }
  }

  func previewAppearanceAsync(for themeID: String, values: ThemeAppearanceValues,
                              completion: @escaping (Result<Void, Error>) -> Void) {
    if deferPreview { previewCalls += 1; deferredPreview = completion; return }
    do { try previewAppearance(for: themeID, values: values); completion(.success(())) }
    catch { completion(.failure(error)) }
  }

  func previewSafeCSSAsync(for themeID: String, css: String,
                           completion: @escaping (Result<Void, Error>) -> Void) {
    previewSafeCSSCalls.append(css)
    if let safeCSSPreviewError { completion(.failure(safeCSSPreviewError)); return }
    completion(.success(()))
  }

  func setPickPartModeAsync(for themeID: String, active: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    pickModeCalls.append(active)
    completion(.success(()))
  }

  func highlightPartAsync(for themeID: String, part: SafeCSSPart?) {
    if let part { highlightPartCalls.append(part.rawValue) }
  }

  func setPickedPartHandler(_ handler: ((String?) -> Void)?) {
    pickedPartHandler = handler
  }

  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues],
                      safeCSS: String?) throws {
    savedSafeCSS = safeCSS
    try saveAppearance(for: themeID, values: values, selectedProfile: selectedProfile, profiles: profiles)
    if let safeCSS, var data = store[themeID] {
      data.safeCSS = safeCSS
      store[themeID] = data
    }
  }

  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues]) throws {
    saveCalls += 1
    if let saveError { throw saveError }
    var data = loadAppearance(for: themeID)
    data.current = values
    data.selectedProfile = selectedProfile
    data.profiles = profiles
    store[themeID] = data
  }

  func copyAppearance(from sourceThemeID: String, values: ThemeAppearanceValues, to targetThemeID: String) throws {
    copyCalls += 1
    var target = loadAppearance(for: targetThemeID)
    target.current = values
    target.selectedProfile = nil
    store[targetThemeID] = target
  }
}

@MainActor
private final class PersistentWorkspaceHost: ThemeAppearanceHost {
  let url: URL
  var session: NativeAppearanceWorkspaceSession?
  init(url: URL) { self.url = url }
  func beginAppearanceEditing(for themeID: String) throws {
    let next = try NativeAppearanceWorkspaceSession(url: url, themeID: themeID, presets: [:])
    session?.end()
    session = next
  }
  func endAppearanceEditing() throws { session?.end(); session = nil }
  func loadAppearance(for themeID: String) -> ThemeAppearanceWorkspaceData {
    var values = ThemeAppearanceValues()
    values.overlayOpacity = session?.initialDraft.appearanceOverrides?.overlayOpacity
    values.imageFocusX = session?.initialDraft.appearanceOverrides?.imageFocusX
    values.imageFocusY = session?.initialDraft.appearanceOverrides?.imageFocusY
    values.imageZoom = session?.initialDraft.appearanceOverrides?.imageZoom
    return .init(themeID: themeID, current: values, authoredTransparency: 30,
      selectedProfile: nil, profiles: [:], presets: [:], isLiveTarget: false, canEditInCodex: false)
  }
  func previewAppearance(for themeID: String, values: ThemeAppearanceValues) throws {
    try session?.preview(entry(values))
  }
  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues]) throws {
    guard let session else { throw CocoaError(.userCancelled) }
    try session.save(entry(values), profiles: .init())
  }
  func copyAppearance(from: String, values: ThemeAppearanceValues, to: String) throws {}
  private func entry(_ values: ThemeAppearanceValues) -> ThemeTransparencyPreferences.Entry {
    var entry = ThemeTransparencyPreferences.Entry()
    var overrides = ThemeTransparencyPreferences.AppearanceOverrides()
    overrides.overlayOpacity = values.overlayOpacity
    overrides.imageFocusX = values.imageFocusX
    overrides.imageFocusY = values.imageFocusY
    overrides.imageZoom = values.imageZoom
    entry.appearanceOverrides = overrides
    return entry
  }
}

@main
@MainActor
enum NativeLibraryChecks {
  static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try condition() == false {
      throw NSError(domain: "NativeLibraryChecks", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: message])
    }
  }

  static func descendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(descendants)
  }

  static func control<View: NSView>(_ name: String, in root: NSView, as type: View.Type) throws -> View {
    guard let view = descendants(root).first(where: { $0.identifier?.rawValue == "theme-library.\(name)" }) as? View else {
      throw NSError(domain: "NativeLibraryChecks", code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Missing control: \(name)"])
    }
    return view
  }

  static func capture(_ view: NSView, at url: URL) throws {
    view.layoutSubtreeIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
      throw CocoaError(.fileWriteUnknown)
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let composite = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: bitmap.pixelsWide,
      pixelsHigh: bitmap.pixelsHigh, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let context = NSGraphicsContext(bitmapImageRep: composite) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let rectangle = NSRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
    context.cgContext.setFillColor(NSColor.windowBackgroundColor.usingColorSpace(.deviceRGB)!.cgColor)
    context.cgContext.fill(rectangle)
    if let content = bitmap.cgImage { context.cgContext.draw(content, in: rectangle) }
    NSGraphicsContext.restoreGraphicsState()
    guard let data = composite.representation(using: .png, properties: [:]) else {
      throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: url)
  }

  static func settle(_ view: NSView) {
    view.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    view.layoutSubtreeIfNeeded()
  }

  static func select(_ index: Int, collection: NSCollectionView, controller: ThemeLibraryWindowController) {
    let paths: Set<IndexPath> = [IndexPath(item: index, section: 0)]
    collection.selectItems(at: paths, scrollPosition: .nearestVerticalEdge)
    controller.collectionView(collection, didSelectItemsAt: paths)
  }

  static func assertDockButtonsNonOverlapping(in root: NSView, contextLabel: String) throws {
    let stripNames = ["quick-look-action", "rename", "export", "reveal", "delete"]
    let allNames = stripNames + ["appearance", "apply", "import", "import-image"]
    var stripRects: [(String, NSRect)] = []
    for name in allNames {
      let button = try control(name, in: root, as: NSButton.self)
      try require(!button.isHidden, "\(contextLabel): \(name) must be visible")
      let rect = button.convert(button.bounds, to: root)
      try require(root.bounds.insetBy(dx: -1, dy: -1).contains(rect), "\(contextLabel): action clipped: \(name) \(rect)")
      try require(rect.width >= 44 && rect.height <= 32, "\(contextLabel): unexpected size for \(name): \(rect)")
      if stripNames.contains(name) { stripRects.append((name, rect)) }
    }
    for i in 0..<stripRects.count {
      for j in (i + 1)..<stripRects.count {
        try require(!stripRects[i].1.intersects(stripRects[j].1),
                    "\(contextLabel): strip buttons overlap: \(stripRects[i].0) vs \(stripRects[j].0)")
      }
    }
  }

  static func writeSafeAbstractCover(to url: URL, width: Int = 1600, height: Int = 1000) throws {
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
      throw CocoaError(.fileWriteUnknown)
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
      CGColor(colorSpace: cs, components: [0.22, 0.30, 0.36, 1])!,
      CGColor(colorSpace: cs, components: [0.12, 0.17, 0.23, 1])!
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
      cg.drawLinearGradient(
        grad,
        start: .zero,
        end: CGPoint(x: CGFloat(width) * 0.3, y: CGFloat(height)),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
      )
    }
    let glow = [
      CGColor(colorSpace: cs, components: [0.56, 0.74, 0.80, 0.38])!,
      CGColor(colorSpace: cs, components: [0.56, 0.74, 0.80, 0.0])!
    ] as CFArray
    if let radial = CGGradient(colorsSpace: cs, colors: glow, locations: [0, 1]) {
      let c = CGPoint(x: CGFloat(width) * 0.62, y: CGFloat(height) * 0.58)
      cg.drawRadialGradient(
        radial,
        startCenter: c, startRadius: 0,
        endCenter: c, endRadius: CGFloat(width) * 0.50,
        options: [.drawsAfterEndLocation]
      )
    }
    cg.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.08])!)
    cg.setLineWidth(1.5)
    for step in 1...3 {
      let y = CGFloat(height) * (0.24 * CGFloat(step))
      cg.move(to: CGPoint(x: 0, y: y))
      cg.addCurve(to: CGPoint(x: CGFloat(width), y: y + (step % 2 == 0 ? 24 : -20)),
                  control1: CGPoint(x: CGFloat(width) * 0.35, y: y + 30),
                  control2: CGPoint(x: CGFloat(width) * 0.68, y: y - 24))
      cg.strokePath()
    }
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
      throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: url, options: .atomic)
  }

  static func main() throws {
    let repository = URL(fileURLWithPath: CommandLine.arguments[1])
    let captures = URL(fileURLWithPath: CommandLine.arguments[2])
    let temporary = URL(fileURLWithPath: "/private/tmp/dreamskin-native-library-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temporary) }
    try FileManager.default.createDirectory(at: captures, withIntermediateDirectories: true)
    let source = repository.appendingPathComponent("macos/presets/preset-gothic-void-crusade")
    let longName = "A second saved theme with a long name that should remain readable"
    let options = [
      SavedThemeOption(id: "first", name: "Gothic Void Crusade", author: "DreamSkin",
                       version: "1.0.0", sourceURL: URL(string: "https://dreamskin.cc/gallery")),
      SavedThemeOption(id: "second", name: "Morning Mist Studio", author: "DreamSkin",
                       version: "1.0.0", sourceURL: URL(string: "https://dreamskin.cc/gallery"))
    ]
    let missingTheme = SavedThemeOption(id: "missing", name: "A theme without its wallpaper")
    for theme in options + [missingTheme] {
      let directory = temporary.appendingPathComponent(theme.id)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let imageName: String
      if theme.id == "second" {
        imageName = "neutral-cover.png"
        try writeSafeAbstractCover(to: directory.appendingPathComponent(imageName))
      } else {
        imageName = "background.jpg"
        if theme.id != "missing" {
          try FileManager.default.copyItem(at: source.appendingPathComponent("background.jpg"),
                                           to: directory.appendingPathComponent(imageName))
        }
      }
      let config: [String: String] = ["id": theme.id, "name": theme.name, "image": imageName]
      try JSONSerialization.data(withJSONObject: config).write(to: directory.appendingPathComponent("theme.json"))
    }

    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    try require(ThemeArtworkLoader(themesRoot: temporary).artwork(for: "first") != nil,
                "Direct production thumbnail read failed: \(temporary.path)")

    var actions: [ThemeLibraryWindowController.Action] = []
    let mockHost = MockAppearanceHost()
    let controller = ThemeLibraryWindowController(themesRoot: temporary) { actions.append($0) }
    controller.appearanceHost = mockHost
    guard let window = controller.window, let root = window.contentView else { throw CocoaError(.fileReadUnknown) }
    window.setFrameAutosaveName("")
    window.setContentSize(NSSize(width: 1040, height: 700))
    window.appearance = NSAppearance(named: .aqua)
    window.alphaValue = 0
    window.orderBack(nil)
    defer { window.close() }

    var snapshot = StatusSnapshot(session: "active", injectorAlive: true, cdpOK: true, codexRunning: true,
                                  themeID: "first", themeName: "Gothic Void Crusade",
                                  appliedThemeID: "first", appliedThemeName: "Gothic Void Crusade")
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    root.layoutSubtreeIfNeeded()
    let frameView = root.superview ?? root

    // 1. Sidebar structure & removed Discover brochure page
    let navThemes = try control("nav-themes", in: root, as: NSButton.self)
    let navCustomize = try control("nav-customize", in: root, as: NSButton.self)
    let navGallery = try control("nav-gallery", in: root, as: NSButton.self)
    let navStudio = try control("nav-studio", in: root, as: NSButton.self)
    let navSettings = try control("nav-settings", in: root, as: NSButton.self)
    try require(!descendants(frameView).contains { $0.identifier?.rawValue == "theme-library.nav-discover" },
                "Bloated Discover brochure navigation must be removed")
    try require(!descendants(frameView).contains { $0.identifier?.rawValue == "theme-library.discover-view" },
                "Bloated Discover brochure view must be removed")
    try require(navCustomize.accessibilityLabel()?.contains("Gothic Void Crusade") == true,
                "Contextual Customize sidebar item must bind clearly to selected theme")

    navGallery.performClick(nil)
    guard case .openGallery? = actions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    navStudio.performClick(nil)
    guard case .openStudio? = actions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    navSettings.performClick(nil)
    guard case .settings? = actions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    actions.removeAll()

    // 2. Selection vs Apply separation + locked button slots + deletion protection
    let collection = try control("gallery", in: root, as: NSCollectionView.self)
    let apply = try control("apply", in: root, as: NSButton.self)
    let importButton = try control("import", in: root, as: NSButton.self)
    let appearance = try control("appearance", in: root, as: NSButton.self)
    let deletion = try control("delete", in: root, as: NSButton.self)
    let quickLookAction = try control("quick-look-action", in: root, as: NSButton.self)
    try require(appearance.keyEquivalent != ",", "Appearance button must never hijack macOS ⌘, Settings shortcut")
    try require(appearance.isEnabled && !deletion.isEnabled, "Configured theme allows appearance but prevents deletion")
    try require(appearance.convert(appearance.bounds, to: root).maxX < apply.convert(apply.bounds, to: root).minX,
                "Customize and Apply buttons must keep stable non-swapping order when applied")

    window.makeFirstResponder(collection)
    let arrow = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: window.windowNumber, context: nil, characters: "\u{f703}", charactersIgnoringModifiers: "\u{f703}",
      isARepeat: false, keyCode: 124)!
    collection.keyDown(with: arrow)
    try require(collection.selectionIndexPaths == [IndexPath(item: 1, section: 0)], "Right arrow must browse the gallery")
    try require(actions.isEmpty, "Browsing must never apply a theme")
    try require(navCustomize.accessibilityLabel()?.contains("Morning Mist Studio") == true,
                "Sidebar Customize sub-item must update its bound theme when selection changes")
    try require(appearance.isEnabled && apply.isEnabled && deletion.isEnabled,
                "Browsing must allow per-theme appearance and permit explicit apply/delete")
    try require(appearance.convert(appearance.bounds, to: root).maxX < apply.convert(apply.bounds, to: root).minX,
                "Customize and Apply buttons must stay in the same physical slots when switching selection")

    apply.performClick(nil)
    guard case .apply("second")? = actions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    actions.removeAll()
    importButton.performClick(nil)
    guard case .importZIP? = actions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    actions.removeAll()
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false,
                      notice: "Imported to your library. Not applied.", selectID: "second")
    try require(actions.isEmpty, "Import selection must never dispatch apply")

    // A verified application transition must update selection and its contextual entry.
    var switched = snapshot
    switched.themeID = "second"
    switched.appliedThemeID = "second"
    switched.themeName = "Morning Mist Studio"
    switched.appliedThemeName = "Morning Mist Studio"
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    var pendingSwitch = switched
    pendingSwitch.operation = "applying"
    controller.update(themes: options, snapshot: pendingSwitch, busy: true, chinese: false)
    controller.update(themes: options, snapshot: switched, busy: false, chinese: false)
    try require(collection.selectionIndexPaths == [IndexPath(item: 1, section: 0)], "Applied A→pending B→verified B must select B")
    try require(navCustomize.accessibilityLabel()?.contains("Morning Mist Studio") == true, "Customize must target newly applied B")
    select(0, collection: collection, controller: controller)
    controller.update(themes: options, snapshot: switched, busy: false, chinese: false)
    try require(collection.selectionIndexPaths == [IndexPath(item: 0, section: 0)], "An unchanged status refresh must preserve browsing selection")
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false)
    try require(navCustomize.accessibilityLabel()?.contains("Gothic Void Crusade") == true, "Switch B→A must update contextual entry again")

    // 3. Busy disables mutations while preserving browsing, Quick Look, and Settings
    controller.update(themes: options, snapshot: snapshot, busy: true, chinese: false)
    try require(!apply.isEnabled && !importButton.isEnabled && !appearance.isEnabled && !deletion.isEnabled && !navCustomize.isEnabled,
                "Busy state must disable mutations")
    try require(quickLookAction.isEnabled && navSettings.isEnabled,
                "Busy state must keep Quick Look and Settings usable")
    select(0, collection: collection, controller: controller)
    try require(collection.isSelectable && actions.isEmpty, "Busy state must preserve browsing without mutations")

    // 4. Paused state must not claim applied and offers Resume
    snapshot.session = "paused"
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    let state = try control("selected-status", in: root, as: NSTextField.self)
    try require(!state.stringValue.contains("Applied"), "Paused state must not claim applied")
    let pause = try control("pause", in: frameView, as: NSButton.self)
    try require(pause.title == "Resume" && pause.isEnabled, "Paused theme must provide an enabled resume action")
    pause.performClick(nil)
    guard case .apply("first")? = actions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    actions.removeAll()

    // 5. Wide English & Chinese captures + Search empty/clear flow
    snapshot.session = "active"
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    let image = try control("wallpaper", in: root, as: NSImageView.self)
    let deadline = Date().addingTimeInterval(3)
    while image.image == nil && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    try require(image.image != nil, "Production artwork loading must produce a preview")
    settle(root)
    try require(abs(root.bounds.width - 1040) < 1, "Default window width changed unexpectedly: \(root.bounds)")
    let flow = collection.collectionViewLayout as! NSCollectionViewFlowLayout
    try require(flow.itemSize.width >= 300, "Gallery must give artwork the main stage")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-en.png"))

    let search = try control("search", in: root, as: NSSearchField.self)
    search.stringValue = "no-such-theme-xyz"
    controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
    settle(root)
    let clearSearch = descendants(root).compactMap { $0 as? NSButton }.first { $0.title == "Clear Search" }
    try require(clearSearch != nil && !clearSearch!.isHidden, "Empty search must show Clear Search recovery action")
    clearSearch!.performClick(nil)
    settle(root)
    try require(collection.numberOfItems(inSection: 0) == 2, "Clear Search must restore all saved themes")

    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: true, selectID: "first")
    settle(root)
    try capture(frameView, at: captures.appendingPathComponent("mac-library-zh.png"))
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    settle(root)

    // 6. Per-theme inline Appearance editor + honest connection states + full draft/conflict/failure guard tests
    mockHost.connectionOverride = .verifiedLive
    appearance.performClick(nil)
    settle(root)
    let workspace = try control("appearance-workspace", in: root, as: NSView.self)
    let connLabel = try control("appearance-connection", in: root, as: NSTextField.self)
    let banner = try control("appearance-banner", in: root, as: NSView.self)
    let retryBtn = try control("appearance-retry", in: root, as: NSButton.self)
    let reloadBtn = try control("appearance-reload", in: root, as: NSButton.self)
    let profilePicker = try control("appearance-profile", in: root, as: NSPopUpButton.self)
    let profileMenuBtn = try control("appearance-profile-menu", in: root, as: NSButton.self)
    try require(!workspace.isHidden && controller.isEditingAppearance, "Per-theme appearance must drill down inline")
    try require(connLabel.stringValue == "Live preview", "Verified live state must show Live preview badge")
    try require(banner.isHidden, "Healthy live state should not show failure banner")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-appearance-inline.png"))

    // Verify connecting & disconnected & previewFailed badges honestly
    mockHost.connectionOverride = .connecting
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    settle(root)
    try require(connLabel.stringValue == "Connecting…" && !banner.isHidden, "Connecting state must display Connecting… badge and banner")

    mockHost.connectionOverride = .disconnected
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    settle(root)
    try require(connLabel.stringValue == "Offline edit", "Disconnected state must show Offline edit")

    mockHost.connectionOverride = .previewFailed("Could not reach Codex")
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    settle(root)
    try require(connLabel.stringValue == "Preview failed" && !banner.isHidden, "Preview failure must surface badge and banner")

    // Restore healthy live connection and capture Dark Chinese appearance view
    mockHost.connectionOverride = .verifiedLive
    window.appearance = NSAppearance(named: .darkAqua)
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: true, selectID: "first")
    settle(root)
    try capture(frameView, at: captures.appendingPathComponent("mac-library-appearance-zh-dark.png"))
    window.appearance = NSAppearance(named: .aqua)
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    settle(root)

    // Modify a slider to create an unsaved draft
    guard let slider = descendants(workspace).compactMap({ $0 as? NSSlider }).first else {
      throw NSError(domain: "NativeLibraryChecks", code: 3, userInfo: [NSLocalizedDescriptionKey: "Missing appearance slider"])
    }
    slider.doubleValue = 44
    _ = slider.sendAction(slider.action!, to: slider.target)
    settle(root)
    try require(controller.hasUnsavedAppearanceDraft, "Adjusting slider must mark appearance draft unsaved")

    mockHost.connectionOverride = .disconnected
    controller.update(themes: options, snapshot: switched, busy: false, chinese: false)
    settle(root)
    try require(controller.hasUnsavedAppearanceDraft, "External switch must retain original editor draft")
    try require(navCustomize.accessibilityLabel()?.contains("Gothic Void Crusade") == true, "Dirty editor must stay pinned to A while B is active")
    try require(connLabel.stringValue == "Offline edit", "Old theme editor must stop claiming live preview")
    mockHost.connectionOverride = .verifiedLive
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false)
    settle(root)
    try require(controller.hasUnsavedAppearanceDraft, "Reconnection must retain draft")

    // 6a. Same-theme openAppearance must NOT reload or drop unsaved draft; non-destructive links/settings stay unblocked
    let beginCountBeforeSameOpen = mockHost.beginEditingCalls.count
    controller.openAppearanceInWindow(for: "first")
    try require(mockHost.beginEditingCalls.count == beginCountBeforeSameOpen && controller.hasUnsavedAppearanceDraft,
                "Re-opening appearance for the same theme must not reload or drop unsaved draft")

    var sheetPrompts = 0
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertThirdButtonReturn) // Cancel
    }
    actions.removeAll()
    navGallery.performClick(nil)
    navStudio.performClick(nil)
    navSettings.performClick(nil)
    try require(sheetPrompts == 0 && actions.count == 3,
                "Non-destructive external links and Settings must NOT be blocked by unsaved draft")
    actions.removeAll()

    // 6a2. Cancel on Esc, Sidebar click, and windowShouldClose must stay in editor and keep draft
    controller.cancelOperation(nil)
    try require(sheetPrompts == 1 && controller.isEditingAppearance && controller.hasUnsavedAppearanceDraft,
                "Esc with Cancel must stay in editor and preserve draft")
    navThemes.performClick(nil)
    try require(sheetPrompts == 2 && controller.isEditingAppearance && controller.hasUnsavedAppearanceDraft,
                "Sidebar My Themes with Cancel must stay in editor and preserve draft")
    let allowClose = controller.windowShouldClose(window)
    try require(!allowClose && sheetPrompts == 3 && controller.isEditingAppearance && controller.hasUnsavedAppearanceDraft,
                "Window close with Cancel must stay open and preserve draft")

    // 6a3. Shared destructive actions (apply, pause, exportZIP) MUST guard unsaved draft: Cancel blocks action!
    // Meanwhile, clicking top-bar Pick in Codex on the active live theme starts lightweight inline picking
    // WITHOUT prompting to discard the draft!
    let editInCodexBtn = try control("appearance-edit-in-codex", in: root, as: NSButton.self)
    let appearanceExportBtn = try control("appearance-export", in: root, as: NSButton.self)
    let pickCallsBeforeTopBar = mockHost.pickModeCalls.count
    editInCodexBtn.performClick(nil)
    try require(sheetPrompts == 3 && mockHost.pickModeCalls.count == pickCallsBeforeTopBar + 1 && controller.hasUnsavedAppearanceDraft,
                "Top-bar Pick in Codex while editing active live theme must start inline picking without a modal prompt or draft loss")
    controller.applySelectedFromMenu()
    pause.performClick(nil)
    appearanceExportBtn.performClick(nil)
    controller.exportSelectedFromMenu()
    try require(sheetPrompts == 7 && actions.isEmpty && controller.hasUnsavedAppearanceDraft,
                "Cancel on apply/pause/export must dispatch ZERO actions and keep draft")

    // 6a4. Quit guard (confirmApplicationTermination): Cancel replies false and keeps draft
    var terminateReply: Bool?
    controller.confirmApplicationTermination { terminateReply = $0 }
    try require(sheetPrompts == 8 && terminateReply == false && controller.hasUnsavedAppearanceDraft,
                "Quit guard with Cancel must reply false and keep draft")

    // 6b. Switching preset with unsaved draft: Cancel keeps draft
    let presetIdx = profilePicker.indexOfItem(withTitle: "Night glaze")
    try require(presetIdx >= 0, "Night glaze preset must be present in profile picker")
    profilePicker.selectItem(at: presetIdx)
    _ = profilePicker.sendAction(profilePicker.action!, to: profilePicker.target)
    try require(sheetPrompts == 9 && controller.hasUnsavedAppearanceDraft,
                "Preset switch with Cancel must keep current unsaved draft")

    // 6c. Reset Look confirmation via profile management menu: Cancel keeps draft
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertFirstButtonReturn) // Cancel is default button on Reset sheet
    }
    guard let resetItem = profileMenuBtn.menu?.items.first(where: { $0.title.contains("Reset") }),
          let resetAction = resetItem.action else {
      throw NSError(domain: "NativeLibraryChecks", code: 4, userInfo: [NSLocalizedDescriptionKey: "Missing Reset Look menu item"])
    }
    _ = NSApp.sendAction(resetAction, to: resetItem.target, from: resetItem)
    try require(sheetPrompts == 10 && controller.hasUnsavedAppearanceDraft,
                "Reset Look Cancel must keep current unsaved draft")

    // 6c2. Copy Appearance to target theme: Cancel must NOT copy; Confirm replaces target
    guard let copyMenu = profileMenuBtn.menu?.items.first(where: { $0.title.contains("Copy Settings") })?.submenu,
          let copyTarget = copyMenu.items.first,
          let copyAction = copyTarget.action else {
      throw NSError(domain: "NativeLibraryChecks", code: 5, userInfo: [NSLocalizedDescriptionKey: "Missing Copy Appearance menu item"])
    }
    _ = NSApp.sendAction(copyAction, to: copyTarget.target, from: copyTarget)
    try require(sheetPrompts == 11 && mockHost.copyCalls == 0, "Copy Appearance Cancel must not overwrite target")
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertSecondButtonReturn) // Replace Appearance
    }
    _ = NSApp.sendAction(copyAction, to: copyTarget.target, from: copyTarget)
    try require(sheetPrompts == 12 && mockHost.copyCalls == 1, "Copy Appearance Confirm must copy to target")

    // 6d. External conflict on Save blocks leave, apply, editInCodex, pause, export AND quit while keeping draft!
    mockHost.saveError = ThemeAppearanceSaveError.conflict("Settings changed elsewhere. Reload latest or retry.")
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertFirstButtonReturn) // Save
    }
    actions.removeAll()
    navThemes.performClick(nil)
    controller.applySelectedFromMenu()
    editInCodexBtn.performClick(nil)
    pause.performClick(nil)
    appearanceExportBtn.performClick(nil)
    terminateReply = nil
    controller.confirmApplicationTermination { terminateReply = $0 }
    settle(root)
    try require(controller.isEditingAppearance && controller.hasUnsavedAppearanceDraft && actions.isEmpty && terminateReply == false,
                "Save conflict/failure must block leave, apply, editInCodex, pause, export, and quit while preserving draft")
    try require(!banner.isHidden && !retryBtn.isHidden && !reloadBtn.isHidden,
                "Save conflict must reveal error banner with Retry and Reload buttons")
    try require(retryBtn.frame.width >= 60 && reloadBtn.frame.width >= 60 && !retryBtn.frame.intersects(reloadBtn.frame),
                "Conflict banner Retry and Reload buttons must have non-zero non-overlapping frames: retry=\(retryBtn.frame) reload=\(reloadBtn.frame)")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-appearance-conflict.png"))

    // 6d2. Reload Latest confirmation: Cancel keeps draft & conflict banner; Confirm reloads & re-begins session
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertFirstButtonReturn) // Cancel
    }
    reloadBtn.performClick(nil)
    try require(controller.hasUnsavedAppearanceDraft && !banner.isHidden,
                "Reload Latest Cancel must keep unsaved draft and conflict banner")
    let beginsBeforeReload = mockHost.beginEditingCalls.count
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertSecondButtonReturn) // Discard & Reload
    }
    reloadBtn.performClick(nil)
    settle(root)
    try require(!controller.hasUnsavedAppearanceDraft && banner.isHidden && mockHost.beginEditingCalls.count == beginsBeforeReload + 1,
                "Reload Latest Confirm must discard draft, reload latest, and refresh editing baseline")

    // Re-dirty slider for Export Save & Apply Save & Quit Save & Discard rollback tests
    mockHost.saveError = nil
    slider.doubleValue = 48
    _ = slider.sendAction(slider.action!, to: slider.target)
    try require(controller.hasUnsavedAppearanceDraft, "Slider edit must dirty draft again")

    // Save & Export succeeds and dispatches .exportZIP
    let savesBeforeExport = mockHost.saveCalls
    controller.confirmSheetPresenter = { _, completion in completion(.alertFirstButtonReturn) } // Save & Export
    appearanceExportBtn.performClick(nil)
    guard case .exportZIP("first")? = actions.last, mockHost.saveCalls == savesBeforeExport + 1 else {
      throw NSError(domain: "NativeLibraryChecks", code: 6, userInfo: [NSLocalizedDescriptionKey: "Save & Export must save first then dispatch exportZIP"])
    }
    actions.removeAll()

    // Save & Apply + Save & EditInCodex + Save & Pause succeed when host is healthy
    slider.doubleValue = 50
    _ = slider.sendAction(slider.action!, to: slider.target)
    controller.applySelectedFromMenu()
    guard case .apply("first")? = actions.last else {
      throw NSError(domain: "NativeLibraryChecks", code: 7, userInfo: [NSLocalizedDescriptionKey: "Save & Apply must dispatch apply after save"])
    }
    actions.removeAll()
    slider.doubleValue = 52
    _ = slider.sendAction(slider.action!, to: slider.target)
    let pickBeforeDirect = mockHost.pickModeCalls.count
    editInCodexBtn.performClick(nil)
    try require(mockHost.pickModeCalls.count == pickBeforeDirect + 1 && controller.hasUnsavedAppearanceDraft,
                "Top-bar Pick in Codex must start live picking directly without forcing Save or dropping draft")
    actions.removeAll()
    slider.doubleValue = 54
    _ = slider.sendAction(slider.action!, to: slider.target)
    pause.performClick(nil)
    guard case .pause? = actions.last else {
      throw NSError(domain: "NativeLibraryChecks", code: 9, userInfo: [NSLocalizedDescriptionKey: "Save & Pause must dispatch pause after save"])
    }
    actions.removeAll()

    // 6e. Discard with preview rollback failure must surface warning instead of swallowing error
    slider.doubleValue = 56
    _ = slider.sendAction(slider.action!, to: slider.target)
    mockHost.previewError = ThemeAppearanceSaveError.failed("Codex unreachable")
    let endsBeforeLeave = mockHost.endEditingCalls
    controller.confirmSheetPresenter = { _, completion in
      sheetPrompts += 1
      completion(.alertSecondButtonReturn) // Discard Changes
    }
    navThemes.performClick(nil)
    settle(root)
    let notice = try control("notice", in: root, as: NSTextField.self)
    try require(!controller.isEditingAppearance && mockHost.endEditingCalls == endsBeforeLeave + 1,
                "Discard must end appearance session and return to My Themes")
    try require(!notice.isHidden && notice.stringValue.contains("could not be reverted"),
                "Preview rollback failure during Discard must surface inline warning")

    // 6f. Healthy Save on Quit guard persists and replies true + ends session
    mockHost.previewError = nil
    navCustomize.performClick(nil)
    settle(root)
    try require(controller.isEditingAppearance, "Sidebar contextual Customize must reopen inline editor")
    slider.doubleValue = 36
    _ = slider.sendAction(slider.action!, to: slider.target)
    let beforeQuitSaves = mockHost.saveCalls
    let beforeQuitEnds = mockHost.endEditingCalls
    controller.confirmSheetPresenter = { _, completion in completion(.alertFirstButtonReturn) } // Save & Quit
    terminateReply = nil
    controller.confirmApplicationTermination { terminateReply = $0 }
    try require(terminateReply == true && mockHost.saveCalls == beforeQuitSaves + 1 && mockHost.endEditingCalls == beforeQuitEnds + 1,
                "Quit guard with healthy Save must save, end session, and reply true")
    navThemes.performClick(nil)
    settle(root)
    try require(!controller.isEditingAppearance, "Returning to My Themes cleanly after saved draft")
    controller.confirmSheetPresenter = nil
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, notice: "", selectID: "first")
    settle(root)

    // Exercise production inline controls against the real persistent workspace session.
    let workspaceURL = temporary.appendingPathComponent("workspace-preferences.json")
    var workspacePrefs = ThemeTransparencyPreferences()
    workspacePrefs.themes["unrelated"] = .init(transparency: 77)
    try workspacePrefs.write(to: workspaceURL)
    let workspaceBaseline = try Data(contentsOf: workspaceURL)
    let persistentHost = PersistentWorkspaceHost(url: workspaceURL)
    controller.appearanceHost = persistentHost
    controller.openAppearanceInWindow(for: "first")
    slider.doubleValue = 42
    _ = slider.sendAction(slider.action!, to: slider.target)
    try require(try Data(contentsOf: workspaceURL) == workspaceBaseline, "Inline slider must not write preferences")
    for (label, value) in [("Horizontal position", 25.0), ("Vertical position", 75.0), ("Wallpaper zoom", 150.0)] {
      let composition = descendants(workspace).compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == label }!
      try require(composition.isContinuous, "Composition sliders must preview while dragging")
      composition.doubleValue = value
      _ = composition.sendAction(composition.action!, to: composition.target)
    }
    controller.saveAppearanceFromMenu()
    try require(try ThemeTransparencyPreferences.read(from: workspaceURL).themes["first"]?.appearanceOverrides?.imageZoom == 150,
                "Inline Save must preserve wallpaper zoom")
    try require(!controller.hasUnsavedAppearanceDraft, "Inline successful Save must clear dirty state")
    try require(try ThemeTransparencyPreferences.read(from: workspaceURL).themes["first"]?.appearanceOverrides?.overlayOpacity == 42,
                "Inline Save must persist slider value")
    slider.doubleValue = 48
    _ = slider.sendAction(slider.action!, to: slider.target)
    var externalPrefs = try ThemeTransparencyPreferences.read(from: workspaceURL)
    externalPrefs.themes["first"] = .init(transparency: 66)
    try externalPrefs.write(to: workspaceURL)
    let externalBytes = try Data(contentsOf: workspaceURL)
    controller.saveAppearanceFromMenu()
    try require(controller.hasUnsavedAppearanceDraft, "Inline conflict must keep draft")
    try require(try Data(contentsOf: workspaceURL) == externalBytes, "Inline conflict must preserve external write")
    controller.confirmSheetPresenter = { _, completion in completion(.alertSecondButtonReturn) }
    navThemes.performClick(nil)
    try require(persistentHost.session == nil && !controller.isEditingAppearance, "Discard and leave must end real workspace")
    try require(try Data(contentsOf: workspaceURL) == externalBytes, "Discard must not overwrite external settings")
    controller.confirmSheetPresenter = nil
    controller.appearanceHost = mockHost

    // 7. Quick Look open/Esc + Unselected + Dark mode captures
    controller.openQuickLookForSelected()
    settle(root)
    let quickLook = try control("quick-look", in: root, as: NSView.self)
    try require(!quickLook.isHidden, "Quick Look must display full wallpaper preview")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-quicklook.png"))
    let esc = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
      isARepeat: false, keyCode: 53)!
    quickLook.keyDown(with: esc)
    settle(root)
    try require(quickLook.isHidden, "Quick Look must close immediately on Esc")

    collection.deselectAll(nil)
    controller.collectionView(collection, didDeselectItemsAt: [IndexPath(item: 0, section: 0)])
    settle(root)
    try capture(frameView, at: captures.appendingPathComponent("mac-library-unselected.png"))

    select(0, collection: collection, controller: controller)
    settle(root)
    window.appearance = NSAppearance(named: .darkAqua)
    settle(root)
    try capture(frameView, at: captures.appendingPathComponent("mac-library-dark.png"))

    // 8. Minimum size 800×520 checks in BOTH English (Light) and Chinese (Dark)
    window.setContentSize(NSSize(width: 800, height: 520))
    window.appearance = NSAppearance(named: .aqua)
    let longOptions = [options[0], SavedThemeOption(id: "second", name: longName)]
    controller.update(themes: longOptions, snapshot: snapshot, busy: false, chinese: false, selectID: "second")
    root.layoutSubtreeIfNeeded()
    try require(abs(root.bounds.width - 800) < 1, "Minimum window width changed unexpectedly: \(root.bounds)")
    let minDeadlineEN = Date().addingTimeInterval(3)
    while image.image == nil && Date() < minDeadlineEN { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    try require(image.image != nil, "Minimum-size EN artwork loading must produce a preview")
    settle(root)
    try assertDockButtonsNonOverlapping(in: root, contextLabel: "800x520 EN")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-en-minimum.png"))

    window.appearance = NSAppearance(named: .darkAqua)
    controller.update(themes: longOptions, snapshot: snapshot, busy: false, chinese: true, selectID: "second")
    root.layoutSubtreeIfNeeded()
    let minimumDeadline = Date().addingTimeInterval(3)
    while image.image == nil && Date() < minimumDeadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    try require(image.image != nil, "Minimum-size ZH artwork loading must produce a preview")
    settle(root)
    let title = try control("selected-name", in: root, as: NSTextField.self)
    try require(title.maximumNumberOfLines == 3 && title.toolTip == longName,
                "Long names must truncate with their full title available")
    try assertDockButtonsNonOverlapping(in: root, contextLabel: "800x520 ZH")
    let metadata = try control("metadata", in: root, as: NSTextField.self)
    let metadataRect = metadata.convert(metadata.bounds, to: root)
    let applyRect = apply.convert(apply.bounds, to: root)
    try require(!metadataRect.intersects(applyRect), "Metadata must not overlap the action dock")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-zh-minimum.png"))

    // 9. Error, Busy, Missing Wallpaper, Empty Library captures
    window.appearance = NSAppearance(named: .aqua)
    snapshot.operation = "failed"
    snapshot.operationMessage = "Could not connect to Codex. Open Codex and try applying again."
    controller.update(themes: options, snapshot: snapshot, busy: false, chinese: false, notice: "", selectID: "first")
    settle(root)
    try require(!state.stringValue.contains("Applied"), "Failure must not show verified applied status")
    try require(!notice.isHidden && notice.stringValue.contains("Could not connect to Codex"),
                "Empty explicit notice must still surface snapshot operation failure inline")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-error.png"))

    snapshot.operation = ""
    controller.update(themes: options, snapshot: snapshot, busy: true, chinese: false)
    settle(root)
    try capture(frameView, at: captures.appendingPathComponent("mac-library-busy.png"))

    controller.update(themes: options + [missingTheme], snapshot: snapshot, busy: false, chinese: false, selectID: "missing")
    settle(root)
    try require(image.image == nil && !(try control("wallpaper-message", in: root, as: NSTextField.self)).isHidden,
                "Missing artwork must give an actionable placeholder")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-missing.png"))

    // 9a. Non-empty library + unlisted configured theme must expose inline Save Current Theme to Library action
    let unlistedSnapshot = StatusSnapshot(session: "paused", themeID: "legacy-unlisted-theme", themeName: "Unlisted Legacy Theme")
    controller.update(themes: options, snapshot: unlistedSnapshot, busy: false, chinese: false, notice: "")
    settle(root)
    let noticeRecover = try control("notice-recover", in: root, as: NSButton.self)
    try require(!noticeRecover.isHidden && noticeRecover.isEnabled,
                "Non-empty library with missing configured theme must expose inline Save Current Theme to Library action")
    let noticeRect = notice.convert(notice.bounds, to: root)
    let noticeRecoverRect = noticeRecover.convert(noticeRecover.bounds, to: root)
    try require(!noticeRect.intersects(noticeRecoverRect) && root.bounds.insetBy(dx: -1, dy: -1).contains(noticeRecoverRect),
                "Inline recover button must fit cleanly without overlapping notice text")
    actions.removeAll()
    noticeRecover.performClick(nil)
    guard case .recoverCurrentTheme? = actions.last else {
      throw NSError(domain: "NativeLibraryChecks", code: 10, userInfo: [NSLocalizedDescriptionKey: "Inline recover button must dispatch .recoverCurrentTheme (never .apply)"])
    }
    actions.removeAll()

    // 9b. Legacy-only install (theme/ active, themes/ empty) must preserve parent title AND expose Save Current Theme to Library
    let legacySnapshot = StatusSnapshot(session: "paused", themeID: "legacy-studio-theme", themeName: "Legacy Studio Theme")
    controller.update(themes: [], snapshot: legacySnapshot, busy: false, chinese: false, notice: "")
    settle(root)
    let emptyTitle = try control("empty-title", in: root, as: NSTextField.self)
    let emptyRecover = try control("empty-recover", in: root, as: NSButton.self)
    let emptyOpenFolder = try control("empty-open-folder", in: root, as: NSButton.self)
    try require(emptyTitle.stringValue.contains("Configured Theme Not in Library") && !emptyOpenFolder.isHidden && !emptyRecover.isHidden && emptyRecover.isEnabled,
                "Empty library with configured theme must show Configured Theme Not in Library + Save Current Theme to Library")
    let emptyRecoverRect = emptyRecover.convert(emptyRecover.bounds, to: root)
    try require(root.bounds.insetBy(dx: -1, dy: -1).contains(emptyRecoverRect),
                "Empty-state Save Current Theme to Library button must not clip at 800x520")
    emptyRecover.performClick(nil)
    guard case .recoverCurrentTheme? = actions.last else {
      throw NSError(domain: "NativeLibraryChecks", code: 11, userInfo: [NSLocalizedDescriptionKey: "Empty-state recover button must dispatch .recoverCurrentTheme (never .apply)"])
    }
    actions.removeAll()
    controller.update(themes: [], snapshot: legacySnapshot, busy: true, chinese: false, notice: "")
    try require(!emptyRecover.isEnabled, "Busy state must disable Save Current Theme to Library")
    controller.update(themes: [], snapshot: legacySnapshot, busy: false, chinese: false, notice: "")
    settle(root)
    try capture(frameView, at: captures.appendingPathComponent("mac-library-legacy-only.png"))

    // 9c. Truly empty library (no saved themes and no legacy active theme)
    controller.update(themes: [], snapshot: StatusSnapshot(), busy: false, chinese: false)
    settle(root)
    try require(apply.isHidden && appearance.isHidden && navCustomize.isHidden && emptyOpenFolder.isHidden && emptyRecover.isHidden && noticeRecover.isHidden,
                "Empty library must hide dead actions, contextual Customize nav, and recovery buttons")
    try require(emptyTitle.stringValue == "No themes yet", "Truly empty library should display No themes yet")
    try require(!(try control("empty-import", in: root, as: NSButton.self)).isHidden, "Empty library needs an import action")
    try capture(frameView, at: captures.appendingPathComponent("mac-library-empty.png"))
    try require(actions.isEmpty, "Language/size updates must never change themes")

    // 10. Settings window verification & Light/Dark captures
    var settingsActions: [ClientSettingsWindowController.Action] = []
    let settings = ClientSettingsWindowController { settingsActions.append($0) }
    settings.update(.init(busy: true, checkingUpdates: true, hasLegacyMenu: true, version: "UI test"))
    let settingsRoot = settings.window!.contentView!
    let settingsViews = descendants(settingsRoot)
    let tabView = settingsViews.compactMap { $0 as? NSTabView }.first!
    let maintenance = tabView.tabViewItems[1].view!
    for identifier in ["repair", "restore", "updates", "legacy"] {
      let button = descendants(maintenance).compactMap { $0 as? NSButton }.first {
        $0.accessibilityIdentifier() == "client-settings.\(identifier)"
      }!
      try require(!button.isEnabled, "Busy settings must disable \(identifier)")
    }
    settings.update(.init(version: "UI test", autoSwitchAppearance: true, lightThemeID: "second", darkThemeID: "first",
                          themes: [.init(id: "first", name: "Gothic Void Crusade"), .init(id: "second", name: "Morning Mist Studio")]))
    let general = tabView.tabViewItems[0].view!
    let language = descendants(general).compactMap { $0 as? NSPopUpButton }.first!
    language.selectItem(at: 2)
    _ = language.sendAction(language.action!, to: language.target)
    guard case .language("chinese")? = settingsActions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    tabView.selectTabViewItem(at: 1)
    let repair = descendants(tabView.tabViewItems[1].view!).compactMap { $0 as? NSButton }.first {
      $0.accessibilityIdentifier() == "client-settings.repair"
    }!
    repair.performClick(nil)
    guard case .installEngine? = settingsActions.last else { throw CocoaError(.validationMissingMandatoryProperty) }
    settings.window?.setContentSize(NSSize(width: 560, height: 476))
    settings.window?.appearance = NSAppearance(named: .aqua)
    settle(settingsRoot)
    try capture(settingsRoot, at: captures.appendingPathComponent("mac-settings-maintenance.png"))
    tabView.selectTabViewItem(at: 0)
    settle(settingsRoot)
    try capture(settingsRoot, at: captures.appendingPathComponent("mac-settings-general.png"))
    settings.window?.appearance = NSAppearance(named: .darkAqua)
    settle(settingsRoot)
    try capture(settingsRoot, at: captures.appendingPathComponent("mac-settings-dark.png"))

    // Connecting means a real handshake starts on entry, without editing any parameter.
    for fail in [false, true] {
      let host = MockAppearanceHost()
      host.connectionOverride = .connecting
      host.forceLiveTarget = true
      if fail { host.previewError = CocoaError(.fileWriteUnknown) }
      let automatic = ThemeLibraryWindowController(themesRoot: temporary) { _ in }
      automatic.appearanceHost = host
      automatic.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
      automatic.openAppearanceInWindow(for: "first")
      settle(automatic.window!.contentView!)
      try require(host.previewCalls == 1 && host.saveCalls == 0, "Opening must connect without writing settings")
      try require(!automatic.hasUnsavedAppearanceDraft, "Initial connection must not create a draft")
      let badge = try control("appearance-connection", in: automatic.window!.contentView!, as: NSTextField.self)
      try require(badge.stringValue == (fail ? "Preview failed" : "Live preview"),
                  "Initial handshake must resolve to success or visible failure")
      automatic.window?.close()
    }

    // Delayed transport must leave UI responsive and report live only after ACK.
    let slowHost = MockAppearanceHost()
    slowHost.forceLiveTarget = true
    slowHost.connectionOverride = .connecting
    slowHost.deferPreview = true
    let slow = ThemeLibraryWindowController(themesRoot: temporary) { _ in }
    slow.appearanceHost = slowHost
    slow.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    slow.openAppearanceInWindow(for: "first")
    settle(slow.window!.contentView!)
    try require(slowHost.deferredPreview != nil, "Initial async handshake must be pending without blocking")
    let slowBadge = try control("appearance-connection", in: slow.window!.contentView!, as: NSTextField.self)
    try require(slowBadge.stringValue == "Connecting…", "Allocated transport is not an acknowledged connection")
    slowHost.deferredPreview?(.success(()))
    try require(slowBadge.stringValue == "Live preview", "ACK must finish initial connection")
    slow.window?.close()

    // Part styles flat tile grid + highlight + saved/unsaved status + Safe CSS bounds + Codex part picker checks
    let partHost = MockAppearanceHost()
    partHost.forceLiveTarget = true
    partHost.connectionOverride = .verifiedLive
    let partController = ThemeLibraryWindowController(themesRoot: temporary) { _ in }
    partController.appearanceHost = partHost
    partController.update(themes: options, snapshot: snapshot, busy: false, chinese: false, selectID: "first")
    partController.openAppearanceInWindow(for: "first")
    let partRoot = partController.window!.contentView!
    settle(partRoot)
    let pickPartBtn = try control("part-pick", in: partRoot, as: NSButton.self)
    let partPopup = try control("part-picker", in: partRoot, as: NSPopUpButton.self)
    let headerTile = try control("part-tile.header", in: partRoot, as: NSControl.self)
    let popoverTile = try control("part-tile.popover", in: partRoot, as: NSControl.self)
    let opacitySlider = try control("part-opacity-slider", in: partRoot, as: NSSlider.self)
    let radiusSlider = try control("part-radius-slider", in: partRoot, as: NSSlider.self)
    let partSaveBtn = try control("appearance-save", in: partRoot, as: NSButton.self)
    let partRevertBtn = try control("appearance-revert", in: partRoot, as: NSButton.self)
    try require(opacitySlider.minValue == 65 && opacitySlider.maxValue == 100,
                "Opacity slider must match Safe CSS legal range 65..100")
    try require((headerTile.accessibilityValue() as? String) == "Default",
                "Unedited part tile must report Default status")
    _ = popoverTile.accessibilityPerformPress()
    settle(partRoot)
    try require(partHost.highlightPartCalls.last == "popover",
                "Clicking a part tile must highlight that part in Codex")
    pickPartBtn.performClick(nil)
    try require(partHost.pickModeCalls.last == true, "Clicking Pick in Codex must activate picker mode")
    partHost.pickedPartHandler?("header")
    settle(partRoot)
    try require(partPopup.selectedItem?.representedObject as? String == "header",
                "Picking a part from Codex must select that part in the inspector")
    radiusSlider.doubleValue = 18
    _ = radiusSlider.sendAction(radiusSlider.action!, to: radiusSlider.target)
    settle(partRoot)
    try require(partController.hasUnsavedAppearanceDraft, "Editing part style must mark appearance draft unsaved")
    try require((headerTile.accessibilityValue() as? String) == "Unsaved edit",
                "Edited part tile must switch to Unsaved edit status before Save")
    try require(partHost.previewSafeCSSCalls.last?.contains("[data-ds-part=\"header\"]") == true &&
                partHost.previewSafeCSSCalls.last?.contains("border-radius: 18px;") == true,
                "Editing part radius must emit live Safe CSS preview for the selected part")
    partSaveBtn.performClick(nil)
    settle(partRoot)
    try require(partHost.savedSafeCSS?.contains("border-radius: 18px;") == true && !partController.hasUnsavedAppearanceDraft,
                "Saving appearance must persist Safe CSS draft and clear dirty state")
    try require((headerTile.accessibilityValue() as? String) == "Saved",
                "Saved part tile must immediately flip to Saved (green check) status")
    radiusSlider.doubleValue = 26
    _ = radiusSlider.sendAction(radiusSlider.action!, to: radiusSlider.target)
    settle(partRoot)
    partRevertBtn.performClick(nil)
    settle(partRoot)
    try require(!partController.hasUnsavedAppearanceDraft && partHost.previewSafeCSSCalls.last?.contains("border-radius: 18px;") == true,
                "Reverting must restore last saved Safe CSS")
    try require((headerTile.accessibilityValue() as? String) == "Saved",
                "Reverting must restore tile status back to Saved")

    // Sidebar User Guide, inline Settings, bottom version/updates & Light/Dark icon checks
    var inlineSettingsActions: [ClientSettingsWindowController.Action] = []
    partController.onSettingsAction = { inlineSettingsActions.append($0) }
    let partFrameView = partController.window!.contentView!.superview!
    partController.updateSettings(.init(chinese: true, version: "1.5.26",
                                        autoDownloadUpdates: true, autoSwitchAppearance: false,
                                        themes: [.init(id: "first", name: "Gothic"), .init(id: "second", name: "Morning")]))
    settle(partRoot)
    try capture(partFrameView, at: captures.appendingPathComponent("mac-library-sidebar-version.png"))
    partController.updateSettings(.init(chinese: true, version: "1.5.26", availableUpdate: "v1.5.27",
                                        autoDownloadUpdates: true, autoSwitchAppearance: true,
                                        lightThemeID: "second", darkThemeID: "first",
                                        themes: [.init(id: "first", name: "Gothic"), .init(id: "second", name: "Morning")]))
    settle(partRoot)
    let navGuideBtn = try control("nav-guide", in: partRoot, as: NSButton.self)
    let guideWorkspace = try control("guide-workspace", in: partRoot, as: NSView.self)
    let settingsWorkspace = try control("settings-workspace", in: partRoot, as: NSView.self)
    let verLabel = try control("sidebar-version", in: partRoot, as: NSTextField.self)
    let updBtn = try control("sidebar-updates", in: partRoot, as: NSButton.self)
    let modeIcon = try control("appearance-mode-icon", in: partRoot, as: NSButton.self)
    try require(verLabel.stringValue == "v1.5.26" && verLabel.frame.width >= ceil(verLabel.intrinsicContentSize.width),
                "Sidebar version label must never truncate: frame=\(verLabel.frame.width) intrinsic=\(verLabel.intrinsicContentSize.width)")
    try require(updBtn.frame.width >= ceil(updBtn.intrinsicContentSize.width) && updBtn.frame.maxX <= modeIcon.frame.minX,
                "Sidebar update button must fit cleanly without clipping or overlapping icon: upd=\(updBtn.frame) icon=\(modeIcon.frame)")
    try require(updBtn.title.contains("1.5.27") && !modeIcon.isHidden,
                "Sidebar bottom strip must expose version, update cue, and Light/Dark icon")
    updBtn.performClick(nil)
    guard case .checkUpdates? = inlineSettingsActions.last else {
      throw NSError(domain: "NativeLibraryChecks", code: 20, userInfo: [NSLocalizedDescriptionKey: "Sidebar update button must dispatch checkUpdates"])
    }
    partController.updateSettings(.init(chinese: true, version: "1.5.26", availableUpdate: "v1.5.27",
                                        autoDownloadUpdates: true, readyUpdateVersion: "v1.5.27",
                                        themes: [.init(id: "first", name: "Gothic")]))
    settle(partRoot)
    try require(updBtn.title.contains("重启") || updBtn.title.contains("Restart"), "Ready update must display Restart & Install cue")
    try capture(partFrameView, at: captures.appendingPathComponent("mac-library-sidebar-ready.png"))
    updBtn.performClick(nil)
    guard case .installReadyUpdate? = inlineSettingsActions.last else {
      throw NSError(domain: "NativeLibraryChecks", code: 21, userInfo: [NSLocalizedDescriptionKey: "Ready update button must dispatch installReadyUpdate"])
    }
    navGuideBtn.performClick(nil)
    settle(partRoot)
    try require(!guideWorkspace.isHidden && settingsWorkspace.isHidden, "Clicking User Guide must show inline guide workspace")
    partController.showSettingsSection()
    settle(partRoot)
    try require(!settingsWorkspace.isHidden && guideWorkspace.isHidden, "Showing Settings must show inline settings workspace")
    try capture(partFrameView, at: captures.appendingPathComponent("mac-library-settings-inline.png"))
    partController.window?.close()

    print("PASS: native library selection/import separation, reorganized sidebar, per-theme appearance draft/conflict/failure guards, non-overlapping 800x520 EN/ZH dock, search recovery, busy browsing, artwork, empty/error/missing states and settings")
  }
}
