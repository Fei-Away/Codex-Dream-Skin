import AppKit
import DreamSkinCore

@MainActor
private enum InspectorTone {
  static func isDark(_ appearance: NSAppearance) -> Bool {
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
  }

  static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in isDark(appearance) ? dark : light }
  }

  static let hairline = dynamic(
    light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09),
    dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.11)
  )
  static let hoverFill = dynamic(
    light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.045),
    dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.07)
  )
  static let errorBackground = dynamic(
    light: NSColor(srgbRed: 0.84, green: 0.16, blue: 0.16, alpha: 0.09),
    dark: NSColor(srgbRed: 1.0, green: 0.36, blue: 0.34, alpha: 0.14)
  )
  static let errorInk = dynamic(
    light: NSColor(srgbRed: 0.72, green: 0.12, blue: 0.14, alpha: 1),
    dark: NSColor(srgbRed: 1.0, green: 0.48, blue: 0.45, alpha: 1)
  )
  static let liveDot = dynamic(
    light: NSColor(srgbRed: 0.15, green: 0.66, blue: 0.30, alpha: 1),
    dark: NSColor(srgbRed: 0.24, green: 0.82, blue: 0.44, alpha: 1)
  )
  static let dirtyDot = dynamic(
    light: NSColor(srgbRed: 0.85, green: 0.50, blue: 0.05, alpha: 1),
    dark: NSColor(srgbRed: 1.0, green: 0.68, blue: 0.22, alpha: 1)
  )
}

@MainActor
private final class FlippedRowView: NSView {
  override var isFlipped: Bool { true }
}

@MainActor
private final class InspectorChromeView: NSView {
  var fillColor: NSColor = .windowBackgroundColor { didSet { needsDisplay = true } }
  var topHairline = false { didSet { needsDisplay = true } }
  var bottomHairline = false { didSet { needsDisplay = true } }
  var onCommandSave: (() -> Void)?
  override var isFlipped: Bool { true }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if let onCommandSave,
       event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
       event.charactersIgnoringModifiers?.lowercased() == "s" {
      onCommandSave()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  override func draw(_ dirtyRect: NSRect) {
    fillColor.setFill()
    bounds.fill()
    InspectorTone.hairline.setFill()
    if topHairline { NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill() }
    if bottomHairline { NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill() }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class InspectorDotView: NSView {
  var dotColor: NSColor = .tertiaryLabelColor { didSet { needsDisplay = true } }

  override func draw(_ dirtyRect: NSRect) {
    let inset = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard inset.width > 0, inset.height > 0 else { return }
    dotColor.setFill()
    NSBezierPath(ovalIn: inset).fill()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class DisclosureHeaderButton: NSButton {
  var isExpanded = false { didSet { updateVisuals() } }
  var sectionTitle = "" { didSet { titleLabel.stringValue = sectionTitle; updateAccessibility() } }
  var badgeText = "" {
    didSet {
      badgeLabel.stringValue = badgeText
      badgeLabel.isHidden = badgeText.isEmpty
      needsLayout = true
      updateAccessibility()
    }
  }
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?
  private let chevronView = NSImageView()
  private let titleLabel = NSTextField(labelWithString: "")
  private let badgeLabel = NSTextField(labelWithString: "")

  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    isBordered = false
    title = ""
    focusRingType = .exterior
    setButtonType(.momentaryChange)

    chevronView.imageScaling = .scaleProportionallyDown
    chevronView.contentTintColor = .secondaryLabelColor
    addSubview(chevronView)

    titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
    titleLabel.textColor = .labelColor
    titleLabel.lineBreakMode = .byTruncatingTail
    addSubview(titleLabel)

    badgeLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    badgeLabel.textColor = .secondaryLabelColor
    badgeLabel.alignment = .right
    badgeLabel.isHidden = true
    addSubview(badgeLabel)

    updateVisuals()
  }

  required init?(coder: NSCoder) { nil }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }

  override func layout() {
    super.layout()
    let h = bounds.height
    chevronView.frame = NSRect(x: 16, y: floor((h - 11) / 2), width: 11, height: 11)
    let badgeW: CGFloat = badgeLabel.isHidden ? 0 : ceil(badgeLabel.intrinsicContentSize.width) + 6
    let rightX = bounds.width - 16
    if !badgeLabel.isHidden {
      badgeLabel.frame = NSRect(x: rightX - badgeW, y: floor((h - 15) / 2), width: badgeW, height: 15)
    }
    let titleX: CGFloat = 33
    let titleRight = badgeLabel.isHidden ? rightX : badgeLabel.frame.minX - 6
    titleLabel.frame = NSRect(x: titleX, y: floor((h - 16) / 2), width: max(40, titleRight - titleX), height: 16)
  }

  override func draw(_ dirtyRect: NSRect) {
    if hovered {
      InspectorTone.hoverFill.setFill()
      bounds.fill()
    }
    InspectorTone.hairline.setFill()
    NSRect(x: 16, y: 0, width: max(0, bounds.width - 32), height: 1).fill()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  private func updateVisuals() {
    let symbol = isExpanded ? "chevron.down" : "chevron.right"
    let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
    chevronView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    updateAccessibility()
  }

  private func updateAccessibility() {
    let combined = badgeText.isEmpty ? sectionTitle : "\(sectionTitle) (\(badgeText))"
    setAccessibilityLabel(combined)
    setAccessibilityExpanded(isExpanded)
  }
}

@MainActor
private final class InspectorResetButton: NSButton {
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    isBordered = false
    title = ""
    setButtonType(.momentaryChange)
    let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .medium)
    image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    contentTintColor = .tertiaryLabelColor
  }

  required init?(coder: NSCoder) { nil }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) {
    hovered = true
    contentTintColor = .labelColor
  }

  override func mouseExited(with event: NSEvent) {
    hovered = false
    contentTintColor = .tertiaryLabelColor
  }

  override func draw(_ dirtyRect: NSRect) {
    if hovered {
      InspectorTone.hoverFill.setFill()
      NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
    }
    super.draw(dirtyRect)
  }
}

@MainActor
final class AppearanceSettings: NSObject, NSTextFieldDelegate, NSWindowDelegate {
  typealias Preferences = ThemeTransparencyPreferences
  typealias Entry = Preferences.Entry
  typealias Overrides = Preferences.AppearanceOverrides
  typealias Preset = Preferences.AppearancePreset
  typealias Profiles = Preferences.AppearanceProfiles
  typealias Shell = Preferences.AppearanceShell

  enum ConnectionStatus: Equatable {
    case live
    case offline
    case reconnecting
    case disconnected(String)
  }

  struct ReloadSnapshot {
    var draft: Entry
    var profiles: Profiles
    var connectionStatus: ConnectionStatus?

    init(draft: Entry, profiles: Profiles, connectionStatus: ConnectionStatus? = nil) {
      self.draft = draft
      self.profiles = profiles
      self.connectionStatus = connectionStatus
    }
  }

  struct NonModalConfiguration {
    var themeName: String
    var connectionStatus: ConnectionStatus
    var floating: Bool
    var onReload: (() throws -> ReloadSnapshot)?
    var onClose: ((Bool) -> Void)?

    init(themeName: String = "",
         connectionStatus: ConnectionStatus = .offline,
         floating: Bool = false,
         onReload: (() throws -> ReloadSnapshot)? = nil,
         onClose: ((Bool) -> Void)? = nil) {
      self.themeName = themeName
      self.connectionStatus = connectionStatus
      self.floating = floating
      self.onReload = onReload
      self.onClose = onClose
    }

    init(themeName: String = "",
         isLiveConnected: Bool,
         floating: Bool = false,
         onReload: (() throws -> ReloadSnapshot)? = nil,
         onClose: ((Bool) -> Void)? = nil) {
      self.init(themeName: themeName,
                connectionStatus: isLiveConnected ? .live : .offline,
                floating: floating,
                onReload: onReload,
                onClose: onClose)
    }
  }

  enum AdvancedSection: Int, CaseIterable {
    case surfaces = 0
    case glass = 1
    case colors = 2
    case wallpaper = 3
  }

  private enum Choice: Equatable {
    case custom
    case preset(Preset)
    case profile(String)
  }

  private enum SectionBucket {
    case common
    case advanced(AdvancedSection)
  }

  private struct ColorRow {
    let bucket: SectionBucket
    let key: WritableKeyPath<Overrides, String?>
    let fallback: String
    let container: NSView
    let caption: NSTextField
    let hexLabel: NSTextField
    let well: NSColorWell
    let toggle: NSSwitch
  }

  private struct NumberRow {
    let bucket: SectionBucket
    let unit: String
    let read: (Entry) -> Double?
    let write: (inout Entry, Double?) -> Void
    let fallback: (Entry) -> Double?
    let defaultValue: Double
    let isAreaTransparency: Bool
    let keepsTransparency: Bool
    let container: NSView
    let caption: NSTextField
    let slider: NSSlider
    let input: NSTextField
    let unitLabel: NSTextField
    let resetButton: InspectorResetButton
  }

  private final class FormDocument: NSView {
    override var isFlipped: Bool { true }
  }

  private enum PresentationMode {
    case modal
    case nonModal
  }

  // Mutable host hooks (initialized from init / showToolWindow; can be rebound by parent if needed)
  var onPreview: ((Entry) throws -> Void)?
  var onPreviewAsync: ((Entry, @escaping (Result<Void, Error>) -> Void) -> Void)?
  private var previewGeneration = 0
  private var previewPending = false
  var onSave: ((Entry, Profiles) throws -> Void)?
  var onReload: (() throws -> ReloadSnapshot)?
  var onClose: ((Bool) -> Void)?
  var confirmSheetPresenter: ((NSAlert, NSWindow, @escaping (NSApplication.ModalResponse) -> Void) -> Void)?

