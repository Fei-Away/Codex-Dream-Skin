import AppKit
import DreamSkinCore
import UniformTypeIdentifiers

@MainActor
struct ThemeAppearanceValues: Equatable {
  var shell: String?
  var overlayColor: String?
  var imageFocusX: Double?
  var imageFocusY: Double?
  var imageZoom: Double?
  var overlayOpacity: Double?
  var textColor: String?
  var mutedColor: String?
  var accentColor: String?
  var caretColor: String?
  var composerColor: String?
  var composerBlur: Double?
  var menuColor: String?
  var menuTransparency: Double?
  var menuBlur: Double?
  var borderOpacity: Double?
  var transparencyEnabled: Bool = true
  var followTheme: Bool = false
  var globalTransparency: Double?
  var sidebar: Double?
  var message: Double?
  var messageFocused: Double?
  var composer: Double?
  var composerFocused: Double?
  var presetKey: String?
}

@MainActor
enum ThemeAppearanceConnectionState: Equatable {
  case verifiedLive
  case connecting
  case disconnected
  case previewFailed(String)
}

enum ThemeAppearanceSaveError: LocalizedError, Equatable {
  case conflict(String)
  case failed(String)

  var errorDescription: String? {
    switch self {
    case .conflict(let message), .failed(let message): return message
    }
  }
}

@MainActor
struct ThemeAppearanceWorkspaceData: Equatable {
  var themeID: String
  var current: ThemeAppearanceValues
  var authoredTransparency: Double
  var selectedProfile: String?
  var profiles: [String: ThemeAppearanceValues]
  var presets: [String: ThemeAppearanceValues]
  var isLiveTarget: Bool
  var canEditInCodex: Bool
  var connectionState: ThemeAppearanceConnectionState? = nil
  var offlineReason: String? = nil
  var canOpenCodex = false
  var safeCSS: String = ""

  var resolvedConnectionState: ThemeAppearanceConnectionState {
    if let connectionState { return connectionState }
    return canEditInCodex ? .verifiedLive : .disconnected
  }
}

@MainActor
protocol ThemeAppearanceHost: AnyObject {
  func loadAppearance(for themeID: String) -> ThemeAppearanceWorkspaceData
  func beginAppearanceEditing(for themeID: String) throws
  func endAppearanceEditing() throws
  func previewAppearance(for themeID: String, values: ThemeAppearanceValues) throws
  func previewAppearanceAsync(for themeID: String, values: ThemeAppearanceValues, completion: @escaping (Result<Void, Error>) -> Void)
  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues]) throws
  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues], safeCSS: String?) throws
  func previewSafeCSSAsync(for themeID: String, css: String, completion: @escaping (Result<Void, Error>) -> Void)
  func setPickPartModeAsync(for themeID: String, active: Bool, completion: @escaping (Result<Void, Error>) -> Void)
  func highlightPartAsync(for themeID: String, part: SafeCSSPart?)
  func setPickedPartHandler(_ handler: ((String?) -> Void)?)
  func copyAppearance(from sourceThemeID: String, values: ThemeAppearanceValues, to targetThemeID: String) throws
}

extension ThemeAppearanceHost {
  func previewAppearanceAsync(for themeID: String, values: ThemeAppearanceValues, completion: @escaping (Result<Void, Error>) -> Void) {
    do { try previewAppearance(for: themeID, values: values); completion(.success(())) }
    catch { completion(.failure(error)) }
  }
  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues], safeCSS: String?) throws {
    try saveAppearance(for: themeID, values: values, selectedProfile: selectedProfile, profiles: profiles)
  }
  func previewSafeCSSAsync(for themeID: String, css: String, completion: @escaping (Result<Void, Error>) -> Void) {
    completion(.success(()))
  }
  func setPickPartModeAsync(for themeID: String, active: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    completion(.failure(CocoaError(.userCancelled)))
  }
  func highlightPartAsync(for themeID: String, part: SafeCSSPart?) {}
  func setPickedPartHandler(_ handler: ((String?) -> Void)?) {}
  func beginAppearanceEditing(for themeID: String) throws {}
  func endAppearanceEditing() throws {}
}

@MainActor
private enum NativeStyle {
  static func isDark(_ appearance: NSAppearance) -> Bool {
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
  }

  static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in isDark(appearance) ? dark : light }
  }

  static let wallpaperMatte = dynamic(
    light: NSColor(srgbRed: 0.93, green: 0.935, blue: 0.945, alpha: 1),
    dark: NSColor(srgbRed: 0.08, green: 0.084, blue: 0.092, alpha: 1)
  )
  static let barFill = dynamic(
    light: NSColor(srgbRed: 0.988, green: 0.990, blue: 0.994, alpha: 1),
    dark: NSColor(srgbRed: 0.125, green: 0.130, blue: 0.144, alpha: 1)
  )
  static let canvasSurface = dynamic(
    light: NSColor(srgbRed: 0.962, green: 0.966, blue: 0.974, alpha: 1),
    dark: NSColor(srgbRed: 0.105, green: 0.110, blue: 0.122, alpha: 1)
  )
  static let cardSurface = dynamic(
    light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
    dark: NSColor(srgbRed: 0.155, green: 0.160, blue: 0.176, alpha: 1)
  )
  static let subtleSurface = dynamic(
    light: NSColor(srgbRed: 0.974, green: 0.977, blue: 0.984, alpha: 1),
    dark: NSColor(srgbRed: 0.132, green: 0.137, blue: 0.150, alpha: 1)
  )
  static let hairline = dynamic(
    light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.085),
    dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.095)
  )
  static let innerHairline = dynamic(
    light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.06),
    dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.065)
  )
  static let artworkStroke = dynamic(
    light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.10),
    dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12)
  )
  static let greenInk = dynamic(
    light: NSColor(srgbRed: 0.07, green: 0.49, blue: 0.23, alpha: 1),
    dark: NSColor(srgbRed: 0.34, green: 0.86, blue: 0.51, alpha: 1)
  )
  static let indigoInk = dynamic(
    light: NSColor(srgbRed: 0.25, green: 0.31, blue: 0.76, alpha: 1),
    dark: NSColor(srgbRed: 0.60, green: 0.67, blue: 1, alpha: 1)
  )
  static let orangeInk = dynamic(
    light: NSColor(srgbRed: 0.72, green: 0.38, blue: 0.02, alpha: 1),
    dark: NSColor(srgbRed: 1, green: 0.69, blue: 0.27, alpha: 1)
  )
  static let redInk = dynamic(
    light: NSColor(srgbRed: 0.76, green: 0.13, blue: 0.15, alpha: 1),
    dark: NSColor(srgbRed: 1, green: 0.45, blue: 0.43, alpha: 1)
  )
  static let secondaryCardTitle = dynamic(
    light: NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.84),
    dark: NSColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 0.82)
  )

  static func tintedImage(_ image: NSImage, color: NSColor, appearance: NSAppearance) -> NSImage {
    var resolved = color
    appearance.performAsCurrentDrawingAppearance {
      resolved = color.usingColorSpace(.sRGB) ?? color
    }
    let copy = NSImage(size: image.size)
    copy.lockFocus()
    image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .sourceOver, fraction: 1)
    resolved.set()
    NSRect(origin: .zero, size: image.size).fill(using: .sourceIn)
    copy.unlockFocus()
    return copy
  }
}

@MainActor
private final class LibraryRootView: NSView {
  var onLayout: (() -> Void)?
  var onDragHover: ((Bool) -> Void)?
  var onDropFile: ((URL) -> Void)?
  var onEscapeKey: (() -> Void)?
  var acceptsDrops = true

  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    registerForDraggedTypes([.fileURL])
  }

  required init?(coder: NSCoder) { nil }

  override func layout() { super.layout(); onLayout?() }

  override func cancelOperation(_ sender: Any?) {
    onEscapeKey?()
  }

  private func supportedURL(from info: NSDraggingInfo) -> URL? {
    guard acceptsDrops else { return nil }
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
          urls.count == 1, let url = urls.first, url.isFileURL else { return nil }
    let ext = url.pathExtension.lowercased()
    guard ["zip", "png", "jpg", "jpeg", "webp", "heic", "tiff", "tif"].contains(ext) else { return nil }
    return url
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard supportedURL(from: sender) != nil else { return [] }
    onDragHover?(true)
    return .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    onDragHover?(false)
  }

  override func draggingEnded(_ sender: NSDraggingInfo) {
    onDragHover?(false)
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    onDragHover?(false)
    guard let url = supportedURL(from: sender) else { return false }
    onDropFile?(url)
    return true
  }
}

@MainActor
private final class ContentPaneView: NSView {
  var fill: NSColor = .windowBackgroundColor
  var topHairline = false
  var bottomHairline = false
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    fill.setFill()
    bounds.fill()
    NativeStyle.hairline.setFill()
    if topHairline { NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill() }
    if bottomHairline { NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill() }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class FlippedVisualEffectView: NSVisualEffectView {
  override var isFlipped: Bool { true }
}

@MainActor
private final class HairlineView: NSView {
  override func draw(_ dirtyRect: NSRect) {
    NativeStyle.hairline.setFill()
    bounds.fill()
  }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class InlineBannerView: NSView {
  var isError = false { didSet { needsDisplay = true } }
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    let dark = NativeStyle.isDark(effectiveAppearance)
    let fill = isError
      ? NSColor.systemRed.withAlphaComponent(dark ? 0.14 : 0.075)
      : (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.04) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.03))
    fill.setFill()
    bounds.fill()
    NativeStyle.hairline.setFill()
    NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class DropOverlayView: NSView {
  let titleLabel = NSTextField(labelWithString: "")
  let subtitleLabel = NSTextField(labelWithString: "")
  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
    titleLabel.alignment = .center
    subtitleLabel.font = .systemFont(ofSize: 13)
    subtitleLabel.textColor = .secondaryLabelColor
    subtitleLabel.alignment = .center
    addSubview(titleLabel)
    addSubview(subtitleLabel)
  }

  required init?(coder: NSCoder) { nil }

  override func layout() {
    super.layout()
    let cy = floor(bounds.height / 2)
    titleLabel.frame = NSRect(x: 32, y: cy - 20, width: max(120, bounds.width - 64), height: 24)
    subtitleLabel.frame = NSRect(x: 32, y: cy + 8, width: max(120, bounds.width - 64), height: 20)
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = NativeStyle.isDark(effectiveAppearance)
    (dark ? NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 0.88)
      : NSColor(srgbRed: 0.97, green: 0.98, blue: 0.99, alpha: 0.90)).setFill()
    bounds.fill()

    let inset = bounds.insetBy(dx: 24, dy: 24)
    let path = NSBezierPath(roundedRect: inset, xRadius: 12, yRadius: 12)
    path.setLineDash([6, 5], count: 2, phase: 0)
    path.lineWidth = 2
    NSColor.controlAccentColor.withAlphaComponent(0.75).setStroke()
    path.stroke()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class QuickLookLightboxView: NSView {
  var onDismiss: (() -> Void)?
  var onStep: ((Int) -> Void)?
  var showsNavigation = false {
    didSet {
      prevButton.isHidden = !showsNavigation
      nextButton.isHidden = !showsNavigation
      needsLayout = true
    }
  }
  let imageView = LibraryWallpaperView()
  let titleLabel = NSTextField(labelWithString: "")
  let subtitleLabel = NSTextField(labelWithString: "")
  let prevButton = MacPushButton()
  let nextButton = MacPushButton()
  let closeButton = MacPushButton()
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    imageView.crops = false
    imageView.cornerRadius = 10
    titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
    titleLabel.textColor = .white
    titleLabel.lineBreakMode = .byTruncatingTail
    subtitleLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    subtitleLabel.textColor = NSColor.white.withAlphaComponent(0.72)
    subtitleLabel.lineBreakMode = .byTruncatingTail

    prevButton.kind = .darkGlass
    prevButton.symbolName = "chevron.left"
    prevButton.target = self
    prevButton.action = #selector(stepPrev)
    prevButton.isHidden = true

    nextButton.kind = .darkGlass
    nextButton.symbolName = "chevron.right"
    nextButton.target = self
    nextButton.action = #selector(stepNext)
    nextButton.isHidden = true

    closeButton.kind = .darkGlass
    closeButton.target = self
    closeButton.action = #selector(dismissSelf)
    for view in [imageView, prevButton, nextButton, titleLabel, subtitleLabel, closeButton] { addSubview(view) }
  }

  required init?(coder: NSCoder) { nil }

  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 49, 53:
      onDismiss?()
    case 123:
      onStep?(-1)
    case 124:
      onStep?(1)
    default:
      super.keyDown(with: event)
    }
  }

  override func cancelOperation(_ sender: Any?) {
    onDismiss?()
  }

  override func mouseDown(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    if !imageView.frame.contains(point) { onDismiss?() }
  }

  override func layout() {
    super.layout()
    let pad: CGFloat = 52
    let footerH: CGFloat = 56
    let availW = max(240, bounds.width - pad * 2)
    let availH = max(160, bounds.height - pad - footerH - 20)
    let aspectW = min(availW, floor(availH * 16 / 9))
    let aspectH = min(availH, floor(aspectW * 9 / 16))
    imageView.frame = NSRect(x: floor((bounds.width - aspectW) / 2),
                             y: floor((bounds.height - footerH - aspectH) / 2),
                             width: aspectW, height: aspectH)
    let navY = imageView.frame.midY - 18
    prevButton.frame = NSRect(x: max(10, imageView.frame.minX - 42), y: navY, width: 32, height: 36)
    nextButton.frame = NSRect(x: min(bounds.width - 42, imageView.frame.maxX + 10), y: navY, width: 32, height: 36)

    let barY = imageView.frame.maxY + 14
    let closeW = max(76, closeButton.intrinsicContentSize.width)
    closeButton.frame = NSRect(x: imageView.frame.maxX - closeW, y: barY + 4, width: closeW, height: 28)
    let textW = max(120, closeButton.frame.minX - imageView.frame.minX - 16)
    titleLabel.frame = NSRect(x: imageView.frame.minX, y: barY, width: textW, height: 20)
    subtitleLabel.frame = NSRect(x: imageView.frame.minX, y: barY + 21, width: textW, height: 16)
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor(srgbRed: 0.035, green: 0.04, blue: 0.055, alpha: 0.965).setFill()
    bounds.fill()
    if !imageView.frame.isEmpty {
      NSGraphicsContext.saveGraphicsState()
      let shadow = NSShadow()
      shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.55)
      shadow.shadowOffset = NSSize(width: 0, height: -8)
      shadow.shadowBlurRadius = 28
      shadow.set()
      NSColor(srgbRed: 0.02, green: 0.02, blue: 0.03, alpha: 1).setFill()
      NSBezierPath(roundedRect: imageView.frame, xRadius: 10, yRadius: 10).fill()
      NSGraphicsContext.restoreGraphicsState()
    }
  }

  @objc private func stepPrev() { onStep?(-1) }
  @objc private func stepNext() { onStep?(1) }
  @objc private func dismissSelf() { onDismiss?() }
}

@MainActor
private final class InteractiveCollectionView: NSCollectionView {
  var onSpaceKey: (() -> Void)?
  var onDeleteKey: (() -> Void)?
  var onEscapeKey: (() -> Void)?

  override func keyDown(with event: NSEvent) {
    if event.keyCode == 49 {
      onSpaceKey?()
      return
    }
    if event.keyCode == 53 {
      onEscapeKey?()
      return
    }
    if event.keyCode == 51 && event.modifierFlags.contains(.command) {
      onDeleteKey?()
      return
    }
    super.keyDown(with: event)
  }
}

@MainActor
private final class CountPillView: NSView {
  var text: String = "" { didSet { needsDisplay = true } }
  override var isFlipped: Bool { true }

  var preferredWidth: CGFloat {
    let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    let w = ceil((text as NSString).size(withAttributes: [.font: font]).width)
    return max(22, w + 14)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard !text.isEmpty else { return }
    let dark = NativeStyle.isDark(effectiveAppearance)
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
    (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.085)
      : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.055)).setFill()
    path.fill()
    let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    let ink = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.68)
      : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.62)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attr = NSAttributedString(string: text, attributes: [
      .font: font, .foregroundColor: ink, .paragraphStyle: paragraph
    ])
    let h = ceil((text as NSString).size(withAttributes: [.font: font]).height)
    attr.draw(in: NSRect(x: 0, y: floor((bounds.height - h) / 2), width: bounds.width, height: h))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class SidebarSessionCardView: NSView {
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let dark = NativeStyle.isDark(effectiveAppearance)
    let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
    (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.052)
      : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.036)).setFill()
    path.fill()
    (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.09)
      : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.075)).setStroke()
    path.lineWidth = 0.75
    path.stroke()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class SidebarRowButton: NSButton {
  var symbolName: String
  var trailingSymbol: String?
  var badgeText: String = "" { didSet { needsDisplay = true } }
  var shortcutText: String = "" { didSet { needsDisplay = true } }
  var active = false { didSet { needsDisplay = true } }
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  init(symbolName: String, trailingSymbol: String? = nil) {
    self.symbolName = symbolName
    self.trailingSymbol = trailingSymbol
    super.init(frame: .zero)
    isBordered = false
    focusRingType = .exterior
    setButtonType(.momentaryChange)
  }

  required init?(coder: NSCoder) { nil }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = NativeStyle.isDark(effectiveAppearance)
    let enabled = isEnabled
    let pressed = cell?.isHighlighted == true
    let path = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7)

    if active {
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.08)).setFill()
      path.fill()
    } else if enabled && (pressed || hovered) {
      let alpha: CGFloat = pressed ? (dark ? 0.12 : 0.09) : (dark ? 0.065 : 0.045)
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha)).setFill()
      path.fill()
    }

    let textColor: NSColor
    let iconColor: NSColor
    if !enabled {
      textColor = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.30)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.30)
      iconColor = textColor
    } else if active {
      textColor = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96)
        : NSColor(srgbRed: 0.07, green: 0.08, blue: 0.11, alpha: 0.96)
      iconColor = .controlAccentColor
    } else {
      textColor = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.84)
        : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.84)
      iconColor = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.56)
        : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.54)
    }

    let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13.5, weight: active ? .medium : .regular)
    if let icon = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
      .withSymbolConfiguration(symbolConfig) {
      let tinted = NativeStyle.tintedImage(icon, color: iconColor, appearance: effectiveAppearance)
      let x = floor(10 + (18 - icon.size.width) / 2)
      let y = floor((bounds.height - icon.size.height) / 2)
      tinted.draw(in: NSRect(x: x, y: y, width: icon.size.width, height: icon.size.height),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    var trailingReserved: CGFloat = 10
    if !badgeText.isEmpty {
      let badgeFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
      let badgeInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.52)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.48)
      let attr = NSAttributedString(string: badgeText, attributes: [.font: badgeFont, .foregroundColor: badgeInk])
      let size = attr.size()
      attr.draw(in: NSRect(x: bounds.width - 10 - ceil(size.width), y: floor((bounds.height - ceil(size.height)) / 2),
                           width: ceil(size.width) + 2, height: ceil(size.height)))
      trailingReserved = ceil(size.width) + 18
    } else if !shortcutText.isEmpty {
      let scFont = NSFont.systemFont(ofSize: 11, weight: .regular)
      let scInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.34)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.32)
      let attr = NSAttributedString(string: shortcutText, attributes: [.font: scFont, .foregroundColor: scInk])
      let size = attr.size()
      attr.draw(in: NSRect(x: bounds.width - 10 - ceil(size.width), y: floor((bounds.height - ceil(size.height)) / 2),
                           width: ceil(size.width) + 2, height: ceil(size.height)))
      trailingReserved = ceil(size.width) + 18
    } else if let trailingSymbol {
      let smallConfig = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
      if let arrow = NSImage(systemSymbolName: trailingSymbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(smallConfig) {
        let arrowInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.34 : 0.18)
          : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: enabled ? 0.30 : 0.16)
        let tinted = NativeStyle.tintedImage(arrow, color: arrowInk, appearance: effectiveAppearance)
        tinted.draw(in: NSRect(x: bounds.width - 10 - arrow.size.width,
                               y: floor((bounds.height - arrow.size.height) / 2),
                               width: arrow.size.width, height: arrow.size.height),
                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        trailingReserved = arrow.size.width + 18
      }
    }

    let font = NSFont.systemFont(ofSize: 13, weight: active ? .medium : .regular)
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    let attr = NSAttributedString(string: title, attributes: [
      .font: font, .foregroundColor: textColor, .paragraphStyle: paragraph
    ])
    let textHeight = ceil((title as NSString).size(withAttributes: [.font: font]).height)
    attr.draw(in: NSRect(x: 34, y: floor((bounds.height - textHeight) / 2),
                         width: max(0, bounds.width - 34 - trailingReserved), height: textHeight))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class SidebarSectionLabel: NSTextField {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    isBezeled = false
    drawsBackground = false
    isEditable = false
    isSelectable = false
    font = .systemFont(ofSize: 11, weight: .semibold)
    textColor = .tertiaryLabelColor
  }
  required init?(coder: NSCoder) { nil }
}

