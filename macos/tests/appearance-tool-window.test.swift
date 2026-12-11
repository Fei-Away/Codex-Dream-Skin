import AppKit
import DreamSkinCore
import Foundation

@main
struct AppearanceToolWindowChecks {
  @MainActor
  static func main() throws {
    let args = CommandLine.arguments
    let captureDir = args.count > 1 ? URL(fileURLWithPath: args[1], isDirectory: true) : nil
    if let captureDir {
      try FileManager.default.createDirectory(at: captureDir, withIntermediateDirectories: true)
    }

    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    let presets = loadBundledPresets()

    try testNonModalLifecycleAndRepeatedSave(presets: presets)
    try testConflictReloadAndFailurePreservation(presets: presets)
    try testRequestCloseContract(presets: presets)
    try testOfflineTruthfulStatusAndWorkspaceIntegration(presets: presets)
    try testAllSectionsAndControlsAccessible(presets: presets)
    try testWallpaperAndRetryPreserveDraft(presets: presets)
    try testConnectsOnOpenWithoutEdits(presets: presets)
    try testEnvironmentTransitions(presets: presets)
    try testAsyncPreviewDoesNotBlock(presets: presets)

    if let captureDir {
      try captureScreenshots(to: captureDir, presets: presets)
    }

    print("PASS: standalone non-modal Appearance Tool Window checks")
  }