  var toolWindow: NSWindow? { editorWindow }
  var isOpen: Bool { editorWindow?.isVisible == true }
  var isLiveConnected: Bool { connectionStatus == .live }
  var hasUnsavedChanges: Bool { draft != initialDraft || profiles != initialProfiles }
  var currentDraft: Entry { draft }
  var currentProfiles: Profiles { profiles }
  var isFloating: Bool {
    get { floatingEnabled }
    set {
      floatingEnabled = newValue
      updateFloatingState()
    }
  }

  private let chinese: Bool
  private let authored: Entry
  private let presets: [Preset: Entry]
  private var initialDraft: Entry
  private var initialProfiles: Profiles
  private var draft: Entry
  private var profiles: Profiles

  private var mode: PresentationMode = .modal
  private var themeName = ""
  private var connectionStatus: ConnectionStatus = .offline
  private var floatingEnabled = false
  private var savedAnyChange = false
  private var savedResult = false
  private var suppressNumberEditing = false
  private var closingConfirmed = false
  private var isBuilt = false

  private var editorWindow: NSWindow?
  private let rootView = InspectorChromeView()
  private let headerBar = InspectorChromeView()
  private let presetPicker = NSPopUpButton()
  private let profileMenuButton = NSButton()
  private let pinButton = NSButton()

  private let scroll = NSScrollView()
  private let document = FormDocument()

  private let shellCaption = NSTextField(labelWithString: "")
  private let shellSegment = NSSegmentedControl()

  private let transparencyModeRow = FlippedRowView()
  private let transparencyToggle = NSSwitch()
  private let transparencyCaption = NSTextField(labelWithString: "")
  private let followThemeRow = FlippedRowView()
  private let followThemeToggle = NSSwitch()
  private let followThemeCaption = NSTextField(labelWithString: "")

  private var sectionHeaders: [AdvancedSection: DisclosureHeaderButton] = [:]
  private var expandedSections: Set<AdvancedSection> = []

  private var colors: [ColorRow] = []
  private var numbers: [NumberRow] = []

  private let alertBar = InspectorChromeView()
  private let alertLabel = NSTextField(wrappingLabelWithString: "")
  private let alertReloadButton = NSButton()
  private var activeAlertMessage: String?
  private var offlineReason: String?
  private var canOpenCodex = false
  private var connectingPreview = false
  var onOpenCodex: (() -> Void)?

  private let footerBar = InspectorChromeView()
  private let statusDot = InspectorDotView()
  private let statusText = NSTextField(labelWithString: "")
  private let secondaryButton = NSButton()
  private let primaryButton = NSButton()

  private let defaultWidth: CGFloat = 340
  private let defaultHeight: CGFloat = 428
  private let minWidth: CGFloat = 316
  private let minHeight: CGFloat = 380
  private let maxWidth: CGFloat = 480
  private let maxHeight: CGFloat = 960

  init(draft: Entry, authored: Entry, presets: [Preset: Entry], profiles: Profiles, chinese: Bool,
       preview: @escaping (Entry) throws -> Void, save: @escaping (Entry, Profiles) throws -> Void) {
    self.draft = draft
    self.initialDraft = draft
    self.initialProfiles = profiles
    self.authored = authored
    self.presets = presets
    self.profiles = profiles
    self.chinese = chinese
    self.onPreview = preview
    self.onSave = save
    super.init()
  }

  // MARK: - Legacy Modal Entry Point (Preserved for existing callers & tests)

  func edit() -> Bool {
    mode = .modal
    themeName = ""
    connectionStatus = .live
    floatingEnabled = false
    savedResult = false
    savedAnyChange = false
    activeAlertMessage = nil
    closingConfirmed = false

    let window = ensureWindow()
    configureWindowForMode(window)
    loadControls()
    if presets.isEmpty {
      showErrorAlert(label("Presets are unavailable. Custom settings are still editable.",
                           "暂时无法读取预设，仍可编辑自定义设置。"))
    }

    let panel = NSColorPanel.shared
    let wasModal = panel.worksWhenModal
    panel.worksWhenModal = true
    defer {
      deactivateColorWells()
      panel.orderOut(nil)
      panel.worksWhenModal = wasModal
      window.orderOut(nil)
      editorWindow = nil
    }

    window.center()
    window.makeFirstResponder(nil)
    NSApp.runModal(for: window)
    return savedResult
  }

  // MARK: - Standalone Non-Modal Tool Window Entry Point

  @discardableResult
  func showToolWindow(_ configuration: NonModalConfiguration = .init()) -> NSWindow {
    mode = .nonModal
    themeName = configuration.themeName
    connectionStatus = configuration.connectionStatus
    floatingEnabled = configuration.floating
    if let onReload = configuration.onReload { self.onReload = onReload }
    if let onClose = configuration.onClose { self.onClose = onClose }
    savedAnyChange = false
    closingConfirmed = false
    activeAlertMessage = nil

    let window = ensureWindow()
    configureWindowForMode(window)
    loadControls()
    if presets.isEmpty {
      showErrorAlert(label("Presets are unavailable. Custom settings are still editable.",
                           "暂时无法读取预设，仍可编辑自定义设置。"))
    }
    if case .disconnected(let reason) = connectionStatus {
      showErrorAlert(reason.isEmpty ? defaultDisconnectMessage : reason)
    }

    positionToolWindowIfNeeded(window)
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(nil)
    scheduleInitialPreviewConnection()
    return window
  }

  private func positionToolWindowIfNeeded(_ window: NSWindow) {
    let autosaveName = NSWindow.FrameAutosaveName("DreamSkinAppearanceToolWindow")
    if window.frameAutosaveName != autosaveName {
      let restored = window.setFrameUsingName(autosaveName)
      window.setFrameAutosaveName(autosaveName)
      let screenFrame = (NSApp.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
        ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
      let frame = window.frame
      let onScreen = screenFrame.intersects(frame.insetBy(dx: 24, dy: 24))
      let atOriginFallback = frame.origin.x <= 4 && frame.origin.y <= 4
      if !restored || !onScreen || atOriginFallback {
        let w = frame.width
        let h = frame.height
        let x = max(screenFrame.minX + 24, screenFrame.maxX - w - 36)
        let y = floor(screenFrame.midY - h / 2)
        window.setFrameOrigin(NSPoint(x: x, y: max(screenFrame.minY + 24, y)))
      }
    }
  }

  func connectLivePreviewIfNeeded() { scheduleInitialPreviewConnection() }

  func updateOfflineContext(_ message: String?, canOpenCodex: Bool) {
    offlineReason = message
    self.canOpenCodex = canOpenCodex
    updateFooterAndTitle()
    layoutRoot()
  }

  private func scheduleInitialPreviewConnection() {
    guard !connectingPreview, case .reconnecting = connectionStatus else { return }
    connectingPreview = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      guard self.isOpen, case .reconnecting = self.connectionStatus else { self.connectingPreview = false; return }
      if self.onPreviewAsync != nil {
        _ = self.apply(self.draft)
        return
      }
      defer { self.connectingPreview = false }
      if self.apply(self.draft) {
        if case .reconnecting = self.connectionStatus { self.updateConnectionStatus(.live) }
      } else if case .reconnecting = self.connectionStatus {
        self.updateConnectionStatus(.disconnected(self.defaultDisconnectMessage))
      }
    }
  }

  func updateConnectionStatus(_ status: ConnectionStatus) {
    if status == .offline {
      previewGeneration += 1
      previewPending = false
      connectingPreview = false
      primaryButton.isEnabled = true
    }
    if case .disconnected(let previous) = connectionStatus, activeAlertMessage == previous {
      activeAlertMessage = nil
    }
    connectionStatus = status
    switch status {
    case .disconnected(let reason):
      showErrorAlert(reason.isEmpty ? defaultDisconnectMessage : reason)
    case .live, .offline, .reconnecting:
      if activeAlertMessage == defaultDisconnectMessage {
        clearErrorAlert()
      }
    }
    updateFooterAndTitle()
    layoutRoot()
  }

  func reload(draft: Entry, profiles: Profiles, themeName: String? = nil,
              connectionStatus: ConnectionStatus? = nil) {
    self.draft = draft
    self.initialDraft = draft
    self.profiles = profiles
    self.initialProfiles = profiles
    if let themeName { self.themeName = themeName }
    if let connectionStatus { self.connectionStatus = connectionStatus }
    clearErrorAlert()
    buildProfileMenu()
    loadControls()
    updateFooterAndTitle()
    scheduleInitialPreviewConnection()
  }

  func showExternalConflict(_ message: String? = nil) {
    let text = message ?? label("Settings changed elsewhere. Reload or reopen to sync.",
                                "设置已在其他位置更改，请重新加载或重开窗口。")
    showErrorAlert(text)
  }

  func setSectionExpanded(_ section: AdvancedSection, expanded: Bool) {
    if expanded { expandedSections.insert(section) }
    else { expandedSections.remove(section) }
    sectionHeaders[section]?.isExpanded = expanded
    layoutDocument()
  }

  func isSectionExpanded(_ section: AdvancedSection) -> Bool {
    expandedSections.contains(section)
  }

  func requestClose(completion: @escaping (Bool) -> Void) {
    guard let window = editorWindow, window.isVisible else {
      completion(true)
      return
    }
    if !hasUnsavedChanges {
      closeImmediately(revertPreview: false)
      completion(true)
      return
    }
    presentUnsavedCloseSheet(on: window) { [weak self] shouldClose in
      guard let self else { completion(false); return }
      if shouldClose {
        self.closingConfirmed = true
        self.finalizeNonModalClose()
      }
      completion(shouldClose)
    }
  }