@MainActor
private final class SidebarContextualRowButton: NSButton {
  var subtitle: String = "" { didSet { needsDisplay = true } }
  var hasUnsavedDot = false { didSet { needsDisplay = true } }
  var active = false { didSet { needsDisplay = true } }
  var hoverMessage: String?
  var onHoverChanged: ((NSView, String?) -> Void)?
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    isBordered = false
    focusRingType = .exterior
    setButtonType(.momentaryChange)
  }

  required init?(coder: NSCoder) { nil }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) {
    hovered = true
    if let msg = hoverMessage ?? toolTip, !msg.isEmpty { onHoverChanged?(self, msg) }
  }
  override func mouseExited(with event: NSEvent) {
    hovered = false
    onHoverChanged?(self, nil)
  }
  override func mouseDown(with event: NSEvent) {
    onHoverChanged?(self, nil)
    super.mouseDown(with: event)
  }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: NSRect(x: 12, y: 0, width: max(0, bounds.width - 12), height: bounds.height),
                 xRadius: 7, yRadius: 7).fill()
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = NativeStyle.isDark(effectiveAppearance)
    let enabled = isEnabled
    let pressed = cell?.isHighlighted == true

    // Subtle tree connector showing this editor belongs under My Themes
    let lineInk = active ? NSColor.controlAccentColor.withAlphaComponent(0.55)
      : (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.12))
    lineInk.setFill()
    NSRect(x: 5, y: 4, width: 1.5, height: max(0, bounds.height - 8)).fill()

    let pillRect = NSRect(x: 12, y: 0, width: max(0, bounds.width - 12), height: bounds.height)
    let path = NSBezierPath(roundedRect: pillRect, xRadius: 7, yRadius: 7)
    if active {
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.08)).setFill()
      path.fill()
    } else if enabled && (pressed || hovered) {
      let alpha: CGFloat = pressed ? (dark ? 0.12 : 0.09) : (dark ? 0.065 : 0.045)
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha)).setFill()
      path.fill()
    }

    let titleInk: NSColor
    let subInk: NSColor
    let iconInk: NSColor
    if !enabled {
      titleInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.30) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.30)
      subInk = titleInk
      iconInk = titleInk
    } else if active {
      titleInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96) : NSColor(srgbRed: 0.07, green: 0.08, blue: 0.11, alpha: 0.96)
      subInk = .controlAccentColor
      iconInk = .controlAccentColor
    } else {
      titleInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.84) : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.84)
      subInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.50) : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.50)
      iconInk = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.56) : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.54)
    }

    let symConfig = NSImage.SymbolConfiguration(pointSize: 12, weight: active ? .medium : .regular)
    if let icon = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)?
      .withSymbolConfiguration(symConfig) {
      let tinted = NativeStyle.tintedImage(icon, color: iconInk, appearance: effectiveAppearance)
      tinted.draw(in: NSRect(x: 20, y: 7, width: icon.size.width, height: icon.size.height),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    let dotReserve: CGFloat = hasUnsavedDot ? 16 : 8
    if hasUnsavedDot {
      NSColor.systemOrange.setFill()
      NSBezierPath(ovalIn: NSRect(x: bounds.width - 13, y: 10, width: 6, height: 6)).fill()
    }

    let titleFont = NSFont.systemFont(ofSize: 12.5, weight: active ? .semibold : .medium)
    let para = NSMutableParagraphStyle()
    para.lineBreakMode = .byTruncatingTail
    let titleAttr = NSAttributedString(string: title, attributes: [
      .font: titleFont, .foregroundColor: titleInk, .paragraphStyle: para
    ])
    titleAttr.draw(in: NSRect(x: 39, y: 5, width: max(0, bounds.width - 39 - dotReserve), height: 15))

    let subFont = NSFont.systemFont(ofSize: 11, weight: .regular)
    let subAttr = NSAttributedString(string: subtitle, attributes: [
      .font: subFont, .foregroundColor: subInk, .paragraphStyle: para
    ])
    subAttr.draw(in: NSRect(x: 39, y: 21, width: max(0, bounds.width - 39 - 8), height: 14))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class MacPushButton: NSButton {
  enum Kind { case primary, secondary, compactSecondary, toolbar, subtle, cardPill, darkGlass }

  var kind: Kind = .secondary { didSet { needsDisplay = true; invalidateIntrinsicContentSize() } }
  var symbolName: String? { didSet { needsDisplay = true; invalidateIntrinsicContentSize() } }
  var destructive = false { didSet { needsDisplay = true } }
  var hoverMessage: String?
  var onHoverChanged: ((NSView, String?) -> Void)?
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    title = ""
    isBordered = false
    focusRingType = .exterior
    setButtonType(.momentaryChange)
  }

  required init?(coder: NSCoder) { nil }

  override var intrinsicContentSize: NSSize {
    let fontSize: CGFloat
    switch kind {
    case .subtle, .cardPill: fontSize = 11.5
    case .compactSecondary: fontSize = 11.5
    case .toolbar, .darkGlass: fontSize = 12.5
    case .primary, .secondary: fontSize = 13
    }
    let weight: NSFont.Weight = (kind == .primary || kind == .cardPill || kind == .compactSecondary) ? .medium : .regular
    let labelFont = NSFont.systemFont(ofSize: fontSize, weight: weight)
    let titleWidth = title.isEmpty ? 0 : ceil((title as NSString).size(withAttributes: [.font: labelFont]).width)
    let symbolSize: CGFloat = kind == .cardPill ? 11 : (kind == .compactSecondary ? 11 : (kind == .toolbar ? 12 : 12.5))
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: symbolSize, weight: kind == .primary ? .medium : .regular)
    let iconWidth = symbolName.flatMap {
      NSImage(systemSymbolName: $0, accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)?.size.width
    }.map { ceil($0) } ?? 0
    let gap: CGFloat = (iconWidth > 0 && titleWidth > 0) ? (kind == .cardPill || kind == .compactSecondary ? 4.5 : 6) : 0
    let pad: CGFloat = title.isEmpty ? 12
      : (kind == .subtle ? 8
         : (kind == .cardPill ? 14
            : (kind == .compactSecondary ? 16
               : (kind == .toolbar ? 16 : 26))))
    let height: CGFloat = kind == .subtle ? 18
      : (kind == .cardPill ? 24
         : (kind == .compactSecondary || kind == .toolbar ? 26 : 30))
    return NSSize(width: titleWidth + iconWidth + gap + pad, height: height)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) {
    hovered = true
    if let msg = hoverMessage ?? toolTip, !msg.isEmpty { onHoverChanged?(self, msg) }
  }
  override func mouseExited(with event: NSEvent) {
    hovered = false
    onHoverChanged?(self, nil)
  }
  override func mouseDown(with event: NSEvent) {
    onHoverChanged?(self, nil)
    super.mouseDown(with: event)
  }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
  }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let radius: CGFloat = (kind == .primary || kind == .secondary || kind == .darkGlass) ? 7 : 6
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    let dark = NativeStyle.isDark(effectiveAppearance)
    let enabled = isEnabled
    let pressed = cell?.isHighlighted == true

    let foreground: NSColor
    switch kind {
    case .primary:
      let base = NSColor.controlAccentColor
      let top = !enabled ? base.withAlphaComponent(dark ? 0.30 : 0.38)
        : pressed ? (base.blended(withFraction: 0.14, of: .black) ?? base)
        : (base.blended(withFraction: hovered ? 0.10 : 0.05, of: .white) ?? base)
      let bottom = !enabled ? base.withAlphaComponent(dark ? 0.30 : 0.38)
        : (base.blended(withFraction: pressed ? 0.22 : 0.08, of: .black) ?? base)
      if enabled && !dark {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = base.withAlphaComponent(0.26)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 3
        shadow.set()
        top.setFill(); path.fill()
        NSGraphicsContext.restoreGraphicsState()
      }
      if let gradient = NSGradient(starting: top, ending: bottom) {
        gradient.draw(in: path, angle: 90)
      } else {
        top.setFill(); path.fill()
      }
      if enabled {
        // Subtle top inner specular highlight
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        NSColor.white.withAlphaComponent(pressed ? 0.08 : 0.24).setStroke()
        let inner = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.75), xRadius: max(0, radius - 0.5), yRadius: max(0, radius - 0.5))
        inner.lineWidth = 0.75
        inner.stroke()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(dark ? 0.28 : 0.12).setStroke()
        path.lineWidth = 0.75
        path.stroke()
      }
      foreground = NSColor.white.withAlphaComponent(enabled ? 0.98 : 0.65)

    case .secondary, .compactSecondary:
      if dark {
        let topAlpha: CGFloat = !enabled ? 0.045 : pressed ? 0.19 : hovered ? 0.165 : 0.115
        let botAlpha: CGFloat = !enabled ? 0.035 : pressed ? 0.15 : hovered ? 0.125 : 0.075
        let top = (enabled && hovered && destructive) ? NSColor.systemRed.withAlphaComponent(0.26)
          : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: topAlpha)
        let bot = (enabled && hovered && destructive) ? NSColor.systemRed.withAlphaComponent(0.18)
          : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: botAlpha)
        if let gradient = NSGradient(starting: top, ending: bot) {
          gradient.draw(in: path, angle: 90)
        } else {
          top.setFill(); path.fill()
        }
        if enabled {
          NSGraphicsContext.saveGraphicsState()
          path.addClip()
          NSColor(srgbRed: 1, green: 1, blue: 1, alpha: pressed ? 0.06 : 0.13).setFill()
          NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
          NSGraphicsContext.restoreGraphicsState()
        }
        let border = (enabled && hovered && destructive)
          ? NSColor.systemRed.withAlphaComponent(0.45)
          : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.125 : 0.055)
        border.setStroke()
        path.lineWidth = 0.75; path.stroke()
        foreground = (enabled && hovered && destructive)
          ? NativeStyle.redInk
          : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.92 : 0.34)
      } else {
        let top = !enabled ? NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.025)
          : pressed ? NSColor(srgbRed: 0.93, green: 0.936, blue: 0.946, alpha: 1)
          : hovered ? (destructive ? NSColor.systemRed.withAlphaComponent(0.08) : NSColor(srgbRed: 0.992, green: 0.994, blue: 0.998, alpha: 1))
          : NSColor.white
        let bot = !enabled ? NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.025)
          : pressed ? NSColor(srgbRed: 0.91, green: 0.916, blue: 0.928, alpha: 1)
          : hovered ? (destructive ? NSColor.systemRed.withAlphaComponent(0.06) : NSColor(srgbRed: 0.962, green: 0.966, blue: 0.974, alpha: 1))
          : NSColor(srgbRed: 0.976, green: 0.979, blue: 0.985, alpha: 1)
        if enabled {
          NSGraphicsContext.saveGraphicsState()
          let shadow = NSShadow()
          shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: hovered ? 0.095 : 0.07)
          shadow.shadowOffset = NSSize(width: 0, height: -0.75)
          shadow.shadowBlurRadius = 1.75
          shadow.set()
          top.setFill(); path.fill()
          NSGraphicsContext.restoreGraphicsState()
        }
        if let gradient = NSGradient(starting: top, ending: bot) {
          gradient.draw(in: path, angle: 90)
        } else {
          top.setFill(); path.fill()
        }
        let border = (enabled && hovered && destructive)
          ? NSColor.systemRed.withAlphaComponent(0.32)
          : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: enabled ? (hovered ? 0.18 : 0.14) : 0.07)
        border.setStroke()
        path.lineWidth = 0.75; path.stroke()
        foreground = (enabled && hovered && destructive)
          ? NativeStyle.redInk
          : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: enabled ? 0.90 : 0.34)
      }

    case .toolbar, .subtle:
      if enabled && (pressed || hovered) {
        let alpha: CGFloat = pressed ? (dark ? 0.14 : 0.10) : (dark ? 0.08 : 0.055)
        (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
          : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha)).setFill()
        path.fill()
      }
      foreground = kind == .subtle && enabled
        ? .controlAccentColor
        : (dark
          ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.86 : 0.32)
          : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: enabled ? 0.84 : 0.32))

    case .cardPill:
      let pillPath = NSBezierPath(roundedRect: rect, xRadius: 5.5, yRadius: 5.5)
      let fill = pressed
        ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.24)
        : hovered ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16)
        : NSColor.clear
      if fill != .clear { fill.setFill(); pillPath.fill() }
      foreground = NSColor.white.withAlphaComponent(enabled ? 0.96 : 0.45)

    case .darkGlass:
      let fillAlpha: CGFloat = pressed ? 0.28 : hovered ? 0.22 : 0.14
      NSColor(srgbRed: 1, green: 1, blue: 1, alpha: fillAlpha).setFill()
      path.fill()
      NSColor(srgbRed: 1, green: 1, blue: 1, alpha: hovered ? 0.30 : 0.20).setStroke()
      path.lineWidth = 0.75
      path.stroke()
      foreground = NSColor.white.withAlphaComponent(enabled ? 0.95 : 0.42)
    }

    let fontSize: CGFloat
    switch kind {
    case .subtle, .cardPill, .compactSecondary: fontSize = 11.5
    case .toolbar, .darkGlass: fontSize = 12.5
    case .primary, .secondary: fontSize = 13
    }
    let weight: NSFont.Weight = (kind == .primary || kind == .cardPill || kind == .compactSecondary || kind == .darkGlass) ? .medium : .regular
    let labelFont = NSFont.systemFont(ofSize: fontSize, weight: weight)
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    let attr = NSAttributedString(string: title, attributes: [
      .font: labelFont, .foregroundColor: foreground, .paragraphStyle: paragraph
    ])
    let symbolSize: CGFloat = kind == .cardPill ? 11 : (kind == .compactSecondary ? 11 : (kind == .toolbar ? 12 : 12.5))
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: symbolSize, weight: kind == .primary ? .medium : .regular)
    let icon = symbolName.flatMap {
      NSImage(systemSymbolName: $0, accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)
    }
    let iconSize = icon?.size ?? .zero
    let gap: CGFloat = (icon != nil && !title.isEmpty) ? (kind == .cardPill || kind == .compactSecondary ? 4.5 : 6) : 0
    let maxTextWidth = max(0, bounds.width - 12 - iconSize.width - gap)
    let textWidth = min(maxTextWidth, ceil((title as NSString).size(withAttributes: [.font: labelFont]).width))
    let textHeight = ceil((title as NSString).size(withAttributes: [.font: labelFont]).height)
    let totalWidth = iconSize.width + gap + textWidth
    var cursorX = floor((bounds.width - totalWidth) / 2)

    if let icon {
      let tinted = NativeStyle.tintedImage(icon, color: foreground, appearance: effectiveAppearance)
      tinted.draw(in: NSRect(x: cursorX, y: floor((bounds.height - iconSize.height) / 2),
                             width: iconSize.width, height: iconSize.height),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      cursorX += iconSize.width + gap
    }
    if !title.isEmpty {
      attr.draw(in: NSRect(x: cursorX, y: floor((bounds.height - textHeight) / 2),
                           width: textWidth + 2, height: textHeight))
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class MacMenuPopUpButton: NSPopUpButton {
  var symbolName = "ellipsis" { didSet { needsDisplay = true } }
  var drawsChrome = false { didSet { needsDisplay = true } }
  var prefersUpward = false
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  override init(frame buttonFrame: NSRect, pullsDown flag: Bool) {
    super.init(frame: buttonFrame, pullsDown: flag)
    isBordered = false
    focusRingType = .exterior
    (cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
  }

  required init?(coder: NSCoder) { nil }

  override func mouseDown(with event: NSEvent) {
    guard isEnabled, let menu = self.menu else { return }
    let hiddenHeader = pullsDown && !menu.items.isEmpty
    let firstItem = hiddenHeader ? menu.items[0] : nil
    firstItem?.isHidden = true
    defer { firstItem?.isHidden = false }

    let visibleItems = menu.items.filter { !$0.isHidden }
    guard !visibleItems.isEmpty else { return }

    let menuFont = NSFont.menuFont(ofSize: 0)
    let maxItemW = visibleItems.reduce(CGFloat(156)) { best, item in
      guard !item.isSeparatorItem else { return best }
      let w = ceil((item.title as NSString).size(withAttributes: [.font: menuFont]).width) + 46
      return max(best, w)
    }
    let menuWidth = max(maxItemW, menu.size.width)
    let estimatedH = visibleItems.reduce(CGFloat(14)) { acc, item in
      acc + (item.isSeparatorItem ? 11 : 25)
    }
    let menuHeight = menu.size.height > 10 ? menu.size.height : estimatedH

    let frameInWindow = convert(bounds, to: nil)
    let windowWidth = window?.contentView?.bounds.width ?? 1040
    var anchorX: CGFloat = 0
    if frameInWindow.minX + menuWidth > windowWidth - 14 {
      anchorX = (windowWidth - 14 - menuWidth) - frameInWindow.minX
    }
    if frameInWindow.minX + anchorX < 14 {
      anchorX = 14 - frameInWindow.minX
    }

    let openUpward = prefersUpward || frameInWindow.minY < menuHeight + 18
    let anchorY: CGFloat = openUpward
      ? (isFlipped ? -menuHeight - 6 : bounds.height + menuHeight + 6)
      : (isFlipped ? bounds.height + 4 : -4)

    menu.popUp(positioning: nil, at: NSPoint(x: anchorX, y: anchorY), in: self)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
  }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
    let dark = NativeStyle.isDark(effectiveAppearance)
    let enabled = isEnabled
    let pressed = cell?.isHighlighted == true

    if drawsChrome {
      if dark {
        let fill = !enabled ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.04)
          : pressed ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.19)
          : hovered ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14)
          : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10)
        fill.setFill(); path.fill()
        NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.11 : 0.05).setStroke()
        path.lineWidth = 0.75; path.stroke()
      } else {
        let fill = !enabled ? NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.03)
          : pressed ? NSColor(srgbRed: 0.93, green: 0.935, blue: 0.945, alpha: 1)
          : hovered ? NSColor(srgbRed: 0.975, green: 0.978, blue: 0.984, alpha: 1)
          : NSColor.white
        fill.setFill(); path.fill()
        NSColor(srgbRed: 0, green: 0, blue: 0, alpha: enabled ? 0.15 : 0.07).setStroke()
        path.lineWidth = 0.75; path.stroke()
      }
    } else if enabled && (pressed || hovered) {
      let alpha: CGFloat = pressed ? (dark ? 0.14 : 0.10) : (dark ? 0.08 : 0.055)
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha)).setFill()
      path.fill()
    }

    let config = NSImage.SymbolConfiguration(pointSize: symbolName == "chevron.down" ? 10 : 12.5, weight: .medium)
    guard let icon = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
      .withSymbolConfiguration(config) else { return }
    let ink = dark
      ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.80 : 0.30)
      : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: enabled ? 0.76 : 0.30)
    let tinted = NativeStyle.tintedImage(icon, color: ink, appearance: effectiveAppearance)
    tinted.draw(in: NSRect(x: floor((bounds.width - icon.size.width) / 2),
                           y: floor((bounds.height - icon.size.height) / 2),
                           width: icon.size.width, height: icon.size.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class FloatingTipView: NSView {
  private let label = NSTextField(labelWithString: "")
  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    label.font = .systemFont(ofSize: 11.5, weight: .medium)
    label.alignment = .center
    label.lineBreakMode = .byTruncatingTail
    addSubview(label)
    isHidden = true
  }

  required init?(coder: NSCoder) { nil }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func present(text: String, anchor: NSView, in container: NSView) {
    guard !text.isEmpty, anchor.window === container.window, !anchor.isHidden else {
      isHidden = true
      return
    }
    label.stringValue = text
    let font = label.font ?? NSFont.systemFont(ofSize: 11.5, weight: .medium)
    let textW = ceil((text as NSString).size(withAttributes: [.font: font]).width)
    let tipW = min(max(64, textW + 20), max(140, container.bounds.width - 24))
    let tipH: CGFloat = 26

    let anchorRect = anchor.convert(anchor.bounds, to: container)
    var x = floor(anchorRect.midX - tipW / 2)
    x = max(12, min(container.bounds.width - 12 - tipW, x))
    var y = anchorRect.minY - tipH - 7
    if y < 10 { y = anchorRect.maxY + 7 }

    frame = NSRect(x: x, y: y, width: tipW, height: tipH)
    label.frame = NSRect(x: 9, y: 5, width: tipW - 18, height: 16)
    let dark = NativeStyle.isDark(effectiveAppearance)
    label.textColor = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.94) : NSColor.white
    isHidden = false
    needsDisplay = true
  }

  func dismiss() {
    isHidden = true
  }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
    let dark = NativeStyle.isDark(effectiveAppearance)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: dark ? 0.42 : 0.24)
    shadow.shadowOffset = NSSize(width: 0, height: -2)
    shadow.shadowBlurRadius = 7
    shadow.set()
    (dark ? NSColor(srgbRed: 0.16, green: 0.17, blue: 0.20, alpha: 0.96)
      : NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.94)).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor(srgbRed: 1, green: 1, blue: 1, alpha: dark ? 0.16 : 0.10).setStroke()
    path.lineWidth = 0.75
    path.stroke()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class ToolStripButton: NSButton {
  var symbolName: String { didSet { needsDisplay = true; invalidateIntrinsicContentSize(); superview?.needsLayout = true } }
  var caption: String = "" { didSet { needsDisplay = true; invalidateIntrinsicContentSize(); superview?.needsLayout = true } }
  var compactCaption: String = "" { didSet { needsDisplay = true; invalidateIntrinsicContentSize(); superview?.needsLayout = true } }
  var usesCompactCaption: Bool = false { didSet { needsDisplay = true; invalidateIntrinsicContentSize() } }
  var destructive = false { didSet { needsDisplay = true } }
  var hoverMessage: String?
  var onHoverChanged: ((NSView, String?) -> Void)?
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  init(symbolName: String) {
    self.symbolName = symbolName
    super.init(frame: .zero)
    title = ""
    isBordered = false
    focusRingType = .exterior
    setButtonType(.momentaryChange)
  }

  required init?(coder: NSCoder) { nil }

  var activeLabel: String {
    (usesCompactCaption && !compactCaption.isEmpty) ? compactCaption : caption
  }

  override var intrinsicContentSize: NSSize {
    let font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    let textW = activeLabel.isEmpty ? 0 : ceil((activeLabel as NSString).size(withAttributes: [.font: font]).width)
    let config = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .regular)
    let iconW = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
      .withSymbolConfiguration(config).map { ceil($0.size.width) } ?? 13
    let gap: CGFloat = textW > 0 ? 4.5 : 0
    return NSSize(width: iconW + gap + textW + 16, height: 24)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) {
    hovered = true
    if let msg = hoverMessage ?? toolTip, !msg.isEmpty { onHoverChanged?(self, msg) }
  }
  override func mouseExited(with event: NSEvent) {
    hovered = false
    onHoverChanged?(self, nil)
  }
  override func mouseDown(with event: NSEvent) {
    onHoverChanged?(self, nil)
    super.mouseDown(with: event)
  }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: 5.5, yRadius: 5.5).fill()
  }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let path = NSBezierPath(roundedRect: rect, xRadius: 5.5, yRadius: 5.5)
    let dark = NativeStyle.isDark(effectiveAppearance)
    let enabled = isEnabled
    let pressed = cell?.isHighlighted == true

    // Quiet borderless macOS utility buttons: zero box clutter at rest, crisp tint on hover/press
    if enabled && (hovered || pressed) {
      let fill: NSColor
      if destructive {
        fill = NSColor.systemRed.withAlphaComponent(pressed ? (dark ? 0.26 : 0.16) : (dark ? 0.16 : 0.09))
      } else {
        let alpha: CGFloat = pressed ? (dark ? 0.15 : 0.095) : (dark ? 0.09 : 0.055)
        fill = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
          : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha)
      }
      fill.setFill()
      path.fill()
    }

    let config = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .regular)
    let icon = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
      .withSymbolConfiguration(config)
    let ink: NSColor
    if enabled && destructive {
      ink = (hovered || pressed) ? NativeStyle.redInk : NativeStyle.redInk.withAlphaComponent(dark ? 0.88 : 0.84)
    } else {
      ink = dark
        ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? (hovered ? 0.94 : 0.74) : 0.28)
        : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: enabled ? (hovered ? 0.92 : 0.72) : 0.28)
    }

    let label = activeLabel
    let font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    let iconSize = icon?.size ?? .zero
    let gap: CGFloat = (icon != nil && !label.isEmpty) ? 4.5 : 0
    let textW = label.isEmpty ? 0 : min(max(0, bounds.width - 12 - iconSize.width - gap),
                                        ceil((label as NSString).size(withAttributes: [.font: font]).width))
    let textH = ceil((label as NSString).size(withAttributes: [.font: font]).height)
    let totalW = iconSize.width + gap + textW
    var x = floor((bounds.width - totalW) / 2)

    if let icon {
      let tinted = NativeStyle.tintedImage(icon, color: ink, appearance: effectiveAppearance)
      tinted.draw(in: NSRect(x: x, y: floor((bounds.height - iconSize.height) / 2),
                             width: iconSize.width, height: iconSize.height),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      x += iconSize.width + gap
    }
    if !label.isEmpty {
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = .byTruncatingTail
      let attr = NSAttributedString(string: label, attributes: [
        .font: font, .foregroundColor: ink, .paragraphStyle: paragraph
      ])
      attr.draw(in: NSRect(x: x, y: floor((bounds.height - textH) / 2), width: textW + 2, height: textH))
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class ActionToolStripView: NSView {
  let leadingButtons: [ToolStripButton]
  let trailingButton: ToolStripButton
  var buttons: [ToolStripButton] { leadingButtons + [trailingButton] }
  override var isFlipped: Bool { true }

  init(leadingButtons: [ToolStripButton], trailingButton: ToolStripButton) {
    self.leadingButtons = leadingButtons
    self.trailingButton = trailingButton
    super.init(frame: .zero)
    for button in leadingButtons + [trailingButton] { addSubview(button) }
  }

  required init?(coder: NSCoder) { nil }

  override func layout() {
    super.layout()
    let compactLabels = bounds.width < 600
    for btn in buttons { btn.usesCompactCaption = compactLabels }
    let btnH: CGFloat = 24
    let y = floor((bounds.height - btnH) / 2)
    let gap: CGFloat = compactLabels ? 2 : 4

    let trailingW = ceil(trailingButton.intrinsicContentSize.width)
    trailingButton.frame = NSRect(x: max(0, bounds.width - trailingW), y: y, width: trailingW, height: btnH)

    var x: CGFloat = 0
    let limit = max(0, trailingButton.frame.minX - 8)
    for button in leadingButtons {
      let w = min(max(36, ceil(button.intrinsicContentSize.width)), max(36, limit - x))
      button.frame = NSRect(x: x, y: y, width: w, height: btnH)
      x = button.frame.maxX + gap
    }
  }
}

@MainActor
private final class StatusDotView: NSView {
  var color: NSColor = .tertiaryLabelColor { didSet { needsDisplay = true } }
  override func draw(_ dirtyRect: NSRect) {
    color.setFill()
    NSBezierPath(ovalIn: bounds).fill()
  }
}

@MainActor
final class LibraryWallpaperView: NSImageView {
  var crops = false
  var showsPlaceholderIcon = true
  var cornerRadius: CGFloat = 8
  var onClick: (() -> Void)? { didSet { needsDisplay = true } }
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    guard onClick != nil else { trackingAreaRef = nil; return }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }
  override func mouseDown(with event: NSEvent) {
    if let onClick, image != nil {
      onClick()
    } else {
      super.mouseDown(with: event)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let clip = NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius)
    NSGraphicsContext.saveGraphicsState()
    clip.addClip()
    NativeStyle.wallpaperMatte.setFill()
    bounds.fill()
    if let image, image.size.width > 0, image.size.height > 0 {
      NSGraphicsContext.current?.imageInterpolation = .high
      let ratio = crops
        ? max(bounds.width / image.size.width, bounds.height / image.size.height)
        : min(bounds.width / image.size.width, bounds.height / image.size.height)
      let size = NSSize(width: image.size.width * ratio, height: image.size.height * ratio)
      image.draw(in: NSRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                            width: size.width, height: size.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      if hovered && onClick != nil {
        NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.36).setFill()
        bounds.fill()
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        if let zoom = NSImage(systemSymbolName: "arrow.up.left.and.arrow.down.right", accessibilityDescription: nil)?
          .withSymbolConfiguration(config) {
          let tinted = NativeStyle.tintedImage(zoom, color: .white, appearance: effectiveAppearance)
          tinted.draw(in: NSRect(x: floor((bounds.width - zoom.size.width) / 2),
                                 y: floor((bounds.height - zoom.size.height) / 2),
                                 width: zoom.size.width, height: zoom.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
      }
    } else if showsPlaceholderIcon {
      let config = NSImage.SymbolConfiguration(pointSize: bounds.width < 80 ? 13 : 22, weight: .regular)
      if let symbol = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let dark = NativeStyle.isDark(effectiveAppearance)
        let tint = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.28)
          : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.24)
        let tinted = NativeStyle.tintedImage(symbol, color: tint, appearance: effectiveAppearance)
        tinted.draw(in: NSRect(x: floor((bounds.width - symbol.size.width) / 2),
                               y: floor((bounds.height - symbol.size.height) / 2),
                               width: symbol.size.width, height: symbol.size.height),
                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      }
    }
    NSGraphicsContext.restoreGraphicsState()
    let strokeRect = bounds.insetBy(dx: 0.5, dy: 0.5)
    let strokePath = NSBezierPath(roundedRect: strokeRect, xRadius: max(0, cornerRadius - 0.5),
                                  yRadius: max(0, cornerRadius - 0.5))
    NativeStyle.artworkStroke.setStroke()
    strokePath.lineWidth = 0.75
    strokePath.stroke()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class ThumbnailBadgeView: NSView {
  let label = NSTextField(labelWithString: "")
  var dotColor: NSColor = .systemGreen { didSet { needsDisplay = true } }
  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    label.font = .systemFont(ofSize: 10.5, weight: .semibold)
    label.textColor = .white
    addSubview(label)
  }

  required init?(coder: NSCoder) { nil }

  var preferredWidth: CGFloat {
    let font = label.font ?? NSFont.systemFont(ofSize: 10.5, weight: .semibold)
    return ceil((label.stringValue as NSString).size(withAttributes: [.font: font]).width) + 28
  }

  override func layout() {
    super.layout()
    label.frame = NSRect(x: 18, y: 2.5, width: max(0, bounds.width - 24), height: 15)
  }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let r = rect.height / 2
    let path = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
    NSColor(srgbRed: 0.05, green: 0.06, blue: 0.085, alpha: 0.76).setFill()
    path.fill()
    NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18).setStroke()
    path.lineWidth = 0.75
    path.stroke()
    let dot = NSRect(x: 8, y: floor((bounds.height - 6) / 2), width: 6, height: 6)
    dotColor.setFill()
    NSBezierPath(ovalIn: dot).fill()
  }
}

@MainActor
private final class CardHoverPillView: NSView {
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -2)
    shadow.shadowBlurRadius = 8
    shadow.set()
    NSColor(srgbRed: 0.06, green: 0.07, blue: 0.095, alpha: 0.84).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.20).setStroke()
    path.lineWidth = 0.75
    path.stroke()
  }
}

@MainActor
private final class ThemeCardView: NSView {
  let artwork = LibraryWallpaperView()
  let name = NSTextField(wrappingLabelWithString: "")
  let authorLabel = NSTextField(labelWithString: "")
  let missingLabel = NSTextField(wrappingLabelWithString: "")
  let badge = ThumbnailBadgeView()
  let hoverBar = CardHoverPillView()
  let hoverPreviewButton = MacPushButton()
  let hoverDivider = NSView()
  let hoverPrimaryButton = MacPushButton()
  var themeID = ""
  var contextMenuProvider: ((String) -> NSMenu?)?
  var onDoubleClick: ((String) -> Void)?
  var onQuickLook: ((String) -> Void)?
  var onQuickPrimary: ((String) -> Void)?
  var hoverActionsEnabled = true { didSet { updateHoverVisibility() } }
  var selected = false { didSet { updateTypography(); needsDisplay = true } }
  private var hovered = false { didSet { updateHoverVisibility(); needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?
  override var isFlipped: Bool { true }

  override init(frame: NSRect) {
    super.init(frame: frame)
    artwork.crops = true
    artwork.cornerRadius = 9
    artwork.setAccessibilityElement(false)
    name.maximumNumberOfLines = 2
    name.lineBreakMode = .byWordWrapping
    (name.cell as? NSTextFieldCell)?.truncatesLastVisibleLine = true
    authorLabel.font = .systemFont(ofSize: 11.5)
    authorLabel.textColor = .secondaryLabelColor
    authorLabel.lineBreakMode = .byTruncatingTail
    authorLabel.isHidden = true
    missingLabel.font = .systemFont(ofSize: 11.5)
    missingLabel.textColor = .secondaryLabelColor
    missingLabel.alignment = .center
    missingLabel.maximumNumberOfLines = 2
    missingLabel.isHidden = true

    hoverPreviewButton.kind = .cardPill
    hoverPreviewButton.symbolName = "eye"
    hoverPreviewButton.target = self
    hoverPreviewButton.action = #selector(triggerQuickLook)
    hoverPrimaryButton.kind = .cardPill
    hoverPrimaryButton.target = self
    hoverPrimaryButton.action = #selector(triggerQuickPrimary)
    hoverDivider.wantsLayer = true
    hoverDivider.layer?.backgroundColor = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22).cgColor
    hoverBar.addSubview(hoverPreviewButton)
    hoverBar.addSubview(hoverDivider)
    hoverBar.addSubview(hoverPrimaryButton)
    hoverBar.isHidden = true

    updateTypography()
    for view in [artwork, missingLabel, badge, hoverBar, name, authorLabel] { addSubview(view) }
  }

  required init?(coder: NSCoder) { nil }

  @objc private func triggerQuickLook() { onQuickLook?(themeID) }
  @objc private func triggerQuickPrimary() { onQuickPrimary?(themeID) }

  private func updateHoverVisibility() {
    hoverBar.isHidden = !hovered || !hoverActionsEnabled || !missingLabel.isHidden
    if !hoverBar.isHidden { needsLayout = true }
  }

  override func menu(for event: NSEvent) -> NSMenu? {
    contextMenuProvider?(themeID)
  }

  override func mouseDown(with event: NSEvent) {
    super.mouseDown(with: event)
    if event.clickCount == 2 {
      onDoubleClick?(themeID)
    }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }

  private func updateTypography() {
    name.font = .systemFont(ofSize: 13, weight: selected ? .semibold : .medium)
    name.textColor = selected ? .labelColor : NativeStyle.secondaryCardTitle
  }

  private var artworkRect: NSRect {
    let inset: CGFloat = 5
    let width = max(0, bounds.width - inset * 2)
    return NSRect(x: inset, y: inset, width: width, height: floor(width * 0.60))
  }

  override func layout() {
    super.layout()
    let cover = artworkRect
    artwork.frame = cover
    missingLabel.frame = NSRect(x: cover.minX + 14, y: cover.midY + 14, width: max(0, cover.width - 28), height: 34)
    let badgeWidth = min(cover.width - 16, badge.preferredWidth)
    badge.frame = NSRect(x: cover.maxX - badgeWidth - 9, y: cover.minY + 9, width: badgeWidth, height: 20)

    let prevW = ceil(hoverPreviewButton.intrinsicContentSize.width)
    let primW = ceil(hoverPrimaryButton.intrinsicContentSize.width)
    let pillW = min(cover.width - 20, prevW + 1 + primW + 14)
    let pillH: CGFloat = 30
    hoverBar.frame = NSRect(x: cover.minX + floor((cover.width - pillW) / 2),
                            y: cover.maxY - pillH - 10,
                            width: pillW, height: pillH)
    hoverPreviewButton.frame = NSRect(x: 4, y: 3, width: prevW, height: 24)
    hoverDivider.frame = NSRect(x: hoverPreviewButton.frame.maxX + 3, y: 8, width: 1, height: 14)
    hoverPrimaryButton.frame = NSRect(x: hoverDivider.frame.maxX + 3, y: 3,
                                      width: max(48, pillW - hoverDivider.frame.maxX - 7), height: 24)

    let hasAuthor = !authorLabel.isHidden && !authorLabel.stringValue.isEmpty
    name.maximumNumberOfLines = hasAuthor ? 1 : 2
    name.frame = NSRect(x: 7, y: cover.maxY + 9, width: max(0, bounds.width - 14), height: hasAuthor ? 18 : 36)
    authorLabel.frame = NSRect(x: 7, y: cover.maxY + 28, width: max(0, bounds.width - 14), height: 15)
  }

  override func draw(_ dirtyRect: NSRect) {
    let cover = artworkRect
    guard cover.width > 0, cover.height > 0 else { return }
    let dark = NativeStyle.isDark(effectiveAppearance)
    if !dark {
      NSGraphicsContext.saveGraphicsState()
      let shadow = NSShadow()
      shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: selected ? 0.14 : (hovered ? 0.13 : 0.08))
      shadow.shadowOffset = NSSize(width: 0, height: -2)
      shadow.shadowBlurRadius = selected || hovered ? 10 : 6
      shadow.set()
      NSColor.black.withAlphaComponent(0.01).setFill()
      NSBezierPath(roundedRect: cover, xRadius: 9, yRadius: 9).fill()
      NSGraphicsContext.restoreGraphicsState()
    }
    if selected {
      let ringRect = cover.insetBy(dx: -3, dy: -3)
      let ringPath = NSBezierPath(roundedRect: ringRect, xRadius: 12, yRadius: 12)
      NSColor.controlAccentColor.setStroke()
      ringPath.lineWidth = 2.4
      ringPath.stroke()
    } else if hovered {
      let hoverRect = cover.insetBy(dx: -2, dy: -2)
      let hoverPath = NSBezierPath(roundedRect: hoverRect, xRadius: 11, yRadius: 11)
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.20)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.16)).setStroke()
      hoverPath.lineWidth = 1.2
      hoverPath.stroke()
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class ThemeCardItem: NSCollectionViewItem {
  override func loadView() { view = ThemeCardView() }
  override var isSelected: Bool { didSet { (view as? ThemeCardView)?.selected = isSelected } }
}

@MainActor
private final class CodexRegionMapView: NSView {
  enum Zone: Int, CaseIterable {
    case wallpaper = 0
    case sidebar = 1
    case messages = 2
    case composer = 3
    case menu = 4
  }

  var onSelectZone: ((Zone) -> Void)?
  var onHoverZone: ((Zone?) -> Void)?