  @MainActor
  private static func testAsyncPreviewDoesNotBlock(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var callbacks: [(Result<Void, Error>) -> Void] = []
    var syncCalls = 0
    var savedEntries: [ThemeTransparencyPreferences.Entry] = []
    let editor = AppearanceSettings(draft: .init(transparency: 35), authored: .init(), presets: presets,
      profiles: .init(), chinese: false, preview: { _ in syncCalls += 1 }, save: { entry, _ in savedEntries.append(entry) })
    editor.onPreviewAsync = { _, done in callbacks.append(done) }
    let window = editor.showToolWindow(.init(themeName: "Async", connectionStatus: .reconnecting))
    defer { editor.closeImmediately(revertPreview: false) }
    if let screen = NSScreen.main ?? NSScreen.screens.first {
      precondition(screen.visibleFrame.intersects(window.frame) && (window.frame.origin.x > 0 || window.frame.origin.y > 0),
        "Standalone tool window must open on-screen instead of drifting to (0,0): \(window.frame)")
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    precondition(callbacks.count == 1 && !editor.isLiveConnected && syncCalls == 0)
    let all = descendants(window.contentView!)
    let save = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.save" }!
    let revert = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.secondary" }!
    precondition(!save.isEnabled, "Save must wait for ACK without blocking UI")
    let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    slider.doubleValue = 51
    _ = slider.sendAction(slider.action!, to: slider.target)
    precondition(editor.currentDraft.transparency == 51 && callbacks.count == 2)
    callbacks[0](.success(()))
    precondition(!editor.isLiveConnected && !save.isEnabled, "Stale ACK must not mark latest draft live")
    callbacks[1](.success(()))
    precondition(editor.isLiveConnected && save.isEnabled && editor.hasUnsavedChanges)
    // Live async Save must persist without triggering a redundant async preview that blocks saveDraft
    save.performClick(nil)
    precondition(savedEntries.count == 1 && savedEntries[0].transparency == 51 && !editor.hasUnsavedChanges && callbacks.count == 2,
      "Live Save in standalone tool window must succeed with onPreviewAsync active")
    // Edit again and revert via async preview (no sync call)
    slider.doubleValue = 62
    _ = slider.sendAction(slider.action!, to: slider.target)
    precondition(editor.hasUnsavedChanges && callbacks.count == 3)
    callbacks[2](.success(()))
    revert.performClick(nil)
    precondition(syncCalls == 0 && callbacks.count == 4 && editor.currentDraft.transparency == 51 && !editor.hasUnsavedChanges)
    callbacks[3](.success(()))
    slider.doubleValue = 55
    _ = slider.sendAction(slider.action!, to: slider.target)
    callbacks.last?(.success(()))
    editor.updateConnectionStatus(.reconnecting)
    editor.connectLivePreviewIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    editor.updateConnectionStatus(.offline)
    callbacks.last?(.failure(CocoaError(.userCancelled)))
    precondition(!editor.isLiveConnected && save.isEnabled && editor.currentDraft.transparency == 55)

    var status = StatusSnapshot(session: "active", operation: "success", injectorAlive: true,
      cdpOK: true, codexRunning: true, themeID: "a", appliedThemeID: "a")
    precondition(status.isReadyForAppearancePreview && !status.isReadyForCommunityApply)
    precondition(status.appearancePreviewUnavailableReason(for: "a", chinese: false) == nil)
    status.cdpOK = false
    precondition(status.appearancePreviewUnavailableReason(for: "a", chinese: false, previewConnected: true) == nil,
      "A transient HTTP probe must not tear down an ACK-confirmed connection")
    status.themeID = "b"
    precondition(status.appearancePreviewUnavailableReason(for: "a", chinese: false, previewConnected: true) != nil)
  }

  @MainActor
  private static func testEnvironmentTransitions(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var opens = 0
    var previews = 0
    var saves = 0
    let editor = AppearanceSettings(draft: .init(transparency: 35), authored: .init(), presets: presets,
      profiles: .init(), chinese: false, preview: { _ in previews += 1 }, save: { _, _ in saves += 1 })
    editor.onOpenCodex = { opens += 1 }
    let window = editor.showToolWindow(.init(themeName: "Theme A", connectionStatus: .offline))
    defer { editor.closeImmediately(revertPreview: false) }
    let all = descendants(window.contentView!)
    let action = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.reload" }!
    var state = StatusSnapshot(themeID: "a")
    editor.updateOfflineContext(state.appearancePreviewUnavailableReason(for: "a", chinese: false), canOpenCodex: true)
    precondition(!action.isHidden && action.title == "Open Codex")
    action.performClick(nil)
    precondition(opens == 1 && previews == 0 && saves == 0, "Open must not mutate or save a draft")
    let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    slider.doubleValue = 47
    _ = slider.sendAction(slider.action!, to: slider.target)
    let draft = editor.currentDraft
    state.codexRunning = true
    let unavailable = state.appearancePreviewUnavailableReason(for: "a", chinese: false)
    precondition(unavailable != nil)
    editor.updateOfflineContext(unavailable, canOpenCodex: false)
    precondition(action.isHidden && editor.currentDraft == draft)
    state.session = "active"
    state.injectorAlive = true
    state.cdpOK = true
    state.appliedThemeID = "a"
    precondition(state.appearancePreviewUnavailableReason(for: "a", chinese: false) == nil)
    editor.updateOfflineContext(nil, canOpenCodex: false)
    editor.updateConnectionStatus(.reconnecting)
    editor.connectLivePreviewIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    precondition(editor.isLiveConnected && editor.hasUnsavedChanges && editor.currentDraft == draft)
    for session in ["paused", "active"] {
      state.session = session
      let reason = state.appearancePreviewUnavailableReason(for: "a", chinese: false)
      precondition((reason == nil) == (session == "active"))
      editor.updateOfflineContext(reason, canOpenCodex: false)
      editor.updateConnectionStatus(reason == nil ? .live : .offline)
      precondition(editor.currentDraft == draft && editor.hasUnsavedChanges)
    }
    state.themeID = "b"
    state.appliedThemeID = "b"
    precondition(state.appearancePreviewUnavailableReason(for: "a", chinese: false)?.contains("not applied") == true)
    editor.updateOfflineContext(state.appearancePreviewUnavailableReason(for: "a", chinese: false), canOpenCodex: false)
    editor.updateConnectionStatus(.offline)
    precondition(!editor.isLiveConnected && editor.currentDraft == draft && action.isHidden)
    state.codexRunning = false
    editor.updateOfflineContext(state.appearancePreviewUnavailableReason(for: "a", chinese: false), canOpenCodex: true)
    precondition(!action.isHidden && action.title == "Open Codex" && saves == 0)
  }

  private static func loadBundledPresets() -> [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry] {
    guard CommandLine.arguments.count > 2 else { return [:] }
    let repoRoot = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    let url = repoRoot.appendingPathComponent("runtime/appearance-presets.json")
    guard let data = try? Data(contentsOf: url),
          let raw = try? JSONDecoder().decode([String: ThemeTransparencyPreferences.Entry].self, from: data)
    else { return [:] }
    var mapped: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry] = [:]
    for (k, v) in raw {
      if let preset = ThemeTransparencyPreferences.AppearancePreset(rawValue: k) {
        mapped[preset] = v
      }
    }
    return mapped
  }

