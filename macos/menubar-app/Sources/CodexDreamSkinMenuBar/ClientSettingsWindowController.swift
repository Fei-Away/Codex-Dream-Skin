import AppKit

@MainActor
private enum PrefsStyle {
  static func isDark(_ appearance: NSAppearance) -> Bool {
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
  }

  static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in isDark(appearance) ? dark : light }
  }

  static let hairline = dynamic(
    light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09),
    dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10)
  )
  static let redInk = dynamic(
    light: NSColor(srgbRed: 0.76, green: 0.13, blue: 0.15, alpha: 1),
    dark: NSColor(srgbRed: 1, green: 0.45, blue: 0.43, alpha: 1)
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
private final class PrefsSurfaceView: NSView {
  var bottomHairline = false
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    bounds.fill()
    if bottomHairline {
      PrefsStyle.hairline.setFill()
      NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class PrefsToolbarTab: NSButton {
  var symbolName: String
  var active = false { didSet { needsDisplay = true } }
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  init(symbolName: String) {
    self.symbolName = symbolName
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
    let dark = PrefsStyle.isDark(effectiveAppearance)
    let path = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7)
    if active {
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.075)).setFill()
      path.fill()
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.09)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.06)).setStroke()
      path.lineWidth = 0.75
      path.stroke()
    } else if hovered {
      (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.055)
        : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.04)).setFill()
      path.fill()
    }

    let iconInk: NSColor = active ? .controlAccentColor
      : (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.56)
        : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.54))
    let textInk: NSColor = active
      ? (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96) : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.96))
      : (dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.62) : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.60))

    let config = NSImage.SymbolConfiguration(pointSize: 16, weight: active ? .medium : .regular)
    if let icon = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
      .withSymbolConfiguration(config) {
      let tinted = PrefsStyle.tintedImage(icon, color: iconInk, appearance: effectiveAppearance)
      tinted.draw(in: NSRect(x: floor((bounds.width - icon.size.width) / 2), y: 7,
                             width: icon.size.width, height: icon.size.height),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    let font = NSFont.systemFont(ofSize: 11, weight: active ? .medium : .regular)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byTruncatingTail
    let attr = NSAttributedString(string: title, attributes: [
      .font: font, .foregroundColor: textInk, .paragraphStyle: paragraph
    ])
    attr.draw(in: NSRect(x: 6, y: 29, width: max(0, bounds.width - 12), height: 15))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
private final class PrefsPushButton: NSButton {
  var destructive = false { didSet { needsDisplay = true } }
  var primary = false { didSet { needsDisplay = true } }
  private var hovered = false { didSet { needsDisplay = true } }
  private var trackingAreaRef: NSTrackingArea?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    isBordered = false
    focusRingType = .exterior
    setButtonType(.momentaryChange)
  }

  required init?(coder: NSCoder) { nil }

  override var intrinsicContentSize: NSSize {
    let font = NSFont.systemFont(ofSize: 12.5, weight: primary ? .medium : .regular)
    let width = ceil((title as NSString).size(withAttributes: [.font: font]).width)
    return NSSize(width: width + 24, height: 26)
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
    let dark = PrefsStyle.isDark(effectiveAppearance)
    let enabled = isEnabled
    let pressed = cell?.isHighlighted == true

    let ink: NSColor
    if primary {
      let base = NSColor.controlAccentColor
      let top = !enabled ? base.withAlphaComponent(0.35)
        : pressed ? (base.blended(withFraction: 0.16, of: .black) ?? base)
        : (base.blended(withFraction: hovered ? 0.08 : 0.04, of: .white) ?? base)
      let bottom = !enabled ? base.withAlphaComponent(0.35)
        : (base.blended(withFraction: pressed ? 0.22 : 0.06, of: .black) ?? base)
      if let gradient = NSGradient(starting: top, ending: bottom) {
        gradient.draw(in: path, angle: 90)
      } else {
        top.setFill(); path.fill()
      }
      if enabled {
        NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22).setStroke()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 5.5, yRadius: 5.5).stroke()
        NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.14).setStroke()
        path.lineWidth = 0.75; path.stroke()
      }
      ink = NSColor.white.withAlphaComponent(enabled ? 0.98 : 0.65)
    } else if dark {
      let top = !enabled ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.04)
        : pressed ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.20)
        : hovered ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16)
        : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.125)
      let bottom = !enabled ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.03)
        : pressed ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.15)
        : hovered ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.11)
        : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.085)
      if let gradient = NSGradient(starting: top, ending: bottom) {
        gradient.draw(in: path, angle: 90)
      } else {
        top.setFill(); path.fill()
      }
      NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.14 : 0.05).setStroke()
      path.lineWidth = 0.75; path.stroke()
      ink = destructive
        ? NSColor(srgbRed: 1, green: 0.45, blue: 0.43, alpha: enabled ? 1 : 0.36)
        : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: enabled ? 0.94 : 0.34)
    } else {
      let fill = !enabled ? NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.03)
        : pressed ? NSColor(srgbRed: 0.93, green: 0.935, blue: 0.945, alpha: 1)
        : hovered ? NSColor(srgbRed: 0.975, green: 0.978, blue: 0.984, alpha: 1)
        : NSColor.white
      if enabled {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.08)
        shadow.shadowOffset = NSSize(width: 0, height: -0.75)
        shadow.shadowBlurRadius = 1.5
        shadow.set()
        fill.setFill(); path.fill()
        NSGraphicsContext.restoreGraphicsState()
      } else {
        fill.setFill(); path.fill()
      }
      NSColor(srgbRed: 0, green: 0, blue: 0, alpha: enabled ? 0.15 : 0.07).setStroke()
      path.lineWidth = 0.75; path.stroke()
      ink = destructive
        ? NSColor(srgbRed: 0.76, green: 0.13, blue: 0.15, alpha: enabled ? 1 : 0.36)
        : NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: enabled ? 0.90 : 0.34)
    }

    let font = NSFont.systemFont(ofSize: 12.5, weight: (primary || destructive) ? .medium : .regular)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byTruncatingTail
    let attr = NSAttributedString(string: title, attributes: [
      .font: font, .foregroundColor: ink, .paragraphStyle: paragraph
    ])
    let textHeight = ceil((title as NSString).size(withAttributes: [.font: font]).height)
    attr.draw(in: NSRect(x: 6, y: floor((bounds.height - textHeight) / 2),
                         width: max(0, bounds.width - 12), height: textHeight))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