  private var artwork: NSImage?
  private var draft = ThemeAppearanceValues()
  private var authoredTransparency: Double = 30
  private var chinese = false
  private var hoveredZone: Zone? {
    didSet {
      if hoveredZone != oldValue {
        onHoverZone?(hoveredZone)
        needsDisplay = true
      }
    }
  }
  private var selectedZone: Zone? { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?
  override var isFlipped: Bool { true }

  func update(artwork: NSImage?, draft: ThemeAppearanceValues, authoredTransparency: Double, chinese: Bool) {
    self.artwork = artwork
    self.draft = draft
    self.authoredTransparency = authoredTransparency
    self.chinese = chinese
    needsDisplay = true
  }

  func updateArtwork(_ artwork: NSImage?) {
    self.artwork = artwork
    needsDisplay = true
  }

  func highlightZone(_ zone: Zone?) {
    selectedZone = zone
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(rect: bounds,
                              options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseMoved(with event: NSEvent) {
    hoveredZone = zone(at: convert(event.locationInWindow, from: nil))
  }

  override func mouseExited(with event: NSEvent) {
    hoveredZone = nil
  }

  override func mouseDown(with event: NSEvent) {
    let hit = zone(at: convert(event.locationInWindow, from: nil))
    selectedZone = hit
    onSelectZone?(hit)
  }

  private var titlebarHeight: CGFloat { 20 }

  private func rect(for zone: Zone) -> NSRect {
    let w = bounds.width
    let top = titlebarHeight
    let bodyH = max(40, bounds.height - top)
    let pad: CGFloat = 7
    let gap: CGFloat = 6
    let sidebarW = floor(w * 0.28)
    let rightX = pad + sidebarW + gap
    let rightW = max(50, w - rightX - pad)
    let composerH: CGFloat = 30
    let menuW: CGFloat = min(64, floor(rightW * 0.40))
    switch zone {
    case .wallpaper:
      return NSRect(x: 0, y: top, width: w, height: bodyH)
    case .sidebar:
      return NSRect(x: pad, y: top + pad, width: sidebarW, height: max(20, bodyH - pad * 2))
    case .menu:
      return NSRect(x: rightX + rightW - menuW - 5, y: top + pad + 5, width: menuW, height: 26)
    case .messages:
      return NSRect(x: rightX, y: top + pad, width: rightW, height: max(24, bodyH - pad * 2 - composerH - gap))
    case .composer:
      return NSRect(x: rightX, y: top + bodyH - pad - composerH, width: rightW, height: composerH)
    }
  }

  private func zone(at point: NSPoint) -> Zone {
    if rect(for: .menu).contains(point) { return .menu }
    if rect(for: .composer).contains(point) { return .composer }
    if rect(for: .sidebar).contains(point) { return .sidebar }
    if rect(for: .messages).contains(point) { return .messages }
    return .wallpaper
  }

  private func parseHex(_ hex: String?, fallback: NSColor) -> NSColor {
    guard let hex, hex.hasPrefix("#"), hex.count == 7,
          let rgb = UInt32(hex.dropFirst(), radix: 16) else { return fallback }
    return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                   green: CGFloat((rgb >> 8) & 255) / 255,
                   blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }

  private func surfaceAlpha(for transparency: Double?) -> CGFloat {
    let base = draft.transparencyEnabled ? (draft.globalTransparency ?? authoredTransparency) : authoredTransparency
    let pct = draft.transparencyEnabled ? (transparency ?? base) : authoredTransparency
    return CGFloat(max(0.10, min(0.94, (100.0 - pct) / 100.0)))
  }

  override func draw(_ dirtyRect: NSRect) {
    let darkUI = NativeStyle.isDark(effectiveAppearance)
    let outerPath = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
    if !darkUI {
      NSGraphicsContext.saveGraphicsState()
      let shadow = NSShadow()
      shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.14)
      shadow.shadowOffset = NSSize(width: 0, height: -2)
      shadow.shadowBlurRadius = 8
      shadow.set()
      NSColor.black.withAlphaComponent(0.01).setFill()
      outerPath.fill()
      NSGraphicsContext.restoreGraphicsState()
    }

    let clip = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
    NSGraphicsContext.saveGraphicsState()
    clip.addClip()

    let isLightShell = draft.shell == "light"
    let titlebarRect = NSRect(x: 0, y: 0, width: bounds.width, height: titlebarHeight)
    (isLightShell
      ? NSColor(srgbRed: 0.94, green: 0.945, blue: 0.955, alpha: 1)
      : NSColor(srgbRed: 0.12, green: 0.128, blue: 0.148, alpha: 1)).setFill()
    titlebarRect.fill()

    // Subtle monochrome diagram header — explicitly labeled as a simulated schematic, never a live Codex window
    let dotColor = isLightShell ? NSColor(srgbRed: 0.15, green: 0.16, blue: 0.20, alpha: 0.24)
      : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.24)
    for idx in 0..<3 {
      dotColor.setFill()
      NSBezierPath(ovalIn: NSRect(x: 7 + CGFloat(idx) * 8, y: 7.5, width: 5, height: 5)).fill()
    }
    let barTitleFont = NSFont.systemFont(ofSize: 9, weight: .medium)
    let barTitleInk = isLightShell ? NSColor(srgbRed: 0.15, green: 0.16, blue: 0.20, alpha: 0.72)
      : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.68)
    let barPara = NSMutableParagraphStyle()
    barPara.alignment = .right
    let barTitle = NSAttributedString(string: chinese ? "效果示意（模拟）" : "Simulated schematic", attributes: [
      .font: barTitleFont, .foregroundColor: barTitleInk, .paragraphStyle: barPara
    ])
    barTitle.draw(in: NSRect(x: 34, y: 4.5, width: max(0, bounds.width - 42), height: 11))
    (isLightShell ? NSColor.black.withAlphaComponent(0.08) : NSColor.white.withAlphaComponent(0.08)).setFill()
    NSRect(x: 0, y: titlebarHeight - 1, width: bounds.width, height: 1).fill()

    let bodyRect = rect(for: .wallpaper)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: bodyRect).addClip()
    NativeStyle.wallpaperMatte.setFill()
    bodyRect.fill()
    if let artwork, artwork.size.width > 0, artwork.size.height > 0 {
      NSGraphicsContext.current?.imageInterpolation = .high
      let ratio = max(bodyRect.width / artwork.size.width, bodyRect.height / artwork.size.height)
      let size = NSSize(width: artwork.size.width * ratio, height: artwork.size.height * ratio)
      artwork.draw(in: NSRect(x: bodyRect.minX + (bodyRect.width - size.width) / 2,
                              y: bodyRect.minY + (bodyRect.height - size.height) / 2,
                              width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    let tintColor = parseHex(draft.overlayColor, fallback: isLightShell ? .white : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 1))
    let tintAlpha = CGFloat(min(0.82, max(0, (draft.overlayOpacity ?? (draft.overlayColor != nil ? 35 : 14)) / 100.0)))
    tintColor.withAlphaComponent(tintAlpha).setFill()
    bodyRect.fill()
    NSGraphicsContext.restoreGraphicsState()

    let baseSurface = isLightShell
      ? NSColor(srgbRed: 0.96, green: 0.97, blue: 0.985, alpha: 1)
      : NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1)
    let textInk = parseHex(draft.textColor, fallback: isLightShell
      ? NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.92)
      : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.92))
    let mutedInk = parseHex(draft.mutedColor, fallback: textInk.withAlphaComponent(0.55))
    let accentInk = parseHex(draft.accentColor, fallback: .controlAccentColor)
    let borderAlpha = CGFloat(max(0.20, min(0.88, (draft.borderOpacity ?? 26) / 100.0)))
    let defaultBorder = (isLightShell ? NSColor.black : NSColor.white).withAlphaComponent(borderAlpha * 0.55)

    func drawZone(_ zone: Zone, fill: NSColor, title: String) {
      let r = rect(for: zone)
      let path = NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6)
      fill.setFill()
      path.fill()
      let active = hoveredZone == zone || selectedZone == zone
      if active {
        NSColor.controlAccentColor.withAlphaComponent(0.16).setFill()
        path.fill()
      }
      (active ? NSColor.controlAccentColor : defaultBorder).setStroke()
      path.lineWidth = active ? 1.6 : 0.75
      path.stroke()

      let font = NSFont.systemFont(ofSize: 9.5, weight: active ? .semibold : .medium)
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = .byTruncatingTail
      let attr = NSAttributedString(string: title, attributes: [
        .font: font, .foregroundColor: textInk.withAlphaComponent(active ? 1.0 : 0.88), .paragraphStyle: paragraph
      ])
      attr.draw(in: NSRect(x: r.minX + 6, y: r.minY + 4, width: max(0, r.width - 12), height: 12))
    }

    drawZone(.sidebar, fill: baseSurface.withAlphaComponent(surfaceAlpha(for: draft.sidebar)),
             title: chinese ? "左侧栏" : "Sidebar")
    let sideR = rect(for: .sidebar)
    accentInk.withAlphaComponent(0.86).setFill()
    NSBezierPath(roundedRect: NSRect(x: sideR.minX + 6, y: sideR.minY + 23, width: max(14, sideR.width - 14), height: 7),
                 xRadius: 3.5, yRadius: 3.5).fill()
    textInk.withAlphaComponent(0.32).setFill()
    NSBezierPath(roundedRect: NSRect(x: sideR.minX + 6, y: sideR.minY + 36, width: max(12, sideR.width - 20), height: 4),
                 xRadius: 2, yRadius: 2).fill()
    mutedInk.withAlphaComponent(0.28).setFill()
    NSBezierPath(roundedRect: NSRect(x: sideR.minX + 6, y: sideR.minY + 45, width: max(10, sideR.width - 26), height: 3.5),
                 xRadius: 1.75, yRadius: 1.75).fill()
    mutedInk.withAlphaComponent(0.22).setFill()
    NSBezierPath(roundedRect: NSRect(x: sideR.minX + 6, y: sideR.minY + 54, width: max(12, sideR.width - 18), height: 3.5),
                 xRadius: 1.75, yRadius: 1.75).fill()

    drawZone(.messages, fill: baseSurface.withAlphaComponent(surfaceAlpha(for: draft.message)),
             title: chinese ? "会话卡片" : "Cards")
    let msgR = rect(for: .messages)
    textInk.withAlphaComponent(0.46).setFill()
    NSBezierPath(roundedRect: NSRect(x: msgR.minX + 6, y: msgR.minY + 23, width: min(76, max(24, msgR.width - 78)), height: 4),
                 xRadius: 2, yRadius: 2).fill()
    mutedInk.withAlphaComponent(0.35).setFill()
    NSBezierPath(roundedRect: NSRect(x: msgR.minX + 6, y: msgR.minY + 31, width: min(56, max(18, msgR.width - 92)), height: 3.5),
                 xRadius: 1.75, yRadius: 1.75).fill()
    textInk.withAlphaComponent(0.30).setFill()
    NSBezierPath(roundedRect: NSRect(x: msgR.minX + 6, y: msgR.minY + 43, width: min(92, max(28, msgR.width - 42)), height: 4),
                 xRadius: 2, yRadius: 2).fill()
    mutedInk.withAlphaComponent(0.26).setFill()
    NSBezierPath(roundedRect: NSRect(x: msgR.minX + 6, y: msgR.minY + 51, width: min(68, max(22, msgR.width - 68)), height: 3.5),
                 xRadius: 1.75, yRadius: 1.75).fill()

    let menuBase = parseHex(draft.menuColor, fallback: baseSurface)
    let menuAlpha = CGFloat(max(0.18, min(0.95, (100.0 - (draft.menuTransparency ?? 28)) / 100.0)))
    drawZone(.menu, fill: menuBase.withAlphaComponent(menuAlpha), title: chinese ? "菜单" : "Menu")
    let menuR = rect(for: .menu)
    mutedInk.withAlphaComponent(0.35).setFill()
    NSBezierPath(roundedRect: NSRect(x: menuR.minX + 6, y: menuR.minY + 18, width: max(12, menuR.width - 16), height: 2.5),
                 xRadius: 1.25, yRadius: 1.25).fill()

    let compBase = parseHex(draft.composerColor, fallback: baseSurface)
    drawZone(.composer, fill: compBase.withAlphaComponent(surfaceAlpha(for: draft.composer)),
             title: chinese ? "输入框" : "Input")
    let compR = rect(for: .composer)
    let caretInk = parseHex(draft.caretColor, fallback: accentInk)
    caretInk.setFill()
    NSRect(x: compR.maxX - 24, y: compR.minY + 9, width: 1.5, height: 12).fill()
    accentInk.setFill()
    NSBezierPath(ovalIn: NSRect(x: compR.maxX - 16, y: compR.minY + 10, width: 9, height: 9)).fill()

    NSGraphicsContext.restoreGraphicsState()

    let borderPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 9.5, yRadius: 9.5)
    let wallActive = hoveredZone == .wallpaper || selectedZone == .wallpaper
    (wallActive ? NSColor.controlAccentColor : NativeStyle.artworkStroke).setStroke()
    borderPath.lineWidth = wallActive ? 1.6 : 0.75
    borderPath.stroke()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class SectionTabBarView: NSView {
  var onSelect: ((Int) -> Void)?
  private var buttons: [NSButton] = []
  private var activeIndex = 0 { didSet { needsDisplay = true; updateButtonStyles() } }
  override var isFlipped: Bool { true }

  init(count: Int) {
    super.init(frame: .zero)
    for idx in 0..<count {
      let btn = NSButton(title: "", target: nil, action: nil)
      btn.isBordered = false
      btn.focusRingType = .exterior
      btn.tag = idx
      btn.target = self
      btn.action = #selector(tapTab(_:))
      addSubview(btn)
      buttons.append(btn)
    }
  }

  required init?(coder: NSCoder) { nil }

  func setTitles(_ titles: [String]) {
    for (idx, title) in titles.enumerated() where buttons.indices.contains(idx) {
      buttons[idx].title = title
    }
    updateButtonStyles()
    needsLayout = true
    needsDisplay = true
  }

  func setActive(_ index: Int) {
    guard buttons.indices.contains(index) else { return }
    activeIndex = index
  }

  var preferredWidth: CGFloat {
    let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    let widths = buttons.map { ceil(($0.title as NSString).size(withAttributes: [.font: font]).width) + 18 }
    return widths.reduce(4, +)
  }

  override func layout() {
    super.layout()
    let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    let rawWidths = buttons.map { max(48, ceil(($0.title as NSString).size(withAttributes: [.font: font]).width) + 16) }
    let sum = rawWidths.reduce(0, +)
    let avail = max(120, bounds.width - 4)
    let scale = sum > avail ? (avail / sum) : 1
    var x: CGFloat = 2
    for (idx, btn) in buttons.enumerated() {
      let w = idx == buttons.count - 1 ? max(36, bounds.width - 2 - x) : floor(rawWidths[idx] * scale)
      btn.frame = NSRect(x: x, y: 2, width: w, height: max(20, bounds.height - 4))
      x += w
    }
  }

  private func updateButtonStyles() {
    let dark = NativeStyle.isDark(effectiveAppearance)
    for (idx, btn) in buttons.enumerated() {
      let active = idx == activeIndex
      let font = NSFont.systemFont(ofSize: 12, weight: active ? .semibold : .regular)
      let ink: NSColor = active
        ? (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96) : NSColor(srgbRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.96))
        : (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.64) : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.62))
      let para = NSMutableParagraphStyle()
      para.alignment = .center
      para.lineBreakMode = .byTruncatingTail
      btn.attributedTitle = NSAttributedString(string: btn.title, attributes: [
        .font: font, .foregroundColor: ink, .paragraphStyle: para
      ])
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = NativeStyle.isDark(effectiveAppearance)
    let track = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
    (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.06)
      : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.055)).setFill()
    track.fill()

    if buttons.indices.contains(activeIndex) {
      let pillRect = buttons[activeIndex].frame
      let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 5.5, yRadius: 5.5)
      if dark {
        NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16).setFill()
        pillPath.fill()
      } else {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09)
        shadow.shadowOffset = NSSize(width: 0, height: -0.75)
        shadow.shadowBlurRadius = 2
        shadow.set()
        NSColor.white.setFill()
        pillPath.fill()
        NSGraphicsContext.restoreGraphicsState()
      }
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateButtonStyles()
    needsDisplay = true
  }

  @objc private func tapTab(_ sender: NSButton) {
    activeIndex = sender.tag
    onSelect?(sender.tag)
  }
}