  func closeImmediately(revertPreview: Bool = true) {
    if revertPreview && hasUnsavedChanges {
      _ = try? onPreview?(initialDraft)
      draft = initialDraft
      profiles = initialProfiles
    }
    closingConfirmed = true
    if mode == .modal {
      savedResult = false
      if NSApp.modalWindow === editorWindow {
        NSApp.stopModal(withCode: .cancel)
      }
    } else {
      finalizeNonModalClose()
    }
  }

  // MARK: - NSWindowDelegate

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard mode == .nonModal else { return true }
    if closingConfirmed || !hasUnsavedChanges {
      return true
    }
    presentUnsavedCloseSheet(on: sender) { [weak self] shouldClose in
      guard let self, shouldClose else { return }
      self.closingConfirmed = true
      self.finalizeNonModalClose()
    }
    return false
  }

  func windowWillClose(_ notification: Notification) {
    if mode == .modal {
      if NSApp.modalWindow === editorWindow {
        NSApp.stopModal(withCode: .cancel)
      }
      return
    }
    finalizeNonModalClose(orderOut: false)
  }

  func windowDidResize(_ notification: Notification) {
    layoutRoot()
  }

  private func finalizeNonModalClose(orderOut: Bool = true) {
    guard let window = editorWindow else { return }
    deactivateColorWells()
    editorWindow = nil
    if orderOut { window.orderOut(nil) }
    let callback = onClose
    onClose = nil
    callback?(savedAnyChange)
  }

  private func deactivateColorWells() {
    colors.forEach { $0.well.deactivate() }
  }

  // MARK: - Window & View Construction