@MainActor
final class ClientSettingsWindowController: NSWindowController, NSTabViewDelegate {
  enum Action {
    case language(String), clientAppearance(String), loginAtStartup, checkUpdates, installEngine, restoreUninstall
    case toggleAutoDownloadUpdates, installReadyUpdate
    case disableLegacyMenu, openThemes, openImages, openWebsite
    case toggleAutoSwitchAppearance, setLightTheme(String), setDarkTheme(String)
  }

  struct ThemeChoice: Equatable {
    var id: String
    var name: String
  }

  struct State: Equatable {
    var chinese = false
    var language = "system"
    var clientAppearance = "system"
    var loginEnabled = false
    var busy = false
    var checkingUpdates = false
    var needsEngineInstall = false
    var hasLegacyMenu = false
    var version = ""
    var availableUpdate = ""
    var autoDownloadUpdates = true
    var updateDownloadProgress: Double? = nil
    var updateVerifying = false
    var readyUpdateVersion = ""
    var updateErrorMessage = ""
    var autoSwitchAppearance = false
    var lightThemeID = ""
    var darkThemeID = ""
    var themes: [ThemeChoice] = []
  }

  private let onAction: (Action) -> Void
  private let rootView = PrefsSurfaceView()
  private let headerBar = PrefsSurfaceView()
  private let generalTab = PrefsToolbarTab(symbolName: "gearshape")
  private let maintenanceTab = PrefsToolbarTab(symbolName: "wrench.and.screwdriver")
  private let tabs = NSTabView()
  private var state = State()
  private var buttons: [NSButton: Action] = [:]
  private let windowWidth: CGFloat = 560
  private let windowHeight: CGFloat = 476
  private let spineX: CGFloat = 176

  init(onAction: @escaping (Action) -> Void) {
    self.onAction = onAction
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 476),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.setAccessibilityIdentifier("client-settings.window")
    super.init(window: window)
    window.contentView = rootView

    headerBar.bottomHairline = true
    headerBar.frame = NSRect(x: 0, y: 0, width: windowWidth, height: 60)
    rootView.addSubview(headerBar)

    generalTab.frame = NSRect(x: 132, y: 6, width: 140, height: 48)
    maintenanceTab.frame = NSRect(x: 288, y: 6, width: 140, height: 48)
    generalTab.target = self
    generalTab.action = #selector(selectGeneralTab)
    maintenanceTab.target = self
    maintenanceTab.action = #selector(selectMaintenanceTab)
    generalTab.setAccessibilityIdentifier("client-settings.tab-general")
    maintenanceTab.setAccessibilityIdentifier("client-settings.tab-maintenance")
    headerBar.addSubview(generalTab)
    headerBar.addSubview(maintenanceTab)