@MainActor
private final class AppearanceStatusBannerView: NSView {
  enum Severity { case info, warning, error }
  var severity: Severity = .info { didSet { needsDisplay = true } }
  let label = NSTextField(wrappingLabelWithString: "")
  let primaryAction = MacPushButton()
  let secondaryAction = MacPushButton()
  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    label.font = .systemFont(ofSize: 12, weight: .medium)
    label.maximumNumberOfLines = 2
    label.lineBreakMode = .byWordWrapping
    primaryAction.kind = .compactSecondary
    secondaryAction.kind = .compactSecondary
    primaryAction.isHidden = true
    secondaryAction.isHidden = true
    for v in [label, primaryAction, secondaryAction] { addSubview(v) }
  }

  required init?(coder: NSCoder) { nil }

  override func layout() {
    super.layout()
    let pad: CGFloat = 18
    var right = bounds.width - pad
    for btn in [secondaryAction, primaryAction] where !btn.isHidden {
      let bw = max(72, ceil(btn.intrinsicContentSize.width))
      btn.frame = NSRect(x: right - bw, y: floor((bounds.height - 24) / 2), width: bw, height: 24)
      right = btn.frame.minX - 6
    }
    let textW = max(120, right - pad - 6)
    let measured = NSAttributedString(
      string: label.stringValue,
      attributes: [.font: label.font ?? NSFont.systemFont(ofSize: 12, weight: .medium)]
    ).boundingRect(with: NSSize(width: textW, height: 36), options: [.usesLineFragmentOrigin, .usesFontLeading])
    let textH = min(34, max(16, ceil(measured.height)))
    label.frame = NSRect(x: pad, y: floor((bounds.height - textH) / 2), width: textW, height: textH)
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = NativeStyle.isDark(effectiveAppearance)
    let fill: NSColor
    switch severity {
    case .error:
      fill = NSColor.systemRed.withAlphaComponent(dark ? 0.16 : 0.08)
    case .warning:
      fill = NSColor.systemOrange.withAlphaComponent(dark ? 0.16 : 0.09)
    case .info:
      fill = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.045)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.03)
    }
    fill.setFill()
    bounds.fill()
    NativeStyle.hairline.setFill()
    NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class SettingsGroupCardView: NSView {
  var rowDividerYs: [CGFloat] = [] { didSet { needsDisplay = true } }
  var highlighted = false { didSet { needsDisplay = true } }
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    guard rect.width > 0, rect.height > 0 else { return }
    let dark = NativeStyle.isDark(effectiveAppearance)
    let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
    if !dark {
      NSGraphicsContext.saveGraphicsState()
      let shadow = NSShadow()
      shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.045)
      shadow.shadowOffset = NSSize(width: 0, height: -1)
      shadow.shadowBlurRadius = 3
      shadow.set()
      NativeStyle.cardSurface.setFill()
      path.fill()
      NSGraphicsContext.restoreGraphicsState()
    } else {
      NativeStyle.cardSurface.setFill()
      path.fill()
    }

    let strokeColor = highlighted ? NSColor.controlAccentColor.withAlphaComponent(0.75) : NativeStyle.hairline
    strokeColor.setStroke()
    path.lineWidth = highlighted ? 1.5 : 0.75
    path.stroke()

    NativeStyle.innerHairline.setFill()
    for y in rowDividerYs {
      NSRect(x: 16, y: y, width: max(0, bounds.width - 32), height: 1).fill()
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class PerThemeAppearanceView: NSView, NSTextFieldDelegate {
  private final class FormDoc: NSView { override var isFlipped: Bool { true } }

  private enum Choice: Equatable {
    case custom
    case preset(String)
    case profile(String)
  }

  private struct ColorControl {
    let key: WritableKeyPath<ThemeAppearanceValues, String?>
    let defaultHex: String
    let en: String
    let zh: String
    let cardIndex: Int
    let rowIndex: Int
    let toggle: NSButton
    let hexLabel: NSTextField
    let well: NSColorWell
  }

  private struct NumberControl {
    let read: (ThemeAppearanceValues) -> Double?
    let write: (inout ThemeAppearanceValues, Double?) -> Void
    let defaultValue: Double
    let isArea: Bool
    let keepsTransparency: Bool
    let unit: String
    let en: String
    let zh: String
    let cardIndex: Int
    let rowIndex: Int
    let label: NSTextField
    let slider: NSSlider
    let input: NSTextField
    let unitLabel: NSTextField
  }

  var onPreview: ((String, ThemeAppearanceValues) throws -> Void)?
  var onSave: ((String, ThemeAppearanceValues, String?, [String: ThemeAppearanceValues], String?) throws -> Void)?
  var onPreviewSafeCSSAsync: ((String, String, @escaping (Result<Void, Error>) -> Void) -> Void)?
  var onSetPickModeAsync: ((String, Bool, @escaping (Result<Void, Error>) -> Void) -> Void)?
  var onHighlightPart: ((String, SafeCSSPart?) -> Void)?
  var onCopyToTheme: ((String, ThemeAppearanceValues, String) throws -> Void)?
  var onReloadLatest: ((String) -> Void)?
  var onExportZIP: ((String) -> Void)?
  var onDirtyChanged: ((Bool) -> Void)?
  var onConnectionStateChanged: ((ThemeAppearanceConnectionState) -> Void)?
  var confirmSheetPresenter: ((NSAlert, @escaping (NSApplication.ModalResponse) -> Void) -> Void)?

  private let ribbon = ContentPaneView()
  private let sectionTabs = SectionTabBarView(count: 5)
  private let profileLabel = NSTextField(labelWithString: "")
  private let profilePicker = NSPopUpButton()
  private let saveAsButton = MacPushButton()
  private let profileMenuButton = MacMenuPopUpButton(frame: .zero, pullsDown: true)

  private let statusBanner = AppearanceStatusBannerView()

  private let scrollBackdrop = ContentPaneView()
  private let scroll = NSScrollView()
  private let doc = FormDoc()

  private let schematicCard = SettingsGroupCardView()
  private let regionMap = CodexRegionMapView()
  private let schematicTitle = NSTextField(labelWithString: "")
  private let schematicHint = NSTextField(wrappingLabelWithString: "")
  private let schematicSummary = NSTextField(labelWithString: "")

  private var groupCards: [SettingsGroupCardView] = []
  private var sectionHeaders: [(NSTextField, String, String)] = []
  private var sectionOffsets: [CGFloat] = []
  private var cardRowCounts: [Int] = [0, 0, 0, 0]
  private let shellLabel = NSTextField(labelWithString: "")
  private let shellPicker = NSPopUpButton()
  private let transparencyToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private let followThemeToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private var colorRows: [ColorControl] = []
  private var numberRows: [NumberControl] = []
  private let partSectionHeading = NSTextField(labelWithString: "")
  private let partInspectorCard = PartStyleInspectorCardView()
  private var draftSafeCSS = ""
  private var pickModeActive = false
  private var pendingStartPickOnLive = false

  private let footer = ContentPaneView()
  private let exportButton = MacPushButton()
  private let statusLabel = NSTextField(labelWithString: "")
  private let revertButton = MacPushButton()
  private let saveButton = MacPushButton()

  private var chinese = false
  private var busy = false
  private var themeID = ""
  private var themeDisplayName = ""
  private var artworkImage: NSImage?
  private var otherThemes: [SavedThemeOption] = []
  private var initialData: ThemeAppearanceWorkspaceData?
  private var draft = ThemeAppearanceValues()
  private var selectedProfile: String?
  private var profiles: [String: ThemeAppearanceValues] = [:]
  private var presets: [String: ThemeAppearanceValues] = [:]
  private var authoredTransparency: Double = 30
  private var isLiveTarget = false
  private var offlineReason: String?
  private var canOpenCodex = false
  var onOpenCodex: (() -> Void)?
  var onPreviewAsync: ((String, ThemeAppearanceValues, @escaping (Result<Void, Error>) -> Void) -> Void)?
  private var previewGeneration = 0
  private var previewPending = false
  private var canEditInCodex = false
  private var connectionState: ThemeAppearanceConnectionState = .disconnected
  private var persistentBannerMessage: (severity: AppearanceStatusBannerView.Severity, message: String, canRetrySave: Bool, canReload: Bool)?
  private var suppressEditing = false

  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    build()
  }

  required init?(coder: NSCoder) { nil }

  private func build() {
    ribbon.bottomHairline = true
    ribbon.fill = NativeStyle.barFill

    sectionTabs.onSelect = { [weak self] idx in self?.scrollToSection(idx) }
    profileLabel.font = .systemFont(ofSize: 12)
    profileLabel.textColor = .secondaryLabelColor
    profilePicker.controlSize = .regular
    profilePicker.target = self
    profilePicker.action = #selector(selectProfileItem(_:))
    profilePicker.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-profile")
    profilePicker.setAccessibilityIdentifier("theme-library.appearance-profile")

    saveAsButton.kind = .compactSecondary
    saveAsButton.target = self
    saveAsButton.action = #selector(saveAsNewProfile)
    saveAsButton.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-save-as")
    saveAsButton.setAccessibilityIdentifier("theme-library.appearance-save-as")

    profileMenuButton.symbolName = "ellipsis"
    profileMenuButton.drawsChrome = true
    profileMenuButton.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-profile-menu")
    profileMenuButton.setAccessibilityIdentifier("theme-library.appearance-profile-menu")

    for view in [sectionTabs, profileLabel, profilePicker, saveAsButton, profileMenuButton] {
      ribbon.addSubview(view)
    }
    addSubview(ribbon)

    statusBanner.isHidden = true
    statusBanner.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-banner")
    statusBanner.setAccessibilityIdentifier("theme-library.appearance-banner")
    statusBanner.primaryAction.target = self
    statusBanner.primaryAction.action = #selector(retrySaveFromBanner)
    statusBanner.primaryAction.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-retry")
    statusBanner.primaryAction.setAccessibilityIdentifier("theme-library.appearance-retry")
    statusBanner.secondaryAction.target = self
    statusBanner.secondaryAction.action = #selector(reloadLatestFromBanner)
    statusBanner.secondaryAction.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-reload")
    statusBanner.secondaryAction.setAccessibilityIdentifier("theme-library.appearance-reload")
    addSubview(statusBanner)

    scrollBackdrop.fill = NativeStyle.canvasSurface
    addSubview(scrollBackdrop)

    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.documentView = doc
    scrollBackdrop.addSubview(scroll)

    buildControls()

    footer.topHairline = true
    footer.fill = NativeStyle.barFill
    exportButton.kind = .secondary
    exportButton.symbolName = "square.and.arrow.up"
    exportButton.target = self
    exportButton.action = #selector(triggerExport)
    exportButton.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-export")
    exportButton.setAccessibilityIdentifier("theme-library.appearance-export")
    statusLabel.font = .systemFont(ofSize: 11.5)
    statusLabel.textColor = .secondaryLabelColor
    statusLabel.lineBreakMode = .byTruncatingTail
    revertButton.kind = .secondary
    revertButton.target = self
    revertButton.action = #selector(revertChanges)
    revertButton.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-revert")
    revertButton.setAccessibilityIdentifier("theme-library.appearance-revert")
    saveButton.kind = .primary
    saveButton.target = self
    saveButton.action = #selector(saveChanges)
    saveButton.keyEquivalent = "s"
    saveButton.keyEquivalentModifierMask = [.command]
    saveButton.identifier = NSUserInterfaceItemIdentifier("theme-library.appearance-save")
    saveButton.setAccessibilityIdentifier("theme-library.appearance-save")
    for view in [exportButton, statusLabel, revertButton, saveButton] { footer.addSubview(view) }
    addSubview(footer)
  }

  private func buildControls() {
    let sectionSpecs: [(String, String)] = [
      ("Wallpaper & Tint", "壁纸与遮罩"),
      ("Colors & Shell", "深浅外观与文字配色"),
      ("Glass, Blur & Borders", "输入框、菜单毛玻璃与边框"),
      ("Per-Area Transparency", "各区域独立透明度")
    ]
    for (en, zh) in sectionSpecs {
      let heading = NSTextField(labelWithString: en)
      heading.font = .systemFont(ofSize: 12, weight: .semibold)
      heading.textColor = .secondaryLabelColor
      doc.addSubview(heading)
      sectionHeaders.append((heading, en, zh))

      let card = SettingsGroupCardView()
      doc.addSubview(card)
      groupCards.append(card)
    }

    func addColor(card: Int, key: WritableKeyPath<ThemeAppearanceValues, String?>, en: String, zh: String, hex: String) {
      let rowIndex = cardRowCounts[card]
      cardRowCounts[card] += 1
      let toggle = NSButton(checkboxWithTitle: en, target: self, action: #selector(changeColor(_:)))
      toggle.font = .systemFont(ofSize: 12.5)
      toggle.tag = colorRows.count
      groupCards[card].addSubview(toggle)

      let hexLabel = NSTextField(labelWithString: "Theme")
      hexLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
      hexLabel.textColor = .tertiaryLabelColor
      hexLabel.alignment = .right
      groupCards[card].addSubview(hexLabel)

      let well = NSColorWell()
      well.colorWellStyle = .minimal
      if #available(macOS 14.0, *) { well.supportsAlpha = false }
      well.color = Self.parseHex(hex)
      well.isEnabled = false
      well.target = self
      well.action = #selector(changeColor(_:))
      well.tag = colorRows.count
      groupCards[card].addSubview(well)

      colorRows.append(ColorControl(key: key, defaultHex: hex, en: en, zh: zh, cardIndex: card, rowIndex: rowIndex,
                                    toggle: toggle, hexLabel: hexLabel, well: well))
    }

    func addNumber(card: Int, en: String, zh: String, unit: String, max: Double, fallback: Double, isArea: Bool, min: Double = 0,
                   keepsTransparency: Bool = false,
                   read: @escaping (ThemeAppearanceValues) -> Double?,
                   write: @escaping (inout ThemeAppearanceValues, Double?) -> Void) {
      let rowIndex = cardRowCounts[card]
      cardRowCounts[card] += 1
      let label = NSTextField(labelWithString: en)
      label.font = .systemFont(ofSize: 12.5)
      label.lineBreakMode = .byTruncatingTail
      groupCards[card].addSubview(label)

      let slider = NSSlider(value: fallback, minValue: min, maxValue: max, target: self, action: #selector(changeSlider(_:)))
      slider.isContinuous = true
      slider.tag = numberRows.count
      groupCards[card].addSubview(slider)

      let input = NSTextField()
      input.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
      input.alignment = .right
      input.placeholderString = String(Int(fallback))
      input.tag = numberRows.count
      input.delegate = self
      groupCards[card].addSubview(input)

      let unitLabel = NSTextField(labelWithString: unit)
      unitLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
      unitLabel.textColor = .tertiaryLabelColor
      groupCards[card].addSubview(unitLabel)

      numberRows.append(NumberControl(read: read, write: write, defaultValue: fallback, isArea: isArea,
                                      keepsTransparency: isArea || keepsTransparency, unit: unit, en: en, zh: zh,
                                      cardIndex: card, rowIndex: rowIndex,
                                      label: label, slider: slider, input: input, unitLabel: unitLabel))
    }

    // Section 0: Wallpaper & Tint
    addColor(card: 0, key: \.overlayColor, en: "Tint color", zh: "壁纸遮罩颜色", hex: "#20232B")
    addNumber(card: 0, en: "Tint strength", zh: "壁纸遮罩浓度", unit: "%", max: 100, fallback: 35, isArea: false,
              read: { $0.overlayOpacity }, write: { $0.overlayOpacity = $1 })

    addNumber(card: 0, en: "Horizontal position", zh: "壁纸水平位置", unit: "%", max: 100, fallback: 50, isArea: false,
              read: { $0.imageFocusX }, write: { $0.imageFocusX = $1 })
    addNumber(card: 0, en: "Vertical position", zh: "壁纸垂直位置", unit: "%", max: 100, fallback: 50, isArea: false,
              read: { $0.imageFocusY }, write: { $0.imageFocusY = $1 })
    addNumber(card: 0, en: "Wallpaper zoom", zh: "壁纸缩放", unit: "%", max: 200, fallback: 100, isArea: false, min: 100,
              read: { $0.imageZoom }, write: { $0.imageZoom = $1 })

    // Section 1: Colors & Shell
    cardRowCounts[1] += 1 // row 0 reserved for shellPicker
    shellLabel.font = .systemFont(ofSize: 12.5)
    groupCards[1].addSubview(shellLabel)
    shellPicker.target = self
    shellPicker.action = #selector(changeShell)
    groupCards[1].addSubview(shellPicker)
    addColor(card: 1, key: \.textColor, en: "Main text & icons", zh: "主要文字和图标", hex: "#F4F5F7")
    addColor(card: 1, key: \.mutedColor, en: "Secondary text & timestamps", zh: "次要文字和时间戳", hex: "#D3D6DE")
    addColor(card: 1, key: \.accentColor, en: "Accent color", zh: "强调色", hex: "#A3E635")
    addColor(card: 1, key: \.caretColor, en: "Input caret color", zh: "输入光标颜色", hex: "#F4F5F7")

    // Section 2: Glass, Blur & Borders
    addColor(card: 2, key: \.composerColor, en: "Input box color", zh: "输入框底色", hex: "#20232B")
    addNumber(card: 2, en: "Input box blur", zh: "输入框模糊", unit: "px", max: 60, fallback: 0, isArea: false,
              read: { $0.composerBlur }, write: { $0.composerBlur = $1 })
    addColor(card: 2, key: \.menuColor, en: "Menu surface color", zh: "弹出菜单底色", hex: "#20232B")
    addNumber(card: 2, en: "Menu transparency", zh: "弹出菜单透明度", unit: "%", max: 100, fallback: 30, isArea: false,
              keepsTransparency: true, read: { $0.menuTransparency }, write: { $0.menuTransparency = $1 })
    addNumber(card: 2, en: "Menu blur", zh: "弹出菜单模糊", unit: "px", max: 60, fallback: 0, isArea: false,
              read: { $0.menuBlur }, write: { $0.menuBlur = $1 })
    addNumber(card: 2, en: "Border strength", zh: "面板边框浓度", unit: "%", max: 100, fallback: 0, isArea: false,
              read: { $0.borderOpacity }, write: { $0.borderOpacity = $1 })

    // Section 3: Per-Area Transparency
    cardRowCounts[3] += 1 // row 0 reserved for transparency toggles
    transparencyToggle.font = .systemFont(ofSize: 12.5)
    transparencyToggle.target = self
    transparencyToggle.action = #selector(changeTransparencyMode)
    groupCards[3].addSubview(transparencyToggle)
    followThemeToggle.font = .systemFont(ofSize: 12.5)
    followThemeToggle.target = self
    followThemeToggle.action = #selector(changeTransparencyMode)
    groupCards[3].addSubview(followThemeToggle)

    addNumber(card: 3, en: "Global / other backgrounds", zh: "全局／其他背景", unit: "%", max: 100, fallback: 30, isArea: true,
              read: { $0.globalTransparency }, write: { $0.globalTransparency = $1 })
    addNumber(card: 3, en: "Left sidebar", zh: "左侧栏", unit: "%", max: 100, fallback: 30, isArea: true,
              read: { $0.sidebar }, write: { $0.sidebar = $1 })
    addNumber(card: 3, en: "Conversation card", zh: "会话卡片", unit: "%", max: 100, fallback: 30, isArea: true,
              read: { $0.message }, write: { $0.message = $1 })
    addNumber(card: 3, en: "Conversation card (focused)", zh: "会话卡片（选中）", unit: "%", max: 100, fallback: 30, isArea: true,
              read: { $0.messageFocused }, write: { $0.messageFocused = $1 })
    addNumber(card: 3, en: "Input box", zh: "输入框", unit: "%", max: 100, fallback: 30, isArea: true,
              read: { $0.composer }, write: { $0.composer = $1 })
    addNumber(card: 3, en: "Input box (focused)", zh: "输入框（选中）", unit: "%", max: 100, fallback: 30, isArea: true,
              read: { $0.composerFocused }, write: { $0.composerFocused = $1 })

    // Section 4: Per-Part Safe CSS Styles & Codex Picker
    partSectionHeading.font = .systemFont(ofSize: 12, weight: .semibold)
    partSectionHeading.textColor = .secondaryLabelColor
    doc.addSubview(partSectionHeading)

    partInspectorCard.onSafeCSSChanged = { [weak self] css in
      self?.pushSafeCSSDraft(css)
    }
    partInspectorCard.onStartPick = { [weak self] in
      self?.startPartPicking()
    }
    partInspectorCard.onCancelPick = { [weak self] in
      self?.cancelPartPicking()
    }
    partInspectorCard.onSelectPart = { [weak self] part in
      guard let self else { return }
      self.onHighlightPart?(self.themeID, part)
    }
    partInspectorCard.onHeightChanged = { [weak self] in
      self?.needsLayout = true
    }
    doc.addSubview(partInspectorCard)
  }

  private func layoutFormDocument(width: CGFloat) {
    let padX: CGFloat = width < 640 ? 16 : 22
    let cardW = max(320, width - padX * 2)
    let rowH: CGFloat = 38
    var y: CGFloat = 14

    sectionOffsets = []
    for idx in 0..<groupCards.count {
      let heading = sectionHeaders[idx].0
      heading.frame = NSRect(x: padX + 4, y: y, width: cardW - 8, height: 16)
      sectionOffsets.append(max(0, y - 10))
      y += 22

      let rows = cardRowCounts[idx]
      let cardH = CGFloat(rows) * rowH
      let card = groupCards[idx]
      card.frame = NSRect(x: padX, y: y, width: cardW, height: cardH)
      card.rowDividerYs = (1..<rows).map { CGFloat($0) * rowH }
      y += cardH + 18
    }

    // Layout shell row (card 1, row 0)
    let shellCardW = groupCards[1].bounds.width
    let pickerW = min(210, max(136, shellCardW * 0.38))
    shellLabel.frame = NSRect(x: 16, y: 10, width: max(100, shellCardW - pickerW - 44), height: 18)
    shellPicker.frame = NSRect(x: shellCardW - 16 - pickerW, y: 7, width: pickerW, height: 24)

    // Layout transparency mode toggles (card 3, row 0)
    let areaCardW = groupCards[3].bounds.width
    let halfW = floor((areaCardW - 40) / 2)
    transparencyToggle.frame = NSRect(x: 16, y: 8, width: halfW, height: 22)
    followThemeToggle.frame = NSRect(x: 24 + halfW, y: 8, width: max(120, areaCardW - 40 - halfW), height: 22)

    // Layout color rows
    for row in colorRows {
      let cw = groupCards[row.cardIndex].bounds.width
      let ry = CGFloat(row.rowIndex) * rowH
      let wellW: CGFloat = 44
      let hexW: CGFloat = 72
      row.well.frame = NSRect(x: cw - 16 - wellW, y: ry + 7, width: wellW, height: 24)
      row.hexLabel.frame = NSRect(x: row.well.frame.minX - 8 - hexW, y: ry + 11, width: hexW, height: 16)
      row.toggle.frame = NSRect(x: 16, y: ry + 8, width: max(120, row.hexLabel.frame.minX - 24), height: 22)
    }

    // Layout number rows
    for row in numberRows {
      let cw = groupCards[row.cardIndex].bounds.width
      let ry = CGFloat(row.rowIndex) * rowH
      let unitW: CGFloat = 20
      let inputW: CGFloat = 54
      let labelW = min(210, max(132, floor(cw * 0.34)))
      row.label.frame = NSRect(x: 16, y: ry + 10, width: labelW, height: 18)
      row.unitLabel.frame = NSRect(x: cw - 14 - unitW, y: ry + 11, width: unitW, height: 16)
      row.input.frame = NSRect(x: row.unitLabel.frame.minX - 4 - inputW, y: ry + 8, width: inputW, height: 22)
      let sliderX = row.label.frame.maxX + 12
      let sliderW = max(84, row.input.frame.minX - 10 - sliderX)
      row.slider.frame = NSRect(x: sliderX, y: ry + 7, width: sliderW, height: 24)
    }

    // Section 4: Per-Part Safe CSS Styles
    partSectionHeading.frame = NSRect(x: padX + 4, y: y, width: cardW - 8, height: 16)
    sectionOffsets.append(max(0, y - 10))
    y += 22
    let partH = partInspectorCard.preferredHeight(for: cardW)
    partInspectorCard.frame = NSRect(x: padX, y: y, width: cardW, height: partH)
    y += partH + 18

    doc.frame = NSRect(x: 0, y: 0, width: width, height: y + 10)
  }

  func load(theme: SavedThemeOption, data: ThemeAppearanceWorkspaceData, artwork: NSImage?,
            otherThemes: [SavedThemeOption], chinese: Bool, busy: Bool, preserveDraft: Bool = false) {
    let languageChanged = self.chinese != chinese
    let themesListChanged = self.otherThemes != otherThemes
    self.chinese = chinese
    self.busy = busy
    self.themeDisplayName = theme.name
    self.artworkImage = artwork
    self.otherThemes = otherThemes
    self.isLiveTarget = data.isLiveTarget
    self.offlineReason = data.offlineReason
    self.canOpenCodex = data.canOpenCodex
    self.canEditInCodex = data.canEditInCodex
    self.authoredTransparency = data.authoredTransparency
    self.presets = data.presets
    self.connectionState = data.resolvedConnectionState

    let switchedTheme = self.themeID != theme.id || !preserveDraft
    if switchedTheme || !isLiveTarget { previewGeneration += 1; connectingPreview = false; previewPending = false }
    self.themeID = theme.id
    if switchedTheme {
      self.initialData = data
      self.draft = data.current
      self.draftSafeCSS = data.safeCSS
      self.pickModeActive = false
      self.pendingStartPickOnLive = false
      self.selectedProfile = data.selectedProfile
      self.profiles = data.profiles
      self.persistentBannerMessage = nil
      showStatus(defaultFooterStatus())
    } else if !hasUnsavedChanges && persistentBannerMessage == nil {
      showStatus(defaultFooterStatus())
    }

    if switchedTheme || languageChanged {
      sectionTabs.setTitles([
        text("Wallpaper", "壁纸"),
        text("Colors", "配色"),
        text("Glass", "毛玻璃"),
        text("Opacity", "透明度"),
        text("Parts", "部件样式")
      ])
      partSectionHeading.stringValue = text("Part Styles & Safe CSS", "部件样式与 Safe CSS（指哪改哪）")

      schematicTitle.stringValue = text("Simulated Effect Schematic", "效果示意（本地模拟）")
      schematicHint.stringValue = text(
        "Click a region on the diagram to jump to its controls. This diagram reflects slider values locally and does not prove Codex is connected.",
        "点击左侧示意图任意区域可快速定位参数。此图仅为本地模拟效果，不代表真实 Codex 连接状态。"
      )

      profileLabel.stringValue = text("Profile:", "方案：")
      saveAsButton.title = text("Save As…", "另存为…")
      exportButton.title = text("Export ZIP…", "导出 ZIP…")
      revertButton.title = text("Revert", "还原")

      for (heading, en, zh) in sectionHeaders { heading.stringValue = text(en, zh) }
      shellLabel.stringValue = text("Appearance mode", "深浅外观")
      let selectedShell = max(0, shellPicker.indexOfSelectedItem)
      shellPicker.removeAllItems()
      shellPicker.addItems(withTitles: [
        text("Theme default", "跟随主题"), text("Follow app", "跟随应用"),
        text("Light", "浅色"), text("Dark", "深色")
      ])
      shellPicker.selectItem(at: min(selectedShell, shellPicker.numberOfItems - 1))

      for row in colorRows { row.toggle.title = text(row.en, row.zh) }
      for row in numberRows {
        row.label.stringValue = text(row.en, row.zh)
        row.slider.setAccessibilityLabel(row.label.stringValue)
        row.input.setAccessibilityLabel(row.label.stringValue)
      }
      transparencyToggle.title = text("Enable area transparency", "启用区域透明度")
      followThemeToggle.title = text("Follow theme defaults", "全部跟随主题")
    }

    saveAsButton.isEnabled = !busy
    exportButton.isEnabled = !busy
    profileMenuButton.isEnabled = !busy
    profilePicker.isEnabled = !busy
    regionMap.update(artwork: artwork, draft: draft, authoredTransparency: authoredTransparency, chinese: chinese)

    if switchedTheme || languageChanged {
      rebuildProfileMenu()
      rebuildProfileManagementMenu()
      syncControlsFromDraft()
    } else if themesListChanged {
      rebuildProfileManagementMenu()
    }
    partInspectorCard.load(
      safeCSS: draftSafeCSS,
      savedSafeCSS: initialData?.safeCSS ?? "",
      chinese: chinese,
      liveAvailable: isLiveTarget && connectionState == .verifiedLive,
      busy: busy,
      picking: pickModeActive,
      preserveSelection: !switchedTheme
    )
    refreshStatusBanner()
    updateDirtyState()
    needsLayout = true
  }

  func updateArtwork(_ image: NSImage?) {
    artworkImage = image
    regionMap.updateArtwork(image)
  }

  private func defaultFooterStatus() -> String {
    switch connectionState {
    case .verifiedLive:
      return text("Saved per theme · live preview enabled for this theme.", "仅作用于此主题 · 已开启实时预览。")
    case .connecting:
      return text("Connecting live preview for this theme…", "正在连接此主题的 Codex 实时预览…")
    case .disconnected:
      return offlineReason != nil
        ? text("Saved per theme · edits save locally until Codex is connected.",
               "仅作用于此主题 · 离线修改可先保存，连接 Codex 后可实时预览。")
        : text("Saved per theme · applies when you switch to this theme.", "仅作用于此主题 · 切换应用后自动生效。")
    case .previewFailed:
      return text("Live preview unavailable · draft kept. Retry to reconnect.", "实时预览暂不可用 · 草稿已保留，可重试连接。")
    }
  }

  private func refreshStatusBanner() {
    if let err = persistentBannerMessage {
      statusBanner.severity = err.severity
      statusBanner.label.stringValue = err.message
      statusBanner.label.textColor = err.severity == .error ? NativeStyle.redInk
        : (err.severity == .warning ? NativeStyle.orangeInk : .secondaryLabelColor)
      statusBanner.primaryAction.title = text("Retry Save", "重试保存")
      statusBanner.primaryAction.isHidden = !err.canRetrySave
      statusBanner.primaryAction.isEnabled = !busy
      statusBanner.secondaryAction.title = text("Reload Latest", "重新载入")
      statusBanner.secondaryAction.isHidden = !err.canReload
      statusBanner.secondaryAction.isEnabled = !busy
      statusBanner.isHidden = false
      statusBanner.needsLayout = true
      needsLayout = true
      return
    }

    switch connectionState {
    case .verifiedLive:
      statusBanner.isHidden = true
    case .disconnected:
      statusBanner.label.stringValue = offlineReason ?? ""
      statusBanner.label.textColor = .secondaryLabelColor
      statusBanner.severity = .warning
      statusBanner.primaryAction.title = text("Open Codex", "打开 Codex")
      statusBanner.primaryAction.isHidden = !canOpenCodex || onOpenCodex == nil
      statusBanner.primaryAction.isEnabled = !busy
      statusBanner.secondaryAction.isHidden = true
      statusBanner.isHidden = offlineReason == nil
    case .connecting:
      statusBanner.severity = .warning
      statusBanner.label.stringValue = text("Connecting to Codex for live preview… Sliders still update your draft.",
                                            "正在连接 Codex 实时预览… 拖动滑块仍会保留本地草稿。")
      statusBanner.label.textColor = NativeStyle.orangeInk
      statusBanner.primaryAction.isHidden = true
      statusBanner.secondaryAction.isHidden = true
      statusBanner.isHidden = false
    case .previewFailed(let detail):
      statusBanner.severity = .warning
      let base = text("Live preview failed", "实时预览失败")
      statusBanner.label.stringValue = detail.isEmpty
        ? text("Live preview failed. Your local draft is preserved and can still be saved.",
               "实时预览失败。本地草稿已保留，仍可继续修改或保存。")
        : "\(base): \(detail)"
      statusBanner.label.textColor = NativeStyle.orangeInk
      statusBanner.primaryAction.title = text("Retry Preview", "重试预览")
      statusBanner.primaryAction.isHidden = false
      statusBanner.primaryAction.isEnabled = !busy
      statusBanner.secondaryAction.isHidden = true
      statusBanner.isHidden = false
    }
    statusBanner.needsLayout = true
    needsLayout = true
  }

  private func updateSchematicSummary() {
    let tint = draft.overlayOpacity.map { "\(Int($0.rounded()))%" } ?? text("Theme", "默认")
    let colorOverrides = [draft.textColor, draft.mutedColor, draft.accentColor, draft.caretColor].compactMap { $0 }.count
    let colorText = colorOverrides > 0 ? text("\(colorOverrides) custom", "\(colorOverrides) 项自定义") : text("Theme", "默认")
    let blur = max(draft.composerBlur ?? 0, draft.menuBlur ?? 0)
    let glassText = blur > 0 ? "\(Int(blur.rounded()))px" : text("Default", "默认")
    let opacityText = draft.transparencyEnabled
      ? "\(Int((draft.globalTransparency ?? authoredTransparency).rounded()))%"
      : text("Off", "关闭")
    schematicSummary.stringValue = text(
      "Tint: \(tint)  ·  Colors: \(colorText)  ·  Blur: \(glassText)  ·  Opacity: \(opacityText)",
      "遮罩：\(tint)  ·  配色：\(colorText)  ·  模糊：\(glassText)  ·  透明度：\(opacityText)"
    )
  }

  private func rebuildProfileMenu() {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ title: String, _ choice: Choice? = nil) {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.isEnabled = choice != nil
      item.representedObject = choice.map { $0 as Any }
      if choice != nil { item.indentationLevel = 1 }
      menu.addItem(item)
    }
    add(text("Profiles for “\(themeDisplayName)”", "「\(themeDisplayName)」的自定义方案"))
    add(text("Custom (unnamed)", "自定义（未命名）"), .custom)
    for name in profiles.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
      add(name, .profile(name))
    }
    let orderedPresets = ["author", "readability-first", "heavy-frost", "night-glaze", "true-color", "hacker-green", "purple-mood"]
    let available = orderedPresets.filter { presets[$0] != nil || draft.presetKey == $0 }
    if !available.isEmpty {
      menu.addItem(.separator())
      add(text("Built-in presets (applied to this theme)", "内置预设模板（仅作用于此主题）"))
      for key in available { add(presetTitle(key), .preset(key)) }
    }
    profilePicker.menu = menu
    selectCurrentProfileInPicker()
  }

  private func selectCurrentProfileInPicker() {
    let choice: Choice = draft.presetKey.map(Choice.preset) ?? selectedProfile.map(Choice.profile) ?? .custom
    let index = profilePicker.itemArray.firstIndex { ($0.representedObject as? Choice) == choice }
    profilePicker.selectItem(at: index ?? 1)
  }

  private func rebuildProfileManagementMenu() {
    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.addItem(NSMenuItem(title: "", action: nil, keyEquivalent: ""))

    let renameItem = NSMenuItem(title: text("Rename Current Profile…", "重命名当前方案…"),
                                action: #selector(renameCurrentProfile), keyEquivalent: "")
    renameItem.target = self
    renameItem.isEnabled = !busy && selectedProfile != nil
    menu.addItem(renameItem)

    let deleteItem = NSMenuItem(title: text("Delete Current Profile…", "删除当前方案…"),
                                action: #selector(deleteCurrentProfile), keyEquivalent: "")
    deleteItem.target = self
    deleteItem.isEnabled = !busy && selectedProfile != nil
    menu.addItem(deleteItem)

    if !otherThemes.isEmpty {
      menu.addItem(.separator())
      let copyRoot = NSMenuItem(title: text("Copy Settings to Theme", "复制外观参数到其他主题"), action: nil, keyEquivalent: "")
      let submenu = NSMenu()
      submenu.autoenablesItems = false
      for target in otherThemes {
        let item = NSMenuItem(title: target.name, action: #selector(copyToThemeMenuAction(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = target.id
        item.isEnabled = !busy
        submenu.addItem(item)
      }
      copyRoot.submenu = submenu
      menu.addItem(copyRoot)
    }

    menu.addItem(.separator())
    let resetItem = NSMenuItem(title: text("Reset Look (Keep Transparency)", "恢复原版外观（保留透明度）"),
                               action: #selector(resetLookKeepingTransparency), keyEquivalent: "")
    resetItem.target = self
    resetItem.isEnabled = !busy
    menu.addItem(resetItem)

    profileMenuButton.menu = menu
  }

  private func syncControlsFromDraft() {
    suppressEditing = true
    defer { suppressEditing = false }
    selectCurrentProfileInPicker()
    let shellOrder = ["auto", "light", "dark"]
    if let s = draft.shell, let idx = shellOrder.firstIndex(of: s) {
      shellPicker.selectItem(at: idx + 1)
    } else {
      shellPicker.selectItem(at: 0)
    }
    for row in colorRows {
      let val = draft[keyPath: row.key]
      row.toggle.state = val == nil ? .off : .on
      row.well.color = Self.parseHex(val ?? row.defaultHex)
      row.well.isEnabled = val != nil
      row.hexLabel.stringValue = val ?? text("Theme", "跟随主题")
      row.hexLabel.textColor = val != nil ? .secondaryLabelColor : .tertiaryLabelColor
    }
    for row in numberRows {
      let val = row.read(draft)
      if row.input.currentEditor() == nil {
        row.input.stringValue = val.map(Self.formatNumber) ?? ""
      }
      let fallback = row.isArea ? (draft.globalTransparency ?? authoredTransparency) : row.defaultValue
      row.slider.doubleValue = val ?? fallback
      row.input.placeholderString = row.isArea ? Self.formatNumber(fallback) : text("Theme", "主题")
    }
    transparencyToggle.state = draft.transparencyEnabled ? .on : .off
    followThemeToggle.state = draft.followTheme ? .on : .off
    regionMap.update(artwork: artworkImage, draft: draft, authoredTransparency: authoredTransparency, chinese: chinese)
    updateSchematicSummary()
  }

  private func readControls(includeAppearance: Bool = true) -> ThemeAppearanceValues? {
    var next = draft
    next.transparencyEnabled = transparencyToggle.state == .on
    next.followTheme = followThemeToggle.state == .on
    if includeAppearance {
      let shellOrder = ["auto", "light", "dark"]
      next.shell = shellPicker.indexOfSelectedItem > 0 ? shellOrder[shellPicker.indexOfSelectedItem - 1] : nil
      for row in colorRows {
        if row.toggle.state == .on, let rgb = row.well.color.usingColorSpace(.sRGB) {
          let r = Int((min(1, max(0, rgb.redComponent)) * 255).rounded())
          let g = Int((min(1, max(0, rgb.greenComponent)) * 255).rounded())
          let b = Int((min(1, max(0, rgb.blueComponent)) * 255).rounded())
          next[keyPath: row.key] = String(format: "#%02X%02X%02X", r, g, b)
        } else {
          next[keyPath: row.key] = nil
        }
      }
    } else {
      next.shell = nil
      next.presetKey = nil
      for row in colorRows { next[keyPath: row.key] = nil }
      next.imageFocusX = nil
      next.imageFocusY = nil
      next.imageZoom = nil
      next.overlayOpacity = nil
      next.composerBlur = nil
      next.menuBlur = nil
      next.borderOpacity = nil
    }
    for row in numberRows where includeAppearance || row.keepsTransparency {
      let raw = row.input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if raw.isEmpty {
        row.write(&next, nil)
      } else if let val = Double(raw), (row.slider.minValue...row.slider.maxValue).contains(val) {
        row.write(&next, val)
      } else {
        showStatus(text("Enter a valid number (\(Int(row.slider.minValue))–\(Int(row.slider.maxValue))).",
                        "请输入有效数值（\(Int(row.slider.minValue))–\(Int(row.slider.maxValue))）。"), error: true)
        return nil
      }
    }
    return next
  }

  private func pushDraft(_ next: ThemeAppearanceValues) {
    if next != draft {
      var updated = next
      if updated.presetKey != nil && presets[updated.presetKey!] != updated {
        updated.presetKey = nil
      }
      draft = updated
    }
    persistentBannerMessage = nil
    if isLiveTarget {
      previewGeneration += 1
      let generation = previewGeneration
      previewPending = true
      let editingID = themeID
      let complete: (Result<Void, Error>) -> Void = { [weak self] result in
        guard let self, self.themeID == editingID, self.previewGeneration == generation, self.isLiveTarget else { return }
        self.connectingPreview = false
        self.previewPending = false
        switch result {
        case .success:
          self.connectionState = self.canEditInCodex ? .verifiedLive : .disconnected
          self.showStatus(self.text("Live preview updated. Click Save to keep changes.", "已实时预览，点击「保存」固化到此主题。"))
        case .failure(let error):
          self.connectionState = .previewFailed(error.localizedDescription)
          self.showStatus(self.text("Preview failed · draft preserved locally.", "实时预览失败 · 本地草稿已保留。"), error: true)
        }
        self.onConnectionStateChanged?(self.connectionState)
        self.partInspectorCard.load(
          safeCSS: self.draftSafeCSS,
          savedSafeCSS: self.initialData?.safeCSS ?? "",
          chinese: self.chinese,
          liveAvailable: self.isLiveTarget && self.connectionState == .verifiedLive,
          busy: self.busy,
          picking: self.pickModeActive,
          preserveSelection: true
        )
        self.refreshStatusBanner()
        self.updateDirtyState()
        if self.pendingStartPickOnLive && self.isLiveTarget && self.connectionState == .verifiedLive {
          self.pendingStartPickOnLive = false
          self.startPartPicking()
        }
      }
      if let onPreviewAsync { onPreviewAsync(themeID, draft, complete) }
      else {
        do { try onPreview?(themeID, draft); complete(.success(())) }
        catch { complete(.failure(error)) }
      }
    } else {
      connectingPreview = false
      showStatus(text("Unsaved draft · click Save to store for this theme.", "草稿已修改 · 点击「保存」存入此主题。"))
    }
    syncControlsFromDraft()
    rebuildProfileManagementMenu()
    refreshStatusBanner()
    updateDirtyState()
  }

  var hasUnsavedChanges: Bool {
    guard let initialData else { return false }
    return draft != initialData.current
      || draftSafeCSS != initialData.safeCSS
      || selectedProfile != initialData.selectedProfile
      || profiles != initialData.profiles
  }

  func handlePickedPart(_ rawPart: String?) {
    pickModeActive = false
    partInspectorCard.setPickingState(false)
    guard let rawPart, let part = SafeCSSPart(rawValue: rawPart) else {
      showStatus(text("Part picking cancelled.", "已取消部件点选。"))
      return
    }
    partInspectorCard.selectPart(part)
    scrollToSection(4)
    partInspectorCard.setValidationFeedback(
      text("Picked “\(part.title(chinese: false))” (\(part.rawValue))",
           "已定位到「\(part.title(chinese: true))」（\(part.rawValue)）"),
      isError: false
    )
    showStatus(text("Selected part: \(part.title(chinese: false)).", "已选中部件：\(part.title(chinese: true))。"))
  }

  func triggerPartPicking() {
    scrollToSection(4)
    guard isLiveTarget, !busy else { return }
    if connectionState == .verifiedLive {
      pendingStartPickOnLive = false
      startPartPicking()
    } else {
      pendingStartPickOnLive = true
      connectLivePreviewIfNeeded()
    }
  }

  private func startPartPicking() {
    guard isLiveTarget, !busy else { return }
    pendingStartPickOnLive = false
    pickModeActive = true
    partInspectorCard.setPickingState(true)
    showStatus(text("Hover Codex to pick any part · Tab for parent · ⌥+Click to open menus · Esc to cancel.",
                    "请在 Codex 中点击部件 · Tab 选上层 · ⌥+点击可展开菜单 · Esc 取消。"))
    let editingID = themeID
    onSetPickModeAsync?(editingID, true) { [weak self] result in
      guard let self, self.themeID == editingID else { return }
      if case .failure(let error) = result {
        self.pickModeActive = false
        self.partInspectorCard.setPickingState(false)
        self.partInspectorCard.setValidationFeedback(
          self.text("Could not start part picker: \(error.localizedDescription)",
                    "无法启动点选模式：\(error.localizedDescription)"),
          isError: true
        )
      }
    }
  }

  private func cancelPartPicking() {
    pickModeActive = false
    partInspectorCard.setPickingState(false)
    onSetPickModeAsync?(themeID, false) { _ in }
  }

  private func pushSafeCSSDraft(_ css: String) {
    draftSafeCSS = css
    persistentBannerMessage = nil
    updateDirtyState()
    guard isLiveTarget, let onPreviewSafeCSSAsync else {
      partInspectorCard.setValidationFeedback(
        text("Draft updated locally · click Save to write theme.css.", "本地部件样式已修改 · 点击「保存」写入 theme.css。"),
        isError: false
      )
      showStatus(text("Unsaved part styles · click Save to store for this theme.", "部件样式已修改 · 点击「保存」存入此主题。"))
      return
    }
    previewGeneration += 1
    let generation = previewGeneration
    previewPending = true
    updateDirtyState()
    let editingID = themeID
    onPreviewSafeCSSAsync(editingID, css) { [weak self] result in
      guard let self, self.themeID == editingID, self.previewGeneration == generation, self.isLiveTarget else { return }
      self.previewPending = false
      switch result {
      case .success:
        let pending = self.partInspectorCard.modifiedPartsList()
        if pending.isEmpty {
          self.partInspectorCard.setValidationFeedback(
            self.text("Safe CSS live preview active.", "Safe CSS 校验通过，已实时预览。"),
            isError: false
          )
          self.showStatus(self.text("Part style preview updated. Click Save to keep changes.", "部件样式已实时预览，点击「保存」固化。"))
        } else {
          let names = pending.prefix(3).map { $0.shortTitle(chinese: self.chinese) }.joined(separator: self.chinese ? "、" : ", ")
          let suffix = pending.count > 3 ? (self.chinese ? " 等 \(pending.count) 项" : " +\(pending.count - 3)") : ""
          self.partInspectorCard.setValidationFeedback(
            self.text("Previewing unsaved edits: \(names)\(suffix)", "已实时预览待保存部件：\(names)\(suffix)"),
            isError: false
          )
          self.showStatus(self.text("Unsaved parts: \(names)\(suffix) · click Save to keep.",
                                    "待保存部件：\(names)\(suffix) · 点击「保存」生效。"))
        }
      case .failure(let error):
        if error is ThemeSafeCSSError {
          self.partInspectorCard.setValidationFeedback(error.localizedDescription, isError: true)
          self.showStatus(self.text("Safe CSS rejected · fix syntax or disallowed properties.", "Safe CSS 未通过校验，请检查属性或语法。"), error: true)
        } else {
          self.connectionState = .previewFailed(error.localizedDescription)
          self.onConnectionStateChanged?(self.connectionState)
          self.refreshStatusBanner()
        }
      }
      self.updateDirtyState()
    }
  }

  var activeThemeDisplayName: String { themeDisplayName }
  private var connectingPreview = false
  func connectLivePreviewIfNeeded() {
    guard !connectingPreview, !busy, isLiveTarget, case .connecting = connectionState else { return }
    connectingPreview = true
    pushDraft(draft)
  }

  var currentConnectionState: ThemeAppearanceConnectionState { connectionState }
  var currentDraft: ThemeAppearanceValues { draft }

  var canStartInlinePartPicking: Bool { isLiveTarget && !busy }

  func updateDirtyState() {
    let dirty = hasUnsavedChanges
    revertButton.isEnabled = !busy && dirty
    let modifiedParts = partInspectorCard.modifiedPartsList().count
    if dirty {
      saveButton.title = modifiedParts > 0
        ? text("Save (\(modifiedParts))", "保存 (\(modifiedParts))")
        : text("Save •", "保存 •")
    } else {
      saveButton.title = text("Save", "保存")
    }
    saveButton.isEnabled = !busy && !previewPending
    onDirtyChanged?(dirty)
    needsLayout = true
  }

  @discardableResult
  func revertLivePreviewAndDiscard() -> Bool {
    guard let initialData else { return true }
    draft = initialData.current
    draftSafeCSS = initialData.safeCSS
    pickModeActive = false
    selectedProfile = initialData.selectedProfile
    profiles = initialData.profiles
    var rollbackSucceeded = true
    if isLiveTarget {
      do {
        try onPreview?(themeID, draft)
      } catch {
        rollbackSucceeded = false
        persistentBannerMessage = (
          .warning,
          text("Local draft was discarded, but live preview could not be reverted: \(error.localizedDescription)",
               "本地草稿已放弃，但未能恢复 Codex 实时预览：\(error.localizedDescription)"),
          false,
          false
        )
      }
      onPreviewSafeCSSAsync?(themeID, draftSafeCSS) { _ in }
    }
    if rollbackSucceeded {
      persistentBannerMessage = nil
    }
    partInspectorCard.load(
      safeCSS: draftSafeCSS,
      savedSafeCSS: initialData.safeCSS,
      chinese: chinese,
      liveAvailable: isLiveTarget && connectionState == .verifiedLive,
      busy: busy,
      picking: false,
      preserveSelection: true
    )
    rebuildProfileMenu()
    rebuildProfileManagementMenu()
    syncControlsFromDraft()
    refreshStatusBanner()
    updateDirtyState()
    return rollbackSucceeded
  }

  func commitSaveIfValid() -> Bool {
    window?.makeFirstResponder(nil)
    guard let current = readControls() else { return false }
    draft = current
    if let name = selectedProfile {
      var profileValue = current
      profileValue.presetKey = nil
      profiles[name] = profileValue
    }
    return commitSave(successMessage: text("Saved appearance for “\(themeDisplayName)”.",
                                           "已保存「\(themeDisplayName)」的外观设置。"))
  }

  override func layout() {
    super.layout()
    let width = bounds.width
    let height = bounds.height
    let pad: CGFloat = width < 680 ? 16 : 22
    let twoRowRibbon = width < 700
    let ribbonHeight: CGFloat = twoRowRibbon ? 74 : 44
    let footerHeight: CGFloat = 48

    ribbon.frame = NSRect(x: 0, y: 0, width: width, height: ribbonHeight)
    let tabW = min(twoRowRibbon ? width - pad * 2 : 344, max(240, sectionTabs.preferredWidth))
    let saveAsW = max(70, ceil(saveAsButton.intrinsicContentSize.width))
    let labelW = ceil(profileLabel.intrinsicContentSize.width) + 2

    if twoRowRibbon {
      sectionTabs.frame = NSRect(x: pad, y: 8, width: min(width - pad * 2, max(240, tabW)), height: 26)
      let row2Y: CGFloat = 41
      profileLabel.frame = NSRect(x: pad, y: row2Y + 4, width: labelW, height: 17)
      let pickerX = profileLabel.frame.maxX + 6
      let pickerW = min(220, max(120, width - pad - 28 - 6 - saveAsW - 6 - pickerX))
      profilePicker.frame = NSRect(x: pickerX, y: row2Y, width: pickerW, height: 24)
      saveAsButton.frame = NSRect(x: profilePicker.frame.maxX + 6, y: row2Y - 1, width: saveAsW, height: 26)
      profileMenuButton.frame = NSRect(x: saveAsButton.frame.maxX + 6, y: row2Y - 1, width: 28, height: 26)
    } else {
      sectionTabs.frame = NSRect(x: pad, y: 9, width: tabW, height: 26)
      var cursor = width - pad
      profileMenuButton.frame = NSRect(x: cursor - 28, y: 9, width: 28, height: 26)
      cursor = profileMenuButton.frame.minX - 6
      saveAsButton.frame = NSRect(x: cursor - saveAsW, y: 9, width: saveAsW, height: 26)
      cursor = saveAsButton.frame.minX - 6
      let maxPickerW = max(124, cursor - sectionTabs.frame.maxX - labelW - 22)
      let pickerW = min(192, maxPickerW)
      profilePicker.frame = NSRect(x: cursor - pickerW, y: 10, width: pickerW, height: 24)
      cursor = profilePicker.frame.minX - 6
      profileLabel.frame = NSRect(x: cursor - labelW, y: 13, width: labelW, height: 17)
    }

    var bodyY = ribbonHeight
    if !statusBanner.isHidden {
      let bannerH: CGFloat = 42
      statusBanner.frame = NSRect(x: 0, y: bodyY, width: width, height: bannerH)
      statusBanner.needsLayout = true
      bodyY += bannerH
    }

    let bodyH = max(80, height - bodyY - footerHeight)
    scrollBackdrop.frame = NSRect(x: 0, y: bodyY, width: width, height: bodyH)
    scroll.frame = scrollBackdrop.bounds
    layoutFormDocument(width: max(320, scroll.contentSize.width))

    footer.frame = NSRect(x: 0, y: height - footerHeight, width: width, height: footerHeight)
    let exportW = max(96, ceil(exportButton.intrinsicContentSize.width))
    exportButton.frame = NSRect(x: pad, y: 10, width: exportW, height: 28)
    let saveW = max(84, ceil(saveButton.intrinsicContentSize.width))
    let revW = max(72, ceil(revertButton.intrinsicContentSize.width))
    saveButton.frame = NSRect(x: width - pad - saveW, y: 10, width: saveW, height: 28)
    revertButton.frame = NSRect(x: saveButton.frame.minX - 8 - revW, y: 10, width: revW, height: 28)
    let statusX = exportButton.frame.maxX + 12
    statusLabel.frame = NSRect(x: statusX, y: 16, width: max(60, revertButton.frame.minX - statusX - 10), height: 17)
  }

  private func jumpToZone(_ zone: CodexRegionMapView.Zone) {
    switch zone {
    case .wallpaper: scrollToSection(0)
    case .sidebar, .messages: scrollToSection(3)
    case .composer, .menu: scrollToSection(2)
    }
  }

  private func scrollToSection(_ index: Int) {
    guard sectionOffsets.indices.contains(index) else { return }
    sectionTabs.setActive(index)
    let maxY = max(0, doc.frame.height - scroll.contentSize.height)
    let targetY = min(maxY, sectionOffsets[index])
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.20
      scroll.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
    }
    for (idx, item) in sectionHeaders.enumerated() {
      item.0.textColor = idx == index ? .controlAccentColor : .secondaryLabelColor
    }
    partSectionHeading.textColor = index == 4 ? .controlAccentColor : .secondaryLabelColor
    for (idx, card) in groupCards.enumerated() {
      card.highlighted = idx == index
    }
    let zoneMap: [CodexRegionMapView.Zone?] = [.wallpaper, .messages, .composer, .sidebar]
    regionMap.highlightZone(zoneMap.indices.contains(index) ? zoneMap[index] : nil)
  }

  private func presentAlert(_ alert: NSAlert, completion: @escaping (NSApplication.ModalResponse) -> Void) {
    if let presenter = confirmSheetPresenter {
      presenter(alert, completion)
    } else if let window {
      alert.beginSheetModal(for: window, completionHandler: completion)
    } else {
      completion(alert.runModal())
    }
  }

  @objc private func triggerExport() { onExportZIP?(themeID) }
  @objc private func retrySaveFromBanner() {
    if persistentBannerMessage == nil, case .disconnected = connectionState, canOpenCodex {
      onOpenCodex?()
    } else if persistentBannerMessage == nil, case .previewFailed = connectionState {
      pushDraft(draft)
    } else {
      _ = commitSaveIfValid()
    }
  }
  @objc private func reloadLatestFromBanner() {
    let performReload = { [weak self] in
      guard let self else { return }
      self.persistentBannerMessage = nil
      self.onReloadLatest?(self.themeID)
    }
    if hasUnsavedChanges {
      let alert = NSAlert()
      alert.alertStyle = .warning
      alert.messageText = text("Discard unsaved changes and reload latest settings?",
                               "放弃未保存修改并重新载入最新设置？")
      alert.informativeText = text("Reloading replaces your current edits for “\(themeDisplayName)” with the latest saved settings.",
                                   "重新载入将丢弃「\(themeDisplayName)」当前未保存的修改，并恢复为已保存的最新设置。")
      alert.addButton(withTitle: text("Cancel", "取消"))
      alert.addButton(withTitle: text("Discard & Reload", "放弃并重新载入"))
      alert.buttons[1].hasDestructiveAction = true
      presentAlert(alert) { response in
        if response == .alertSecondButtonReturn { performReload() }
      }
      return
    }
    performReload()
  }

  func syncLivePreviewAfterReload() {
    guard isLiveTarget else { return }
    do {
      try onPreview?(themeID, draft)
    } catch {
      persistentBannerMessage = (
        .warning,
        text("Reloaded saved settings, but live preview could not be synced: \(error.localizedDescription)",
             "已重新载入最新保存设置，但未能同步更新 Codex 实时预览：\(error.localizedDescription)"),
        false,
        false
      )
      refreshStatusBanner()
      showStatus(text("Reloaded · live preview sync failed.", "已重新载入 · 实时预览同步失败。"), error: true)
    }
  }

  private func applyProfileChoice(_ choice: Choice) {
    switch choice {
    case .preset(let key):
      guard var template = presets[key] else { selectCurrentProfileInPicker(); return }
      template.presetKey = key
      selectedProfile = nil
      draft = template
      pushDraft(template)
    case .profile(let name):
      guard let saved = profiles[name] else { selectCurrentProfileInPicker(); return }
      selectedProfile = name
      draft = saved
      pushDraft(saved)
    case .custom:
      selectedProfile = nil
      draft.presetKey = nil
      rebuildProfileManagementMenu()
      selectCurrentProfileInPicker()
    }
  }

  @objc private func selectProfileItem(_ sender: NSPopUpButton) {
    guard let choice = sender.selectedItem?.representedObject as? Choice else {
      selectCurrentProfileInPicker(); return
    }
    let currentChoice: Choice = draft.presetKey.map(Choice.preset) ?? selectedProfile.map(Choice.profile) ?? .custom
    if choice == currentChoice { return }

    // Never silently overwrite unsaved edits when switching to another profile or built-in preset
    if hasUnsavedChanges && choice != .custom {
      selectCurrentProfileInPicker()
      let targetLabel: String
      switch choice {
      case .preset(let key): targetLabel = presetTitle(key)
      case .profile(let name): targetLabel = name
      case .custom: targetLabel = text("Custom", "自定义")
      }
      let alert = NSAlert()
      alert.alertStyle = .warning
      alert.messageText = text("Switch to “\(targetLabel)”?", "切换到「\(targetLabel)」？")
      alert.informativeText = text("Switching profiles or presets replaces your unsaved changes for “\(themeDisplayName)”.",
                                   "切换方案或内置预设会替换「\(themeDisplayName)」当前未保存的修改。")
      alert.addButton(withTitle: text("Save First", "先保存再切换"))
      alert.addButton(withTitle: text("Discard & Switch", "放弃并切换"))
      alert.addButton(withTitle: text("Cancel", "取消"))
      alert.buttons[1].hasDestructiveAction = true
      presentAlert(alert) { [weak self] response in
        guard let self else { return }
        if response == .alertFirstButtonReturn {
          if self.commitSaveIfValid() { self.applyProfileChoice(choice) }
        } else if response == .alertSecondButtonReturn {
          self.applyProfileChoice(choice)
        }
      }
      return
    }
    applyProfileChoice(choice)
  }

  @objc private func saveAsNewProfile() {
    window?.makeFirstResponder(nil)
    guard let current = readControls() else { return }
    guard profiles.count < 32 else {
      showStatus(text("This theme reached the 32-profile limit.", "此主题自定义方案已达 32 套上限。"), error: true)
      return
    }
    promptProfileNameSheet(
      title: text("Save as Profile for This Theme", "另存为此主题的自定义方案"),
      message: text("This profile belongs only to “\(themeDisplayName)”.", "该方案仅保存在「\(themeDisplayName)」下。"),
      initial: suggestedProfileName(base: text("My Look", "我的方案"))
    ) { [weak self] name in
      guard let self else { return }
      var stored = current
      stored.presetKey = nil
      self.profiles[name] = stored
      self.selectedProfile = name
      self.draft = stored
      _ = self.commitSave(successMessage: self.text("Saved profile “\(name)”.", "已保存方案「\(name)」。"))
    }
  }

  @objc private func renameCurrentProfile() {
    guard let oldName = selectedProfile, let entry = profiles[oldName] else { return }
    promptProfileNameSheet(
      title: text("Rename Profile", "重命名方案"),
      message: text("Enter a new name for “\(oldName)”.", "为「\(oldName)」输入新名称。"),
      initial: oldName,
      excluding: oldName
    ) { [weak self] newName in
      guard let self else { return }
      self.profiles.removeValue(forKey: oldName)
      self.profiles[newName] = entry
      self.selectedProfile = newName
      _ = self.commitSave(successMessage: self.text("Renamed profile to “\(newName)”.", "方案已重命名为「\(newName)」。"))
    }
  }

  @objc private func deleteCurrentProfile() {
    guard let name = selectedProfile else { return }
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = text("Delete profile “\(name)”?", "删除方案「\(name)」？")
    alert.informativeText = text("Your current appearance sliders stay intact as an unnamed custom look.",
                                 "删除后当前界面参数仍会保留为未命名自定义设置。")
    alert.addButton(withTitle: text("Cancel", "取消"))
    alert.addButton(withTitle: text("Delete", "删除"))
    alert.buttons[1].hasDestructiveAction = true
    presentAlert(alert) { [weak self] response in
      guard let self, response == .alertSecondButtonReturn else { return }
      self.profiles.removeValue(forKey: name)
      self.selectedProfile = nil
      _ = self.commitSave(successMessage: self.text("Deleted profile “\(name)”.", "已删除方案「\(name)」。"))
    }
  }

  @objc private func copyToThemeMenuAction(_ sender: NSMenuItem) {
    guard let targetID = sender.representedObject as? String,
          let current = readControls() else { return }
    let targetName = otherThemes.first(where: { $0.id == targetID })?.name ?? targetID
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = text("Replace appearance settings for “\(targetName)”?", "覆盖「\(targetName)」的外观设置？")
    alert.informativeText = hasUnsavedChanges
      ? text("This copies your current edited parameters from “\(themeDisplayName)” and overwrites “\(targetName)”’s saved appearance. Target named profiles stay intact.",
             "将把「\(themeDisplayName)」当前调整中的参数复制到「\(targetName)」，并覆盖其已保存的外观设置（不会删除目标的自定义方案列表）。")
      : text("This overwrites “\(targetName)”’s saved appearance with “\(themeDisplayName)”’s settings. Target named profiles stay intact.",
             "将使用「\(themeDisplayName)」的外观参数覆盖「\(targetName)」已保存的外观设置（不会删除目标的自定义方案列表）。")
    alert.addButton(withTitle: text("Cancel", "取消"))
    alert.addButton(withTitle: text("Replace Appearance", "覆盖目标外观"))
    alert.buttons[1].hasDestructiveAction = true
    presentAlert(alert) { [weak self] response in
      guard let self, response == .alertSecondButtonReturn else { return }
      do {
        try self.onCopyToTheme?(self.themeID, current, targetID)
        self.showStatus(self.text("Copied appearance settings to “\(targetName)”.", "已将外观参数复制到「\(targetName)」。"))
      } catch {
        self.showStatus(self.text("Could not copy settings to target theme.", "无法复制外观参数到目标主题。"), error: true)
      }
    }
  }

  @objc private func resetLookKeepingTransparency() {
    let performReset = { [weak self] in
      guard let self, let reset = self.readControls(includeAppearance: false) else { return }
      self.selectedProfile = nil
      self.draft = reset
      self.pushDraft(reset)
    }
    if hasUnsavedChanges {
      let alert = NSAlert()
      alert.alertStyle = .warning
      alert.messageText = text("Reset look to theme defaults?", "恢复「\(themeDisplayName)」原版外观？")
      alert.informativeText = text("Your unsaved color, tint, and glass changes will be replaced. Area transparency values are kept.",
                                   "当前未保存的颜色、遮罩与毛玻璃修改将被重置，区域透明度会保留。")
      alert.addButton(withTitle: text("Cancel", "取消"))
      alert.addButton(withTitle: text("Reset Look", "恢复原版外观"))
      alert.buttons[1].hasDestructiveAction = true
      presentAlert(alert) { response in
        if response == .alertSecondButtonReturn { performReset() }
      }
      return
    }
    performReset()
  }

  @objc private func revertChanges() {
    if isLiveTarget, onPreviewAsync != nil, let initialData {
      draft = initialData.current
      let cssChanged = draftSafeCSS != initialData.safeCSS
      draftSafeCSS = initialData.safeCSS
      pickModeActive = false
      selectedProfile = initialData.selectedProfile
      profiles = initialData.profiles
      persistentBannerMessage = nil
      partInspectorCard.load(
        safeCSS: draftSafeCSS,
        chinese: chinese,
        liveAvailable: isLiveTarget && connectionState == .verifiedLive,
        busy: busy,
        picking: false,
        preserveSelection: true
      )
      rebuildProfileMenu()
      rebuildProfileManagementMenu()
      pushDraft(draft)
      if cssChanged {
        onPreviewSafeCSSAsync?(themeID, draftSafeCSS) { _ in }
      }
      showStatus(text("Reverted unsaved changes.", "已还原未保存的修改。"))
      return
    }
    let ok = revertLivePreviewAndDiscard()
    if ok {
      showStatus(text("Reverted unsaved changes.", "已还原未保存的修改。"))
    } else {
      showStatus(text("Local draft reverted, but live preview rollback failed.", "本地草稿已还原，但实时预览回滚失败。"), error: true)
    }
  }

  @objc private func saveChanges() {
    _ = commitSaveIfValid()
  }

  @discardableResult
  private func commitSave(successMessage: String) -> Bool {
    guard !previewPending else { return false }
    do {
      let cssToSave: String? = (initialData != nil && draftSafeCSS != initialData?.safeCSS) ? draftSafeCSS : nil
      try onSave?(themeID, draft, selectedProfile, profiles, cssToSave)
      if var initCopy = initialData {
        initCopy.current = draft
        initCopy.safeCSS = draftSafeCSS
        initCopy.selectedProfile = selectedProfile
        initCopy.profiles = profiles
        initialData = initCopy
      }
      persistentBannerMessage = nil
      partInspectorCard.load(
        safeCSS: draftSafeCSS,
        savedSafeCSS: draftSafeCSS,
        chinese: chinese,
        liveAvailable: isLiveTarget && connectionState == .verifiedLive,
        busy: busy,
        picking: pickModeActive,
        preserveSelection: true
      )
      partInspectorCard.setValidationFeedback(nil, isError: false)
      rebuildProfileMenu()
      rebuildProfileManagementMenu()
      syncControlsFromDraft()
      refreshStatusBanner()
      updateDirtyState()
      showStatus(successMessage)
      return true
    } catch let saveError as ThemeAppearanceSaveError {
      switch saveError {
      case .conflict(let detail):
        let msg = detail.isEmpty
          ? text("Settings changed elsewhere. Your draft is preserved — reload latest or retry.",
                 "外部已修改此主题设置。当前草稿已保留，请重新载入或重试保存。")
          : detail
        persistentBannerMessage = (.error, msg, true, true)
      case .failed(let detail):
        let msg = detail.isEmpty
          ? text("Could not save appearance settings. Your unsaved draft is preserved.",
                 "保存外观设置失败，当前草稿已完整保留，可稍后重试。")
          : detail
        persistentBannerMessage = (.error, msg, true, false)
      }
      refreshStatusBanner()
      showStatus(text("Save failed · draft kept.", "保存失败 · 草稿已保留。"), error: true)
      return false
    } catch {
      let reflected = String(reflecting: error)
      let isConflict = reflected.contains("preferencesChanged")
        || error.localizedDescription.localizedCaseInsensitiveContains("changed elsewhere")
      if isConflict {
        persistentBannerMessage = (
          .error,
          text("Settings changed elsewhere. Your draft is preserved — reload latest or retry.",
               "外部已修改此主题设置。当前草稿已保留，请重新载入或重试保存。"),
          true,
          true
        )
        refreshStatusBanner()
        showStatus(text("Conflict detected · draft kept.", "检测到外部修改冲突 · 草稿已保留。"), error: true)
      } else {
        persistentBannerMessage = (
          .error,
          text("Could not save appearance settings. Your unsaved draft is preserved.",
               "保存外观设置失败，当前草稿已完整保留，可点击重试。"),
          true,
          false
        )
        refreshStatusBanner()
        showStatus(text("Save failed · draft kept.", "保存失败 · 草稿已保留。"), error: true)
      }
      return false
    }
  }

  @objc private func changeColor(_ sender: NSControl) {
    guard colorRows.indices.contains(sender.tag) else { return }
    let row = colorRows[sender.tag]
    row.well.isEnabled = row.toggle.state == .on
    if let next = readControls() { pushDraft(next) }
  }

  @objc private func changeShell() {
    if let next = readControls() { pushDraft(next) }
  }

  @objc private func changeTransparencyMode() {
    if let next = readControls() { pushDraft(next) }
  }

  @objc private func changeSlider(_ sender: NSSlider) {
    guard numberRows.indices.contains(sender.tag) else { return }
    let row = numberRows[sender.tag]
    sender.doubleValue = sender.doubleValue.rounded()
    row.input.stringValue = Self.formatNumber(sender.doubleValue)
    if row.isArea {
      transparencyToggle.state = .on
      followThemeToggle.state = .off
    }
    if let next = readControls() { pushDraft(next) }
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    guard !suppressEditing, let input = notification.object as? NSTextField,
          numberRows.indices.contains(input.tag) else { return }
    let row = numberRows[input.tag]
    if row.isArea {
      transparencyToggle.state = .on
      followThemeToggle.state = .off
    }
    if let next = readControls() { pushDraft(next) }
  }

  private func promptProfileNameSheet(title: String, message: String, initial: String,
                                      excluding: String? = nil, onConfirm: @escaping (String) -> Void) {
    let dialog = NSAlert()
    dialog.messageText = title
    dialog.informativeText = message
    dialog.addButton(withTitle: text("Save", "保存"))
    dialog.addButton(withTitle: text("Cancel", "取消"))
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    field.stringValue = initial
    dialog.accessoryView = field
    dialog.window.initialFirstResponder = field

    presentAlert(dialog) { [weak self] response in
      guard let self, response == .alertFirstButtonReturn else { return }
      dialog.window.makeFirstResponder(nil)
      guard let clean = SavedThemeOption.validatedDisplayText(field.stringValue, maximum: 64) else {
        self.promptProfileNameSheet(
          title: title,
          message: self.text("Enter 1–64 characters without control characters.", "请输入 1–64 个有效字符。"),
          initial: field.stringValue, excluding: excluding, onConfirm: onConfirm
        )
        return
      }
      let duplicate = self.profiles.keys.contains { key in
        if let excluding, key.caseInsensitiveCompare(excluding) == .orderedSame { return false }
        return key.caseInsensitiveCompare(clean) == .orderedSame
      }
      if duplicate {
        self.promptProfileNameSheet(
          title: title,
          message: self.text("A profile with this name already exists for this theme.", "此主题下已存在同名方案，请换一个名称。"),
          initial: clean, excluding: excluding, onConfirm: onConfirm
        )
        return
      }
      onConfirm(clean)
    }
  }

  private func suggestedProfileName(base: String) -> String {
    if !profiles.keys.contains(where: { $0.caseInsensitiveCompare(base) == .orderedSame }) { return base }
    for n in 2...40 {
      let candidate = "\(base) \(n)"
      if !profiles.keys.contains(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) { return candidate }
    }
    return base
  }

  private func showStatus(_ message: String, error: Bool = false) {
    statusLabel.stringValue = message
    statusLabel.toolTip = message
    statusLabel.textColor = error ? NativeStyle.redInk : .secondaryLabelColor
  }

  private func presetTitle(_ key: String) -> String {
    switch key {
    case "author": return text("Author's preset", "作者自用")
    case "hacker-green": return text("Hacker Green", "黑客绿")
    case "heavy-frost": return text("Heavy frost", "重磨砂")
    case "night-glaze": return text("Night glaze", "暗夜釉色")
    case "readability-first": return text("Readability first", "可读优先")
    case "true-color": return text("True color", "原色直出")
    case "purple-mood": return text("Purple Mood", "紫色心情")
    default: return key
    }
  }

  private func text(_ en: String, _ zh: String) -> String { chinese ? zh : en }

  private static func formatNumber(_ number: Double) -> String {
    number.rounded() == number ? String(Int(number)) : String(number)
  }

  private static func parseHex(_ hex: String) -> NSColor {
    let rgb = UInt32(hex.dropFirst(), radix: 16) ?? 0
    return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                   green: CGFloat((rgb >> 8) & 255) / 255,
                   blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
}

@MainActor
final class ThemeLibraryWindowController: NSWindowController, NSWindowDelegate,
  NSCollectionViewDataSource, NSCollectionViewDelegate, NSSearchFieldDelegate, NSToolbarDelegate {
  enum Action {
    case apply(String)
    case importZIP
    case importZIPFile(URL)
    case chooseBackground
    case importImageFile(URL)
    case appearance
    case editInCodex
    case delete(String)
    case rename(String, String)
    case exportZIP(String)
    case exportAndSubmitToStudio(String)
    case revealInFinder(String)
    case openThemeSource(URL)
    case openThemesFolder
    case openGallery
    case openGalleryPopular
    case openGalleryRecent
    case openStudio
    case pause
    case openCodex
    case settings
    case recoverCurrentTheme
  }

  private enum ActiveView: Equatable {
    case themes
    case themeAppearance(String)
    case guide
    case settings
  }

  weak var appearanceHost: ThemeAppearanceHost?
  var onSettingsAction: ((ClientSettingsWindowController.Action) -> Void)?
  var confirmSheetPresenter: ((NSAlert, @escaping (NSApplication.ModalResponse) -> Void) -> Void)? {
    didSet { appearanceView.confirmSheetPresenter = confirmSheetPresenter }
  }

  private let onAction: (Action) -> Void
  private let artworkLoader: ThemeArtworkLoader
  private let artworkQueue = DispatchQueue(label: "cc.dreamskin.library-artwork", qos: .userInitiated)
  private let artworkImageCache = NSCache<NSString, NSImage>()
  private var artworkMetaCache: [String: (width: Int, height: Int, filename: String)] = [:]

  private let rootView = LibraryRootView()
  private let sidebar = FlippedVisualEffectView()
  private let sidebarDivider = HairlineView()
  private let contentPane = ContentPaneView()

  private let librarySectionLabel = SidebarSectionLabel()
  private let navLibrary = SidebarRowButton(symbolName: "photo.on.rectangle.angled")
  private let navCustomize = SidebarContextualRowButton()
  private let communitySectionLabel = SidebarSectionLabel()
  private let navGallery = SidebarRowButton(symbolName: "safari", trailingSymbol: "arrow.up.right")
  private let navStudio = SidebarRowButton(symbolName: "wand.and.stars", trailingSymbol: "arrow.up.right")
  private let navGuide = SidebarRowButton(symbolName: "book.pages")
  private let sessionCard = SidebarSessionCardView()
  private let sessionDot = StatusDotView()
  private let progress = NSProgressIndicator()
  private let status = NSTextField(labelWithString: "")
  private let statusThemeLabel = NSTextField(labelWithString: "")
  private let codexButton = MacPushButton()
  private let pauseButton = MacPushButton()
  private let sidebarBottomDivider = HairlineView()
  private let navSettings = SidebarRowButton(symbolName: "gearshape")
  private let sidebarVersionLabel = NSTextField(labelWithString: "")
  private let sidebarUpdateButton = NSButton(title: "", target: nil, action: nil)
  private let sidebarAppearanceButton = NSButton(title: "", target: nil, action: nil)
  private let guideView = UserGuideWorkspaceView()
  private let settingsView = InlineSettingsWorkspaceView()
  private var settingsState = ClientSettingsWindowController.State()
  private var suspendedAppearanceThemeID: String?

  private let topBarDivider = HairlineView()
  private let backButton = MacPushButton()
  private let breadcrumbSlash = NSTextField(labelWithString: "/")
  private let editorThumb = LibraryWallpaperView()
  private let libraryLabel = NSTextField(labelWithString: "")
  private let editorConnDot = StatusDotView()
  private let editorConnLabel = NSTextField(labelWithString: "")
  private let editorEditInCodexButton = MacPushButton()
  private let editorApplyButton = MacPushButton()
  private let countPill = CountPillView()
  private let searchField = NSSearchField()
  private let importButton = MacPushButton()
  private let importImageButton = MacPushButton()

  private let noticeBanner = InlineBannerView()
  private let noticeLabel = NSTextField(wrappingLabelWithString: "")
  private let noticeRecoverButton = MacPushButton()

  private let collection = InteractiveCollectionView()
  private let flow = NSCollectionViewFlowLayout()
  private let scroll = NSScrollView()

  private let noSearchResultsLabel = NSTextField(labelWithString: "")
  private let clearSearchButton = MacPushButton()

  private let selectionBar = ContentPaneView()
  private let preview = LibraryWallpaperView()
  private let previewCaption = NSTextField(labelWithString: "")
  private let previewMessage = NSTextField(wrappingLabelWithString: "")
  private let nameLabel = NSTextField(wrappingLabelWithString: "")
  private let stateDot = StatusDotView()
  private let stateLabel = NSTextField(labelWithString: "")
  private let metadataLabel = NSTextField(wrappingLabelWithString: "")
  private let sourceLinkButton = MacPushButton()
  private let dockInnerDivider = HairlineView()
  private let quickLookStripButton = ToolStripButton(symbolName: "eye")
  private let renameStripButton = ToolStripButton(symbolName: "pencil")
  private let exportStripButton = ToolStripButton(symbolName: "square.and.arrow.up")
  private let revealStripButton = ToolStripButton(symbolName: "folder")
  private let deleteStripButton = ToolStripButton(symbolName: "trash")
  private lazy var actionToolStrip = ActionToolStripView(
    leadingButtons: [quickLookStripButton, renameStripButton, exportStripButton, revealStripButton],
    trailingButton: deleteStripButton
  )
  private let appearanceButton = MacPushButton()
  private let applyButton = MacPushButton()

  private let emptyIcon = NSImageView()
  private let emptyTitle = NSTextField(labelWithString: "")
  private let emptyLabel = NSTextField(wrappingLabelWithString: "")
  private let emptyRecoverButton = MacPushButton()
  private let emptyImport = MacPushButton()
  private let emptyImage = MacPushButton()
  private let emptyOpenFolder = MacPushButton()

  private let appearanceView = PerThemeAppearanceView()
  private let dropOverlay = DropOverlayView()
  private let quickLookOverlay = QuickLookLightboxView()
  private let floatingTip = FloatingTipView()
  private var tipTimer: Timer?

  private var activeView: ActiveView = .themes
  private var themes: [SavedThemeOption] = []
  private var filteredThemes: [SavedThemeOption] = []
  private var searchQuery = ""
  private var snapshot = StatusSnapshot()
  private var busy = false
  private var chinese = false
  private var selectedID: String?
  private var quickLookThemeID: String?
  private var generation = 0
  private var updatingSelection = false
  private var previewThemeID: String?
  private var previewArtworkImage: NSImage?
  private var rawMetadata = ""
  private var shortMetadata = ""
  private var commands: [NSButton: Action] = [:]
  private var fallbackAppearanceStore: [String: ThemeAppearanceWorkspaceData] = [:]
  private var hasActiveEditingSession = false

  init(themesRoot: URL, onAction: @escaping (Action) -> Void) {
    self.onAction = onAction
    artworkLoader = ThemeArtworkLoader(themesRoot: themesRoot)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 700),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
    window.contentMinSize = NSSize(width: 800, height: 520)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.setAccessibilityIdentifier("theme-library.window")
    window.setFrameAutosaveName("DreamSkinThemeLibrary")
    super.init(window: window)
    window.delegate = self
    window.contentView = rootView
    buildWindow()
    update(themes: [], snapshot: StatusSnapshot(), busy: false, chinese: false)
    window.center()
  }

  required init?(coder: NSCoder) { nil }

  var isEditingAppearance: Bool {
    if case .themeAppearance = activeView { return true }
    return false
  }

  var hasUnsavedAppearanceDraft: Bool {
    (isEditingAppearance || suspendedAppearanceThemeID != nil) && appearanceView.hasUnsavedChanges
  }

  func updateSettings(_ state: ClientSettingsWindowController.State) {
    settingsState = state
    settingsView.update(state)
    refreshSidebarUtilityStrip()
  }

  func showSettingsSection() {
    if case .themeAppearance(let id) = activeView {
      suspendedAppearanceThemeID = id
    }
    dismissQuickLook()
    activeView = .settings
    settingsView.update(settingsState)
    refreshSectionVisibility()
    rootView.needsLayout = true
  }

  func showGuideSection() {
    if case .themeAppearance(let id) = activeView {
      suspendedAppearanceThemeID = id
    }
    dismissQuickLook()
    activeView = .guide
    guideView.update(chinese: chinese)
    refreshSectionVisibility()
    rootView.needsLayout = true
  }

  func leaveAppearanceForToolWindow(then proceed: @escaping () -> Void) {
    guardLeaveAppearance { [weak self] in
      self?.switchToThemesUnchecked()
      proceed()
    }
  }

  func showMyThemesSection() {
    showThemesSection()
  }

  func showDiscoverSectionFromMenu() {
    onAction(.openGallery)
  }

  func saveAppearanceFromMenu() {
    guard isEditingAppearance else { return }
    _ = appearanceView.commitSaveIfValid()
  }

  func confirmApplicationTermination(reply: @escaping (Bool) -> Void) {
    guard case .themeAppearance = activeView, appearanceView.hasUnsavedChanges else {
      reply(true)
      return
    }
    showWindow(nil)
    window?.makeKeyAndOrderFront(nil)
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: text("Save appearance changes for “\(name)” before quitting?", "退出前保存「\(name)」的外观修改？"),
      informative: text("Unsaved sliders will be lost if you quit without saving. If saving fails, Dream Skin stays open with your draft intact.",
                        "不保存退出将丢弃未保存的调整。如果保存失败，Dream Skin 会保持打开并保留你的草稿。"),
      saveButtonTitle: text("Save & Quit", "保存并退出"),
      discardButtonTitle: text("Discard & Quit", "放弃并退出"),
      then: { [weak self] in
        self?.endAppearanceSessionIfNeeded()
        reply(true)
      },
      onCancel: { reply(false) }
    )
  }

  func handleEscapeKey() {
    if !quickLookOverlay.isHidden {
      dismissQuickLook()
      return
    }
    if isEditingAppearance {
      showThemesSection()
      return
    }
    if activeView == .guide || activeView == .settings {
      if let resumedID = suspendedAppearanceThemeID {
        suspendedAppearanceThemeID = nil
        activeView = .themeAppearance(resumedID)
        refreshSectionVisibility()
        rootView.needsLayout = true
      } else {
        switchToThemesUnchecked()
      }
      return
    }
    if !searchQuery.isEmpty {
      clearSearch()
    }
  }

  @objc override func cancelOperation(_ sender: Any?) {
    handleEscapeKey()
  }

  func focusSearch() {
    guardLeaveAppearance { [weak self] in
      guard let self else { return }
      if self.activeView != .themes { self.switchToThemesUnchecked() }
      self.window?.makeFirstResponder(self.searchField)
    }
  }

  func openAppearanceForSelectedOrConfigured() {
    if let target = selected ?? themes.first(where: { $0.id == snapshot.themeID }) ?? themes.first {
      openAppearance(for: target.id)
    }
  }

  func openAppearanceInWindow(for themeID: String) {
    openAppearance(for: themeID)
  }

  func startPartPickingInCodex(for themeID: String) {
    if case .themeAppearance(let currentID) = activeView, currentID == themeID {
      appearanceView.triggerPartPicking()
      return
    }
    openAppearance(for: themeID)
    appearanceView.triggerPartPicking()
  }

  func applySelectedFromMenu() {
    applySelected()
  }

  func openEditInCodexFromMenu() {
    triggerEditInCodexAction()
  }

  func renameSelectedFromMenu() {
    renameSelectedAction()
  }

  func exportSelectedFromMenu() {
    exportSelectedAction()
  }

  func revealSelectedFromMenu() {
    revealSelectedAction()
  }

  func deleteSelectedFromMenu() {
    deleteSelected()
  }

  func openQuickLookForSelected() {
    guard activeView == .themes, let theme = selected, previewMessage.isHidden else { return }
    showQuickLook(for: theme)
  }

  private var lastVerifiedAppliedThemeID: String?

  func update(themes: [SavedThemeOption], snapshot: StatusSnapshot, busy: Bool, chinese: Bool,
              notice: String? = nil, selectID: String? = nil) {
    let appliedThemeChanged = snapshot.isReadyForAppearancePreview
      && lastVerifiedAppliedThemeID != nil && lastVerifiedAppliedThemeID != snapshot.appliedThemeID
    if snapshot.isReadyForAppearancePreview { lastVerifiedAppliedThemeID = snapshot.appliedThemeID }
    let themesChanged = self.themes != themes
    let reload = themesChanged || self.snapshot != snapshot || self.chinese != chinese
      || self.busy != (busy || snapshot.busy)
    if themesChanged {
      artworkImageCache.removeAllObjects()
      artworkMetaCache.removeAll()
    }
    self.themes = themes
    self.snapshot = snapshot
    self.busy = busy || snapshot.busy
    self.chinese = chinese
    rootView.acceptsDrops = !self.busy

    if let selectID, themes.contains(where: { $0.id == selectID }) {
      selectedID = selectID
    } else if appliedThemeChanged, activeView == .themes, snapshot.isReadyForAppearancePreview,
              themes.contains(where: { $0.id == snapshot.appliedThemeID }) {
      selectedID = snapshot.appliedThemeID
    } else if let current = selectedID, !themes.contains(where: { $0.id == current }) {
      selectedID = themes.first(where: { $0.id == snapshot.themeID })?.id ?? themes.first?.id
    } else if selectedID == nil && reload && !themes.isEmpty && !snapshot.themeID.isEmpty {
      selectedID = themes.first(where: { $0.id == snapshot.themeID })?.id ?? themes.first?.id
    }

    if case .themeAppearance(let editID) = activeView, !themes.contains(where: { $0.id == editID }) {
      endAppearanceSessionIfNeeded()
      activeView = .themes
    }

    applyFilter()
    localize()

    let explicitNotice = (notice ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let legacyUnlistedNotice: String
    if hasUnlistedConfiguredTheme {
      let legacyName = snapshot.themeName.isEmpty ? snapshot.themeID : snapshot.themeName
      legacyUnlistedNotice = text(
        "The configured theme “\(legacyName)” is not listed in your saved library. Its local files need to be checked.",
        "当前配置的主题「\(legacyName)」未出现在已保存主题库中，需要检查本地文件。"
      )
    } else {
      legacyUnlistedNotice = ""
    }
    let noticeText = !explicitNotice.isEmpty ? explicitNotice
      : (snapshot.operation == "failed" ? snapshot.operationMessage : legacyUnlistedNotice)
    let isError = snapshot.operation == "failed" && explicitNotice.isEmpty
    noticeBanner.isError = isError
    noticeLabel.stringValue = noticeText
    noticeLabel.textColor = isError ? NativeStyle.redInk
      : (!legacyUnlistedNotice.isEmpty && explicitNotice.isEmpty ? NativeStyle.orangeInk : .secondaryLabelColor)
    noticeLabel.toolTip = noticeText
    let showNoticeRecover = hasUnlistedConfiguredTheme && activeView == .themes
    noticeRecoverButton.isHidden = !showNoticeRecover
    noticeRecoverButton.isEnabled = !self.busy
    noticeLabel.isHidden = noticeText.isEmpty && !showNoticeRecover
    noticeBanner.isHidden = noticeText.isEmpty && !showNoticeRecover
    updateStatus()

    updatingSelection = true
    if reload { generation += 1; previewThemeID = nil; collection.reloadData() }
    syncCollectionSelection(scrollToSelected: selectID != nil)
    updatingSelection = false

    refreshSectionVisibility()
    refreshDetail()
    refreshButtons()
    if case .themeAppearance(let editID) = activeView {
      reloadAppearanceView(for: editID, preserveDraft: true)
    }
    rootView.needsLayout = true
    rootView.layoutSubtreeIfNeeded()
  }

  private var selected: SavedThemeOption? { themes.first { $0.id == selectedID } }
  private var hasLegacyOnlyActiveTheme: Bool { themes.isEmpty && !snapshot.themeID.isEmpty }
  private var hasUnlistedConfiguredTheme: Bool {
    !themes.isEmpty && !snapshot.themeID.isEmpty
      && !themes.contains(where: { Self.matchesThemeID($0.id, snapshot.themeID) })
  }
  private static func matchesThemeID(_ left: String, _ right: String) -> Bool {
    let a = left.lowercased(), b = right.lowercased()
    if a == b { return true }
    let gothic: Set<String> = ["gothic-void-crusade", "preset-gothic-void-crusade"]
    return gothic.contains(a) && gothic.contains(b)
  }
  private var verifiedAppliedID: String? {
    guard !busy, snapshot.session == "active", snapshot.operation != "failed", snapshot.injectorAlive,
          snapshot.cdpOK, snapshot.codexRunning, !snapshot.themeID.isEmpty,
          snapshot.themeID == snapshot.appliedThemeID else { return nil }
    return snapshot.appliedThemeID
  }

  private func canDelete(themeID: String) -> Bool {
    !busy && themeID != snapshot.themeID
      && !(snapshot.session == "active" && themeID == snapshot.appliedThemeID)
  }

  private func applyFilter() {
    let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty {
      filteredThemes = themes
    } else {
      filteredThemes = themes.filter { theme in
        theme.name.lowercased().contains(q)
          || theme.id.lowercased().contains(q)
          || (theme.author?.lowercased().contains(q) ?? false)
      }
    }
  }

  private func syncCollectionSelection(scrollToSelected: Bool) {
    if let index = filteredThemes.firstIndex(where: { $0.id == selectedID }) {
      let indexPath = IndexPath(item: index, section: 0)
      collection.selectionIndexPaths = [indexPath]
      if scrollToSelected { collection.scrollToItems(at: [indexPath], scrollPosition: .nearestVerticalEdge) }
    } else {
      collection.selectionIndexPaths = []
    }
  }

  private func buildWindow() {
    artworkImageCache.countLimit = 64
    rootView.onLayout = { [weak self] in self?.layoutWindow() }
    rootView.onEscapeKey = { [weak self] in self?.handleEscapeKey() }
    rootView.onDragHover = { [weak self] hovering in
      guard let self, !self.busy else { return }
      self.dropOverlay.isHidden = !hovering
    }
    rootView.onDropFile = { [weak self] url in
      guard let self, !self.busy else { return }
      if url.pathExtension.lowercased() == "zip" {
        self.onAction(.importZIPFile(url))
      } else {
        self.onAction(.importImageFile(url))
      }
    }

    sidebar.material = .sidebar
    sidebar.blendingMode = .behindWindow
    sidebar.state = .active
    rootView.addSubview(sidebar)
    rootView.addSubview(sidebarDivider)
    rootView.addSubview(contentPane)

    navLibrary.active = true
    navLibrary.target = self
    navLibrary.action = #selector(showThemesSection)
    navCustomize.target = self
    navCustomize.action = #selector(openContextAppearanceFromSidebar)
    bind(navGallery, action: .openGallery)
    bind(navStudio, action: .openStudio)
    navGuide.target = self
    navGuide.action = #selector(showGuideFromSidebar)
    navSettings.shortcutText = "⌘,"
    bind(navSettings, action: .settings)

    sidebarVersionLabel.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
    sidebarVersionLabel.textColor = .tertiaryLabelColor
    sidebarVersionLabel.lineBreakMode = .byClipping

    sidebarUpdateButton.isBordered = false
    sidebarUpdateButton.font = .systemFont(ofSize: 10.5, weight: .medium)
    sidebarUpdateButton.alignment = .left
    sidebarUpdateButton.lineBreakMode = .byClipping
    sidebarUpdateButton.contentTintColor = .secondaryLabelColor
    sidebarUpdateButton.target = self
    sidebarUpdateButton.action = #selector(sidebarCheckUpdatesClicked)

    sidebarAppearanceButton.isBordered = false
    sidebarAppearanceButton.imagePosition = .imageOnly
    sidebarAppearanceButton.target = self
    sidebarAppearanceButton.action = #selector(sidebarAppearanceIconClicked)

    status.font = .systemFont(ofSize: 11.5, weight: .semibold)
    status.lineBreakMode = .byTruncatingTail
    statusThemeLabel.font = .systemFont(ofSize: 11, weight: .regular)
    statusThemeLabel.textColor = .secondaryLabelColor
    statusThemeLabel.lineBreakMode = .byTruncatingTail
    progress.style = .spinning
    progress.controlSize = .small
    codexButton.kind = .compactSecondary
    codexButton.symbolName = "macwindow"
    pauseButton.kind = .compactSecondary
    bind(codexButton, action: .openCodex)
    pauseButton.target = self
    pauseButton.action = #selector(togglePause)

    for view in [sessionDot, progress, status, statusThemeLabel, codexButton, pauseButton] {
      sessionCard.addSubview(view)
    }
    for view in [librarySectionLabel, navLibrary, navCustomize,
                 communitySectionLabel, navGallery, navStudio, navGuide,
                 sessionCard, sidebarBottomDivider, navSettings,
                 sidebarVersionLabel, sidebarUpdateButton, sidebarAppearanceButton] {
      sidebar.addSubview(view)
    }

    backButton.kind = .toolbar
    backButton.symbolName = "chevron.left"
    backButton.target = self
    backButton.action = #selector(showThemesSection)
    breadcrumbSlash.font = .systemFont(ofSize: 13)
    breadcrumbSlash.textColor = .tertiaryLabelColor
    editorThumb.crops = true
    editorThumb.cornerRadius = 4
    editorThumb.showsPlaceholderIcon = false
    libraryLabel.font = .systemFont(ofSize: 14.5, weight: .semibold)
    libraryLabel.lineBreakMode = .byTruncatingTail
    editorConnLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
    editorConnLabel.lineBreakMode = .byTruncatingTail
    editorEditInCodexButton.kind = .compactSecondary
    editorEditInCodexButton.symbolName = "cursorarrow.rays"
    editorEditInCodexButton.target = self
    editorEditInCodexButton.action = #selector(triggerEditInCodexAction)
    editorApplyButton.kind = .primary
    editorApplyButton.target = self
    editorApplyButton.action = #selector(applyEditingThemeAction)

    searchField.controlSize = .regular
    searchField.font = .systemFont(ofSize: 12.5)
    searchField.sendsSearchStringImmediately = true
    searchField.delegate = self

    importButton.kind = .secondary
    importButton.symbolName = "plus"
    importImageButton.kind = .secondary
    importImageButton.symbolName = "photo.badge.plus"
    bind(importButton, action: .importZIP)
    bind(importImageButton, action: .chooseBackground)

    noticeLabel.font = .systemFont(ofSize: 12)
    noticeLabel.maximumNumberOfLines = 2
    noticeLabel.lineBreakMode = .byWordWrapping
    noticeRecoverButton.kind = .compactSecondary
    noticeRecoverButton.symbolName = "square.and.arrow.down"
    noticeRecoverButton.isHidden = true
    noticeRecoverButton.target = self
    noticeRecoverButton.action = #selector(recoverCurrentThemeAction)
    noticeBanner.addSubview(noticeLabel)
    noticeBanner.addSubview(noticeRecoverButton)

    flow.minimumInteritemSpacing = 16
    flow.minimumLineSpacing = 18
    collection.collectionViewLayout = flow
    collection.backgroundColors = [.clear]
    collection.isSelectable = true
    collection.allowsMultipleSelection = false
    collection.allowsEmptySelection = true
    collection.dataSource = self
    collection.delegate = self
    collection.register(ThemeCardItem.self, forItemWithIdentifier: NSUserInterfaceItemIdentifier("theme"))
    collection.onSpaceKey = { [weak self] in self?.openQuickLookForSelected() }
    collection.onDeleteKey = { [weak self] in self?.deleteSelected() }
    collection.onEscapeKey = { [weak self] in self?.handleEscapeKey() }
    scroll.documentView = collection
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = false

    noSearchResultsLabel.font = .systemFont(ofSize: 14, weight: .medium)
    noSearchResultsLabel.textColor = .secondaryLabelColor
    noSearchResultsLabel.alignment = .center
    clearSearchButton.kind = .secondary
    clearSearchButton.target = self
    clearSearchButton.action = #selector(clearSearch)

    selectionBar.fill = NativeStyle.barFill
    selectionBar.topHairline = true
    preview.crops = true
    preview.cornerRadius = 6
    preview.onClick = { [weak self] in self?.openQuickLookForSelected() }
    previewCaption.font = .systemFont(ofSize: 10.5)
    previewCaption.textColor = .tertiaryLabelColor
    previewCaption.isHidden = true
    previewMessage.font = .systemFont(ofSize: 11.5)
    previewMessage.textColor = NativeStyle.orangeInk
    previewMessage.maximumNumberOfLines = 2
    previewMessage.lineBreakMode = .byTruncatingTail
    nameLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
    nameLabel.maximumNumberOfLines = 3
    nameLabel.lineBreakMode = .byWordWrapping
    (nameLabel.cell as? NSTextFieldCell)?.truncatesLastVisibleLine = true
    stateLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
    stateLabel.lineBreakMode = .byTruncatingTail
    metadataLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
    metadataLabel.textColor = .secondaryLabelColor
    metadataLabel.maximumNumberOfLines = 1
    metadataLabel.lineBreakMode = .byTruncatingTail

    sourceLinkButton.kind = .subtle
    sourceLinkButton.target = self
    sourceLinkButton.action = #selector(openSelectedThemeSource)
    sourceLinkButton.isHidden = true

    quickLookStripButton.target = self
    quickLookStripButton.action = #selector(openQuickLookAction)
    renameStripButton.target = self
    renameStripButton.action = #selector(renameSelectedAction)
    exportStripButton.target = self
    exportStripButton.action = #selector(exportSelectedAction)
    revealStripButton.target = self
    revealStripButton.action = #selector(revealSelectedAction)
    deleteStripButton.destructive = true
    deleteStripButton.target = self
    deleteStripButton.action = #selector(deleteSelected)

    appearanceButton.kind = .secondary
    appearanceButton.symbolName = "slider.horizontal.3"
    appearanceButton.target = self
    appearanceButton.action = #selector(openAppearanceForSelectedAction)
    applyButton.kind = .primary
    applyButton.target = self
    applyButton.action = #selector(applySelected)

    importButton.keyEquivalent = "o"
    importButton.keyEquivalentModifierMask = [.command]
    importImageButton.keyEquivalent = "n"
    importImageButton.keyEquivalentModifierMask = [.command, .shift]
    applyButton.keyEquivalent = "\r"
    applyButton.keyEquivalentModifierMask = [.command]
    appearanceButton.keyEquivalent = "e"
    appearanceButton.keyEquivalentModifierMask = [.command]

    for view in [preview, previewCaption, previewMessage, nameLabel, stateDot, stateLabel,
                 metadataLabel, sourceLinkButton, dockInnerDivider, actionToolStrip,
                 appearanceButton, applyButton] {
      selectionBar.addSubview(view)
    }

    emptyIcon.image = NSImage(systemSymbolName: "photo.stack", accessibilityDescription: nil)
    emptyIcon.contentTintColor = .tertiaryLabelColor
    emptyIcon.imageScaling = .scaleProportionallyDown
    emptyTitle.font = .systemFont(ofSize: 18, weight: .semibold)
    emptyTitle.alignment = .center
    emptyLabel.font = .systemFont(ofSize: 13)
    emptyLabel.textColor = .secondaryLabelColor
    emptyLabel.alignment = .center
    emptyRecoverButton.kind = .primary
    emptyRecoverButton.symbolName = "square.and.arrow.down"
    emptyRecoverButton.target = self
    emptyRecoverButton.action = #selector(recoverCurrentThemeAction)
    emptyImport.kind = .primary
    emptyImage.kind = .secondary
    emptyOpenFolder.kind = .secondary
    emptyOpenFolder.symbolName = "folder"
    bind(emptyImport, action: .importZIP)
    bind(emptyImage, action: .chooseBackground)
    bind(emptyOpenFolder, action: .openThemesFolder)

    appearanceView.isHidden = true
    appearanceView.onOpenCodex = { [weak self] in self?.onAction(.openCodex) }
    appearanceView.onPreview = { [weak self] id, values in
      guard let self else { return }
      if let host = self.appearanceHost {
        try host.previewAppearance(for: id, values: values)
      } else {
        var stored = self.fallbackAppearanceData(for: id)
        stored.current = values
        self.fallbackAppearanceStore[id] = stored
      }
    }
    appearanceView.onPreviewAsync = { [weak self] id, values, completion in
      guard let self else { completion(.failure(CocoaError(.userCancelled))); return }
      if let host = self.appearanceHost {
        host.previewAppearanceAsync(for: id, values: values, completion: completion)
      } else {
        do { try self.appearanceView.onPreview?(id, values); completion(.success(())) }
        catch { completion(.failure(error)) }
      }
    }
    appearanceView.onSave = { [weak self] id, values, selectedProfile, profiles, safeCSS in
      guard let self else { return }
      if let host = self.appearanceHost {
        try host.saveAppearance(for: id, values: values, selectedProfile: selectedProfile, profiles: profiles, safeCSS: safeCSS)
      } else {
        var stored = self.fallbackAppearanceData(for: id)
        stored.current = values
        if let safeCSS { stored.safeCSS = safeCSS }
        stored.selectedProfile = selectedProfile
        stored.profiles = profiles
        self.fallbackAppearanceStore[id] = stored
      }
    }
    appearanceView.onPreviewSafeCSSAsync = { [weak self] id, css, completion in
      guard let self else { completion(.failure(CocoaError(.userCancelled))); return }
      if let host = self.appearanceHost {
        host.previewSafeCSSAsync(for: id, css: css, completion: completion)
      } else {
        completion(.success(()))
      }
    }
    appearanceView.onSetPickModeAsync = { [weak self] id, active, completion in
      guard let self else { completion(.failure(CocoaError(.userCancelled))); return }
      if let host = self.appearanceHost {
        host.setPickPartModeAsync(for: id, active: active, completion: completion)
      } else {
        completion(.failure(CocoaError(.userCancelled)))
      }
    }
    appearanceView.onHighlightPart = { [weak self] id, part in
      self?.appearanceHost?.highlightPartAsync(for: id, part: part)
    }
    appearanceView.onCopyToTheme = { [weak self] sourceID, values, targetID in
      guard let self else { return }
      if let host = self.appearanceHost {
        try host.copyAppearance(from: sourceID, values: values, to: targetID)
      } else {
        var target = self.fallbackAppearanceData(for: targetID)
        target.current = values
        target.selectedProfile = nil
        self.fallbackAppearanceStore[targetID] = target
      }
    }
    appearanceView.onReloadLatest = { [weak self] id in
      guard let self else { return }
      do {
        try self.appearanceHost?.beginAppearanceEditing(for: id)
        self.hasActiveEditingSession = true
      } catch {
        self.showInlineNotice(
          self.text("Could not refresh appearance baseline: \(error.localizedDescription)",
                    "无法重新建立外观编辑基线：\(error.localizedDescription)"),
          isError: true
        )
        return
      }
      self.reloadAppearanceView(for: id, preserveDraft: false)
      self.appearanceView.syncLivePreviewAfterReload()
    }
    appearanceView.onExportZIP = { [weak self] id in
      self?.exportThemeWithDraftGuard(id: id)
    }
    appearanceView.onDirtyChanged = { [weak self] dirty in
      self?.navCustomize.hasUnsavedDot = dirty
    }
    appearanceView.onConnectionStateChanged = { [weak self] state in
      self?.updateEditorConnectionDisplay(state)
    }

    guideView.isHidden = true
    guideView.onOpenCustomize = { [weak self] in self?.openContextAppearanceFromSidebar() }
    guideView.onOpenSettings = { [weak self] in self?.showSettingsSection() }
    guideView.onOpenWebsite = { [weak self] in self?.onSettingsAction?(.openWebsite) }
    settingsView.isHidden = true
    settingsView.onAction = { [weak self] action in self?.onSettingsAction?(action) }

    for view in [backButton, breadcrumbSlash, editorThumb, libraryLabel, editorConnDot, editorConnLabel,
                 editorEditInCodexButton, editorApplyButton, countPill, searchField,
                 importButton, importImageButton,
                 topBarDivider, noticeBanner, scroll, noSearchResultsLabel, clearSearchButton,
                 selectionBar, emptyIcon, emptyTitle, emptyLabel, emptyRecoverButton, emptyImport, emptyImage, emptyOpenFolder,
                 appearanceView, guideView, settingsView] {
      contentPane.addSubview(view)
    }

    dropOverlay.isHidden = true
    quickLookOverlay.isHidden = true
    quickLookOverlay.onDismiss = { [weak self] in self?.dismissQuickLook() }
    quickLookOverlay.onStep = { [weak self] delta in self?.stepQuickLook(by: delta) }
    rootView.addSubview(dropOverlay)
    rootView.addSubview(quickLookOverlay)
    rootView.addSubview(floatingTip)

    let hoverHandler: (NSView, String?) -> Void = { [weak self] view, msg in
      self?.handleHoverTip(anchor: view, text: msg)
    }
    navCustomize.onHoverChanged = hoverHandler
    for stripBtn in actionToolStrip.buttons { stripBtn.onHoverChanged = hoverHandler }
    for pushBtn in [appearanceButton, applyButton, importButton, importImageButton, codexButton, pauseButton,
                    editorEditInCodexButton, editorApplyButton] {
      pushBtn.onHoverChanged = hoverHandler
    }

    for (view, identifier) in [
      (collection, "gallery"), (nameLabel, "selected-name"), (stateLabel, "selected-status"),
      (metadataLabel, "metadata"), (preview, "wallpaper"), (previewMessage, "wallpaper-message"),
      (previewCaption, "wallpaper-caption"), (status, "session-status"), (noticeLabel, "notice"),
      (applyButton, "apply"), (importButton, "import"), (importImageButton, "import-image"),
      (appearanceButton, "appearance"), (actionToolStrip, "action-strip"),
      (quickLookStripButton, "quick-look-action"), (renameStripButton, "rename"),
      (exportStripButton, "export"), (revealStripButton, "reveal"), (deleteStripButton, "delete"),
      (pauseButton, "pause"), (codexButton, "open-codex"),
      (noticeRecoverButton, "notice-recover"),
      (emptyTitle, "empty-title"), (emptyRecoverButton, "empty-recover"), (emptyImport, "empty-import"), (emptyOpenFolder, "empty-open-folder"),
      (searchField, "search"),
      (navLibrary, "nav-themes"), (navCustomize, "nav-customize"),
      (navGallery, "nav-gallery"), (navStudio, "nav-studio"), (navGuide, "nav-guide"), (navSettings, "nav-settings"),
      (sidebarVersionLabel, "sidebar-version"), (sidebarUpdateButton, "sidebar-updates"),
      (sidebarAppearanceButton, "appearance-mode-icon"),
      (guideView, "guide-workspace"), (settingsView, "settings-workspace"),
      (editorConnLabel, "appearance-connection"), (editorEditInCodexButton, "appearance-edit-in-codex"),
      (editorApplyButton, "appearance-apply"),
      (appearanceView, "appearance-workspace"),
      (quickLookOverlay, "quick-look")
    ] as [(NSView, String)] {
      view.identifier = NSUserInterfaceItemIdentifier("theme-library.\(identifier)")
      view.setAccessibilityIdentifier("theme-library.\(identifier)")
    }
    window?.initialFirstResponder = collection
    window?.recalculateKeyViewLoop()
  }

  private func fallbackAppearanceData(for themeID: String) -> ThemeAppearanceWorkspaceData {
    if let existing = fallbackAppearanceStore[themeID] {
      var copy = existing
      copy.isLiveTarget = themeID == snapshot.themeID
      copy.canEditInCodex = themeID == verifiedAppliedID
      return copy
    }
    let fresh = ThemeAppearanceWorkspaceData(
      themeID: themeID, current: ThemeAppearanceValues(), authoredTransparency: 30,
      selectedProfile: nil, profiles: [:], presets: [:],
      isLiveTarget: themeID == snapshot.themeID, canEditInCodex: themeID == verifiedAppliedID
    )
    fallbackAppearanceStore[themeID] = fresh
    return fresh
  }

  private func reloadAppearanceView(for themeID: String, preserveDraft: Bool) {
    guard let theme = themes.first(where: { $0.id == themeID }) else { return }
    let data = appearanceHost?.loadAppearance(for: themeID) ?? fallbackAppearanceData(for: themeID)
    let others = themes.filter { $0.id != themeID }
    let initialThumb = artworkImageCache.object(forKey: themeID as NSString)
      ?? ((themeID == previewThemeID) ? previewArtworkImage : nil)
    editorThumb.image = initialThumb
    editorThumb.needsDisplay = true
    let previousConnectionState = appearanceView.currentConnectionState
    appearanceView.load(theme: theme, data: data, artwork: initialThumb, otherThemes: others,
                        chinese: chinese, busy: busy, preserveDraft: preserveDraft)
    updateEditorConnectionDisplay(appearanceView.currentConnectionState)
    if !preserveDraft || previousConnectionState != .connecting {
      // Render the editor first, then initiate the handshake even without a slider edit.
      DispatchQueue.main.async { [weak self] in
        guard let self, self.hasActiveEditingSession,
              case .themeAppearance(let activeID) = self.activeView, activeID == themeID else { return }
        self.appearanceView.connectLivePreviewIfNeeded()
      }
    }
    editorEditInCodexButton.isHidden = !data.canEditInCodex
    editorEditInCodexButton.isEnabled = !busy
    editorApplyButton.isHidden = data.canEditInCodex
    editorApplyButton.isEnabled = !busy
    if initialThumb == nil {
      loadArtwork(themeID) { [weak self] artwork in
        guard let self, case .themeAppearance(let activeID) = self.activeView, activeID == themeID else { return }
        self.editorThumb.image = artwork?.image
        self.editorThumb.needsDisplay = true
        self.appearanceView.updateArtwork(artwork?.image)
      }
    }
    rootView.needsLayout = true
  }

  private func updateEditorConnectionDisplay(_ state: ThemeAppearanceConnectionState) {
    switch state {
    case .verifiedLive:
      editorConnDot.color = .systemGreen
      editorConnLabel.stringValue = text("Live preview", "实时预览")
      editorConnLabel.textColor = NativeStyle.greenInk
    case .connecting:
      editorConnDot.color = .systemOrange
      editorConnLabel.stringValue = text("Connecting…", "连接中…")
      editorConnLabel.textColor = NativeStyle.orangeInk
    case .disconnected:
      editorConnDot.color = .tertiaryLabelColor
      editorConnLabel.stringValue = text("Offline edit", "离线编辑")
      editorConnLabel.textColor = .secondaryLabelColor
    case .previewFailed:
      editorConnDot.color = .systemRed
      editorConnLabel.stringValue = text("Preview failed", "预览失败")
      editorConnLabel.textColor = NativeStyle.redInk
    }
    editorConnLabel.toolTip = editorConnLabel.stringValue
    rootView.needsLayout = true
  }

  private func openAppearance(for themeID: String) {
    guard themes.contains(where: { $0.id == themeID }) else { return }
    if case .themeAppearance(let currentID) = activeView {
      if Self.matchesThemeID(currentID, themeID) { return }
      guardLeaveAppearance { [weak self] in
        self?.enterAppearanceUnchecked(for: themeID)
      }
      return
    }
    enterAppearanceUnchecked(for: themeID)
  }

  private func enterAppearanceUnchecked(for themeID: String) {
    dismissHoverTip()
    endAppearanceSessionIfNeeded()
    do {
      try appearanceHost?.beginAppearanceEditing(for: themeID)
      appearanceHost?.setPickedPartHandler { [weak self] part in
        guard let self else { return }
        self.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.appearanceView.handlePickedPart(part)
      }
      hasActiveEditingSession = true
    } catch {
      showInlineNotice(
        text("Could not open appearance editor: \(error.localizedDescription)",
             "无法打开外观编辑器：\(error.localizedDescription)"),
        isError: true
      )
      return
    }
    selectedID = themeID
    activeView = .themeAppearance(themeID)
    refreshSectionVisibility()
    reloadAppearanceView(for: themeID, preserveDraft: false)
    rootView.needsLayout = true
  }

  private func endAppearanceSessionIfNeeded() {
    guard hasActiveEditingSession else { return }
    hasActiveEditingSession = false
    do {
      try appearanceHost?.endAppearanceEditing()
    } catch {
      showInlineNotice(
        text("Appearance session closed with a cleanup warning: \(error.localizedDescription)",
             "退出外观编辑时清理会话失败：\(error.localizedDescription)"),
        isError: true
      )
    }
  }

  private func showInlineNotice(_ message: String, isError: Bool) {
    noticeBanner.isError = isError
    noticeLabel.stringValue = message
    noticeLabel.textColor = isError ? NativeStyle.redInk : .secondaryLabelColor
    noticeLabel.toolTip = message
    noticeLabel.isHidden = message.isEmpty
    noticeBanner.isHidden = message.isEmpty && noticeRecoverButton.isHidden
    rootView.needsLayout = true
  }

  private func showQuickLook(for theme: SavedThemeOption) {
    dismissHoverTip()
    quickLookThemeID = theme.id
    let list = filteredThemes.isEmpty ? themes : filteredThemes
    let idx = list.firstIndex(where: { $0.id == theme.id })
    let countPrefix = idx.map { "\($0 + 1) / \(list.count)" }
    quickLookOverlay.showsNavigation = list.count > 1
    quickLookOverlay.titleLabel.stringValue = theme.name
    quickLookOverlay.closeButton.title = text("Close", "关闭")
    let cachedImage = artworkImageCache.object(forKey: theme.id as NSString)
      ?? ((theme.id == previewThemeID) ? previewArtworkImage : nil)
    quickLookOverlay.imageView.image = cachedImage
    quickLookOverlay.subtitleLabel.stringValue = text("Wallpaper preview", "壁纸预览")
    quickLookOverlay.isHidden = false
    quickLookOverlay.needsLayout = true
    window?.makeFirstResponder(quickLookOverlay)
    loadArtwork(theme.id) { [weak self] artwork in
      guard let self, !self.quickLookOverlay.isHidden, self.quickLookThemeID == theme.id else { return }
      self.quickLookOverlay.imageView.image = artwork?.image
      self.quickLookOverlay.imageView.needsDisplay = true
      var parts: [String] = []
      if let countPrefix, list.count > 1 { parts.append(countPrefix) }
      if let author = theme.author { parts.append(self.text("by \(author)", "作者：\(author)")) }
      if let artwork { parts.append("\(artwork.width) × \(artwork.height)  ·  \(artwork.filename)") }
      parts.append(list.count > 1
        ? self.text("← → to browse · Space or Esc to close", "← → 切换壁纸 · 空格或 Esc 关闭")
        : self.text("Press Space or Esc to close", "按空格或 Esc 关闭"))
      self.quickLookOverlay.subtitleLabel.stringValue = parts.joined(separator: "  ·  ")
    }
  }

  private func stepQuickLook(by delta: Int) {
    let list = filteredThemes.isEmpty ? themes : filteredThemes
    guard list.count > 1 else { return }
    let currentIndex = list.firstIndex(where: { $0.id == quickLookThemeID }) ?? 0
    let nextIndex = (currentIndex + delta + list.count) % list.count
    let nextTheme = list[nextIndex]
    selectedID = nextTheme.id
    updatingSelection = true
    syncCollectionSelection(scrollToSelected: true)
    updatingSelection = false
    refreshDetail()
    refreshButtons()
    showQuickLook(for: nextTheme)
  }

  private func dismissQuickLook() {
    guard !quickLookOverlay.isHidden else { return }
    quickLookOverlay.isHidden = true
    quickLookThemeID = nil
    if activeView == .themes {
      window?.makeFirstResponder(collection)
    }
  }

  private var contextAppearanceTheme: SavedThemeOption? {
    if case .themeAppearance(let id) = activeView, let active = themes.first(where: { $0.id == id }) {
      return active
    }
    return selected ?? themes.first(where: { $0.id == snapshot.themeID }) ?? themes.first
  }

  private func refreshSectionVisibility() {
    let inThemes = activeView == .themes
    let inGuide = activeView == .guide
    let inSettings = activeView == .settings
    let inAppearance: Bool
    let appearanceThemeName: String
    if case .themeAppearance(let id) = activeView {
      inAppearance = true
      appearanceThemeName = themes.first(where: { $0.id == id })?.name ?? id
    } else {
      inAppearance = false
      appearanceThemeName = ""
    }

    navLibrary.active = inThemes
    navCustomize.active = inAppearance
    navGuide.active = inGuide
    navSettings.active = inSettings
    if let ctxTheme = contextAppearanceTheme {
      navCustomize.isHidden = false
      navCustomize.subtitle = ctxTheme.name
      navCustomize.isEnabled = !busy
      navCustomize.hasUnsavedDot = (inAppearance || suspendedAppearanceThemeID != nil) && appearanceView.hasUnsavedChanges
      navCustomize.toolTip = text("Customize appearance & profiles for “\(ctxTheme.name)” (⌘E)",
                                  "自定义「\(ctxTheme.name)」的外观参数与独立方案 (⌘E)")
      navCustomize.hoverMessage = navCustomize.toolTip
      navCustomize.setAccessibilityLabel(text("Customize appearance for \(ctxTheme.name)", "自定义 \(ctxTheme.name) 外观"))
    } else {
      navCustomize.isHidden = true
      navCustomize.subtitle = ""
      navCustomize.hasUnsavedDot = false
    }

    let emptyLibrary = themes.isEmpty
    let emptySearch = !emptyLibrary && filteredThemes.isEmpty

    appearanceView.isHidden = !inAppearance
    guideView.isHidden = !inGuide
    settingsView.isHidden = !inSettings

    for view in [emptyIcon, emptyTitle, emptyLabel, emptyImport, emptyImage] {
      view.isHidden = !inThemes || !emptyLibrary
    }
    emptyRecoverButton.isHidden = !inThemes || !hasLegacyOnlyActiveTheme
    emptyOpenFolder.isHidden = !inThemes || !hasLegacyOnlyActiveTheme
    emptyImport.kind = hasLegacyOnlyActiveTheme ? .secondary : .primary
    noticeRecoverButton.isHidden = !inThemes || !hasUnlistedConfiguredTheme
    noSearchResultsLabel.isHidden = !inThemes || !emptySearch
    clearSearchButton.isHidden = !inThemes || !emptySearch
    scroll.isHidden = !inThemes || emptyLibrary || emptySearch
    selectionBar.isHidden = !inThemes || emptyLibrary || selected == nil

    backButton.isHidden = !inAppearance
    breadcrumbSlash.isHidden = !inAppearance
    editorThumb.isHidden = !inAppearance
    editorConnDot.isHidden = !inAppearance
    editorConnLabel.isHidden = !inAppearance
    if !inAppearance {
      editorEditInCodexButton.isHidden = true
      editorApplyButton.isHidden = true
    }
    searchField.isHidden = !inThemes || emptyLibrary
    importButton.isHidden = !inThemes || emptyLibrary
    importImageButton.isHidden = !inThemes || emptyLibrary

    if inThemes {
      libraryLabel.stringValue = text("My Themes", "我的主题")
      countPill.text = chinese ? "\(themes.count) 套" : "\(themes.count)"
      countPill.isHidden = false
    } else if inGuide {
      libraryLabel.stringValue = text("User Guide", "使用指南")
      countPill.isHidden = true
    } else if inSettings {
      libraryLabel.stringValue = text("Settings & Maintenance", "设置与维护")
      countPill.isHidden = true
    } else {
      backButton.title = text("My Themes", "我的主题")
      libraryLabel.stringValue = appearanceThemeName
      countPill.isHidden = true
    }
  }

  private func layoutWindow() {
    let size = rootView.bounds.size
    let compact = size.width < 880 || size.height < 580
    let sidebarWidth: CGFloat = compact ? 196 : 216
    let contentWidth = max(320, size.width - sidebarWidth - 1)

    sidebar.frame = NSRect(x: 0, y: 0, width: sidebarWidth, height: size.height)
    sidebarDivider.frame = NSRect(x: sidebarWidth, y: 0, width: 1, height: size.height)
    contentPane.frame = NSRect(x: sidebarWidth + 1, y: 0, width: contentWidth, height: size.height)
    dropOverlay.frame = NSRect(origin: .zero, size: size)
    quickLookOverlay.frame = NSRect(origin: .zero, size: size)

    layoutSidebar(width: sidebarWidth, height: size.height, compact: compact)
    layoutContentPane(width: contentWidth, height: size.height, compact: compact)
  }

  private func layoutSidebar(width: CGFloat, height: CGFloat, compact: Bool) {
    let pad: CGFloat = 10
    let rowWidth = width - pad * 2
    let rowHeight: CGFloat = 30
    var y: CGFloat = 46

    librarySectionLabel.frame = NSRect(x: pad + 8, y: y, width: rowWidth - 16, height: 15)
    y += 19
    navLibrary.frame = NSRect(x: pad, y: y, width: rowWidth, height: rowHeight)
    y += rowHeight + 3

    if !navCustomize.isHidden {
      navCustomize.frame = NSRect(x: pad, y: y, width: rowWidth, height: 40)
      y += 40 + 14
    } else {
      y += 12
    }

    communitySectionLabel.frame = NSRect(x: pad + 8, y: y, width: rowWidth - 16, height: 15)
    y += 19
    navGallery.frame = NSRect(x: pad, y: y, width: rowWidth, height: rowHeight)
    y += rowHeight + 3
    navStudio.frame = NSRect(x: pad, y: y, width: rowWidth, height: rowHeight)
    y += rowHeight + 3
    navGuide.frame = NSRect(x: pad, y: y, width: rowWidth, height: rowHeight)

    // Bottom utility strip: [vX.Y.Z] [Check Updates]  <flex spacer>  [Light/Dark Icon]
    let utilH: CGFloat = 24
    let utilY = height - 8 - utilH
    let iconW: CGFloat = 24
    sidebarAppearanceButton.frame = NSRect(x: width - pad - iconW, y: utilY, width: iconW, height: utilH)
    let verX = pad + 8
    let verW = sidebarVersionLabel.stringValue.isEmpty
      ? 0
      : ceil(sidebarVersionLabel.intrinsicContentSize.width) + 4
    sidebarVersionLabel.frame = NSRect(x: verX, y: utilY + 4, width: verW, height: 16)
    let updX = verW > 0 ? (verX + verW + 6) : verX
    let maxUpdW = max(44, sidebarAppearanceButton.frame.minX - 6 - updX)
    let updW = min(maxUpdW, ceil(sidebarUpdateButton.intrinsicContentSize.width) + 6)
    sidebarUpdateButton.frame = NSRect(x: updX, y: utilY, width: updW, height: utilH)

    let settingsY = utilY - 4 - rowHeight
    let bottomDividerY = settingsY - 8
    sidebarBottomDivider.frame = NSRect(x: pad, y: bottomDividerY, width: rowWidth, height: 1)
    navSettings.frame = NSRect(x: pad, y: settingsY, width: rowWidth, height: rowHeight)

    let hasSubline = !statusThemeLabel.isHidden && !statusThemeLabel.stringValue.isEmpty
    let cardH: CGFloat = hasSubline ? 82 : 66
    let cardY = bottomDividerY - 10 - cardH
    sessionCard.frame = NSRect(x: pad, y: cardY, width: rowWidth, height: cardH)

    let innerPad: CGFloat = 10
    let innerW = rowWidth - innerPad * 2
    sessionDot.frame = NSRect(x: innerPad, y: 13, width: 7, height: 7)
    progress.frame = NSRect(x: innerPad - 2, y: 10, width: 13, height: 13)
    status.frame = NSRect(x: innerPad + 13, y: 9, width: max(40, innerW - 13), height: 16)
    if hasSubline {
      statusThemeLabel.frame = NSRect(x: innerPad + 13, y: 26, width: max(40, innerW - 13), height: 15)
    } else {
      statusThemeLabel.frame = .zero
    }

    let btnY = cardH - 9 - 26
    let gap: CGFloat = 6
    let codexW = compact ? floor((innerW - gap) * 0.52) : floor((innerW - gap) * 0.60)
    codexButton.title = compact ? "Codex" : text("Open Codex", "打开 Codex")
    codexButton.frame = NSRect(x: innerPad, y: btnY, width: codexW, height: 26)
    pauseButton.frame = NSRect(x: innerPad + codexW + gap, y: btnY, width: innerW - codexW - gap, height: 26)
  }

  private func layoutContentPane(width: CGFloat, height: CGFloat, compact: Bool) {
    let topBarHeight: CGFloat = 50
    let pad: CGFloat = compact ? 16 : 22

    var rightCursor = width - pad
    let wantsSearch = activeView == .themes && !themes.isEmpty

    if !backButton.isHidden {
      searchField.isHidden = true
      let actionBtn: MacPushButton? = !editorEditInCodexButton.isHidden ? editorEditInCodexButton
        : (!editorApplyButton.isHidden ? editorApplyButton : nil)
      if let actionBtn {
        let bw = max(92, ceil(actionBtn.intrinsicContentSize.width))
        let bh: CGFloat = actionBtn === editorApplyButton ? 28 : 26
        actionBtn.frame = NSRect(x: rightCursor - bw, y: floor((topBarHeight - bh) / 2), width: bw, height: bh)
        rightCursor = actionBtn.frame.minX - 10
      }

      let backW = ceil(backButton.intrinsicContentSize.width)
      backButton.frame = NSRect(x: pad - 6, y: 12, width: backW, height: 26)
      breadcrumbSlash.frame = NSRect(x: backButton.frame.maxX + 2, y: 15, width: 10, height: 18)
      editorThumb.frame = NSRect(x: breadcrumbSlash.frame.maxX + 4, y: 17, width: 24, height: 16)

      let connFont = editorConnLabel.font ?? NSFont.systemFont(ofSize: 11.5, weight: .medium)
      let connW = ceil((editorConnLabel.stringValue as NSString).size(withAttributes: [.font: connFont]).width) + 4
      let titleX = editorThumb.frame.maxX + 8
      let titleFont = libraryLabel.font ?? NSFont.systemFont(ofSize: 14.5, weight: .semibold)
      let measuredTitleW = ceil((libraryLabel.stringValue as NSString).size(withAttributes: [.font: titleFont]).width) + 4
      let availForTitleAndConn = max(80, rightCursor - titleX)
      let connNeed = 10 + 7 + 5 + connW
      if availForTitleAndConn > connNeed + 80 {
        let titleW = min(measuredTitleW, availForTitleAndConn - connNeed)
        libraryLabel.frame = NSRect(x: titleX, y: 15, width: titleW, height: 19)
        editorConnDot.isHidden = false
        editorConnLabel.isHidden = false
        editorConnDot.frame = NSRect(x: libraryLabel.frame.maxX + 10, y: 22, width: 6.5, height: 6.5)
        editorConnLabel.frame = NSRect(x: editorConnDot.frame.maxX + 5, y: 17, width: connW, height: 16)
      } else {
        libraryLabel.frame = NSRect(x: titleX, y: 15, width: availForTitleAndConn, height: 19)
        editorConnDot.isHidden = true
        editorConnLabel.isHidden = true
      }
    } else {
      if !importImageButton.isHidden {
        let imgW = ceil(importImageButton.intrinsicContentSize.width)
        importImageButton.frame = NSRect(x: rightCursor - imgW, y: 11, width: imgW, height: 28)
        rightCursor = importImageButton.frame.minX - 8
      }
      if !importButton.isHidden {
        let zipW = ceil(importButton.intrinsicContentSize.width)
        importButton.frame = NSRect(x: rightCursor - zipW, y: 11, width: zipW, height: 28)
        rightCursor = importButton.frame.minX - 10
      }

      let titleFont = libraryLabel.font ?? NSFont.systemFont(ofSize: 14.5, weight: .semibold)
      let measuredTitleW = ceil((libraryLabel.stringValue as NSString).size(withAttributes: [.font: titleFont]).width) + 6
      let maxTitleW = wantsSearch ? min(180, max(90, rightCursor - pad - 12)) : max(120, rightCursor - pad - 12)
      let titleWidth = min(maxTitleW, measuredTitleW)
      libraryLabel.frame = NSRect(x: pad, y: 15, width: titleWidth, height: 20)

      let pillW: CGFloat = countPill.isHidden ? 0 : countPill.preferredWidth
      countPill.frame = NSRect(x: libraryLabel.frame.maxX + 8, y: 15, width: pillW, height: 20)

      if wantsSearch {
        let leftEdge = (countPill.isHidden ? libraryLabel.frame.maxX : countPill.frame.maxX) + 12
        let maxSearchW = rightCursor - leftEdge
        if maxSearchW >= 104 {
          let sw = min(compact ? 168 : 220, maxSearchW)
          searchField.isHidden = false
          searchField.frame = NSRect(x: rightCursor - sw, y: 12, width: sw, height: 26)
        } else {
          searchField.isHidden = true
        }
      } else {
        searchField.isHidden = true
      }
    }

    topBarDivider.frame = NSRect(x: 0, y: topBarHeight, width: width, height: 1)
    var cursorY = topBarHeight + 1

    if !noticeBanner.isHidden {
      let showRecover = !noticeRecoverButton.isHidden
      let recoverW: CGFloat = showRecover ? max(128, ceil(noticeRecoverButton.intrinsicContentSize.width)) : 0
      let textWidth = max(120, width - pad * 2 - (showRecover ? recoverW + 12 : 0))
      let measured = NSAttributedString(
        string: noticeLabel.stringValue,
        attributes: [.font: noticeLabel.font ?? NSFont.systemFont(ofSize: 12)]
      ).boundingRect(with: NSSize(width: textWidth, height: 38), options: [.usesLineFragmentOrigin, .usesFontLeading])
      let textHeight = min(32, max(16, ceil(measured.height)))
      let bannerHeight = max(showRecover ? 36 : 30, textHeight + 14)
      noticeBanner.frame = NSRect(x: 0, y: cursorY, width: width, height: bannerHeight)
      noticeLabel.frame = NSRect(x: pad, y: floor((bannerHeight - textHeight) / 2), width: textWidth, height: textHeight)
      if showRecover {
        noticeRecoverButton.frame = NSRect(x: width - pad - recoverW, y: floor((bannerHeight - 24) / 2), width: recoverW, height: 24)
      }
      cursorY += bannerHeight
    }

    if case .themeAppearance = activeView {
      appearanceView.frame = NSRect(x: 0, y: cursorY, width: width, height: max(0, height - cursorY))
      return
    }
    if activeView == .guide {
      guideView.frame = NSRect(x: 0, y: cursorY, width: width, height: max(0, height - cursorY))
      return
    }
    if activeView == .settings {
      settingsView.frame = NSRect(x: 0, y: cursorY, width: width, height: max(0, height - cursorY))
      return
    }

    if themes.isEmpty {
      let centerY = cursorY + floor((height - cursorY) * 0.36)
      emptyIcon.frame = NSRect(x: floor((width - 42) / 2), y: centerY - 58, width: 42, height: 36)
      emptyTitle.frame = NSRect(x: pad, y: centerY - 10, width: width - pad * 2, height: 26)
      let labelW = min(560, max(240, width - pad * 2 - 24))
      let measuredEmpty = NSAttributedString(
        string: emptyLabel.stringValue,
        attributes: [.font: emptyLabel.font ?? NSFont.systemFont(ofSize: 13)]
      ).boundingRect(with: NSSize(width: labelW, height: 90), options: [.usesLineFragmentOrigin, .usesFontLeading])
      let labelH = max(40, ceil(measuredEmpty.height) + 4)
      emptyLabel.frame = NSRect(x: floor((width - labelW) / 2), y: centerY + 20, width: labelW, height: labelH)
      let btnY = emptyLabel.frame.maxY + 18
      let w1 = max(116, ceil(emptyImport.intrinsicContentSize.width))
      let w2 = max(124, ceil(emptyImage.intrinsicContentSize.width))
      if !emptyRecoverButton.isHidden {
        let rw = max(180, ceil(emptyRecoverButton.intrinsicContentSize.width))
        emptyRecoverButton.frame = NSRect(x: floor((width - rw) / 2), y: btnY, width: rw, height: 30)
        let row2Y = btnY + 40
        let w3 = max(128, ceil(emptyOpenFolder.intrinsicContentSize.width))
        let total = w1 + 10 + w2 + 10 + w3
        let startX = floor((width - total) / 2)
        emptyImport.frame = NSRect(x: startX, y: row2Y, width: w1, height: 28)
        emptyImage.frame = NSRect(x: startX + w1 + 10, y: row2Y, width: w2, height: 28)
        emptyOpenFolder.frame = NSRect(x: emptyImage.frame.maxX + 10, y: row2Y, width: w3, height: 28)
      } else {
        let startX = floor((width - (w1 + 10 + w2)) / 2)
        emptyImport.frame = NSRect(x: startX, y: btnY, width: w1, height: 28)
        emptyImage.frame = NSRect(x: startX + w1 + 10, y: btnY, width: w2, height: 28)
      }
      return
    }

    if filteredThemes.isEmpty {
      let cy = cursorY + floor((height - cursorY) * 0.42)
      noSearchResultsLabel.frame = NSRect(x: pad, y: cy - 16, width: width - pad * 2, height: 22)
      let cw = max(108, clearSearchButton.intrinsicContentSize.width)
      clearSearchButton.frame = NSRect(x: floor((width - cw) / 2), y: cy + 16, width: cw, height: 28)
    }

    let barHeight: CGFloat
    if selectionBar.isHidden {
      barHeight = 0
    } else {
      let primaryGap: CGFloat = 8
      appearanceButton.symbolName = "slider.horizontal.3"
      let applyWidth = max(compact ? 84 : 96, ceil(applyButton.intrinsicContentSize.width))
      let appearanceWidth = max(compact ? 94 : 108, ceil(appearanceButton.intrinsicContentSize.width))
      let primaryActionsWidth = appearanceWidth + primaryGap + applyWidth

      let swatchWidth: CGFloat = compact ? 44 : 48
      let swatchHeight: CGFloat = compact ? 28 : 30
      let textX = pad + swatchWidth + (compact ? 10 : 12)
      let infoWidth = max(140, width - pad - primaryActionsWidth - 14 - textX)

      let hasSourceLink = selected?.sourceURL != nil
      let titleFont = nameLabel.font ?? NSFont.systemFont(ofSize: 13.5, weight: .semibold)
      let singleLineTitleW = ceil((nameLabel.stringValue as NSString).size(withAttributes: [.font: titleFont]).width) + 4
      let sourceBtnW: CGFloat = hasSourceLink ? min(136, ceil(sourceLinkButton.intrinsicContentSize.width)) : 0
      let placeSourceOnTitleLine = hasSourceLink && (singleLineTitleW + 6 + sourceBtnW <= infoWidth)

      let titleLayoutW = placeSourceOnTitleLine ? singleLineTitleW : infoWidth
      let measuredTitle = NSAttributedString(
        string: nameLabel.stringValue,
        attributes: [.font: titleFont]
      ).boundingRect(with: NSSize(width: titleLayoutW, height: 52),
                     options: [.usesLineFragmentOrigin, .usesFontLeading]).height
      let titleHeight = min(52, max(17, ceil(measuredTitle) + 1))
      let hasMissingMsg = !previewMessage.isHidden
      let hasMeta = !rawMetadata.isEmpty
      let secondLineHeight: CGFloat = 15
      let missingMsgHeight: CGFloat = hasMissingMsg
        ? min(28, max(15, ceil(NSAttributedString(
          string: previewMessage.stringValue,
          attributes: [.font: previewMessage.font ?? NSFont.systemFont(ofSize: 11.5)]
        ).boundingRect(with: NSSize(width: infoWidth, height: 30),
                       options: [.usesLineFragmentOrigin, .usesFontLeading]).height)))
        : 0

      let stateFont = stateLabel.font ?? NSFont.systemFont(ofSize: 11.5, weight: .medium)
      let dotVisible = !stateDot.isHidden
      let stateW = min(infoWidth - (dotVisible ? 11 : 0),
                       ceil((stateLabel.stringValue as NSString).size(withAttributes: [.font: stateFont]).width) + 6)
      let metaFont = metadataLabel.font ?? NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
      let inlineMetaX = (dotVisible ? textX + 11 : textX) + stateW + 8
      let inlineMetaAvail = max(0, textX + infoWidth - inlineMetaX)
      let fullInlineMeta = "· \(rawMetadata)"
      let shortInlineMeta = "· \(shortMetadata)"
      let fullInlineW = ceil((fullInlineMeta as NSString).size(withAttributes: [.font: metaFont]).width) + 4
      let shortInlineW = ceil((shortInlineMeta as NSString).size(withAttributes: [.font: metaFont]).width) + 4
      let placeMetaInline = hasMeta && !hasMissingMsg && (fullInlineW <= inlineMetaAvail || shortInlineW <= inlineMetaAvail)

      let thirdLineHeight: CGFloat = hasMissingMsg ? missingMsgHeight : ((hasMeta && !placeMetaInline) ? 15 : 0)
      let textBlockHeight = titleHeight + 3 + secondLineHeight + (thirdLineHeight > 0 ? 2 + thirdLineHeight : 0)
      let topTierHeight = max(compact ? 48 : 50, textBlockHeight + 14)
      let utilityTierHeight: CGFloat = 31
      barHeight = topTierHeight + 1 + utilityTierHeight

      selectionBar.frame = NSRect(x: 0, y: height - barHeight, width: width, height: barHeight)
      preview.frame = NSRect(x: pad, y: floor((topTierHeight - swatchHeight) / 2), width: swatchWidth, height: swatchHeight)

      let topY = floor((topTierHeight - textBlockHeight) / 2)
      nameLabel.frame = NSRect(x: textX, y: topY, width: titleLayoutW, height: titleHeight)
      if placeSourceOnTitleLine {
        sourceLinkButton.isHidden = false
        sourceLinkButton.frame = NSRect(x: nameLabel.frame.maxX + 5, y: topY - 1, width: sourceBtnW, height: 18)
      } else {
        sourceLinkButton.isHidden = true
      }

      let stateY = topY + titleHeight + 3
      stateDot.frame = NSRect(x: textX, y: stateY + 4.5, width: 6.5, height: 6.5)
      let stateX = dotVisible ? textX + 11 : textX
      stateLabel.frame = NSRect(x: stateX, y: stateY, width: stateW, height: secondLineHeight)

      if hasMissingMsg {
        metadataLabel.stringValue = ""
        metadataLabel.frame = .zero
        previewMessage.frame = NSRect(x: textX, y: stateY + secondLineHeight + 2, width: infoWidth, height: missingMsgHeight)
      } else if hasMeta {
        if placeMetaInline {
          let chosen = fullInlineW <= inlineMetaAvail ? fullInlineMeta : shortInlineMeta
          metadataLabel.stringValue = chosen
          let chosenW = min(inlineMetaAvail, ceil((chosen as NSString).size(withAttributes: [.font: metaFont]).width) + 4)
          metadataLabel.frame = NSRect(x: inlineMetaX, y: stateY, width: chosenW, height: secondLineHeight)
        } else {
          let fullW = ceil((rawMetadata as NSString).size(withAttributes: [.font: metaFont]).width) + 4
          metadataLabel.stringValue = fullW <= infoWidth ? rawMetadata : shortMetadata
          metadataLabel.frame = NSRect(x: textX, y: stateY + secondLineHeight + 2, width: infoWidth, height: 15)
        }
      } else {
        metadataLabel.stringValue = ""
        metadataLabel.frame = .zero
      }

      let primaryBtnH: CGFloat = 28
      let actionY = floor((topTierHeight - primaryBtnH) / 2)
      applyButton.frame = NSRect(x: width - pad - applyWidth, y: actionY, width: applyWidth, height: primaryBtnH)
      appearanceButton.frame = NSRect(x: applyButton.frame.minX - primaryGap - appearanceWidth,
                                      y: actionY, width: appearanceWidth, height: primaryBtnH)

      dockInnerDivider.frame = NSRect(x: pad, y: topTierHeight, width: max(0, width - pad * 2), height: 1)
      actionToolStrip.frame = NSRect(x: pad, y: topTierHeight + 1, width: max(0, width - pad * 2), height: utilityTierHeight)
      actionToolStrip.needsLayout = true
    }

    scroll.frame = NSRect(x: 0, y: cursorY, width: width, height: max(0, height - cursorY - barHeight))

    let insetX = pad - 4
    let spacing: CGFloat = compact ? 12 : 16
    flow.minimumInteritemSpacing = spacing
    flow.minimumLineSpacing = compact ? 14 : 18
    flow.sectionInset = NSEdgeInsets(top: compact ? 14 : 20, left: insetX, bottom: 20, right: insetX)
    let columns: CGFloat = width >= 980 ? 3 : 2
    let available = max(240, scroll.contentSize.width - insetX * 2 - (columns - 1) * spacing)
    let itemWidth = floor(available / columns)
    let coverHeight = floor(max(120, itemWidth - 8) * 0.60)
    let itemSize = NSSize(width: max(160, itemWidth), height: coverHeight + 50)
    if flow.itemSize != itemSize {
      flow.itemSize = itemSize
      flow.invalidateLayout()
    }
  }

  private func localize() {
    window?.title = text("Dream Skin — Theme Library", "Dream Skin — 主题库")
    librarySectionLabel.stringValue = text("Library", "主题")
    communitySectionLabel.stringValue = text("Explore & Help", "发现与帮助")
    navLibrary.title = text("My Themes", "我的主题")
    navLibrary.badgeText = "\(themes.count)"
    navCustomize.title = text("Customize", "自定义外观")
    navGallery.title = text("Theme Gallery", "主题广场")
    navGallery.toolTip = text("Opens dreamskin.cc gallery in your browser", "在浏览器中打开 DreamSkin.cc 主题广场")
    navStudio.title = text("Online Studio", "在线 Studio")
    navStudio.toolTip = text("Opens DreamSkin Online Studio in your browser", "在浏览器中打开在线 Studio")
    navGuide.title = text("User Guide", "使用指南")
    navGuide.toolTip = text("Quick start, part picking tips, and shortcuts", "快速上手、部件点选技巧与快捷键说明")
    navSettings.title = text("Settings", "设置与维护")
    navSettings.toolTip = text("Settings & Maintenance (⌘,)", "设置与维护 (⌘,)")
    guideView.update(chinese: chinese)
    refreshSidebarUtilityStrip()

    editorEditInCodexButton.title = text("Edit in Codex", "在 Codex 中点选")
    editorEditInCodexButton.toolTip = text("Pick and tune live elements inside the Codex window", "在已应用的 Codex 窗口中直接点选调试")
    editorEditInCodexButton.hoverMessage = editorEditInCodexButton.toolTip
    editorApplyButton.title = text("Apply Theme", "应用此主题")
    editorApplyButton.toolTip = text("Apply this theme to Codex", "将此主题应用到 Codex")
    editorApplyButton.hoverMessage = editorApplyButton.toolTip

    searchField.placeholderString = text("Search themes", "搜索主题")
    noSearchResultsLabel.stringValue = text("No themes match your search.", "没有找到匹配的主题。")
    clearSearchButton.title = text("Clear Search", "清除搜索")

    dropOverlay.titleLabel.stringValue = text("Drop ZIP or Image to Import", "松开以导入主题包或图片")
    dropOverlay.subtitleLabel.stringValue = text("Saves to your library without changing Codex.", "仅保存到主题库，不会自动更改 Codex。")

    collection.setAccessibilityLabel(text("Saved themes. Select to preview; apply explicitly.", "已保存主题。选择仅预览，点击应用才生效。"))
    importButton.title = text("Import ZIP…", "导入 ZIP…")
    importImageButton.title = text("New from Image…", "从图片新建…")
    emptyImport.title = importButton.title
    emptyImage.title = importImageButton.title
    appearanceButton.title = text("Customize", "自定义外观")
    codexButton.title = text("Open Codex", "打开 Codex")
    let isActive = snapshot.session == "active"
    pauseButton.title = isActive ? text("Pause", "暂停") : text("Resume", "恢复")
    pauseButton.symbolName = isActive ? "pause" : "play"
    previewCaption.stringValue = text("Wallpaper preview", "壁纸预览")
    preview.toolTip = text("Click or press Space to preview wallpaper", "点击或按空格放大预览壁纸")

    quickLookStripButton.caption = text("Quick Look", "预览壁纸")
    quickLookStripButton.compactCaption = text("Preview", "预览")
    quickLookStripButton.toolTip = text("Quick Look wallpaper (Space)", "放大预览壁纸 (空格)")
    quickLookStripButton.hoverMessage = quickLookStripButton.toolTip
    quickLookStripButton.setAccessibilityLabel(text("Quick Look wallpaper", "放大预览壁纸"))

    renameStripButton.caption = text("Rename", "重命名")
    renameStripButton.compactCaption = text("Rename", "重命名")
    renameStripButton.toolTip = text("Rename this theme…", "重命名此主题…")
    renameStripButton.hoverMessage = renameStripButton.toolTip
    renameStripButton.setAccessibilityLabel(text("Rename theme", "重命名主题"))

    exportStripButton.caption = text("Export ZIP", "导出 ZIP")
    exportStripButton.compactCaption = text("Export", "导出")
    exportStripButton.toolTip = text("Export as shareable .zip (⇧⌘E)", "导出为可分享的主题包 .zip (⇧⌘E)")
    exportStripButton.hoverMessage = exportStripButton.toolTip
    exportStripButton.setAccessibilityLabel(text("Export as ZIP", "导出为主题包"))

    revealStripButton.caption = text("Show in Finder", "在访达中显示")
    revealStripButton.compactCaption = text("Finder", "访达")
    revealStripButton.toolTip = text("Show theme folder in Finder (⇧⌘R)", "在访达中显示主题文件夹 (⇧⌘R)")
    revealStripButton.hoverMessage = revealStripButton.toolTip
    revealStripButton.setAccessibilityLabel(text("Show in Finder", "在访达中显示"))

    deleteStripButton.caption = text("Move to Trash", "移到废纸篓")
    deleteStripButton.compactCaption = text("Delete", "删除")
    deleteStripButton.setAccessibilityLabel(text("Move to Trash", "移到废纸篓"))

    let recoverTitle = text("Save Current Theme to Library", "将当前主题保存到主题库")
    emptyRecoverButton.title = recoverTitle
    emptyRecoverButton.toolTip = text("Save the active theme from theme/ into your saved library without reapplying Codex",
                                      "将当前 theme/ 中的主题保存到主题库，不会重新应用或覆盖 Codex")
    noticeRecoverButton.title = recoverTitle
    noticeRecoverButton.toolTip = emptyRecoverButton.toolTip
    emptyOpenFolder.title = text("Open Themes Folder", "打开主题文件夹")
    if hasLegacyOnlyActiveTheme {
      let legacyName = snapshot.themeName.isEmpty ? snapshot.themeID : snapshot.themeName
      emptyIcon.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)
      emptyIcon.contentTintColor = .systemOrange
      emptyTitle.stringValue = text("Configured Theme Not in Library", "当前主题尚未收录")
      emptyLabel.stringValue = text(
        "The current configuration refers to “\(legacyName)” (\(snapshot.themeID)), but it is not listed in the saved library.\nCheck its local files before restoring or importing a copy.",
        "当前配置记录了「\(legacyName)」（\(snapshot.themeID)），但已保存主题库中没有对应条目。\n请先检查本地主题文件，再恢复或导入副本。"
      )
    } else {
      emptyIcon.image = NSImage(systemSymbolName: "photo.stack", accessibilityDescription: nil)
      emptyIcon.contentTintColor = .tertiaryLabelColor
      emptyTitle.stringValue = text("No themes yet", "还没有保存的主题")
      emptyLabel.stringValue = text("Import a theme ZIP, drag an image here, or start from New from Image.\nNothing changes in Codex until you apply a theme.",
                                    "导入主题 ZIP、拖入图片或点击从图片新建。\n点击应用之前，Codex 不会发生任何改变。")
    }
    appearanceButton.toolTip = text("Customize wallpaper tint, colors, glass blur & per-area transparency (⌘E)",
                                    "自定义壁纸叠色、文字配色、毛玻璃与各区域透明度 (⌘E)")
    appearanceButton.hoverMessage = appearanceButton.toolTip
    importButton.toolTip = text("Import a theme ZIP without applying it (⌘O)", "导入主题包并保存到库，不自动应用 (⌘O)")
    importButton.hoverMessage = importButton.toolTip
    importImageButton.toolTip = text("Create a saved theme from any image without applying it (⇧⌘N)",
                                     "从任意图片新建并保存主题，不自动应用 (⇧⌘N)")
    importImageButton.hoverMessage = importImageButton.toolTip
    codexButton.toolTip = text("Bring Codex window to front", "打开或切换到 Codex 窗口")
    codexButton.hoverMessage = codexButton.toolTip
    pauseButton.toolTip = isActive
      ? text("Temporarily pause skin in Codex", "暂时暂停 Codex 皮肤效果")
      : text("Resume skin in Codex", "恢复当前配置的 Codex 皮肤")
    pauseButton.hoverMessage = pauseButton.toolTip

    for button in [importButton, importImageButton, emptyRecoverButton, emptyImport, emptyImage,
                   emptyOpenFolder, noticeRecoverButton, applyButton, appearanceButton,
                   pauseButton, codexButton, navLibrary, navGallery, navStudio, navSettings,
                   editorEditInCodexButton, editorApplyButton] {
      button.setAccessibilityLabel(button.title)
    }
    refreshSectionVisibility()
  }

  private func buildCardContextMenu(for themeID: String) -> NSMenu? {
    guard let theme = themes.first(where: { $0.id == themeID }) else { return nil }
    if selectedID != themeID {
      selectedID = themeID
      syncCollectionSelection(scrollToSelected: false)
      refreshSectionVisibility()
      refreshDetail()
      refreshButtons()
      rootView.needsLayout = true
    }

    let menu = NSMenu()
    menu.autoenablesItems = false

    let isApplied = theme.id == verifiedAppliedID
    let applyItem = NSMenuItem(title: isApplied ? text("Reapply Theme", "重新应用主题") : text("Apply Theme", "应用主题"),
                               action: #selector(applyContextTheme(_:)), keyEquivalent: "")
    applyItem.target = self
    applyItem.representedObject = theme.id
    applyItem.isEnabled = !busy
    menu.addItem(applyItem)

    let appearanceItem = NSMenuItem(title: text("Appearance & Profiles", "外观与方案"),
                                    action: #selector(openAppearanceContextTheme(_:)), keyEquivalent: "")
    appearanceItem.target = self
    appearanceItem.representedObject = theme.id
    appearanceItem.isEnabled = !busy
    menu.addItem(appearanceItem)

    if isApplied {
      let codexEditItem = NSMenuItem(title: text("Edit in Codex…", "在 Codex 中点选调试…"),
                                     action: #selector(triggerEditInCodexAction), keyEquivalent: "")
      codexEditItem.target = self
      codexEditItem.isEnabled = !busy
      menu.addItem(codexEditItem)
    }

    let quickLookItem = NSMenuItem(title: text("Quick Look Wallpaper", "放大预览壁纸"),
                                   action: #selector(quickLookContextTheme(_:)), keyEquivalent: "")
    quickLookItem.target = self
    quickLookItem.representedObject = theme.id
    menu.addItem(quickLookItem)

    menu.addItem(.separator())

    let renameItem = NSMenuItem(title: text("Rename…", "重命名…"),
                                action: #selector(renameContextTheme(_:)), keyEquivalent: "")
    renameItem.target = self
    renameItem.representedObject = theme.id
    renameItem.isEnabled = !busy
    menu.addItem(renameItem)

    let exportItem = NSMenuItem(title: text("Export as ZIP…", "导出为主题包 (.zip)…"),
                                action: #selector(exportContextTheme(_:)), keyEquivalent: "")
    exportItem.target = self
    exportItem.representedObject = theme.id
    exportItem.isEnabled = !busy
    menu.addItem(exportItem)

    let others = themes.filter { $0.id != theme.id }
    if !others.isEmpty {
      let copyRoot = NSMenuItem(title: text("Copy Appearance to", "复制外观参数到"), action: nil, keyEquivalent: "")
      let submenu = NSMenu()
      submenu.autoenablesItems = false
      for target in others {
        let item = NSMenuItem(title: target.name, action: #selector(copyAppearanceContextTheme(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = [theme.id, target.id]
        item.isEnabled = !busy
        submenu.addItem(item)
      }
      copyRoot.submenu = submenu
      menu.addItem(copyRoot)
    }

    let revealItem = NSMenuItem(title: text("Show in Finder", "在访达中显示"),
                                action: #selector(revealContextTheme(_:)), keyEquivalent: "")
    revealItem.target = self
    revealItem.representedObject = theme.id
    menu.addItem(revealItem)

    if let sourceURL = theme.sourceURL {
      let sourceItem = NSMenuItem(title: text("View on DreamSkin.cc ↗", "在 DreamSkin.cc 查看 ↗"),
                                  action: #selector(openSourceContextURL(_:)), keyEquivalent: "")
      sourceItem.target = self
      sourceItem.representedObject = sourceURL
      menu.addItem(sourceItem)
    }

    menu.addItem(.separator())

    let deletable = canDelete(themeID: theme.id)
    let delTitle = deletable
      ? text("Move to Trash…", "移到废纸篓…")
      : text("Move to Trash… (Switch theme first)", "移到废纸篓…（请先切换主题）")
    let delItem = NSMenuItem(title: delTitle, action: #selector(deleteContextTheme(_:)), keyEquivalent: "")
    delItem.target = self
    delItem.representedObject = theme.id
    delItem.isEnabled = deletable
    menu.addItem(delItem)

    return menu
  }

  private func updateStatus() {
    let dotColor: NSColor
    let ink: NSColor
    var activeName: String?
    if busy {
      status.stringValue = text("Working…", "正在处理…")
      dotColor = .secondaryLabelColor
      ink = .secondaryLabelColor
    } else if snapshot.operation == "failed" {
      status.stringValue = text("Operation failed", "操作失败")
      dotColor = .systemRed
      ink = NativeStyle.redInk
    } else if !snapshot.codexRunning {
      status.stringValue = text("Codex not running", "Codex 未启动")
      dotColor = .tertiaryLabelColor
      ink = .secondaryLabelColor
    } else if snapshot.session == "paused" || snapshot.session == "off" {
      status.stringValue = text("Theme paused", "主题已暂停")
      activeName = themes.first { $0.id == snapshot.themeID }?.name
        ?? (snapshot.themeName.isEmpty ? nil : snapshot.themeName)
      dotColor = .systemOrange
      ink = NativeStyle.orangeInk
    } else if let id = verifiedAppliedID {
      status.stringValue = text("Applied in Codex", "Codex 已应用")
      activeName = themes.first { $0.id == id }?.name ?? snapshot.appliedThemeName
      dotColor = .systemGreen
      ink = .labelColor
    } else if snapshot.session == "stale" || (snapshot.session == "unknown" && !snapshot.themeID.isEmpty) {
      status.stringValue = text("Theme needs repair", "主题需要修复")
      activeName = themes.first { $0.id == snapshot.themeID }?.name
        ?? (snapshot.themeName.isEmpty ? nil : snapshot.themeName)
      dotColor = .systemOrange
      ink = NativeStyle.orangeInk
    } else {
      status.stringValue = text("Codex disconnected", "尚未连接 Codex")
      dotColor = .tertiaryLabelColor
      ink = .secondaryLabelColor
    }
    status.textColor = ink
    status.toolTip = activeName.map { "\(status.stringValue) · \($0)" } ?? status.stringValue
    if let activeName, !activeName.isEmpty {
      statusThemeLabel.stringValue = activeName
      statusThemeLabel.toolTip = activeName
      statusThemeLabel.isHidden = false
    } else {
      statusThemeLabel.stringValue = ""
      statusThemeLabel.isHidden = true
    }
    sessionDot.color = dotColor
    sessionDot.isHidden = busy
    progress.isHidden = !busy
    if busy { progress.startAnimation(nil) } else { progress.stopAnimation(nil) }
  }

  private func activeAppearanceProfileSummary(for themeID: String) -> String? {
    guard let host = appearanceHost else { return nil }
    let data = host.loadAppearance(for: themeID)
    if let profile = data.selectedProfile, !profile.isEmpty {
      return text("Profile: \(profile)", "方案：\(profile)")
    }
    if let preset = data.current.presetKey, !preset.isEmpty {
      let names: [String: (String, String)] = [
        "author": ("Author's preset", "作者自用"),
        "hacker-green": ("Hacker Green", "黑客绿"),
        "heavy-frost": ("Heavy frost", "重磨砂"),
        "night-glaze": ("Night glaze", "暗夜釉色"),
        "readability-first": ("Readability first", "可读优先"),
        "true-color": ("True color", "原色直出"),
        "purple-mood": ("Purple Mood", "紫色心情")
      ]
      let label = names[preset].map { chinese ? $0.1 : $0.0 } ?? preset
      return text("Preset: \(label)", "预设：\(label)")
    }
    if data.current != ThemeAppearanceValues() {
      return text("Custom appearance", "已自定义外观")
    }
    return nil
  }

  private func refreshDetail() {
    let hasTheme = selected != nil
    for view in [nameLabel, stateLabel, metadataLabel, dockInnerDivider, actionToolStrip,
                 appearanceButton, applyButton] {
      view.isHidden = !hasTheme
    }
    guard let theme = selected else {
      nameLabel.stringValue = ""
      stateLabel.stringValue = ""
      stateDot.isHidden = true
      rawMetadata = ""
      shortMetadata = ""
      metadataLabel.stringValue = ""
      sourceLinkButton.isHidden = true
      preview.image = nil
      previewArtworkImage = nil
      previewThemeID = nil
      previewMessage.isHidden = true
      return
    }
    nameLabel.stringValue = theme.name
    nameLabel.toolTip = theme.name
    if theme.id == verifiedAppliedID {
      stateLabel.stringValue = text("Applied in Codex", "Codex 已应用")
      stateLabel.textColor = NativeStyle.greenInk
      stateDot.color = .systemGreen
      stateDot.isHidden = false
    } else if theme.id == snapshot.themeID {
      stateLabel.stringValue = text("Configured · Not confirmed in Codex", "已配置 · 尚未确认生效")
      stateLabel.textColor = NativeStyle.indigoInk
      stateDot.color = .systemIndigo
      stateDot.isHidden = false
    } else {
      stateLabel.stringValue = text("Not applied", "尚未应用")
      stateLabel.textColor = .secondaryLabelColor
      stateDot.isHidden = true
    }
    stateLabel.toolTip = stateLabel.stringValue
    metadataLabel.toolTip = text("Library directory: ", "主题目录：") + theme.id

    if theme.sourceURL != nil {
      sourceLinkButton.title = theme.author.map { "by \($0) ↗" } ?? "DreamSkin.cc ↗"
      sourceLinkButton.isHidden = false
    } else {
      sourceLinkButton.isHidden = true
    }

    let profileSummary = activeAppearanceProfileSummary(for: theme.id)
    func applyMeta(width w: Int, height h: Int, filename: String, profile: String?) {
      var shortParts: [String] = []
      if let profile { shortParts.append(profile) }
      shortParts.append("\(w)×\(h)")
      shortMetadata = shortParts.joined(separator: " · ")
      rawMetadata = "\(shortMetadata) · \(filename)"
      metadataLabel.stringValue = rawMetadata
      metadataLabel.toolTip = "\(filename)  ·  " + text("Library directory: ", "主题目录：") + theme.id
    }

    if previewThemeID == theme.id {
      if let meta = artworkMetaCache[theme.id] {
        applyMeta(width: meta.width, height: meta.height, filename: meta.filename, profile: profileSummary)
      }
      return
    }

    previewThemeID = theme.id
    preview.setAccessibilityLabel(text("Wallpaper preview: ", "壁纸预览：") + theme.name)
    if let cached = artworkImageCache.object(forKey: theme.id as NSString),
       let meta = artworkMetaCache[theme.id] {
      previewArtworkImage = cached
      preview.image = cached
      preview.needsDisplay = true
      previewMessage.isHidden = true
      quickLookStripButton.isEnabled = true
      applyMeta(width: meta.width, height: meta.height, filename: meta.filename, profile: profileSummary)
      return
    }

    rawMetadata = ""
    shortMetadata = ""
    metadataLabel.stringValue = ""
    preview.image = nil
    previewArtworkImage = nil
    previewMessage.stringValue = text("Loading preview…", "正在载入预览…")
    previewMessage.isHidden = true
    quickLookStripButton.isEnabled = true
    loadArtwork(theme.id) { [weak self] artwork in
      guard let self, self.selectedID == theme.id else { return }
      self.previewArtworkImage = artwork?.image
      self.preview.image = artwork?.image
      self.preview.needsDisplay = true
      self.previewMessage.isHidden = artwork != nil
      self.quickLookStripButton.isEnabled = artwork != nil
      self.previewMessage.stringValue = self.text("Wallpaper unavailable. Reimport to restore the image.",
                                                  "壁纸不可用，请重新导入以恢复图片。")
      if let artwork {
        let summary = self.activeAppearanceProfileSummary(for: theme.id)
        var shortParts: [String] = []
        if let summary { shortParts.append(summary) }
        shortParts.append("\(artwork.width)×\(artwork.height)")
        self.shortMetadata = shortParts.joined(separator: " · ")
        self.rawMetadata = "\(self.shortMetadata) · \(artwork.filename)"
        self.metadataLabel.stringValue = self.rawMetadata
        self.metadataLabel.toolTip = "\(artwork.filename)  ·  " + self.text("Library directory: ", "主题目录：") + theme.id
      } else {
        self.rawMetadata = ""
        self.shortMetadata = ""
        self.metadataLabel.stringValue = ""
      }
      self.rootView.needsLayout = true
    }
  }

  private func refreshButtons() {
    for button in [importButton, importImageButton, emptyRecoverButton, noticeRecoverButton, emptyImport, emptyImage] {
      button.isEnabled = !busy
    }
    let hasSelected = selected != nil
    let applied = selectedID != nil && selectedID == verifiedAppliedID
    let needsRepair = selectedID == snapshot.themeID && (snapshot.session == "stale" || snapshot.session == "unknown")
    applyButton.isEnabled = !busy && hasSelected
    applyButton.title = needsRepair ? text("Repair & Apply", "修复并应用")
      : applied ? text("Reapply", "重新应用") : text("Apply Theme", "应用主题")
    applyButton.kind = applied ? .secondary : .primary
    appearanceButton.isEnabled = !busy && hasSelected
    appearanceButton.kind = applied ? .primary : .secondary

    quickLookStripButton.isEnabled = hasSelected && previewMessage.isHidden
    renameStripButton.isEnabled = !busy && hasSelected
    exportStripButton.isEnabled = !busy && hasSelected
    revealStripButton.isEnabled = hasSelected
    let deletable = selected.map { canDelete(themeID: $0.id) } ?? false
    deleteStripButton.isEnabled = deletable
    deleteStripButton.toolTip = deletable
      ? text("Move to Trash… (⌘⌫)", "移到废纸篓… (⌘⌫)")
      : text("Active/configured theme cannot be deleted · Switch theme first", "当前已应用或已配置主题不能删除 · 请先切换其他主题")
    deleteStripButton.hoverMessage = deleteStripButton.toolTip
    quickLookStripButton.hoverMessage = quickLookStripButton.isEnabled
      ? text("Quick Look wallpaper (Space)", "放大预览壁纸 (空格)")
      : text("Wallpaper unavailable · Reimport to restore", "壁纸不可用 · 请重新导入以恢复")
    applyButton.toolTip = applied
      ? text("Reapply this theme to Codex (⌘↩)", "重新应用此主题到 Codex (⌘↩)")
      : text("Apply this theme to Codex (⌘↩)", "将此主题应用到 Codex (⌘↩)")
    applyButton.hoverMessage = applyButton.toolTip

    pauseButton.isEnabled = !busy && (snapshot.session == "active" || !snapshot.themeID.isEmpty)
    codexButton.isEnabled = !busy
    for button in [applyButton, appearanceButton, pauseButton] { button.setAccessibilityLabel(button.title) }
    rootView.needsLayout = true
  }

  func controlTextDidChange(_ obj: Notification) {
    guard let field = obj.object as? NSSearchField, field === searchField else { return }
    searchQuery = field.stringValue
    applyFilter()
    updatingSelection = true
    collection.reloadData()
    syncCollectionSelection(scrollToSelected: false)
    updatingSelection = false
    refreshSectionVisibility()
    rootView.needsLayout = true
  }

  func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
    filteredThemes.count
  }

  func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
    let item = collectionView.makeItem(withIdentifier: NSUserInterfaceItemIdentifier("theme"), for: indexPath)
    guard let card = item.view as? ThemeCardView else { return item }
    let theme = filteredThemes[indexPath.item]
    card.themeID = theme.id
    card.name.stringValue = theme.name
    card.name.toolTip = theme.name
    if let author = theme.author, !author.isEmpty {
      card.authorLabel.stringValue = text("by \(author)", "作者：\(author)")
      card.authorLabel.isHidden = false
    } else {
      card.authorLabel.stringValue = ""
      card.authorLabel.isHidden = true
    }
    let cachedImg = artworkImageCache.object(forKey: theme.id as NSString)
    card.artwork.image = cachedImg
    card.missingLabel.isHidden = true
    card.selected = theme.id == selectedID
    let cardApplied = theme.id == verifiedAppliedID
    card.hoverActionsEnabled = !busy
    card.hoverPreviewButton.title = text("Preview", "预览")
    card.hoverPrimaryButton.title = cardApplied ? text("Appearance", "外观") : text("Apply", "应用")
    card.hoverPrimaryButton.symbolName = cardApplied ? "slider.horizontal.3" : "checkmark"
    card.contextMenuProvider = { [weak self] id in self?.buildCardContextMenu(for: id) }
    card.onDoubleClick = { [weak self] id in
      guard let self, let target = self.themes.first(where: { $0.id == id }) else { return }
      self.showQuickLook(for: target)
    }
    card.onQuickLook = { [weak self] id in
      guard let self, let target = self.themes.first(where: { $0.id == id }) else { return }
      self.showQuickLook(for: target)
    }
    card.onQuickPrimary = { [weak self] id in
      guard let self, !self.busy else { return }
      if id == self.verifiedAppliedID {
        self.openAppearance(for: id)
      } else {
        self.onAction(.apply(id))
      }
    }
    card.setAccessibilityIdentifier("theme-library.theme.\(theme.id)")
    card.setAccessibilityLabel(theme.name)
    if theme.id == verifiedAppliedID {
      card.badge.label.stringValue = text("Applied", "已应用")
      card.badge.dotColor = .systemGreen
      card.badge.isHidden = false
    } else if theme.id == snapshot.themeID {
      card.badge.label.stringValue = text("Configured", "已配置")
      card.badge.dotColor = .systemIndigo
      card.badge.isHidden = false
    } else {
      card.badge.label.stringValue = ""
      card.badge.isHidden = true
    }
    card.needsLayout = true
    if cachedImg == nil {
      let expectedGeneration = generation
      loadArtwork(theme.id) { [weak self, weak card] artwork in
        guard let self, let card, card.themeID == theme.id, self.generation == expectedGeneration else { return }
        card.artwork.image = artwork?.image
        card.artwork.needsDisplay = true
        card.missingLabel.stringValue = self.text("Wallpaper unavailable", "壁纸不可用")
        card.missingLabel.isHidden = artwork != nil
      }
    }
    return item
  }

  func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
    guard !updatingSelection, let index = indexPaths.first?.item, filteredThemes.indices.contains(index) else { return }
    selectedID = filteredThemes[index].id
    refreshSectionVisibility()
    refreshDetail()
    refreshButtons()
    rootView.needsLayout = true
  }

  func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) {
    guard !updatingSelection, collectionView.selectionIndexPaths.isEmpty else { return }
    selectedID = nil
    refreshSectionVisibility()
    refreshDetail()
    refreshButtons()
    rootView.needsLayout = true
  }

  func windowDidResize(_ notification: Notification) { dismissHoverTip(); rootView.needsLayout = true }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if case .themeAppearance = activeView, appearanceView.hasUnsavedChanges {
      guardLeaveAppearance { [weak self] in
        self?.endAppearanceSessionIfNeeded()
        self?.window?.performClose(nil)
      }
      return false
    }
    endAppearanceSessionIfNeeded()
    return true
  }

  func windowWillClose(_ notification: Notification) {
    endAppearanceSessionIfNeeded()
    activeView = .themes
    refreshSectionVisibility()
  }

  private func guardLeaveAppearance(then proceed: @escaping () -> Void) {
    guardUnsavedAppearanceDraft(then: proceed)
  }

  private func guardUnsavedAppearanceDraft(
    title: String? = nil,
    informative: String? = nil,
    saveButtonTitle: String? = nil,
    discardButtonTitle: String? = nil,
    then proceed: @escaping () -> Void,
    onCancel: (() -> Void)? = nil
  ) {
    guard case .themeAppearance = activeView, appearanceView.hasUnsavedChanges else {
      proceed()
      return
    }
    let name = appearanceView.activeThemeDisplayName
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = title ?? text("Save appearance changes for “\(name)”?", "保存「\(name)」的外观修改？")
    alert.informativeText = informative ?? text(
      "If you continue without saving, unsaved sliders will be discarded and live preview reverted.",
      "如果不保存继续，当前未保存的参数将被丢弃，实时预览也会恢复原状。"
    )
    alert.addButton(withTitle: saveButtonTitle ?? text("Save", "保存"))
    alert.addButton(withTitle: discardButtonTitle ?? text("Discard Changes", "放弃修改"))
    alert.addButton(withTitle: text("Cancel", "取消"))
    alert.buttons[1].hasDestructiveAction = true
    let handle: (NSApplication.ModalResponse) -> Void = { [weak self] response in
      guard let self else { onCancel?(); return }
      if response == .alertFirstButtonReturn {
        if self.appearanceView.commitSaveIfValid() {
          proceed()
        } else {
          onCancel?()
        }
      } else if response == .alertSecondButtonReturn {
        let rolledBack = self.appearanceView.revertLivePreviewAndDiscard()
        if !rolledBack {
          self.noticeBanner.isError = true
          self.noticeLabel.stringValue = self.text(
            "Local draft discarded, but live Codex preview could not be reverted.",
            "已放弃本地草稿，但未能同步恢复 Codex 实时预览。"
          )
          self.noticeLabel.textColor = NativeStyle.orangeInk
          self.noticeLabel.isHidden = false
          self.noticeBanner.isHidden = false
        }
        proceed()
      } else {
        onCancel?()
      }
    }
    if let presenter = confirmSheetPresenter {
      presenter(alert, handle)
    } else if let window {
      alert.beginSheetModal(for: window, completionHandler: handle)
    } else {
      handle(alert.runModal())
    }
  }

  private func exportThemeWithDraftGuard(id: String) {
    guard !busy else { return }
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: text("Save appearance changes before exporting “\(name)”?", "导出「\(name)」前是否保存外观修改？"),
      informative: text("Exported ZIP packages only include saved appearance settings. Save to include your edits, or discard to export the last saved version.",
                        "导出的主题包仅包含已保存的外观参数。选择「保存并导出」可带上最新调整，或选择「放弃并导出」以导出上次保存的版本。"),
      saveButtonTitle: text("Save & Export", "保存并导出"),
      discardButtonTitle: text("Discard & Export", "放弃并导出"),
      then: { [weak self] in self?.onAction(.exportZIP(id)) }
    )
  }

  private func promptRename(for theme: SavedThemeOption, message: String? = nil, initial: String? = nil) {
    let alert = NSAlert()
    alert.messageText = text("Rename Theme", "重命名主题")
    alert.informativeText = message ?? text("Update the display name for “\(theme.name)”.", "修改「\(theme.name)」的显示名称。")
    alert.addButton(withTitle: text("Rename", "重命名"))
    alert.addButton(withTitle: text("Cancel", "取消"))
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    field.stringValue = initial ?? theme.name
    alert.accessoryView = field
    alert.window.initialFirstResponder = field
    let handle: (NSApplication.ModalResponse) -> Void = { [weak self] response in
      guard let self, response == .alertFirstButtonReturn else { return }
      alert.window.makeFirstResponder(nil)
      guard let newName = SavedThemeOption.validatedDisplayText(field.stringValue, maximum: 80) else {
        self.promptRename(for: theme,
                          message: self.text("Enter 1–80 valid characters.", "请输入 1–80 个有效字符。"),
                          initial: field.stringValue)
        return
      }
      if newName != theme.name { self.onAction(.rename(theme.id, newName)) }
    }
    if let window {
      alert.beginSheetModal(for: window, completionHandler: handle)
    } else {
      handle(alert.runModal())
    }
  }

  private struct LoadedArtwork {
    let image: NSImage
    let width: Int
    let height: Int
    let filename: String
  }

  private func loadArtwork(_ id: String, completion: @escaping @MainActor (LoadedArtwork?) -> Void) {
    if let cached = artworkImageCache.object(forKey: id as NSString),
       let meta = artworkMetaCache[id] {
      completion(LoadedArtwork(image: cached, width: meta.width, height: meta.height, filename: meta.filename))
      return
    }
    let loader = artworkLoader
    artworkQueue.async { [weak self] in
      let artwork = loader.artwork(for: id)
      DispatchQueue.main.async {
        guard let self else { return }
        if let artwork {
          let image = NSImage(cgImage: artwork.image, size: .zero)
          self.artworkImageCache.setObject(image, forKey: id as NSString)
          self.artworkMetaCache[id] = (artwork.pixelWidth, artwork.pixelHeight, artwork.filename)
          completion(LoadedArtwork(image: image, width: artwork.pixelWidth,
                                   height: artwork.pixelHeight, filename: artwork.filename))
        } else {
          completion(nil)
        }
      }
    }
  }

  private func handleHoverTip(anchor: NSView, text: String?) {
    tipTimer?.invalidate()
    tipTimer = nil
    guard let text, !text.isEmpty, quickLookOverlay.isHidden else {
      floatingTip.dismiss()
      return
    }
    tipTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { [weak self, weak anchor] _ in
      Task { @MainActor [weak self, weak anchor] in
        guard let self, let anchor, self.quickLookOverlay.isHidden else { return }
        self.floatingTip.present(text: text, anchor: anchor, in: self.rootView)
      }
    }
  }

  private func dismissHoverTip() {
    tipTimer?.invalidate()
    tipTimer = nil
    floatingTip.dismiss()
  }

  private func bind(_ button: NSButton, action: Action) {
    button.target = self
    button.action = #selector(performAction(_:))
    commands[button] = action
  }

  private func switchToThemesUnchecked() {
    dismissHoverTip()
    suspendedAppearanceThemeID = nil
    endAppearanceSessionIfNeeded()
    activeView = .themes
    dismissQuickLook()
    refreshSectionVisibility()
    refreshDetail()
    refreshButtons()
    rootView.needsLayout = true
    window?.makeFirstResponder(collection)
  }

  @objc private func showThemesSection() {
    guardLeaveAppearance { [weak self] in
      self?.switchToThemesUnchecked()
    }
  }

  @objc private func showGuideFromSidebar() {
    showGuideSection()
  }

  @objc private func openContextAppearanceFromSidebar() {
    guard !busy else { return }
    if let resumedID = suspendedAppearanceThemeID {
      suspendedAppearanceThemeID = nil
      activeView = .themeAppearance(resumedID)
      refreshSectionVisibility()
      rootView.needsLayout = true
      return
    }
    guard let target = contextAppearanceTheme else { return }
    openAppearance(for: target.id)
  }

  private func refreshSidebarUtilityStrip() {
    let ver = settingsState.version.isEmpty ? "" : "v\(settingsState.version)"
    sidebarVersionLabel.stringValue = ver
    let hasReady = !settingsState.readyUpdateVersion.isEmpty
    let hasUpdate = !settingsState.availableUpdate.isEmpty
    if hasReady {
      sidebarUpdateButton.title = text("Restart", "重启更新")
      sidebarUpdateButton.contentTintColor = .systemGreen
    } else if settingsState.updateVerifying {
      sidebarUpdateButton.title = text("Verifying…", "校验中…")
      sidebarUpdateButton.contentTintColor = .controlAccentColor
    } else if let progress = settingsState.updateDownloadProgress {
      let pct = Int((progress * 100).rounded())
      sidebarUpdateButton.title = text("Downloading \(pct)%", "下载 \(pct)%")
      sidebarUpdateButton.contentTintColor = .controlAccentColor
    } else if settingsState.checkingUpdates {
      sidebarUpdateButton.title = text("Checking…", "检查中…")
      sidebarUpdateButton.contentTintColor = .tertiaryLabelColor
    } else if hasUpdate {
      sidebarUpdateButton.title = text("Update \(settingsState.availableUpdate)", "更新 \(settingsState.availableUpdate)")
      sidebarUpdateButton.contentTintColor = .controlAccentColor
    } else {
      sidebarUpdateButton.title = text("Updates", "检查更新")
      sidebarUpdateButton.contentTintColor = .secondaryLabelColor
    }
    sidebarUpdateButton.isEnabled = !settingsState.busy
      && !settingsState.checkingUpdates
      && settingsState.updateDownloadProgress == nil
      && !settingsState.updateVerifying
    sidebarUpdateButton.toolTip = hasReady
      ? text("\(settingsState.readyUpdateVersion) downloaded & verified — click to restart and install",
             "\(settingsState.readyUpdateVersion) 已后台下载并校验通过，点击重启即可更新")
      : (hasUpdate
        ? text("Update available: \(settingsState.availableUpdate)", "发现新版本：\(settingsState.availableUpdate)")
        : text("Check for Dream Skin updates", "检查 Dream Skin 最新版本"))

    let symbol: String
    switch settingsState.clientAppearance {
    case "light": symbol = "sun.max.fill"
    case "dark": symbol = "moon.fill"
    default: symbol = "circle.lefthalf.filled"
    }
    let cfg = NSImage.SymbolConfiguration(pointSize: 12.5, weight: .medium)
    sidebarAppearanceButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(cfg)
    sidebarAppearanceButton.contentTintColor = settingsState.autoSwitchAppearance ? .controlAccentColor : .secondaryLabelColor
    sidebarAppearanceButton.toolTip = text(
      "Light / Dark appearance & automatic theme switching",
      "切换客户端浅色 / 深色与主题深浅自动切换"
    )
    sidebarAppearanceButton.setAccessibilityLabel(text("Light and Dark Appearance", "浅色与深色切换"))
    rootView.needsLayout = true
  }

  @objc private func sidebarCheckUpdatesClicked() {
    if !settingsState.readyUpdateVersion.isEmpty {
      onSettingsAction?(.installReadyUpdate)
    } else {
      onSettingsAction?(.checkUpdates)
    }
  }

  @objc private func sidebarAppearanceIconClicked() {
    let menu = NSMenu()
    menu.autoenablesItems = false

    let appHeader = NSMenuItem(title: text("App Appearance", "客户端外观"), action: nil, keyEquivalent: "")
    appHeader.isEnabled = false
    menu.addItem(appHeader)

    for (title, val) in [
      (text("Follow System", "跟随系统"), "system"),
      (text("Light", "浅色模式"), "light"),
      (text("Dark", "深色模式"), "dark")
    ] {
      let item = NSMenuItem(title: title, action: #selector(pickClientAppearanceFromMenu(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = val
      item.state = settingsState.clientAppearance == val ? .on : .off
      menu.addItem(item)
    }

    menu.addItem(.separator())

    let autoItem = NSMenuItem(
      title: text("Auto-Switch Theme with macOS Light / Dark", "跟随系统深浅自动切换主题"),
      action: #selector(toggleAutoSwitchFromMenu),
      keyEquivalent: ""
    )
    autoItem.target = self
    autoItem.state = settingsState.autoSwitchAppearance ? .on : .off
    menu.addItem(autoItem)

    func themeSubmenu(selectedID: String, action: Selector) -> NSMenu {
      let sub = NSMenu()
      let keep = NSMenuItem(title: text("Keep current", "保持当前"), action: action, keyEquivalent: "")
      keep.target = self
      keep.representedObject = ""
      keep.state = selectedID.isEmpty ? .on : .off
      sub.addItem(keep)
      if !settingsState.themes.isEmpty { sub.addItem(.separator()) }
      for choice in settingsState.themes {
        let it = NSMenuItem(title: choice.name, action: action, keyEquivalent: "")
        it.target = self
        it.representedObject = choice.id
        it.state = selectedID == choice.id ? .on : .off
        sub.addItem(it)
      }
      return sub
    }

    let lightItem = NSMenuItem(title: text("Light Mode Theme", "浅色主题"), action: nil, keyEquivalent: "")
    lightItem.submenu = themeSubmenu(selectedID: settingsState.lightThemeID, action: #selector(pickLightThemeFromMenu(_:)))
    lightItem.isEnabled = !settingsState.themes.isEmpty
    menu.addItem(lightItem)

    let darkItem = NSMenuItem(title: text("Dark Mode Theme", "深色主题"), action: nil, keyEquivalent: "")
    darkItem.submenu = themeSubmenu(selectedID: settingsState.darkThemeID, action: #selector(pickDarkThemeFromMenu(_:)))
    darkItem.isEnabled = !settingsState.themes.isEmpty
    menu.addItem(darkItem)

    let anchor = NSPoint(x: 0, y: sidebarAppearanceButton.bounds.height + 4)
    menu.popUp(positioning: nil, at: anchor, in: sidebarAppearanceButton)
  }

  @objc private func pickClientAppearanceFromMenu(_ sender: NSMenuItem) {
    if let val = sender.representedObject as? String { onSettingsAction?(.clientAppearance(val)) }
  }

  @objc private func toggleAutoSwitchFromMenu() {
    onSettingsAction?(.toggleAutoSwitchAppearance)
  }

  @objc private func pickLightThemeFromMenu(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { onSettingsAction?(.setLightTheme(id)) }
  }

  @objc private func pickDarkThemeFromMenu(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { onSettingsAction?(.setDarkTheme(id)) }
  }

  @objc private func applyEditingThemeAction() {
    guard !busy, case .themeAppearance(let id) = activeView else { return }
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: text("Save appearance changes before applying “\(name)”?", "应用「\(name)」前是否保存外观修改？"),
      informative: text("Save your edits before applying, or discard them to apply the last saved appearance.",
                        "应用主题前请先决定是否保存当前未保存的外观修改。"),
      saveButtonTitle: text("Save & Apply", "保存并应用"),
      discardButtonTitle: text("Discard & Apply", "放弃并应用"),
      then: { [weak self] in self?.onAction(.apply(id)) }
    )
  }

  @objc private func clearSearch() {
    searchQuery = ""
    searchField.stringValue = ""
    applyFilter()
    updatingSelection = true
    collection.reloadData()
    syncCollectionSelection(scrollToSelected: false)
    updatingSelection = false
    refreshSectionVisibility()
    rootView.needsLayout = true
  }

  @objc private func openAppearanceForSelectedAction() {
    refreshButtons()
    guard appearanceButton.isEnabled, let selected else { return }
    openAppearance(for: selected.id)
  }

  @objc private func openQuickLookAction() { openQuickLookForSelected() }

  @objc private func openSelectedThemeSource() {
    guard let url = selected?.sourceURL else { return }
    onAction(.openThemeSource(url))
  }

  @objc private func triggerEditInCodexAction() {
    guard !busy else { return }
    // When already editing the active applied theme inline, start lightweight Codex picking
    // directly without leaving the session or prompting to discard unsaved drafts.
    if case .themeAppearance(let editID) = activeView,
       editID == verifiedAppliedID,
       appearanceView.canStartInlinePartPicking {
      appearanceView.triggerPartPicking()
      return
    }
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: text("Save appearance changes before editing in Codex?", "进入 Codex 点选调试前是否保存外观修改？"),
      informative: text("Save or discard your unsaved edits for “\(name)” before starting an in-Codex picking session.",
                        "开始 Codex 窗口内点选调试前，请先保存或放弃「\(name)」未保存的修改。"),
      saveButtonTitle: text("Save & Continue", "保存并继续"),
      discardButtonTitle: text("Discard & Continue", "放弃并继续"),
      then: { [weak self] in self?.onAction(.editInCodex) }
    )
  }

  @objc private func renameSelectedAction() {
    guard !busy, let selected else { return }
    promptRename(for: selected)
  }

  @objc private func exportSelectedAction() {
    guard !busy else { return }
    let targetID: String?
    if case .themeAppearance(let editID) = activeView {
      targetID = editID
    } else {
      targetID = selected?.id
    }
    guard let id = targetID else { return }
    exportThemeWithDraftGuard(id: id)
  }

  @objc private func revealSelectedAction() {
    guard let selected else { return }
    onAction(.revealInFinder(selected.id))
  }

  @objc private func applyContextTheme(_ sender: NSMenuItem) {
    guard !busy, let id = sender.representedObject as? String else { return }
    onAction(.apply(id))
  }

  @objc private func openAppearanceContextTheme(_ sender: NSMenuItem) {
    guard !busy, let id = sender.representedObject as? String else { return }
    openAppearance(for: id)
  }

  @objc private func quickLookContextTheme(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String,
          let theme = themes.first(where: { $0.id == id }) else { return }
    showQuickLook(for: theme)
  }

  @objc private func renameContextTheme(_ sender: NSMenuItem) {
    guard !busy, let id = sender.representedObject as? String,
          let theme = themes.first(where: { $0.id == id }) else { return }
    promptRename(for: theme)
  }

  @objc private func exportContextTheme(_ sender: NSMenuItem) {
    guard !busy, let id = sender.representedObject as? String else { return }
    onAction(.exportZIP(id))
  }

  @objc private func copyAppearanceContextTheme(_ sender: NSMenuItem) {
    guard !busy, let pair = sender.representedObject as? [String], pair.count == 2 else { return }
    let sourceID = pair[0], targetID = pair[1]
    let sourceName = themes.first(where: { $0.id == sourceID })?.name ?? sourceID
    let targetName = themes.first(where: { $0.id == targetID })?.name ?? targetID
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = text("Replace appearance settings for “\(targetName)”?", "覆盖「\(targetName)」的外观设置？")
    alert.informativeText = text("This overwrites “\(targetName)”’s current appearance with “\(sourceName)”’s saved settings. Target named profiles stay intact.",
                                 "将使用「\(sourceName)」已保存的外观参数覆盖「\(targetName)」的当前外观设置（不会删除目标的自定义方案列表）。")
    alert.addButton(withTitle: text("Cancel", "取消"))
    alert.addButton(withTitle: text("Replace Appearance", "覆盖目标外观"))
    alert.buttons[1].hasDestructiveAction = true
    let handle: (NSApplication.ModalResponse) -> Void = { [weak self] response in
      guard let self, response == .alertSecondButtonReturn else { return }
      let data = self.appearanceHost?.loadAppearance(for: sourceID) ?? self.fallbackAppearanceData(for: sourceID)
      do {
        if let host = self.appearanceHost {
          try host.copyAppearance(from: sourceID, values: data.current, to: targetID)
        } else {
          var target = self.fallbackAppearanceData(for: targetID)
          target.current = data.current
          target.selectedProfile = nil
          self.fallbackAppearanceStore[targetID] = target
        }
        self.noticeBanner.isError = false
        self.noticeLabel.stringValue = self.text("Copied appearance settings to “\(targetName)”.", "已将外观参数复制到「\(targetName)」。")
        self.noticeLabel.textColor = .secondaryLabelColor
        self.noticeLabel.isHidden = false
        self.noticeBanner.isHidden = false
        self.rootView.needsLayout = true
      } catch {
        self.noticeBanner.isError = true
        self.noticeLabel.stringValue = self.text("Could not copy appearance settings.", "无法复制外观参数。")
        self.noticeLabel.textColor = NativeStyle.redInk
        self.noticeLabel.isHidden = false
        self.noticeBanner.isHidden = false
        self.rootView.needsLayout = true
      }
    }
    if let presenter = confirmSheetPresenter {
      presenter(alert, handle)
    } else if let window {
      alert.beginSheetModal(for: window, completionHandler: handle)
    } else {
      handle(alert.runModal())
    }
  }

  @objc private func revealContextTheme(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    onAction(.revealInFinder(id))
  }

  @objc private func openSourceContextURL(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else { return }
    onAction(.openThemeSource(url))
  }

  @objc private func deleteContextTheme(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String, canDelete(themeID: id) else { return }
    onAction(.delete(id))
  }

  @objc private func openSettings() { onAction(.settings) }

  @objc private func performAction(_ sender: NSButton) {
    refreshButtons()
    guard sender.isEnabled, let action = commands[sender] else { return }
    onAction(action)
  }
  @objc private func applySelected() {
    guard !busy else { return }
    let targetID: String?
    if case .themeAppearance(let editID) = activeView {
      targetID = editID
    } else {
      targetID = selected?.id
    }
    guard let id = targetID else { return }
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: text("Save appearance changes before applying theme?", "应用主题前是否保存外观修改？"),
      informative: text("Save or discard your unsaved edits for “\(name)” before applying.",
                        "应用主题前请先保存或放弃「\(name)」未保存的外观修改。"),
      saveButtonTitle: text("Save & Apply", "保存并应用"),
      discardButtonTitle: text("Discard & Apply", "放弃并应用"),
      then: { [weak self] in self?.onAction(.apply(id)) }
    )
  }
  @objc private func deleteSelected() {
    guard activeView == .themes else { return }
    refreshButtons()
    guard let selected, canDelete(themeID: selected.id) else { return }
    onAction(.delete(selected.id))
  }
  @objc private func chooseImage() { guard !busy else { return }; onAction(.chooseBackground) }
  @objc private func togglePause() {
    guard !busy else { return }
    let nextAction: Action?
    if snapshot.session == "active" {
      nextAction = .pause
    } else if !snapshot.themeID.isEmpty {
      nextAction = .apply(snapshot.themeID)
    } else {
      nextAction = nil
    }
    guard let action = nextAction else { return }
    let pausing = snapshot.session == "active"
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: pausing
        ? text("Save appearance changes before pausing skin?", "暂停皮肤前是否保存外观修改？")
        : text("Save appearance changes before resuming skin?", "恢复皮肤前是否保存外观修改？"),
      informative: text("Save or discard your unsaved edits for “\(name)” first.",
                        "继续前请先保存或放弃「\(name)」未保存的外观修改。"),
      saveButtonTitle: text("Save & Continue", "保存并继续"),
      discardButtonTitle: text("Discard & Continue", "放弃并继续"),
      then: { [weak self] in self?.onAction(action) }
    )
  }
  @objc private func recoverCurrentThemeAction() {
    guard !busy else { return }
    let name = appearanceView.activeThemeDisplayName
    guardUnsavedAppearanceDraft(
      title: text("Save appearance changes before saving current theme?", "保存当前主题前是否保存外观修改？"),
      informative: text("Save or discard your unsaved edits for “\(name)” first.",
                        "继续前请先保存或放弃「\(name)」未保存的外观修改。"),
      saveButtonTitle: text("Save & Continue", "保存并继续"),
      discardButtonTitle: text("Discard & Continue", "放弃并继续"),
      then: { [weak self] in self?.onAction(.recoverCurrentTheme) }
    )
  }

  @objc private func openFolder() { onAction(.openThemesFolder) }
  @objc private func openGallery() { onAction(.openGallery) }
  @objc private func openStudio() { onAction(.openStudio) }
  private func text(_ english: String, _ chinese: String) -> String { self.chinese ? chinese : english }
}