  private func ensureWindow() -> NSWindow {
    if let existing = editorWindow { return existing }
    let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: defaultWidth, height: defaultHeight),
                          styleMask: style, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: minWidth, height: minHeight)
    window.maxSize = NSSize(width: maxWidth, height: maxHeight)
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.delegate = self
    window.setAccessibilityIdentifier("appearance-settings.window")

    if !isBuilt {
      buildViews()
      isBuilt = true
    }

    rootView.frame = NSRect(x: 0, y: 0, width: defaultWidth, height: defaultHeight)
    window.contentView = rootView
    editorWindow = window
    layoutRoot()
    return window
  }

  private func configureWindowForMode(_ window: NSWindow) {
    if mode == .modal {
      window.styleMask = [.titled, .closable, .resizable]
      window.level = .normal
      pinButton.isHidden = true
      secondaryButton.title = label("Cancel", "取消")
      secondaryButton.keyEquivalent = "\u{1b}"
      secondaryButton.isEnabled = true
      primaryButton.title = label("Save", "保存")
      primaryButton.keyEquivalent = "\r"
      primaryButton.keyEquivalentModifierMask = []
    } else {
      window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
      pinButton.isHidden = false
      updateFloatingState()
      secondaryButton.title = label("Revert", "还原")
      secondaryButton.keyEquivalent = ""
      primaryButton.title = label("Save", "保存")
      primaryButton.keyEquivalent = "\r"
      primaryButton.keyEquivalentModifierMask = []
    }
    rootView.onCommandSave = { [weak self] in self?.performSave() }
    buildProfileMenu()
    updateFooterAndTitle()
    layoutRoot()
  }

  private func updateFloatingState() {
    editorWindow?.level = (mode == .nonModal && floatingEnabled) ? .floating : .normal
    let symbol = floatingEnabled ? "pin.fill" : "pin"
    let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
    pinButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    pinButton.contentTintColor = floatingEnabled ? .controlAccentColor : .secondaryLabelColor
    pinButton.state = floatingEnabled ? .on : .off
    let tip = floatingEnabled
      ? label("Unpin from top", "取消置顶")
      : label("Keep above Codex", "置顶于 Codex 上方")
    pinButton.toolTip = tip
    pinButton.setAccessibilityLabel(tip)
  }

  private func buildViews() {
    // 1. Top compact profile bar
    headerBar.bottomHairline = true
    rootView.addSubview(headerBar)

    presetPicker.controlSize = .small
    presetPicker.font = .systemFont(ofSize: 12)
    presetPicker.target = self
    presetPicker.action = #selector(selectPreset(_:))
    presetPicker.setAccessibilityLabel(label("Profile", "外观方案"))
    presetPicker.setAccessibilityIdentifier("appearance-tool.profile-picker")
    headerBar.addSubview(presetPicker)

    profileMenuButton.bezelStyle = .rounded
    profileMenuButton.controlSize = .small
    profileMenuButton.title = ""
    let ellipsisCfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
    profileMenuButton.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: nil)?
      .withSymbolConfiguration(ellipsisCfg)
    profileMenuButton.target = self
    profileMenuButton.action = #selector(openProfileActionsMenu(_:))
    profileMenuButton.toolTip = label("Profile actions", "方案操作")
    profileMenuButton.setAccessibilityLabel(label("Profile actions", "方案操作"))
    profileMenuButton.setAccessibilityIdentifier("appearance-tool.profile-actions")
    headerBar.addSubview(profileMenuButton)

    pinButton.bezelStyle = .rounded
    pinButton.controlSize = .small
    pinButton.title = ""
    pinButton.target = self
    pinButton.action = #selector(toggleFloating)
    pinButton.setAccessibilityIdentifier("appearance-tool.pin")
    headerBar.addSubview(pinButton)

    // 2. Scrollable flat inspector document
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.documentView = document
    rootView.addSubview(scroll)

    buildDocumentControls()

    // 3. Conditional inline alert strip (hidden when normal)
    alertBar.fillColor = InspectorTone.errorBackground
    alertBar.topHairline = true
    alertBar.isHidden = true
    alertBar.setAccessibilityIdentifier("appearance-tool.alert")
    rootView.addSubview(alertBar)

    alertLabel.font = .systemFont(ofSize: 11.5)
    alertLabel.textColor = InspectorTone.errorInk
    alertLabel.maximumNumberOfLines = 3
    alertLabel.lineBreakMode = .byWordWrapping
    alertLabel.setAccessibilityIdentifier("appearance-tool.alert-message")
    alertBar.addSubview(alertLabel)

    alertReloadButton.bezelStyle = .rounded
    alertReloadButton.controlSize = .small
    alertReloadButton.title = label("Reload", "重新加载")
    alertReloadButton.target = self
    alertReloadButton.action = #selector(performReload)
    alertReloadButton.setAccessibilityIdentifier("appearance-tool.reload")
    alertBar.addSubview(alertReloadButton)

    // 4. Compact sticky footer
    footerBar.topHairline = true
    rootView.addSubview(footerBar)

    footerBar.addSubview(statusDot)

    statusText.font = .systemFont(ofSize: 11.5)
    statusText.textColor = .secondaryLabelColor
    statusText.lineBreakMode = .byTruncatingTail
    statusText.setAccessibilityIdentifier("appearance-tool.status")
    footerBar.addSubview(statusText)

    secondaryButton.bezelStyle = .rounded
    secondaryButton.controlSize = .regular
    secondaryButton.target = self
    secondaryButton.action = #selector(performSecondaryAction)
    secondaryButton.setAccessibilityIdentifier("appearance-tool.secondary")
    footerBar.addSubview(secondaryButton)

    primaryButton.bezelStyle = .rounded
    primaryButton.controlSize = .regular
    primaryButton.bezelColor = .controlAccentColor
    primaryButton.target = self
    primaryButton.action = #selector(performSave)
    primaryButton.setAccessibilityIdentifier("appearance-tool.save")
    footerBar.addSubview(primaryButton)
  }

  private func buildDocumentControls() {
    // --- Common Section (always visible, zero cards) ---
    shellCaption.stringValue = label("Appearance", "深浅外观")
    shellCaption.font = .systemFont(ofSize: 12, weight: .medium)
    shellCaption.textColor = .secondaryLabelColor
    document.addSubview(shellCaption)

    shellSegment.segmentCount = 4
    shellSegment.segmentStyle = .rounded
    shellSegment.controlSize = .small
    shellSegment.trackingMode = .selectOne
    shellSegment.segmentDistribution = .fillEqually
    let shellTitles = [
      label("Theme", "主题"),
      label("Auto", "自动"),
      label("Light", "浅色"),
      label("Dark", "深色")
    ]
    for (index, title) in shellTitles.enumerated() {
      shellSegment.setLabel(title, forSegment: index)
    }
    shellSegment.setAccessibilityLabel(label("Appearance mode", "深浅外观"))
    shellSegment.setAccessibilityIdentifier("appearance-tool.shell")
    shellSegment.target = self
    shellSegment.action = #selector(changeShell)
    document.addSubview(shellSegment)

    // Overall transparency (keeps exact accessibility label for legacy fixture compatibility)
    addNumber(bucket: .common, en: "Overall transparency", zh: "整体透明度",
              accessibilityEn: "Global / other backgrounds", accessibilityZh: "全局／其他背景",
              unit: "%", max: 100, fallback: authored.transparency ?? 30,
              isAreaTransparency: true,
              read: { $0.transparency }, write: { $0.transparency = $1 })

    // Wallpaper tint color + strength
    addColor(bucket: .common, \.overlayColor, en: "Wallpaper tint", zh: "壁纸遮罩", fallback: "#20232B")
    addAppearanceNumber(bucket: .common, \.overlayOpacity, en: "Tint strength", zh: "遮罩浓度",
                        unit: "%", max: 100, fallback: 35)

    addSectionHeader(.wallpaper, en: "Wallpaper Composition", zh: "壁纸构图")
    addAppearanceNumber(bucket: .advanced(.wallpaper), \.imageFocusX, en: "Horizontal position", zh: "水平位置",
                        unit: "%", max: 100, fallback: 50)
    addAppearanceNumber(bucket: .advanced(.wallpaper), \.imageFocusY, en: "Vertical position", zh: "垂直位置",
                        unit: "%", max: 100, fallback: 50)
    addAppearanceNumber(bucket: .advanced(.wallpaper), \.imageZoom, en: "Wallpaper zoom", zh: "壁纸缩放",
                        unit: "%", max: 200, fallback: 100, min: 100)

    // --- Advanced Disclosure Section 1: Per-Area Transparency ---
    addSectionHeader(.surfaces, en: "Per-Area Transparency", zh: "区域透明度")

    transparencyCaption.stringValue = label("Enable transparency", "启用区域透明度")
    transparencyCaption.font = .systemFont(ofSize: 12.5)
    transparencyCaption.lineBreakMode = .byTruncatingTail
    transparencyToggle.controlSize = .small
    transparencyToggle.target = self
    transparencyToggle.action = #selector(changeTransparencyMode)
    transparencyToggle.setAccessibilityLabel(transparencyCaption.stringValue)
    transparencyModeRow.addSubview(transparencyCaption)
    transparencyModeRow.addSubview(transparencyToggle)
    document.addSubview(transparencyModeRow)

    followThemeCaption.stringValue = label("Follow theme for all areas", "全部跟随主题")
    followThemeCaption.font = .systemFont(ofSize: 12.5)
    followThemeCaption.lineBreakMode = .byTruncatingTail
    followThemeToggle.controlSize = .small
    followThemeToggle.target = self
    followThemeToggle.action = #selector(changeTransparencyMode)
    followThemeToggle.setAccessibilityLabel(followThemeCaption.stringValue)
    followThemeRow.addSubview(followThemeCaption)
    followThemeRow.addSubview(followThemeToggle)
    document.addSubview(followThemeRow)

    addSurface(\.sidebar, en: "Left sidebar", zh: "左侧栏")
    addSurface(\.message, en: "Messages", zh: "会话卡片")
    addSurface(\.messageFocused, en: "Messages (focused)", zh: "会话卡片（聚焦）", fallback: \.message)
    addSurface(\.composer, en: "Input box", zh: "输入框")
    addSurface(\.composerFocused, en: "Input box (focused)", zh: "输入框（聚焦）", fallback: \.composer)

    // --- Advanced Disclosure Section 2: Glass & Borders ---
    addSectionHeader(.glass, en: "Glass & Borders", zh: "毛玻璃与边框")
    addColor(bucket: .advanced(.glass), \.composerColor, en: "Input box color", zh: "输入框底色", fallback: "#20232B")
    addAppearanceNumber(bucket: .advanced(.glass), \.composerBlur, en: "Input box blur", zh: "输入框模糊",
                        unit: "px", max: 60, fallback: 0)
    addColor(bucket: .advanced(.glass), \.menuColor, en: "Menu color", zh: "菜单底色", fallback: "#20232B")
    addAppearanceNumber(bucket: .advanced(.glass), \.menuTransparency, en: "Menu transparency", zh: "菜单透明度",
                        unit: "%", max: 100, fallback: authored.transparency ?? 30, keepsTransparency: true)
    addAppearanceNumber(bucket: .advanced(.glass), \.menuBlur, en: "Menu blur", zh: "菜单模糊",
                        unit: "px", max: 60, fallback: 0)
    addAppearanceNumber(bucket: .advanced(.glass), \.borderOpacity, en: "Border strength", zh: "边框浓度",
                        unit: "%", max: 100, fallback: 0)

    // --- Advanced Disclosure Section 3: Text & Accent Colors ---
    addSectionHeader(.colors, en: "Text & Accent", zh: "文字与强调色")
    addColor(bucket: .advanced(.colors), \.textColor, en: "Main text", zh: "主要文字", fallback: "#F4F5F7")
    addColor(bucket: .advanced(.colors), \.mutedColor, en: "Muted text", zh: "次要文字", fallback: "#D3D6DE")
    addColor(bucket: .advanced(.colors), \.accentColor, en: "Accent", zh: "强调色", fallback: "#A3E635")
    addColor(bucket: .advanced(.colors), \.caretColor, en: "Input caret", zh: "输入光标", fallback: "#F4F5F7")
  }

  private func addSectionHeader(_ section: AdvancedSection, en: String, zh: String) {
    let button = DisclosureHeaderButton()
    button.sectionTitle = label(en, zh)
    button.tag = section.rawValue
    button.target = self
    button.action = #selector(toggleSection(_:))
    button.setAccessibilityIdentifier("appearance-tool.section.\(section.rawValue)")
    document.addSubview(button)
    sectionHeaders[section] = button
  }

  private func addColor(bucket: SectionBucket, _ key: WritableKeyPath<Overrides, String?>,
                        en: String, zh: String, fallback: String) {
    let title = label(en, zh)
    let container = FlippedRowView()
    let caption = NSTextField(labelWithString: title)
    caption.font = .systemFont(ofSize: 12.5)
    caption.lineBreakMode = .byTruncatingTail
    container.addSubview(caption)

    let hexLabel = NSTextField(labelWithString: "")
    hexLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    hexLabel.textColor = .tertiaryLabelColor
    hexLabel.alignment = .right
    container.addSubview(hexLabel)

    let well = NSColorWell()
    well.colorWellStyle = .minimal
    if #available(macOS 14.0, *) { well.supportsAlpha = false }
    well.setAccessibilityLabel(title)
    well.target = self
    well.action = #selector(changeColorWell(_:))
    well.tag = colors.count
    container.addSubview(well)

    let toggle = NSSwitch()
    toggle.controlSize = .small
    toggle.setAccessibilityLabel(title)
    toggle.target = self
    toggle.action = #selector(changeColorToggle(_:))
    toggle.tag = colors.count
    container.addSubview(toggle)

    document.addSubview(container)
    colors.append(ColorRow(bucket: bucket, key: key, fallback: fallback, container: container,
                           caption: caption, hexLabel: hexLabel, well: well, toggle: toggle))
  }

  private func addAppearanceNumber(bucket: SectionBucket, _ key: WritableKeyPath<Overrides, Double?>,
                                   en: String, zh: String, unit: String, max: Double,
                                   fallback: Double, keepsTransparency: Bool = false, min: Double = 0) {
    addNumber(bucket: bucket, en: en, zh: zh, unit: unit, max: max, fallback: fallback, min: min,
              isAreaTransparency: false, keepsTransparency: keepsTransparency,
              read: { $0.appearanceOverrides?[keyPath: key] },
              write: { entry, value in
                var overrides = entry.appearanceOverrides ?? .init()
                overrides[keyPath: key] = value
                entry.appearanceOverrides = overrides.isEmpty ? nil : overrides
              })
  }

  private func addSurface(_ key: WritableKeyPath<Preferences.Surfaces, Double?>, en: String, zh: String,
                          fallback: KeyPath<Preferences.Surfaces, Double?>? = nil) {
    let inherited: (Entry) -> Double? = { entry in
      entry.effectiveSurfaceTransparency(key, inheriting: fallback)
    }
    addNumber(bucket: .advanced(.surfaces), en: en, zh: zh, unit: "%", max: 100, fallback: 30,
              isAreaTransparency: true, inherited: inherited,
              read: { $0.surfaceTransparency?[keyPath: key] },
              write: { entry, value in
                var surfaces = entry.surfaceTransparency ?? .init()
                surfaces[keyPath: key] = value
                entry.surfaceTransparency = surfaces.isEmpty ? nil : surfaces
              })
  }

  private func addNumber(bucket: SectionBucket, en: String, zh: String,
                         accessibilityEn: String? = nil, accessibilityZh: String? = nil,
                         unit: String, max: Double, fallback: Double, min: Double = 0,
                         isAreaTransparency: Bool, keepsTransparency: Bool = false,
                         inherited: ((Entry) -> Double?)? = nil,
                         read: @escaping (Entry) -> Double?,
                         write: @escaping (inout Entry, Double?) -> Void) {
    let title = label(en, zh)
    let a11yTitle = label(accessibilityEn ?? en, accessibilityZh ?? zh)
    let container = FlippedRowView()

    let caption = NSTextField(labelWithString: title)
    caption.font = .systemFont(ofSize: 12.5)
    caption.lineBreakMode = .byTruncatingTail
    container.addSubview(caption)

    let input = NSTextField()
    input.controlSize = .small
    input.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
    input.alignment = .right
    input.bezelStyle = .roundedBezel
    input.placeholderString = label("Theme", "主题")
    input.setAccessibilityLabel(a11yTitle)
    input.tag = numbers.count
    input.delegate = self
    container.addSubview(input)

    let unitLabel = NSTextField(labelWithString: unit)
    unitLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    unitLabel.textColor = .tertiaryLabelColor
    container.addSubview(unitLabel)

    let resetButton = InspectorResetButton()
    resetButton.tag = numbers.count
    resetButton.target = self
    resetButton.action = #selector(resetSingleNumber(_:))
    let resetTip = label("Inherit from theme", "恢复继承")
    resetButton.toolTip = resetTip
    resetButton.setAccessibilityLabel("\(title): \(resetTip)")
    resetButton.isHidden = true
    container.addSubview(resetButton)

    let slider = NSSlider(value: fallback, minValue: min, maxValue: max,
                          target: self, action: #selector(changeSlider(_:)))
    slider.controlSize = .small
    slider.isContinuous = true
    slider.tag = numbers.count
    slider.setAccessibilityLabel(a11yTitle)
    container.addSubview(slider)

    document.addSubview(container)
    numbers.append(NumberRow(bucket: bucket, unit: unit, read: read, write: write,
                             fallback: inherited ?? { _ in isAreaTransparency ? fallback : nil },
                             defaultValue: fallback, isAreaTransparency: isAreaTransparency,
                             keepsTransparency: isAreaTransparency || keepsTransparency,
                             container: container, caption: caption, slider: slider,
                             input: input, unitLabel: unitLabel, resetButton: resetButton))
  }

  // MARK: - Responsive Layout (Compact 316pt–480pt)

  private func layoutRoot() {
    guard let window = editorWindow else { return }
    let size = window.contentLayoutRect.size
    let width = max(minWidth, size.width)
    let height = max(minHeight, size.height)
    rootView.frame = NSRect(x: 0, y: 0, width: width, height: height)

    let headerHeight: CGFloat = 46
    let footerHeight: CGFloat = 48
    let padX: CGFloat = 16

    // Header bar
    headerBar.frame = NSRect(x: 0, y: 0, width: width, height: headerHeight)
    var rightCursor = width - padX
    if !pinButton.isHidden {
      pinButton.frame = NSRect(x: rightCursor - 28, y: 11, width: 28, height: 24)
      rightCursor = pinButton.frame.minX - 6
    }
    profileMenuButton.frame = NSRect(x: rightCursor - 28, y: 11, width: 28, height: 24)
    rightCursor = profileMenuButton.frame.minX - 6
    presetPicker.frame = NSRect(x: padX, y: 11, width: max(120, rightCursor - padX), height: 24)

    // Footer bar
    footerBar.frame = NSRect(x: 0, y: height - footerHeight, width: width, height: footerHeight)
    primaryButton.sizeToFit()
    secondaryButton.sizeToFit()
    let primaryW = max(68, ceil(primaryButton.frame.width))
    let secondaryW = max(68, ceil(secondaryButton.frame.width))
    primaryButton.frame = NSRect(x: width - padX - primaryW, y: 11, width: primaryW, height: 26)
    secondaryButton.frame = NSRect(x: primaryButton.frame.minX - 8 - secondaryW, y: 11, width: secondaryW, height: 26)

    statusDot.frame = NSRect(x: padX, y: 20, width: 8, height: 8)
    let statusX = statusDot.frame.maxX + 6
    statusText.frame = NSRect(x: statusX, y: 16, width: max(40, secondaryButton.frame.minX - 8 - statusX), height: 16)

    // Conditional inline alert strip above footer
    var alertHeight: CGFloat = 0
    let offlineMessage = connectionStatus == .offline ? offlineReason : nil
    if let msg = activeAlertMessage ?? offlineMessage, !msg.isEmpty {
      alertBar.isHidden = false
      let canRetryPreview: Bool
      if case .disconnected = connectionStatus { canRetryPreview = onPreview != nil }
      else { canRetryPreview = false }
      let canLaunch = activeAlertMessage == nil && offlineMessage != nil && canOpenCodex && onOpenCodex != nil
      alertReloadButton.title = canLaunch ? label("Open Codex", "打开 Codex") : (canRetryPreview ? label("Retry Preview", "重试预览") : label("Reload", "重新加载"))
      let showReload = mode == .nonModal && (canLaunch || (activeAlertMessage != nil && (canRetryPreview || onReload != nil)))
      alertLabel.textColor = activeAlertMessage == nil ? .secondaryLabelColor : .systemRed
      alertReloadButton.isHidden = !showReload
      var reloadW: CGFloat = 0
      if showReload {
        alertReloadButton.sizeToFit()
        reloadW = max(66, ceil(alertReloadButton.frame.width))
      }
      let textW = max(120, width - padX * 2 - (showReload ? reloadW + 10 : 0))
      alertLabel.stringValue = msg
      let textH = ceil(alertLabel.sizeThatFits(NSSize(width: textW, height: 80)).height)
      alertHeight = max(36, textH + 16)
      alertBar.frame = NSRect(x: 0, y: footerBar.frame.minY - alertHeight, width: width, height: alertHeight)
      alertLabel.frame = NSRect(x: padX, y: floor((alertHeight - textH) / 2), width: textW, height: textH)
      if showReload {
        alertReloadButton.frame = NSRect(x: width - padX - reloadW, y: floor((alertHeight - 22) / 2),
                                         width: reloadW, height: 22)
      }
    } else {
      alertBar.isHidden = true
    }

    // Scroll view
    let scrollHeight = max(120, height - headerHeight - footerHeight - alertHeight)
    scroll.frame = NSRect(x: 0, y: headerHeight, width: width, height: scrollHeight)
    layoutDocument()
  }

  private func layoutDocument() {
    let width = max(minWidth, scroll.contentSize.width)
    let padX: CGFloat = 16
    let innerW = max(240, width - padX * 2)
    var y: CGFloat = 10

    // Common: Appearance segmented control
    shellCaption.frame = NSRect(x: padX, y: y, width: innerW, height: 15)
    y += 19
    shellSegment.frame = NSRect(x: padX, y: y, width: innerW, height: 22)
    y += 30

    // Common: Overall transparency slider
    if let overall = numbers.first(where: { matches($0.bucket, .common) && $0.isAreaTransparency }) {
      layoutNumberRow(overall, x: padX, y: &y, width: innerW)
      y += 4
    }

    // Common: Wallpaper tint color + strength
    if let tintColor = colors.first(where: { matches($0.bucket, .common) }) {
      layoutColorRow(tintColor, x: padX, y: &y, width: innerW)
      y += 3
    }
    if let tintStrength = numbers.first(where: { matches($0.bucket, .common) && !$0.isAreaTransparency }) {
      layoutNumberRow(tintStrength, x: padX, y: &y, width: innerW)
      y += 8
    }

    // Advanced disclosure sections
    for section in [AdvancedSection.wallpaper, .surfaces, .glass, .colors] {
      if let header = sectionHeaders[section] {
        header.frame = NSRect(x: 0, y: y, width: width, height: 31)
        y += 31
      }
      let expanded = expandedSections.contains(section)
      if section == .wallpaper {
        for row in numbers where matches(row.bucket, .advanced(.wallpaper)) {
          row.container.isHidden = !expanded
          if expanded {
            layoutNumberRow(row, x: padX, y: &y, width: innerW)
            y += 4
          }
        }
        if expanded { y += 6 }
      } else if section == .surfaces {
        transparencyModeRow.isHidden = !expanded
        followThemeRow.isHidden = !expanded
        if expanded {
          y += 2
          layoutSwitchRow(transparencyModeRow, caption: transparencyCaption, toggle: transparencyToggle,
                          x: padX, y: &y, width: innerW)
          layoutSwitchRow(followThemeRow, caption: followThemeCaption, toggle: followThemeToggle,
                          x: padX, y: &y, width: innerW)
          y += 4
        }
        for row in numbers where matches(row.bucket, .advanced(.surfaces)) {
          row.container.isHidden = !expanded
          if expanded {
            layoutNumberRow(row, x: padX, y: &y, width: innerW)
            y += 4
          }
        }
        if expanded { y += 6 }
      } else if section == .glass {
        // Interleave glass colors and numbers cleanly in registration order
        let glassItems: [(Bool, Int)] = [
          (true, colorIndex(for: \.composerColor)),
          (false, numberIndex(in: .advanced(.glass), offset: 0)),
          (true, colorIndex(for: \.menuColor)),
          (false, numberIndex(in: .advanced(.glass), offset: 1)),
          (false, numberIndex(in: .advanced(.glass), offset: 2)),
          (false, numberIndex(in: .advanced(.glass), offset: 3))
        ]
        if expanded { y += 4 }
        for (isColor, idx) in glassItems where idx >= 0 {
          if isColor {
            let row = colors[idx]
            row.container.isHidden = !expanded
            if expanded {
              layoutColorRow(row, x: padX, y: &y, width: innerW)
              y += 2
            }
          } else {
            let row = numbers[idx]
            row.container.isHidden = !expanded
            if expanded {
              layoutNumberRow(row, x: padX, y: &y, width: innerW)
              y += 4
            }
          }
        }
        if expanded { y += 6 }
      } else if section == .colors {
        if expanded { y += 4 }
        for row in colors where matches(row.bucket, .advanced(.colors)) {
          row.container.isHidden = !expanded
          if expanded {
            layoutColorRow(row, x: padX, y: &y, width: innerW)
            y += 2
          }
        }
        if expanded { y += 8 }
      }
    }

    document.frame = NSRect(x: 0, y: 0, width: width, height: max(scroll.contentSize.height, y + 10))
  }

  private func layoutSwitchRow(_ container: NSView, caption: NSTextField, toggle: NSSwitch,
                               x: CGFloat, y: inout CGFloat, width: CGFloat) {
    let rowH: CGFloat = 28
    container.frame = NSRect(x: x, y: y, width: width, height: rowH)
    let toggleSize = toggle.intrinsicContentSize
    toggle.frame = NSRect(x: width - toggleSize.width, y: floor((rowH - toggleSize.height) / 2),
                          width: toggleSize.width, height: toggleSize.height)
    caption.frame = NSRect(x: 0, y: floor((rowH - 16) / 2), width: max(80, toggle.frame.minX - 10), height: 16)
    y += rowH
  }

  private func layoutColorRow(_ row: ColorRow, x: CGFloat, y: inout CGFloat, width: CGFloat) {
    let rowH: CGFloat = 29
    row.container.frame = NSRect(x: x, y: y, width: width, height: rowH)
    let toggleSize = row.toggle.intrinsicContentSize
    row.toggle.frame = NSRect(x: width - toggleSize.width, y: floor((rowH - toggleSize.height) / 2),
                              width: toggleSize.width, height: toggleSize.height)
    let wellW: CGFloat = 36
    let wellH: CGFloat = 22
    row.well.frame = NSRect(x: row.toggle.frame.minX - 8 - wellW, y: floor((rowH - wellH) / 2),
                            width: wellW, height: wellH)
    let hexW: CGFloat = 60
    row.hexLabel.frame = NSRect(x: row.well.frame.minX - 8 - hexW, y: floor((rowH - 15) / 2),
                                width: hexW, height: 15)
    row.caption.frame = NSRect(x: 0, y: floor((rowH - 16) / 2),
                               width: max(64, row.hexLabel.frame.minX - 6), height: 16)
    y += rowH
  }

  private func layoutNumberRow(_ row: NumberRow, x: CGFloat, y: inout CGFloat, width: CGFloat) {
    let rowH: CGFloat = 39
    row.container.frame = NSRect(x: x, y: y, width: width, height: rowH)
    var rightX = width
    if !row.resetButton.isHidden {
      row.resetButton.frame = NSRect(x: rightX - 18, y: 1, width: 18, height: 18)
      rightX = row.resetButton.frame.minX - 3
    }
    let unitW: CGFloat = row.unit == "px" ? 16 : 12
    row.unitLabel.frame = NSRect(x: rightX - unitW, y: 3, width: unitW, height: 15)
    rightX = row.unitLabel.frame.minX - 4
    let inputW: CGFloat = 56
    row.input.frame = NSRect(x: rightX - inputW, y: 0, width: inputW, height: 20)
    row.caption.frame = NSRect(x: 0, y: 2, width: max(76, row.input.frame.minX - 8), height: 16)
    row.slider.frame = NSRect(x: 0, y: 21, width: width, height: 17)
    y += rowH
  }

  private func matches(_ a: SectionBucket, _ b: SectionBucket) -> Bool {
    switch (a, b) {
    case (.common, .common): return true
    case (.advanced(let lhs), .advanced(let rhs)): return lhs == rhs
    default: return false
    }
  }

  private func colorIndex(for key: WritableKeyPath<Overrides, String?>) -> Int {
    colors.firstIndex { $0.key == key } ?? -1
  }

  private func numberIndex(in bucket: SectionBucket, offset: Int) -> Int {
    let matching = numbers.enumerated().filter { matches($0.element.bucket, bucket) }
    guard offset < matching.count else { return -1 }
    return matching[offset].offset
  }

  // MARK: - Profile Menu & Actions

  private func buildProfileMenu() {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ title: String, _ choice: Choice? = nil) {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.isEnabled = choice != nil
      item.representedObject = choice.map { $0 as Any }
      if choice != nil { item.indentationLevel = 1 }
      menu.addItem(item)
    }
    add(label("Custom profiles", "自定义方案"))
    add(label("Custom (unnamed)", "自定义（未命名）"), .custom)
    for name in profiles.profiles.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
      add(name, .profile(name))
    }
    if !presets.isEmpty || draft.appearancePreset != nil {
      menu.addItem(.separator())
      add(label("Built-in presets", "内置预设"))
      for preset in Preset.allCases where presets[preset] != nil || draft.appearancePreset == preset {
        add(presetTitle(preset), .preset(preset))
      }
    }
    presetPicker.menu = menu
  }

  @objc private func openProfileActionsMenu(_ sender: NSButton) {
    let menu = NSMenu()
    menu.autoenablesItems = false

    let saveAs = NSMenuItem(title: label("Save As New Profile…", "另存为新方案…"),
                            action: #selector(performSaveAs), keyEquivalent: "")
    saveAs.target = self
    saveAs.isEnabled = profiles.profiles.count < Profiles.limit
    menu.addItem(saveAs)

    let hasNamedProfile = profiles.selected.flatMap { profiles.profiles[$0] } != nil
    let rename = NSMenuItem(title: label("Rename Profile…", "重命名方案…"),
                            action: #selector(performRenameProfile), keyEquivalent: "")
    rename.target = self
    rename.isEnabled = hasNamedProfile
    menu.addItem(rename)

    let delete = NSMenuItem(title: label("Delete Profile…", "删除方案…"),
                            action: #selector(performDeleteProfile), keyEquivalent: "")
    delete.target = self
    delete.isEnabled = hasNamedProfile
    menu.addItem(delete)

    menu.addItem(.separator())

    let resetLook = NSMenuItem(title: label("Reset Look (Keep Transparency)", "恢复原版（保留透明度）"),
                               action: #selector(restoreOriginal), keyEquivalent: "")
    resetLook.target = self
    menu.addItem(resetLook)

    let resetAll = NSMenuItem(title: label("Reset All to Theme", "全部恢复主题默认"),
                              action: #selector(resetAllToTheme), keyEquivalent: "")
    resetAll.target = self
    resetAll.isEnabled = !draft.isEmpty
    menu.addItem(resetAll)

    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
  }

  // MARK: - Control Sync & Validation

  private func loadControls() {
    suppressNumberEditing = true
    defer { suppressNumberEditing = false }
    selectCurrentPreset()

    let shellIndex = draft.appearanceOverrides?.shell.flatMap { Shell.allCases.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
    shellSegment.selectedSegment = shellIndex

    for row in colors {
      let value = draft.appearanceOverrides?[keyPath: row.key]
      row.toggle.state = value == nil ? .off : .on
      row.well.color = Self.color(from: value ?? row.fallback)
      row.well.alphaValue = value == nil ? 0.42 : 1.0
      row.hexLabel.stringValue = value?.uppercased() ?? label("Theme", "主题")
      row.hexLabel.textColor = value == nil ? .tertiaryLabelColor : .secondaryLabelColor
    }

    for row in numbers {
      let value = row.read(draft)
      row.input.stringValue = value.map(Self.numberString) ?? ""
      let effective = row.fallback(draft)
      row.slider.doubleValue = row.isAreaTransparency && (draft.transparencyEnabled == false || draft.followTheme == true)
        ? effective ?? row.defaultValue : value ?? effective ?? row.defaultValue
      row.input.placeholderString = effective.map(Self.numberString) ?? label("Theme", "主题")
      row.resetButton.isHidden = value == nil
      row.input.toolTip = effective.map {
        label("Inherited transparency: ", "继承透明度：") + Self.numberString($0) + "%"
      } ?? label("Theme default. Leave empty to inherit; drag to override.", "跟随主题。留空继承，拖动滑块可自定义。")
      row.slider.toolTip = row.input.toolTip
    }

    transparencyToggle.state = draft.transparencyEnabled == false ? .off : .on
    followThemeToggle.state = draft.followTheme == true ? .on : .off

    updateSectionBadges()
    updateFooterAndTitle()
    layoutDocument()
  }

  private func updateSectionBadges() {
    let surfaceCount = (draft.transparencyEnabled == false ? 1 : 0)
      + (draft.followTheme == true ? 1 : 0)
      + numbers.filter { matches($0.bucket, .advanced(.surfaces)) && $0.read(draft) != nil }.count

    let glassColorCount = colors.filter { matches($0.bucket, .advanced(.glass)) && draft.appearanceOverrides?[keyPath: $0.key] != nil }.count
    let glassNumCount = numbers.filter { matches($0.bucket, .advanced(.glass)) && $0.read(draft) != nil }.count
    let glassCount = glassColorCount + glassNumCount

    let textColorCount = colors.filter { matches($0.bucket, .advanced(.colors)) && draft.appearanceOverrides?[keyPath: $0.key] != nil }.count

    for (section, count) in [
      (AdvancedSection.wallpaper, numbers.filter { matches($0.bucket, .advanced(.wallpaper)) && $0.read(draft) != nil }.count),
      (AdvancedSection.surfaces, surfaceCount),
      (AdvancedSection.glass, glassCount),
      (AdvancedSection.colors, textColorCount)
    ] {
      sectionHeaders[section]?.badgeText = count > 0
        ? label("\(count) set", "已改 \(count) 项")
        : ""
    }
  }

  private func updateFooterAndTitle() {
    if let window = editorWindow {
      if themeName.isEmpty {
        window.title = label("Appearance", "外观")
      } else {
        window.title = themeName
      }
      if mode == .nonModal {
        window.subtitle = hasUnsavedChanges
          ? label("Appearance · Edited", "外观 · 未保存")
          : label("Appearance", "外观")
      } else {
        window.subtitle = ""
      }
    }

    if mode == .nonModal {
      secondaryButton.isEnabled = hasUnsavedChanges
    }

    if case .disconnected = connectionStatus {
      statusDot.dotColor = InspectorTone.errorInk
      statusText.stringValue = label("Disconnected", "已断开")
      statusText.textColor = InspectorTone.errorInk
    } else if hasUnsavedChanges {
      statusDot.dotColor = InspectorTone.dirtyDot
      statusText.stringValue = connectionStatus == .live
        ? label("Unsaved · Live", "未保存 · 实时")
        : label("Unsaved", "未保存")
      statusText.textColor = .secondaryLabelColor
    } else {
      switch connectionStatus {
      case .live:
        statusDot.dotColor = InspectorTone.liveDot
        statusText.stringValue = savedAnyChange ? label("Saved · Live", "已保存 · 实时") : label("Live preview", "实时预览")
        statusText.textColor = .secondaryLabelColor
      case .offline:
        statusDot.dotColor = .tertiaryLabelColor
        statusText.stringValue = savedAnyChange ? label("Saved", "已保存") : label("Offline", "离线编辑")
        statusText.textColor = .secondaryLabelColor
      case .reconnecting:
        statusDot.dotColor = InspectorTone.dirtyDot
        statusText.stringValue = label("Reconnecting…", "正在重连…")
        statusText.textColor = .secondaryLabelColor
      case .disconnected:
        break
      }
    }
  }

  private func readControls(includeAppearance: Bool = true) throws -> Entry {
    var entry = draft
    entry.transparencyEnabled = transparencyToggle.state == .off ? false : (draft.transparencyEnabled == true ? true : nil)
    entry.followTheme = followThemeToggle.state == .on ? true : (draft.followTheme == false ? false : nil)
    var overrides = Overrides()
    if includeAppearance {
      for row in colors where row.toggle.state == .on {
        guard let color = row.well.color.usingColorSpace(.sRGB) else {
          throw InputError.invalid(label("Choose an RGB color.", "请选择 RGB 颜色。"))
        }
        let bytes = [color.redComponent, color.greenComponent, color.blueComponent]
          .map { Int((min(1, max(0, $0)) * 255).rounded()) }
        let hex = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
        let saved = draft.appearanceOverrides?[keyPath: row.key]
        overrides[keyPath: row.key] = saved?.uppercased() == hex ? saved : hex
      }
      let index = shellSegment.selectedSegment
      if index > 0 && index <= Shell.allCases.count {
        overrides.shell = Shell.allCases[index - 1]
      }
    }
    entry.appearanceOverrides = overrides.isEmpty ? nil : overrides
    for row in numbers where includeAppearance || row.keepsTransparency {
      let text = row.input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if text.isEmpty {
        row.write(&entry, nil)
        continue
      }
      let maximum = row.slider.maxValue
      guard let value = Double(text), (row.slider.minValue...maximum).contains(value) else {
        let name = row.caption.stringValue
        throw InputError.invalid(label("\(name) must be \(Int(row.slider.minValue))–\(Int(maximum)).",
                                       "\(name)须为 \(Int(row.slider.minValue))–\(Int(maximum))。"))
      }
      row.write(&entry, value)
    }
    return entry
  }

  private enum InputError: Error { case invalid(String) }

  @discardableResult
  private func applyControls() -> Bool {
    do {
      return apply(try readControls())
    } catch InputError.invalid(let message) {
      showErrorAlert(message)
    } catch {
      showErrorAlert(label("Check the entered values.", "请检查输入的数值。"))
    }
    return false
  }

  @discardableResult
  private func apply(_ entry: Entry) -> Bool {
    do {
      var updated = entry
      if updated.appearancePreset != nil, updated != draft { updated.appearancePresetEditable = true }
      draft = updated
      loadControls()
      if mode == .nonModal, let onPreviewAsync {
        previewGeneration += 1
        let generation = previewGeneration
        previewPending = true
        primaryButton.isEnabled = false
        onPreviewAsync(updated) { [weak self] result in
          guard let self, self.previewGeneration == generation else { return }
          self.previewPending = false
          self.connectingPreview = false
          self.primaryButton.isEnabled = true
          switch result {
          case .success:
            self.clearErrorAlert()
            if self.connectionStatus == .reconnecting { self.updateConnectionStatus(.live) }
          case .failure:
            self.updateConnectionStatus(.disconnected(self.label("Preview disconnected. Your draft is kept. Retry Preview to reconnect.", "预览连接已断开，草稿已保留。请重试预览。")))
          }
          self.updateFooterAndTitle()
        }
        return true
      }
      try onPreview?(updated)
      clearErrorAlert()
      loadControls()
      return true
    } catch Preferences.AppearancePreview.Conflict.preferencesChanged {
      showExternalConflict()
    } catch {
      showErrorAlert(connectionStatus == .live
        ? label("Could not update the live preview. Try again.", "无法更新实时预览，请重试。")
        : label("Could not apply changes. Try again.", "无法应用更改，请重试。"))
    }
    return false
  }

  private func validateControlsForSave() -> Bool {
    guard !previewPending else { return false }
    do {
      var updated = try readControls()
      if updated.appearancePreset != nil, updated != draft { updated.appearancePresetEditable = true }
      draft = updated
      return true
    } catch InputError.invalid(let message) {
      showErrorAlert(message)
    } catch {
      showErrorAlert(label("Check the entered values.", "请检查输入的数值。"))
    }
    return false
  }

  private func prepareControlsForSave() -> Bool {
    if mode == .nonModal && onPreviewAsync != nil {
      return validateControlsForSave()
    }
    return applyControls()
  }

  private func saveDraft(asNew: Bool = false) -> Bool {
    guard !previewPending else { return false }
    var entry = draft
    var library = profiles
    if asNew {
      guard library.profiles.count < Profiles.limit else {
        showErrorAlert(label("This theme has reached its custom profile limit.", "此主题的自定义方案已达上限。"))
        return false
      }
      guard let name = requestProfileName(title: label("Save as custom profile", "另存为自定义方案"),
                                          prompt: label("Enter a name for this profile.", "请输入新方案的名称。"),
                                          initial: profiles.suggestedName(entry.appearancePreset.map(profileBaseName) ?? label("My appearance", "我的外观")))
      else { return false }
      library.selected = name
      entry = entry.profileSettings
    } else if (entry != initialDraft || library != initialProfiles),
              let preset = entry.appearancePreset, let template = presets[preset] {
      if entry.profileSettings == template {
        entry = Entry(appearancePreset: preset)
        library.selected = nil
      } else {
        guard library.profiles.count < Profiles.limit else {
          showErrorAlert(label("This theme has reached its custom profile limit.", "此主题的自定义方案已达上限。"))
          return false
        }
        guard let name = requestProfileName(title: label("Save as custom profile", "另存为自定义方案"),
                                            prompt: label("Enter a name for your edited preset.", "请为修改后的内置预设取名。"),
                                            initial: profiles.suggestedName(profileBaseName(preset)))
        else { return false }
        library.selected = name
        entry = entry.profileSettings
      }
    }
    if let name = library.selected, entry != initialDraft || library != initialProfiles {
      library.profiles[name] = entry
    }
    do {
      try onSave?(entry, library)
      draft = entry
      profiles = library
      initialDraft = entry
      initialProfiles = library
      savedAnyChange = true
      clearErrorAlert()
      buildProfileMenu()
      loadControls()
      return true
    } catch Preferences.AppearancePreview.Conflict.preferencesChanged {
      showExternalConflict()
    } catch {
      showErrorAlert(label("Could not save appearance settings. Try again.", "无法保存外观设置，请重试。"))
    }
    return false
  }

  private func requestProfileName(title: String, prompt: String, initial: String,
                                  excluding existingName: String? = nil) -> String? {
    let dialog = NSAlert()
    dialog.messageText = title
    dialog.informativeText = prompt
    dialog.addButton(withTitle: label("Save", "保存"))
    dialog.addButton(withTitle: label("Cancel", "取消"))
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 248, height: 24))
    field.stringValue = initial
    field.setAccessibilityLabel(label("Profile name", "方案名称"))
    dialog.accessoryView = field
    dialog.window.initialFirstResponder = field
    while dialog.runModal() == .alertFirstButtonReturn {
      dialog.window.makeFirstResponder(nil)
      let name = Profiles.normalizedName(field.stringValue)
      let isSameAsSelf = existingName.map { Profiles.normalizedName($0) == name } ?? false
      if Profiles.isValidName(name) && (!profiles.containsName(name) || isSameAsSelf) {
        return name
      }
      dialog.informativeText = label("Enter a unique name of 1–64 UTF-16 units without surrounding whitespace or control characters.",
                                     "名称须唯一、长度不超过 64 个 UTF-16 单元，且不含首尾空白或控制字符。")
    }
    return nil
  }

  private func presentSheet(_ alert: NSAlert, on window: NSWindow,
                            completion: @escaping (NSApplication.ModalResponse) -> Void) {
    if let presenter = confirmSheetPresenter {
      presenter(alert, window, completion)
    } else {
      alert.beginSheetModal(for: window, completionHandler: completion)
    }
  }

  private func presentUnsavedCloseSheet(on window: NSWindow, completion: @escaping (Bool) -> Void) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = themeName.isEmpty
      ? label("Save appearance changes?", "保存外观更改？")
      : label("Save changes to “\(themeName)”?", "保存对「\(themeName)」的外观更改？")
    alert.informativeText = connectionStatus == .live
      ? label("Your live preview has unsaved changes.", "当前实时预览中有尚未保存的更改。")
      : label("You have unsaved appearance changes.", "当前有尚未保存的外观更改。")
    alert.addButton(withTitle: label("Save", "保存"))
    let discard = alert.addButton(withTitle: label("Discard", "放弃更改"))
    discard.hasDestructiveAction = true
    alert.addButton(withTitle: label("Continue Editing", "继续编辑"))
    presentSheet(alert, on: window) { [weak self] response in
      guard let self else { completion(false); return }
      switch response {
      case .alertFirstButtonReturn:
        window.makeFirstResponder(nil)
        if self.prepareControlsForSave(), self.saveDraft(asNew: false) {
          completion(true)
        } else {
          completion(false)
        }
      case .alertSecondButtonReturn:
        _ = try? self.onPreview?(self.initialDraft)
        self.draft = self.initialDraft
        self.profiles = self.initialProfiles
        completion(true)
      default:
        completion(false)
      }
    }
  }

  private func profileBaseName(_ preset: Preset) -> String {
    label("\(presetTitle(preset)) Profile", "\(presetTitle(preset))方案")
  }

  // MARK: - Actions

  @objc private func performSave() {
    editorWindow?.makeFirstResponder(nil)
    guard prepareControlsForSave(), saveDraft(asNew: false) else { return }
    if mode == .modal {
      savedResult = true
      NSApp.stopModal(withCode: .OK)
    }
  }

  @objc private func performSaveAs() {
    editorWindow?.makeFirstResponder(nil)
    guard prepareControlsForSave(), saveDraft(asNew: true) else { return }
    if mode == .modal {
      savedResult = true
      NSApp.stopModal(withCode: .OK)
    }
  }

  @objc private func performSecondaryAction() {
    if mode == .modal {
      savedResult = false
      NSApp.stopModal(withCode: .cancel)
      return
    }
    editorWindow?.makeFirstResponder(nil)
    guard hasUnsavedChanges else { return }
    let targetDraft = initialDraft
    let targetProfiles = initialProfiles
    if onPreviewAsync != nil {
      profiles = targetProfiles
      clearErrorAlert()
      buildProfileMenu()
      _ = apply(targetDraft)
      return
    }
    do {
      try onPreview?(targetDraft)
      draft = targetDraft
      profiles = targetProfiles
      clearErrorAlert()
      buildProfileMenu()
      loadControls()
    } catch {
      showErrorAlert(connectionStatus == .live
        ? label("Could not revert the live preview.", "无法还原实时预览。")
        : label("Could not revert changes.", "无法还原更改。"))
    }
  }

  @objc private func performReload() {
    if connectionStatus == .offline, activeAlertMessage == nil, canOpenCodex {
      onOpenCodex?()
      return
    }
    if case .disconnected = connectionStatus, onPreview != nil {
      _ = apply(draft)
      return
    }
    guard onReload != nil else { return }
    if hasUnsavedChanges, mode == .nonModal, let window = editorWindow {
      let confirm = NSAlert()
      confirm.alertStyle = .warning
      confirm.messageText = label("Reload latest settings?", "重新加载最新设置？")
      confirm.informativeText = label("Reloading will discard your unsaved changes in this window.",
                                      "重新加载会放弃此窗口中尚未保存的更改。")
      let reloadBtn = confirm.addButton(withTitle: label("Discard & Reload", "放弃并重新加载"))
      reloadBtn.hasDestructiveAction = true
      confirm.addButton(withTitle: label("Cancel", "取消"))
      presentSheet(confirm, on: window) { [weak self] response in
        guard let self, response == .alertFirstButtonReturn else { return }
        self.executeReloadConfirmed()
      }
      return
    }
    executeReloadConfirmed()
  }

  private func executeReloadConfirmed() {
    guard let onReload else { return }
    do {
      let fresh = try onReload()
      reload(draft: fresh.draft, profiles: fresh.profiles, connectionStatus: fresh.connectionStatus)
    } catch {
      // Preserve current draft and baseline on reload failure
      showErrorAlert(label("Could not reload latest settings.", "无法重新加载最新设置。"))
    }
  }

  @objc private func performRenameProfile() {
    guard let current = profiles.selected, profiles.profiles[current] != nil else { return }
    guard let next = requestProfileName(title: label("Rename profile", "重命名方案"),
                                        prompt: label("Enter a new name for “\(current)”.", "请输入「\(current)」的新名称。"),
                                        initial: current, excluding: current)
    else { return }
    guard next != current else { return }
    let stored = profiles.profiles.removeValue(forKey: current)
    profiles.profiles[next] = stored ?? draft.profileSettings
    profiles.selected = next
    buildProfileMenu()
    loadControls()
  }

  @objc private func performDeleteProfile() {
    guard let current = profiles.selected, profiles.profiles[current] != nil else { return }
    let confirm = NSAlert()
    confirm.alertStyle = .warning
    confirm.messageText = label("Delete profile “\(current)”?", "删除方案「\(current)」？")
    confirm.informativeText = label("Current values stay in the editor as an unnamed custom draft until you save.",
                                    "当前参数会保留为未命名草稿，保存后才会正式移除此方案。")
    let del = confirm.addButton(withTitle: label("Delete", "删除"))
    del.hasDestructiveAction = true
    confirm.addButton(withTitle: label("Cancel", "取消"))
    let finishDelete = { [weak self] in
      guard let self else { return }
      self.profiles.profiles.removeValue(forKey: current)
      self.profiles.selected = nil
      self.buildProfileMenu()
      self.loadControls()
    }
    if mode == .nonModal, let window = editorWindow {
      presentSheet(confirm, on: window) { response in
        if response == .alertFirstButtonReturn { finishDelete() }
      }
    } else if confirm.runModal() == .alertFirstButtonReturn {
      finishDelete()
    }
  }

  @objc private func toggleFloating() {
    floatingEnabled.toggle()
    updateFloatingState()
  }

  @objc private func toggleSection(_ sender: DisclosureHeaderButton) {
    guard let section = AdvancedSection(rawValue: sender.tag) else { return }
    setSectionExpanded(section, expanded: !expandedSections.contains(section))
  }

  @objc private func selectPreset(_ sender: NSPopUpButton) {
    guard let choice = sender.selectedItem?.representedObject as? Choice else {
      selectCurrentPreset()
      return
    }
    defer { selectCurrentPreset() }
    switch choice {
    case .preset(let preset):
      guard var template = presets[preset] else {
        showErrorAlert(label("This preset is unavailable.", "暂时无法读取此预设。"))
        return
      }
      template.appearancePreset = preset
      template.appearancePresetEditable = true
      if apply(template) {
        profiles.selected = nil
        loadControls()
      }
    case .profile(let name):
      if let settings = profiles.profiles[name], apply(settings) {
        profiles.selected = name
        loadControls()
      }
    case .custom:
      do {
        if apply(try readControls().profileSettings) {
          profiles.selected = nil
          loadControls()
        }
      } catch {
        applyControls()
      }
    }
  }

  private func selectCurrentPreset() {
    let choice = draft.appearancePreset.map(Choice.preset) ?? profiles.selected.map(Choice.profile) ?? .custom
    let index = presetPicker.itemArray.firstIndex { ($0.representedObject as? Choice) == choice }
    presetPicker.selectItem(at: index ?? 1)
  }

  @objc private func restoreOriginal() {
    do {
      if apply(try readControls(includeAppearance: false).profileSettings) {
        profiles.selected = nil
        loadControls()
      }
    } catch InputError.invalid(let message) {
      showErrorAlert(message)
    } catch {
      showErrorAlert(label("Check the transparency values.", "请检查透明度数值。"))
    }
  }

  @objc private func resetAllToTheme() {
    if apply(Entry()) {
      profiles.selected = nil
      loadControls()
    }
  }

  @objc private func changeColorToggle(_ sender: NSSwitch) {
    let row = colors[sender.tag]
    row.well.alphaValue = sender.state == .on ? 1.0 : 0.42
    applyControls()
  }

  @objc private func changeColorWell(_ sender: NSColorWell) {
    let row = colors[sender.tag]
    if row.toggle.state == .off {
      row.toggle.state = .on
      row.well.alphaValue = 1.0
    }
    applyControls()
  }

  @objc private func changeShell() { applyControls() }

  @objc private func changeTransparencyMode() { applyControls() }

  @objc private func resetSingleNumber(_ sender: InspectorResetButton) {
    let row = numbers[sender.tag]
    row.input.stringValue = ""
    applyControls()
  }

  @objc private func changeSlider(_ sender: NSSlider) {
    let row = numbers[sender.tag]
    let rounded = sender.doubleValue.rounded()
    sender.doubleValue = rounded
    row.input.stringValue = Self.numberString(rounded)
    row.resetButton.isHidden = false
    if row.isAreaTransparency { enableCustomTransparency() }
    // Sync-callback callers defer IPC until release; async coalesced transport previews continuously while dragging.
    if onPreviewAsync == nil && NSApp.currentEvent?.type == .leftMouseDragged {
      return
    }
    applyControls()
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    guard !suppressNumberEditing, let input = notification.object as? NSTextField else { return }
    let row = numbers[input.tag]
    let text = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    let value = Double(text)
    guard !text.isEmpty || row.read(draft) != nil else { return }
    if let value, value == row.read(draft) { return }
    if row.isAreaTransparency && row.read(draft) != value { enableCustomTransparency() }
    if applyControls() { row.slider.doubleValue = value ?? row.fallback(draft) ?? row.defaultValue }
  }

  private func enableCustomTransparency() {
    transparencyToggle.state = .on
    followThemeToggle.state = .off
  }

  // MARK: - Alert & Copy Helpers

  private var defaultDisconnectMessage: String {
    label("Live preview disconnected. Reload to reconnect.", "实时预览已断开，请重新加载连接。")
  }

  private func showErrorAlert(_ message: String) {
    activeAlertMessage = message
    layoutRoot()
  }

  private func clearErrorAlert() {
    guard activeAlertMessage != nil else { return }
    activeAlertMessage = nil
    layoutRoot()
  }

  private func presetTitle(_ preset: Preset) -> String {
    switch preset {
    case .author: return label("Author’s preset", "作者自用")
    case .hackerGreen: return label("Hacker Green", "黑客绿")
    case .heavyFrost: return label("Heavy frost", "重磨砂")
    case .nightGlaze: return label("Night glaze", "暗夜釉色")
    case .readabilityFirst: return label("Readability first", "可读优先")
    case .trueColor: return label("True color", "原色直出")
    case .purpleMood: return label("Purple Mood", "紫色心情")
    }
  }

  private func label(_ en: String, _ zh: String) -> String { chinese ? zh : en }

  private static func numberString(_ number: Double) -> String {
    number.rounded() == number ? String(Int(number)) : String(number)
  }

  private static func color(from hex: String) -> NSColor {
    let rgb = UInt32(hex.dropFirst(), radix: 16) ?? 0
    return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                   green: CGFloat((rgb >> 8) & 255) / 255,
                   blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
}