    tabs.tabViewType = .noTabsNoBorder
    tabs.drawsBackground = false
    tabs.delegate = self
    tabs.frame = NSRect(x: 0, y: 60, width: windowWidth, height: windowHeight - 60)
    tabs.autoresizingMask = [.width, .height]
    rootView.addSubview(tabs)
    window.center()
  }

  required init?(coder: NSCoder) { nil }

  func update(_ state: State) {
    guard self.state != state || tabs.numberOfTabViewItems == 0 else { return }
    self.state = state
    let selection = tabs.selectedTabViewItem.map { tabs.indexOfTabViewItem($0) } ?? 0
    tabs.tabViewItems.forEach { tabs.removeTabViewItem($0) }
    buttons.removeAll()
    window?.title = text("Settings", "设置")
    generalTab.title = text("General", "通用")
    maintenanceTab.title = text("Updates & Maintenance", "更新与维护")

    buildGeneralPage()
    buildMaintenancePage()

    let targetIndex = (selection >= 0 && selection < tabs.numberOfTabViewItems) ? selection : 0
    tabs.selectTabViewItem(at: targetIndex)
    syncTabs(index: targetIndex)
  }

  func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
    guard let tabViewItem else { return }
    syncTabs(index: tabView.indexOfTabViewItem(tabViewItem))
  }

  private func syncTabs(index: Int) {
    generalTab.active = index == 0
    maintenanceTab.active = index == 1
  }

  private func buildGeneralPage() {
    let general = page("general", title: text("General", "通用"))

    addKeyLabel(text("Language:", "语言："), on: general, y: 24)
    let language = NSPopUpButton(frame: NSRect(x: spineX, y: 20, width: 196, height: 26))
    for (title, value) in [(text("Follow System", "跟随系统"), "system"), ("English", "english"), ("中文", "chinese")] {
      language.addItem(withTitle: title)
      language.lastItem?.representedObject = value
      if state.language == value { language.select(language.lastItem) }
    }
    language.target = self
    language.action = #selector(changeLanguage(_:))
    language.setAccessibilityIdentifier("client-settings.language")
    language.setAccessibilityLabel(text("Language", "语言"))
    general.addSubview(language)

    addKeyLabel(text("Startup:", "启动："), on: general, y: 60)
    let login = NSButton(checkboxWithTitle: text("Launch Dream Skin at login", "登录时自动启动 Dream Skin"),
                         target: self, action: #selector(performSettingsAction(_:)))
    login.font = .systemFont(ofSize: 13)
    login.state = state.loginEnabled ? .on : .off
    login.frame = NSRect(x: spineX, y: 59, width: 340, height: 20)
    login.setAccessibilityIdentifier("client-settings.login")
    buttons[login] = .loginAtStartup
    general.addSubview(login)

    addDivider(on: general, y: 94)

    addKeyLabel(text("Auto Switch:", "深浅切换："), on: general, y: 112)
    let autoSwitch = NSButton(checkboxWithTitle: text("Switch theme automatically with macOS Light / Dark", "跟随系统浅色 / 深色自动切换主题"),
                              target: self, action: #selector(performSettingsAction(_:)))
    autoSwitch.font = .systemFont(ofSize: 13)
    autoSwitch.state = state.autoSwitchAppearance ? .on : .off
    autoSwitch.frame = NSRect(x: spineX, y: 111, width: 356, height: 20)
    autoSwitch.setAccessibilityIdentifier("client-settings.auto-switch")
    buttons[autoSwitch] = .toggleAutoSwitchAppearance
    general.addSubview(autoSwitch)

    addKeyLabel(text("Light Mode:", "浅色主题："), on: general, y: 146)
    let lightPicker = makeThemePicker(selectedID: state.lightThemeID, action: #selector(changeLightTheme(_:)), identifier: "light-theme")
    lightPicker.frame = NSRect(x: spineX, y: 142, width: 224, height: 26)
    lightPicker.isEnabled = state.autoSwitchAppearance && !state.themes.isEmpty
    general.addSubview(lightPicker)

    addKeyLabel(text("Dark Mode:", "深色主题："), on: general, y: 180)
    let darkPicker = makeThemePicker(selectedID: state.darkThemeID, action: #selector(changeDarkTheme(_:)), identifier: "dark-theme")
    darkPicker.frame = NSRect(x: spineX, y: 176, width: 224, height: 26)
    darkPicker.isEnabled = state.autoSwitchAppearance && !state.themes.isEmpty
    general.addSubview(darkPicker)

    addDivider(on: general, y: 218)

    addKeyLabel(text("Local Library:", "本地目录："), on: general, y: 238)
    let themesBtn = makeButton(text("Themes Folder…", "主题文件夹…"), action: .openThemes, identifier: "themes")
    let imagesBtn = makeButton(text("Images Folder…", "图片文件夹…"), action: .openImages, identifier: "images")
    let w1 = max(124, themesBtn.intrinsicContentSize.width)
    let w2 = max(124, imagesBtn.intrinsicContentSize.width)
    themesBtn.frame = NSRect(x: spineX, y: 234, width: w1, height: 26)
    imagesBtn.frame = NSRect(x: themesBtn.frame.maxX + 10, y: 234, width: w2, height: 26)
    general.addSubview(themesBtn)
    general.addSubview(imagesBtn)
    addHint(text("Your saved themes and wallpapers stay locally on this Mac.", "所有主题与壁纸均保存在这台 Mac 本地。"),
            on: general, y: 266)

    addDivider(on: general, y: 302)

    addKeyLabel(text("Community:", "社区网站："), on: general, y: 324)
    let websiteBtn = makeButton(text("Open DreamSkin.cc ↗", "访问 DreamSkin.cc ↗"), action: .openWebsite, identifier: "website")
    let wWeb = max(156, websiteBtn.intrinsicContentSize.width)
    websiteBtn.frame = NSRect(x: spineX, y: 320, width: wWeb, height: 26)
    general.addSubview(websiteBtn)
    addHint(text("Browse community themes or build new packs in Online Studio.", "在网站浏览社区主题，或使用在线 Studio 制作与投稿。"),
            on: general, y: 352)
  }

  private func makeThemePicker(selectedID: String, action: Selector, identifier: String) -> NSPopUpButton {
    let picker = NSPopUpButton()
    picker.addItem(withTitle: text("Keep current", "保持当前"))
    picker.lastItem?.representedObject = ""
    for choice in state.themes {
      picker.addItem(withTitle: choice.name)
      picker.lastItem?.representedObject = choice.id
      if choice.id == selectedID { picker.select(picker.lastItem) }
    }
    picker.target = self
    picker.action = action
    picker.setAccessibilityIdentifier("client-settings.\(identifier)")
    return picker
  }

  private func buildMaintenancePage() {
    let maintenance = page("maintenance", title: text("Updates & Maintenance", "更新与维护"))

    addKeyLabel(text("Version:", "当前版本："), on: maintenance, y: 28)
    let versionField = NSTextField(labelWithString: "Dream Skin \(state.version)")
    versionField.font = .systemFont(ofSize: 13, weight: .semibold)
    versionField.frame = NSRect(x: spineX, y: 28, width: 340, height: 18)
    maintenance.addSubview(versionField)

    let hasUpdate = !state.availableUpdate.isEmpty
    let updateHint = hasUpdate
      ? text("Update available: ", "可更新至：") + state.availableUpdate
      : text("Check for the latest public release.", "检查最新公开版本。")
    addHint(updateHint, on: maintenance, y: 50, accented: hasUpdate)

    let updatesTitle = state.checkingUpdates ? text("Checking…", "正在检查…") : text("Check for Updates…", "检查更新…")
    let updatesBtn = makeButton(updatesTitle, action: .checkUpdates, identifier: "updates", primary: hasUpdate)
    updatesBtn.isEnabled = !state.busy && !state.checkingUpdates
    let wUpd = max(142, updatesBtn.intrinsicContentSize.width)
    updatesBtn.frame = NSRect(x: spineX, y: 74, width: wUpd, height: 26)
    maintenance.addSubview(updatesBtn)

    addDivider(on: maintenance, y: 118)

    addKeyLabel(text("Skin Engine:", "换肤引擎："), on: maintenance, y: 140)
    let repairBtn = makeButton(
      state.needsEngineInstall ? text("Install Engine…", "安装引擎…") : text("Repair Engine…", "修复引擎…"),
      action: .installEngine, identifier: "repair", mutation: true
    )
    let wRep = max(130, repairBtn.intrinsicContentSize.width)
    repairBtn.frame = NSRect(x: spineX, y: 136, width: wRep, height: 26)
    maintenance.addSubview(repairBtn)
    addHint(text("Repair the skin engine if applying themes fails.", "应用主题异常时，可修复换肤引擎。"),
            on: maintenance, y: 168)

    var nextDividerY: CGFloat = 204
    if state.hasLegacyMenu {
      let legacyBtn = makeButton(text("Disable Old SwiftBar Menu…", "停用旧 SwiftBar 菜单…"),
                                 action: .disableLegacyMenu, identifier: "legacy", mutation: true)
      let wLeg = max(180, legacyBtn.intrinsicContentSize.width)
      legacyBtn.frame = NSRect(x: spineX, y: 194, width: wLeg, height: 26)
      maintenance.addSubview(legacyBtn)
      nextDividerY = 236
    }

    addDivider(on: maintenance, y: nextDividerY)

    let uninstallY = nextDividerY + 22
    addKeyLabel(text("Uninstall:", "恢复与卸载："), on: maintenance, y: uninstallY)
    let restoreBtn = makeButton(text("Restore & Uninstall…", "恢复并卸载…"),
                                action: .restoreUninstall, identifier: "restore",
                                mutation: true, destructive: true)
    restoreBtn.hasDestructiveAction = true
    let wRes = max(150, restoreBtn.intrinsicContentSize.width)
    restoreBtn.frame = NSRect(x: spineX, y: uninstallY - 4, width: wRes, height: 26)
    maintenance.addSubview(restoreBtn)
    addHint(text("Restore Codex's original appearance and remove Dream Skin.", "恢复 Codex 原貌并卸载 Dream Skin。"),
            on: maintenance, y: uninstallY + 28)
  }

  private func page(_ identifier: String, title: String) -> NSView {
    let item = NSTabViewItem(identifier: identifier)
    item.label = title
    let content = PrefsSurfaceView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight - 60))
    item.view = content
    tabs.addTabViewItem(item)
    return content
  }

  private func addKeyLabel(_ title: String, on parent: NSView, y: CGFloat) {
    let field = NSTextField(labelWithString: title)
    field.font = .systemFont(ofSize: 13)
    field.alignment = .right
    field.frame = NSRect(x: 20, y: y, width: spineX - 32, height: 18)
    parent.addSubview(field)
  }

  private func addHint(_ title: String, on parent: NSView, y: CGFloat, accented: Bool = false) {
    let field = NSTextField(wrappingLabelWithString: title)
    field.font = .systemFont(ofSize: 11.5)
    field.textColor = accented ? .controlAccentColor : .secondaryLabelColor
    field.frame = NSRect(x: spineX, y: y, width: windowWidth - spineX - 28, height: 30)
    parent.addSubview(field)
  }

  private func addDivider(on parent: NSView, y: CGFloat) {
    let line = NSBox(frame: NSRect(x: 28, y: y, width: windowWidth - 56, height: 1))
    line.boxType = .separator
    parent.addSubview(line)
  }

  private func makeButton(_ title: String, action: Action, identifier: String,
                          mutation: Bool = false, primary: Bool = false,
                          destructive: Bool = false) -> PrefsPushButton {
    let button = PrefsPushButton()
    button.title = title
    button.primary = primary
    button.destructive = destructive
    button.target = self
    button.action = #selector(performSettingsAction(_:))
    button.isEnabled = !mutation || !state.busy
    button.setAccessibilityIdentifier("client-settings.\(identifier)")
    button.setAccessibilityLabel(title)
    buttons[button] = action
    return button
  }

  @objc private func selectGeneralTab() { tabs.selectTabViewItem(at: 0) }
  @objc private func selectMaintenanceTab() { tabs.selectTabViewItem(at: 1) }

  @objc private func performSettingsAction(_ sender: NSButton) {
    guard sender.isEnabled, let action = buttons[sender] else { return }
    onAction(action)
  }

  @objc private func changeLanguage(_ sender: NSPopUpButton) {
    guard let language = sender.selectedItem?.representedObject as? String else { return }
    onAction(.language(language))
  }

  @objc private func changeLightTheme(_ sender: NSPopUpButton) {
    guard let id = sender.selectedItem?.representedObject as? String else { return }
    onAction(.setLightTheme(id))
  }

  @objc private func changeDarkTheme(_ sender: NSPopUpButton) {
    guard let id = sender.selectedItem?.representedObject as? String else { return }
    onAction(.setDarkTheme(id))
  }

  private func text(_ english: String, _ chinese: String) -> String { state.chinese ? chinese : english }
}