  @MainActor
  private static func descendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(descendants)
  }

  @MainActor
  private static func testNonModalLifecycleAndRepeatedSave(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var previewed: [ThemeTransparencyPreferences.Entry] = []
    var savedEntries: [(ThemeTransparencyPreferences.Entry, ThemeTransparencyPreferences.AppearanceProfiles)] = []
    var closeCalls: [Bool] = []

    let initial = ThemeTransparencyPreferences.Entry(transparency: 35)
    let editor = AppearanceSettings(
      draft: initial,
      authored: .init(transparency: 30),
      presets: presets,
      profiles: .init(),
      chinese: false,
      preview: { previewed.append($0) },
      save: { savedEntries.append(($0, $1)) }
    )

    let window = editor.showToolWindow(.init(
      themeName: "Gothic Void Crusade",
      isLiveConnected: true,
      floating: false,
      onClose: { closeCalls.append($0) }
    ))

    precondition(NSApp.modalWindow == nil, "Tool window must be non-modal")
    precondition(editor.isOpen)
    precondition(editor.isLiveConnected)
    precondition(!editor.hasUnsavedChanges)
    precondition(window.title == "Gothic Void Crusade")
    precondition(window.level == .normal)
    precondition(!editor.isSectionExpanded(.surfaces))
    precondition(!editor.isSectionExpanded(.glass))
    precondition(!editor.isSectionExpanded(.colors))

    // Toggle floating pin
    let all = descendants(window.contentView!)
    let pin = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.pin" }!
    pin.performClick(nil)
    precondition(editor.isFloating)
    precondition(window.level == .floating)
    pin.performClick(nil)
    precondition(!editor.isFloating)
    precondition(window.level == .normal)

    // First edit + Save: window stays open and baseline advances
    let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    slider.doubleValue = 54
    _ = slider.sendAction(slider.action!, to: slider.target)
    precondition(previewed.last?.transparency == 54)
    precondition(editor.hasUnsavedChanges)

    let saveButton = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.save" }!
    saveButton.performClick(nil)
    precondition(savedEntries.count == 1)
    precondition(savedEntries[0].0.transparency == 54)
    precondition(editor.isOpen, "Non-modal Save must keep window open for repeated saves")
    precondition(!editor.hasUnsavedChanges, "Successful Save must advance baseline")
    precondition(closeCalls.isEmpty)

    // Second edit + Revert restores to 54 (not 35!)
    slider.doubleValue = 72
    _ = slider.sendAction(slider.action!, to: slider.target)
    precondition(editor.hasUnsavedChanges)
    let revertButton = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.secondary" }!
    precondition(revertButton.isEnabled)
    revertButton.performClick(nil)
    precondition(!editor.hasUnsavedChanges)
    precondition(editor.currentDraft.transparency == 54)
    precondition(previewed.last?.transparency == 54)

    // Second Save
    slider.doubleValue = 61
    _ = slider.sendAction(slider.action!, to: slider.target)
    saveButton.performClick(nil)
    precondition(savedEntries.count == 2)
    precondition(savedEntries[1].0.transparency == 61)
    precondition(!editor.hasUnsavedChanges)

    // Clean close fires onClose once with hadSaved=true
    var completed: Bool?
    editor.requestClose { completed = $0 }
    precondition(completed == true)
    precondition(!editor.isOpen)
    precondition(closeCalls == [true])
  }

  @MainActor
  private static func testConflictReloadAndFailurePreservation(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var shouldFailSave = true
    var shouldFailReload = true
    var reloadCalls = 0
    var confirmResponses: [NSApplication.ModalResponse] = [
      .alertSecondButtonReturn, // cancel first reload while dirty
      .alertFirstButtonReturn,  // confirm second reload (will throw)
      .alertFirstButtonReturn   // confirm third reload (will succeed)
    ]

    let editor = AppearanceSettings(
      draft: .init(transparency: 25),
      authored: .init(transparency: 30),
      presets: presets,
      profiles: .init(),
      chinese: false,
      preview: { _ in },
      save: { _, _ in
        if shouldFailSave {
          throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged
        }
      }
    )
    editor.confirmSheetPresenter = { _, _, completion in
      completion(confirmResponses.removeFirst())
    }

    let window = editor.showToolWindow(.init(
      themeName: "Gothic Void Crusade",
      isLiveConnected: true,
      onReload: {
        reloadCalls += 1
        if shouldFailReload { throw CocoaError(.fileReadCorruptFile) }
        return .init(draft: .init(transparency: 80), profiles: .init(), connectionStatus: .live)
      }
    ))

    let all = descendants(window.contentView!)
    let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    slider.doubleValue = 48
    _ = slider.sendAction(slider.action!, to: slider.target)

    let saveButton = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.save" }!
    saveButton.performClick(nil)

    // Conflict keeps window open and retains unsaved draft 48
    precondition(editor.isOpen)
    precondition(editor.currentDraft.transparency == 48)
    let alertMsg = all.compactMap { $0 as? NSTextField }.first { $0.accessibilityIdentifier() == "appearance-tool.alert-message" }!
    precondition(alertMsg.stringValue.contains("Settings changed elsewhere"))

    let reloadBtn = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.reload" }!
    precondition(!reloadBtn.isHidden)

    // 1. Click Reload while dirty -> user cancels confirmation -> onReload NOT called, draft intact
    reloadBtn.performClick(nil)
    precondition(reloadCalls == 0)
    precondition(editor.currentDraft.transparency == 48)

    // 2. Click Reload -> user confirms -> onReload throws -> draft & baseline preserved!
    reloadBtn.performClick(nil)
    precondition(reloadCalls == 1)
    precondition(editor.currentDraft.transparency == 48)
    precondition(editor.hasUnsavedChanges)

    // 3. Click Reload -> user confirms -> onReload succeeds -> baseline & draft replaced cleanly!
    shouldFailReload = false
    reloadBtn.performClick(nil)
    precondition(reloadCalls == 2)
    precondition(editor.currentDraft.transparency == 80)
    precondition(!editor.hasUnsavedChanges)

    shouldFailSave = false
    editor.closeImmediately(revertPreview: false)
  }

  @MainActor
  private static func testRequestCloseContract(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var failSave = true
    var closeCount = 0
    var previewed: [ThemeTransparencyPreferences.Entry] = []
    var sheetDecision: NSApplication.ModalResponse = .alertThirdButtonReturn // Continue Editing

    let editor = AppearanceSettings(
      draft: .init(transparency: 20),
      authored: .init(transparency: 30),
      presets: presets,
      profiles: .init(),
      chinese: false,
      preview: { previewed.append($0) },
      save: { _, _ in
        if failSave { throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged }
      }
    )
    editor.confirmSheetPresenter = { _, _, completion in completion(sheetDecision) }

    let window = editor.showToolWindow(.init(
      themeName: "Gothic Void Crusade",
      isLiveConnected: true,
      onClose: { _ in closeCount += 1 }
    ))

    let all = descendants(window.contentView!)
    let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    slider.doubleValue = 51
    _ = slider.sendAction(slider.action!, to: slider.target)

    // Cancel close -> returns false, stays open, onClose not fired
    var res1: Bool?
    editor.requestClose { res1 = $0 }
    precondition(res1 == false)
    precondition(editor.isOpen)
    precondition(closeCount == 0)

    // Save on close fails -> returns false, stays open, onClose not fired
    sheetDecision = .alertFirstButtonReturn
    var res2: Bool?
    editor.requestClose { res2 = $0 }
    precondition(res2 == false)
    precondition(editor.isOpen)
    precondition(closeCount == 0)

    // Discard on close -> rolls back preview to 20, closes, onClose fires ONCE, returns true
    sheetDecision = .alertSecondButtonReturn
    var res3: Bool?
    editor.requestClose { res3 = $0 }
    precondition(res3 == true)
    precondition(!editor.isOpen)
    precondition(closeCount == 1)
    precondition(previewed.last?.transparency == 20)

    // Now test Save-succeeds-on-close path
    failSave = false
    var closeCount2 = 0
    let editor2 = AppearanceSettings(
      draft: .init(transparency: 20),
      authored: .init(transparency: 30),
      presets: presets,
      profiles: .init(),
      chinese: false,
      preview: { _ in },
      save: { _, _ in }
    )
    editor2.confirmSheetPresenter = { _, _, completion in completion(.alertFirstButtonReturn) }
    let w2 = editor2.showToolWindow(.init(
      themeName: "Gothic Void Crusade",
      isLiveConnected: false,
      onClose: { saved in
        precondition(saved == true)
        closeCount2 += 1
      }
    ))
    let s2 = descendants(w2.contentView!).compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    s2.doubleValue = 66
    _ = s2.sendAction(s2.action!, to: s2.target)
    var res4: Bool?
    editor2.requestClose { res4 = $0 }
    precondition(res4 == true)
    precondition(!editor2.isOpen)
    precondition(closeCount2 == 1)
  }

  @MainActor
  private static func testOfflineTruthfulStatusAndWorkspaceIntegration(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("appearance-tool-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }

    let prefsURL = temp.appendingPathComponent("theme-preferences.json")
    var prefs = ThemeTransparencyPreferences()
    prefs.themes["gothic"] = .init(transparency: 33)
    try prefs.write(to: prefsURL)
    let baselineBytes = try Data(contentsOf: prefsURL)

    let session = try NativeAppearanceWorkspaceSession(url: prefsURL, themeID: "gothic", presets: presets)
    var sessionEnded = false
    let editor = AppearanceSettings(
      draft: session.initialDraft,
      authored: .init(transparency: 30),
      presets: presets,
      profiles: session.initialProfiles,
      chinese: false,
      preview: { try session.preview($0) },
      save: { try session.save($0, profiles: $1) }
    )
    let window = editor.showToolWindow(.init(
      themeName: "Gothic Void Crusade",
      isLiveConnected: session.supportsLivePreview,
      onClose: { _ in
        session.end()
        sessionEnded = true
      }
    ))

    precondition(!editor.isLiveConnected)
    let all = descendants(window.contentView!)
    let status = all.compactMap { $0 as? NSTextField }.first { $0.accessibilityIdentifier() == "appearance-tool.status" }!
    precondition(status.stringValue == "Offline", "Must never claim live preview when isLiveConnected=false; got \(status.stringValue)")

    // Preview does NOT write to disk
    let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
    slider.doubleValue = 47
    _ = slider.sendAction(slider.action!, to: slider.target)
    let afterPreviewBytes = try Data(contentsOf: prefsURL)
    precondition(afterPreviewBytes == baselineBytes)
    precondition(status.stringValue == "Unsaved")

    // Save writes to disk and advances baseline
    let saveBtn = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.save" }!
    saveBtn.performClick(nil)
    let savedTransparency = try ThemeTransparencyPreferences.read(from: prefsURL).themes["gothic"]?.transparency
    precondition(savedTransparency == 47)
    precondition(status.stringValue == "Saved")

    editor.closeImmediately(revertPreview: false)
    precondition(sessionEnded)
  }

  @MainActor
  private static func testAllSectionsAndControlsAccessible(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var overrides = ThemeTransparencyPreferences.AppearanceOverrides()
    overrides.shell = .dark
    overrides.overlayColor = "#112233"
    overrides.overlayOpacity = 28
    overrides.composerColor = "#1C1A18"
    overrides.composerBlur = 18
    overrides.menuBlur = 20
    overrides.accentColor = "#C8A55A"

    var surfaces = ThemeTransparencyPreferences.Surfaces()
    surfaces.sidebar = 45
    surfaces.composer = 52

    let entry = ThemeTransparencyPreferences.Entry(
      transparency: 40,
      surfaceTransparency: surfaces,
      transparencyEnabled: true,
      followTheme: false,
      appearanceOverrides: overrides
    )

    var latestPreview: ThemeTransparencyPreferences.Entry?
    let editor = AppearanceSettings(
      draft: entry,
      authored: .init(transparency: 30),
      presets: presets,
      profiles: .init(),
      chinese: true,
      preview: { latestPreview = $0 },
      save: { _, _ in }
    )
    let window = editor.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: true))
    let all = descendants(window.contentView!)

    // Expand all 3 sections and verify every section opens cleanly
    for section in AppearanceSettings.AdvancedSection.allCases {
      let header = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.section.\(section.rawValue)" }!
      header.performClick(nil)
      precondition(editor.isSectionExpanded(section))
    }

    // Switch shell segmented control to Light (index 2)
    let seg = all.compactMap { $0 as? NSSegmentedControl }.first { $0.accessibilityIdentifier() == "appearance-tool.shell" }!
    seg.selectedSegment = 2
    _ = seg.sendAction(seg.action!, to: seg.target)
    precondition(latestPreview?.appearanceOverrides?.shell == .light)

    editor.closeImmediately(revertPreview: false)
  }

  @MainActor
  private static func testConnectsOnOpenWithoutEdits(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    for fail in [false, true] {
      var previews = 0
      var saves = 0
      let initial = ThemeTransparencyPreferences.Entry(transparency: 41)
      let editor = AppearanceSettings(draft: initial, authored: .init(), presets: presets,
        profiles: .init(), chinese: false,
        preview: { entry in
          previews += 1
          precondition(entry == initial)
          if fail { throw CocoaError(.fileWriteUnknown) }
        }, save: { _, _ in saves += 1 })
      let window = editor.showToolWindow(.init(themeName: "Connect on open", connectionStatus: .reconnecting))
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
      precondition(previews == 1 && saves == 0 && !editor.hasUnsavedChanges, "fail=\(fail) previews=\(previews) saves=\(saves) dirty=\(editor.hasUnsavedChanges) open=\(editor.isOpen)")
      precondition(editor.isLiveConnected == !fail)
      if fail {
        let retry = descendants(window.contentView!).compactMap { $0 as? NSButton }.first {
          $0.accessibilityIdentifier() == "appearance-tool.reload"
        }!
        precondition(!retry.isHidden && retry.title == "Retry Preview")
      }
      editor.closeImmediately(revertPreview: false)
    }
  }

  @MainActor
  private static func testWallpaperAndRetryPreserveDraft(
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var latest: ThemeTransparencyPreferences.Entry?
    var saved: ThemeTransparencyPreferences.Entry?
    var failPreview = true
    var reloads = 0
    let editor = AppearanceSettings(draft: .init(), authored: .init(), presets: presets,
      profiles: .init(), chinese: false,
      preview: { entry in
        latest = entry
        if failPreview { throw CocoaError(.fileWriteUnknown) }
      }, save: { entry, _ in saved = entry })
    let window = editor.showToolWindow(.init(themeName: "Composition", connectionStatus: .live,
      onReload: { reloads += 1; return .init(draft: .init(), profiles: .init()) }))
    editor.setSectionExpanded(.wallpaper, expanded: true)
    window.contentView!.layoutSubtreeIfNeeded()
    let all = descendants(window.contentView!)
    for (label, value) in [("Horizontal position", 20.0), ("Vertical position", 80.0), ("Wallpaper zoom", 150.0)] {
      let slider = all.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == label }!
      precondition(!slider.isHiddenOrHasHiddenAncestor && slider.frame.height > 0)
      if label == "Wallpaper zoom" { precondition(slider.minValue == 100 && slider.maxValue == 200) }
      slider.doubleValue = value
      _ = slider.sendAction(slider.action!, to: slider.target)
    }
    precondition(saved == nil && editor.hasUnsavedChanges)
    precondition(editor.currentDraft.appearanceOverrides?.imageFocusX == 20)
    precondition(editor.currentDraft.appearanceOverrides?.imageFocusY == 80)
    precondition(editor.currentDraft.appearanceOverrides?.imageZoom == 150)
    editor.updateConnectionStatus(.disconnected("Disconnected"))
    failPreview = false
    let retry = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.reload" }!
    precondition(retry.title == "Retry Preview")
    retry.performClick(nil)
    precondition(reloads == 0, "Retry must not reload disk or discard draft")
    precondition(latest == editor.currentDraft && editor.hasUnsavedChanges)
    editor.updateConnectionStatus(.live)
    let save = all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.save" }!
    save.performClick(nil)
    precondition(saved?.appearanceOverrides?.imageZoom == 150 && !editor.hasUnsavedChanges)
    editor.closeImmediately(revertPreview: false)
  }

  @MainActor
  private static func captureWindow(_ window: NSWindow, to url: URL, dark: Bool, size: NSSize) throws {
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.setContentSize(size)
    guard let root = window.contentView else { throw CocoaError(.fileWriteUnknown) }
    root.layoutSubtreeIfNeeded()
    guard let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) else {
      throw CocoaError(.fileWriteUnknown)
    }
    root.cacheDisplay(in: root.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else {
      throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: url)
  }

  @MainActor
  private static func captureScreenshots(
    to dir: URL,
    presets: [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry]
  ) throws {
    var overrides = ThemeTransparencyPreferences.AppearanceOverrides()
    overrides.shell = .dark
    overrides.overlayColor = "#181512"
    overrides.overlayOpacity = 26
    overrides.composerColor = "#1A1714"
    overrides.composerBlur = 18
    overrides.menuTransparency = 36
    overrides.menuBlur = 22
    overrides.borderOpacity = 32
    overrides.accentColor = "#C8A55A"
    overrides.textColor = "#F3EAD7"

    var surfaces = ThemeTransparencyPreferences.Surfaces()
    surfaces.sidebar = 44
    surfaces.composer = 52

    let richEntry = ThemeTransparencyPreferences.Entry(
      transparency: 42,
      surfaceTransparency: surfaces,
      transparencyEnabled: true,
      followTheme: false,
      appearanceOverrides: overrides
    )

    var profiles = ThemeTransparencyPreferences.AppearanceProfiles()
    profiles.profiles["Focus Dark"] = richEntry
    profiles.selected = "Focus Dark"

    // 1. Light EN default (restrained collapsed advanced sections, Live)
    do {
      let editor = AppearanceSettings(
        draft: richEntry, authored: .init(transparency: 30), presets: presets, profiles: profiles, chinese: false,
        preview: { _ in }, save: { _, _ in }
      )
      let w = editor.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: true))
      try captureWindow(w, to: dir.appendingPathComponent("tool-light-en-default.png"),
                        dark: false, size: NSSize(width: 340, height: 428))
      editor.closeImmediately(revertPreview: false)
    }

    // 2. Dark ZH default (collapsed advanced sections with badges, Live)
    do {
      let editor = AppearanceSettings(
        draft: richEntry, authored: .init(transparency: 30), presets: presets, profiles: profiles, chinese: true,
        preview: { _ in }, save: { _, _ in }
      )
      let w = editor.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: true, floating: true))
      try captureWindow(w, to: dir.appendingPathComponent("tool-dark-zh-default.png"),
                        dark: true, size: NSSize(width: 340, height: 428))
      editor.closeImmediately(revertPreview: false)
    }

    // 3. Dark ZH expanded (Glass & Borders + Text & Accent disclosed)
    do {
      let editor = AppearanceSettings(
        draft: richEntry, authored: .init(transparency: 30), presets: presets, profiles: profiles, chinese: true,
        preview: { _ in }, save: { _, _ in }
      )
      let w = editor.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: true))
      editor.setSectionExpanded(.glass, expanded: true)
      editor.setSectionExpanded(.colors, expanded: true)
      try captureWindow(w, to: dir.appendingPathComponent("tool-dark-zh-expanded.png"),
                        dark: true, size: NSSize(width: 340, height: 680))
      editor.closeImmediately(revertPreview: false)
    }

    // 4. Light ZH minimum compact size (316 x 380)
    do {
      let editor = AppearanceSettings(
        draft: richEntry, authored: .init(transparency: 30), presets: presets, profiles: profiles, chinese: true,
        preview: { _ in }, save: { _, _ in }
      )
      let w = editor.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: true))
      try captureWindow(w, to: dir.appendingPathComponent("tool-light-zh-compact.png"),
                        dark: false, size: NSSize(width: 316, height: 380))
      editor.closeImmediately(revertPreview: false)
    }

    // 5. Dark EN external conflict strip + Reload + Unsaved state
    do {
      let editor = AppearanceSettings(
        draft: richEntry, authored: .init(transparency: 30), presets: presets, profiles: profiles, chinese: false,
        preview: { _ in },
        save: { _, _ in throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged }
      )
      let w = editor.showToolWindow(.init(
        themeName: "Gothic Void Crusade",
        isLiveConnected: true,
        onReload: { AppearanceSettings.ReloadSnapshot(draft: richEntry, profiles: profiles, connectionStatus: .live) }
      ))
      let all = descendants(w.contentView!)
      let slider = all.compactMap { $0 as? NSSlider }.first!
      slider.doubleValue = 58
      _ = slider.sendAction(slider.action!, to: slider.target)
      all.compactMap { $0 as? NSButton }.first { $0.accessibilityIdentifier() == "appearance-tool.save" }!.performClick(nil)
      try captureWindow(w, to: dir.appendingPathComponent("tool-dark-en-conflict.png"),
                        dark: true, size: NSSize(width: 340, height: 444))
      editor.closeImmediately(revertPreview: false)
    }

    // 6. Light EN Offline mode (isLiveConnected: false)
    do {
      let editor = AppearanceSettings(
        draft: .init(), authored: .init(transparency: 30), presets: presets, profiles: .init(), chinese: false,
        preview: { _ in }, save: { _, _ in }
      )
      let w = editor.showToolWindow(.init(themeName: "Gothic Void Crusade", isLiveConnected: false))
      try captureWindow(w, to: dir.appendingPathComponent("tool-light-en-offline.png"),
                        dark: false, size: NSSize(width: 340, height: 428))
      editor.closeImmediately(revertPreview: false)
    }
  }
}
