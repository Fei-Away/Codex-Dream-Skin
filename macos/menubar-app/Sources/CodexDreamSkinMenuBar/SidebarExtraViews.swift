import AppKit

@MainActor
private final class FlippedSectionView: NSView {
  override var isFlipped: Bool { true }
}

@MainActor
private final class RoundedCardBox: NSView {
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let fill = dark ? NSColor.white.withAlphaComponent(0.05) : NSColor.controlBackgroundColor
    let stroke = dark ? NSColor.white.withAlphaComponent(0.10) : NSColor.black.withAlphaComponent(0.08)
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
    fill.setFill()
    path.fill()
    stroke.setStroke()
    path.lineWidth = 1
    path.stroke()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

/// Native inline User Guide page shown when clicking "使用指南" in the left sidebar.
@MainActor
final class UserGuideWorkspaceView: NSView {
  var onOpenCustomize: (() -> Void)?
  var onOpenSettings: (() -> Void)?
  var onOpenWebsite: (() -> Void)?

  private var chinese = false
  private let scroll = NSScrollView()
  private let doc = FlippedSectionView()
  private var builtCards: [NSView] = []
  private var quickActionButtons: [NSButton] = []

  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.documentView = doc
    addSubview(scroll)
    rebuildContent()
  }

  required init?(coder: NSCoder) { nil }

  func update(chinese: Bool) {
    guard self.chinese != chinese || builtCards.isEmpty else { return }
    self.chinese = chinese
    rebuildContent()
    needsLayout = true
  }

  private func t(_ en: String, _ zh: String) -> String { chinese ? zh : en }

  private func rebuildContent() {
    doc.subviews.forEach { $0.removeFromSuperview() }
    builtCards.removeAll()
    quickActionButtons.removeAll()

    // Card 1: 3-Step Quick Start
    let stepCard = makeCard(
      symbol: "sparkles",
      title: t("Quick Start in 3 Steps", "3 步快速上手"),
      rows: [
        (t("1. Add a Theme", "1. 添加主题"),
         t("Import a .zip theme pack or click “New from Image…” to turn any wallpaper into a theme. Importing saves to your library without changing Codex automatically.",
           "点击「导入 ZIP…」载入主题包，或点「从图片新建…」把任意壁纸一键做成主题。导入只会存入主题库，不会自动替换当前皮肤。")),
        (t("2. Preview & Apply", "2. 预览并应用"),
         t("Select any card in My Themes to inspect its wallpaper (press Space for Quick Look). Click “Apply Theme” when ready to skin Codex.",
           "在「我的主题」选中卡片可预览壁纸（按空格放大查看），确认后再点「应用主题」让 Codex 生效。")),
        (t("3. Customize Live", "3. 实时微调外观"),
         t("Click “Customize” to fine-tune wallpaper framing, tint, blur, transparency, and per-part Safe CSS styles live in memory before clicking Save.",
           "点「自定义外观」即可在内存中实时调节壁纸构图、遮罩、毛玻璃、各区域透明度与部件样式，满意后再点「保存」写入磁盘。"))
      ]
    )
    builtCards.append(stepCard)

    // Card 2: Per-Part Picker & Flat Tile Grid
    let partCard = makeCard(
      symbol: "cursorarrow.rays",
      title: t("Part Picker & Safe CSS Inspector", "指哪改哪：部件点选与 Safe CSS 精修"),
      rows: [
        (t("Flat Tile States", "平铺小卡片三态"),
         t("Default (neutral) · Unsaved edit (amber dot ●, counted on Save) · Saved (green check ✓). Use “All / Edited” to filter customized parts.",
           "默认（中性灰）· 待保存（琥珀圆点 ●，底部保存按钮同步计数）· 已保存（绿勾 ✓）。可点顶部「全部 / 已配置」快速筛选。")),
        (t("Click to Highlight", "点击卡片高亮定位"),
         t("Click any part tile (or “Highlight”) to flash every matching region in Codex with a live match count.",
           "点击任意部件小卡片（或点「高亮定位」），Codex 中所有命中的区域会立刻闪烁蓝框并提示命中数量。")),
        (t("Pick in Codex", "在 Codex 中点选"),
         t("Click “Pick in Codex” to hover and click any of the 19 registered UI parts directly inside Codex (including nav rail, sidebar items, popovers, buttons, and code blocks).",
           "点击顶部或卡片里的「在 Codex 点选」，直接在 Codex 窗口悬停点击全部 19 类部件（含图标栏、侧栏项、弹出菜单、按钮胶囊、代码块等）。"))
      ]
    )
    builtCards.append(partCard)

    // Card 3: Keyboard Shortcuts
    let shortcutCard = makeCard(
      symbol: "command",
      title: t("Useful Shortcuts", "常用快捷键"),
      rows: [
        ("Tab / ⇧Tab", t("While picking in Codex, cycle up/down to parent or child containers (e.g. Button → Context Bar → Home).",
                         "在 Codex 点选模式下，逐层切换上/下级容器（如 按钮胶囊 → 上下文栏 → 首页）。")),
        ("⌥ + Click", t("Hold Option while clicking in Codex Pick Mode to interact normally (e.g. open a dropdown menu so you can pick the Popover).",
                        "点选模式下按住 Option 键点击可正常操作 Codex（例如先展开下拉菜单，再松开 ⌥ 点选弹出菜单）。")),
        ("Esc", t("Cancel Codex Pick Mode, close Quick Look, or return from Appearance Editor.",
                  "取消 Codex 点选模式、关闭放大预览，或返回主题库。")),
        ("Space · ⌘S · ⌘,", t("Quick Look wallpaper · Save Appearance changes · Open Settings & Maintenance.",
                              "空格放大预览壁纸 · ⌘S 保存外观修改 · ⌘, 切换至设置与维护。"))
      ]
    )
    builtCards.append(shortcutCard)

    // Card 4: Tips, Sharing & Safety
    let safetyCard = makeCard(
      symbol: "checkmark.shield",
      title: t("Safety, Sharing & Troubleshooting", "安全边界、分享与排障"),
      rows: [
        (t("Non-Destructive", "不修改官方 Codex"),
         t("Dream Skin never modifies Codex's app bundle or signature. Pause anytime from the sidebar, or restore completely in Settings & Maintenance.",
           "Dream Skin 从不改动官方 Codex 安装包或签名；随时可在左侧栏「暂停」，或在「设置与维护」一键恢复并卸载。")),
        (t("Export & Share ZIP", "导出与分享主题包"),
         t("Export any theme as a standard .zip containing theme.json, theme.css, and background artwork — including your framing & Safe CSS tweaks.",
           "在主题或外观页点击「导出 ZIP…」即可打包标准主题包（含构图参数与 Safe CSS 精修），方便备份或分享到社区。")),
        (t("Codex Not Updating?", "Codex 没看到变化？"),
         t("Click “Open Codex” in the sidebar so Codex launches with Dream Skin attached, or run “Repair Engine” in Settings & Maintenance.",
           "请从左侧栏点击「打开 Codex」启动带皮肤的 Codex；若仍异常，可在「设置与维护」执行「修复引擎」。"))
      ]
    )
    builtCards.append(safetyCard)

    // Quick Action Row
    let actionsRow = FlippedSectionView()
    let btnCustomize = NSButton(title: t("Customize Active Theme", "进入自定义外观"), target: self, action: #selector(handleOpenCustomize))
    btnCustomize.bezelStyle = .rounded
    btnCustomize.setAccessibilityIdentifier("theme-library.guide-customize")
    let btnSettings = NSButton(title: t("Open Settings & Maintenance", "前往设置与维护"), target: self, action: #selector(handleOpenSettings))
    btnSettings.bezelStyle = .rounded
    btnSettings.setAccessibilityIdentifier("theme-library.guide-settings")
    let btnWeb = NSButton(title: t("Visit DreamSkin.cc ↗", "访问 DreamSkin.cc ↗"), target: self, action: #selector(handleOpenWebsite))
    btnWeb.bezelStyle = .rounded
    btnWeb.setAccessibilityIdentifier("theme-library.guide-website")
    quickActionButtons = [btnCustomize, btnSettings, btnWeb]
    for b in quickActionButtons { actionsRow.addSubview(b) }
    builtCards.append(actionsRow)

    for c in builtCards { doc.addSubview(c) }
  }

  private func makeCard(symbol: String, title: String, rows: [(String, String)]) -> NSView {
    let card = RoundedCardBox()
    let icon = NSImageView()
    if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
      icon.image = img
      icon.contentTintColor = .controlAccentColor
    }
    icon.tag = 100
    card.addSubview(icon)

    let heading = NSTextField(labelWithString: title)
    heading.font = .systemFont(ofSize: 13.5, weight: .semibold)
    heading.textColor = .labelColor
    heading.tag = 101
    card.addSubview(heading)

    for (idx, (key, body)) in rows.enumerated() {
      let k = NSTextField(labelWithString: key)
      k.font = .systemFont(ofSize: 12, weight: .semibold)
      k.textColor = .labelColor
      k.tag = 200 + idx * 2
      card.addSubview(k)

      let b = NSTextField(wrappingLabelWithString: body)
      b.font = .systemFont(ofSize: 12)
      b.textColor = .secondaryLabelColor
      b.tag = 201 + idx * 2
      card.addSubview(b)
    }
    return card
  }

  override func layout() {
    super.layout()
    scroll.frame = bounds
    let w = max(320, bounds.width)
    let pad: CGFloat = 22
    let cardW = min(760, max(280, w - pad * 2))
    let startX = floor((w - cardW) / 2)
    var y: CGFloat = 18

    for card in builtCards {
      if card is RoundedCardBox {
        var cy: CGFloat = 14
        if let icon = card.viewWithTag(100) {
          icon.frame = NSRect(x: 16, y: cy + 1, width: 16, height: 16)
        }
        if let heading = card.viewWithTag(101) {
          heading.frame = NSRect(x: 38, y: cy, width: cardW - 54, height: 19)
        }
        cy += 28
        var idx = 0
        while let k = card.viewWithTag(200 + idx * 2) as? NSTextField,
              let b = card.viewWithTag(201 + idx * 2) as? NSTextField {
          let keyW: CGFloat = 132
          let bodyX = 16 + keyW + 12
          let bodyW = max(140, cardW - bodyX - 16)
          let measured = NSAttributedString(
            string: b.stringValue,
            attributes: [.font: b.font ?? NSFont.systemFont(ofSize: 12)]
          ).boundingRect(with: NSSize(width: bodyW, height: 220), options: [.usesLineFragmentOrigin, .usesFontLeading])
          let rowHeight = max(20, ceil(measured.height) + 4)
          k.frame = NSRect(x: 16, y: cy, width: keyW, height: 18)
          b.frame = NSRect(x: bodyX, y: cy, width: bodyW, height: rowHeight)
          cy += rowHeight + 10
          idx += 1
        }
        card.frame = NSRect(x: startX, y: y, width: cardW, height: cy + 6)
        y += cy + 18
      } else {
        // Quick action row
        var bx: CGFloat = 0
        for b in quickActionButtons {
          let bw = max(118, ceil(b.intrinsicContentSize.width) + 12)
          b.frame = NSRect(x: bx, y: 0, width: bw, height: 28)
          bx += bw + 10
        }
        card.frame = NSRect(x: startX, y: y, width: cardW, height: 32)
        y += 46
      }
    }
    doc.frame = NSRect(x: 0, y: 0, width: w, height: max(bounds.height, y + 16))
  }

  @objc private func handleOpenCustomize() { onOpenCustomize?() }
  @objc private func handleOpenSettings() { onOpenSettings?() }
  @objc private func handleOpenWebsite() { onOpenWebsite?() }
}

/// Native inline Settings & Maintenance page shown inside the main window when clicking "设置与维护" in the left sidebar.
@MainActor
final class InlineSettingsWorkspaceView: NSView {
  var onAction: ((ClientSettingsWindowController.Action) -> Void)?

  private struct SettingsRow {
    let label: NSTextField
    let primary: NSView
    let trailing: NSButton?
  }
  private struct SettingsCardSpec {
    let card: RoundedCardBox
    let icon: NSImageView
    let heading: NSTextField
    var rows: [SettingsRow]
  }

  private var state = ClientSettingsWindowController.State()
  private let scroll = NSScrollView()
  private let doc = FlippedSectionView()
  private var cardSpecs: [SettingsCardSpec] = []
  private var buttonActions: [NSButton: ClientSettingsWindowController.Action] = [:]

  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.documentView = doc
    addSubview(scroll)
  }

  required init?(coder: NSCoder) { nil }

  func update(_ next: ClientSettingsWindowController.State) {
    guard state != next || cardSpecs.isEmpty else { return }
    state = next
    rebuild()
    needsLayout = true
  }

  private func t(_ en: String, _ zh: String) -> String { state.chinese ? zh : en }

  private func rebuild() {
    doc.subviews.forEach { $0.removeFromSuperview() }
    cardSpecs.removeAll()
    buttonActions.removeAll()

    // Card 1: General (Language, App Appearance, Login at startup)
    var generalSpec = makeCardSpec(t("General", "通用设置"), symbol: "gearshape")

    let langPicker = NSPopUpButton()
    for (title, val) in [(t("Follow System", "跟随系统"), "system"), ("English", "english"), ("中文", "chinese")] {
      langPicker.addItem(withTitle: title)
      langPicker.lastItem?.representedObject = val
      if state.language == val { langPicker.select(langPicker.lastItem) }
    }
    langPicker.target = self
    langPicker.action = #selector(languageChanged(_:))
    langPicker.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-language")
    langPicker.setAccessibilityIdentifier("theme-library.settings-language")
    addRow(label: t("Language", "界面语言"), primary: langPicker, to: &generalSpec)

    let appAppearancePicker = NSPopUpButton()
    for (title, val) in [
      (t("Follow System", "跟随系统"), "system"),
      (t("Light", "浅色外观"), "light"),
      (t("Dark", "深色外观"), "dark")
    ] {
      appAppearancePicker.addItem(withTitle: title)
      appAppearancePicker.lastItem?.representedObject = val
      if state.clientAppearance == val { appAppearancePicker.select(appAppearancePicker.lastItem) }
    }
    appAppearancePicker.target = self
    appAppearancePicker.action = #selector(clientAppearanceChanged(_:))
    appAppearancePicker.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-appearance")
    appAppearancePicker.setAccessibilityIdentifier("theme-library.settings-appearance")
    addRow(label: t("App Appearance", "客户端深浅外观"), primary: appAppearancePicker, to: &generalSpec)

    let loginCheck = NSButton(checkboxWithTitle: t("Launch Dream Skin at login", "登录时自动启动 Dream Skin"),
                              target: self, action: #selector(buttonTapped(_:)))
    loginCheck.font = .systemFont(ofSize: 12.5)
    loginCheck.state = state.loginEnabled ? .on : .off
    loginCheck.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-login")
    loginCheck.setAccessibilityIdentifier("theme-library.settings-login")
    buttonActions[loginCheck] = .loginAtStartup
    addRow(label: t("Startup", "开机启动"), primary: loginCheck, to: &generalSpec)
    cardSpecs.append(generalSpec)

    // Card 2: Automatic Light / Dark Theme Switching
    var switchSpec = makeCardSpec(t("Automatic Light / Dark Theme", "深浅自动切换主题"), symbol: "circle.lefthalf.filled")

    let autoCheck = NSButton(checkboxWithTitle: t("Switch Codex theme with macOS Light / Dark", "跟随系统浅色 / 深色自动切换 Codex 主题"),
                             target: self, action: #selector(buttonTapped(_:)))
    autoCheck.font = .systemFont(ofSize: 12.5)
    autoCheck.state = state.autoSwitchAppearance ? .on : .off
    autoCheck.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-auto-switch")
    autoCheck.setAccessibilityIdentifier("theme-library.settings-auto-switch")
    buttonActions[autoCheck] = .toggleAutoSwitchAppearance
    addRow(label: t("Auto Switch", "自动切换"), primary: autoCheck, to: &switchSpec)

    let lightPicker = makeThemePicker(selectedID: state.lightThemeID, action: #selector(lightThemeChanged(_:)), id: "settings-light-theme")
    lightPicker.isEnabled = state.autoSwitchAppearance && !state.themes.isEmpty
    addRow(label: t("Light Mode Theme", "浅色模式主题"), primary: lightPicker, to: &switchSpec)

    let darkPicker = makeThemePicker(selectedID: state.darkThemeID, action: #selector(darkThemeChanged(_:)), id: "settings-dark-theme")
    darkPicker.isEnabled = state.autoSwitchAppearance && !state.themes.isEmpty
    addRow(label: t("Dark Mode Theme", "深色模式主题"), primary: darkPicker, to: &switchSpec)
    cardSpecs.append(switchSpec)

    // Card 3: Updates & Local Files
    var versionSpec = makeCardSpec(t("Updates & Local Library", "版本更新与本地目录"), symbol: "arrow.triangle.2.circlepath")

    let hasReady = !state.readyUpdateVersion.isEmpty
    let hasUpdate = !state.availableUpdate.isEmpty
    let verText: String
    let verColor: NSColor
    if hasReady {
      verText = "Dream Skin \(state.version)  ·  " + t("\(state.readyUpdateVersion) verified & ready to install", "\(state.readyUpdateVersion) 已下载校验完成，重启即可更新")
      verColor = .systemGreen
    } else if state.updateVerifying {
      verText = "Dream Skin \(state.version)  ·  " + t("Verifying SHA-256 & signature…", "正在校验 SHA-256 与签名…")
      verColor = .controlAccentColor
    } else if let progress = state.updateDownloadProgress {
      let pct = Int((progress * 100).rounded())
      verText = "Dream Skin \(state.version)  ·  " + t("Downloading \(state.availableUpdate) (\(pct)%)…", "后台下载 \(state.availableUpdate) 中（\(pct)%）…")
      verColor = .controlAccentColor
    } else if !state.updateErrorMessage.isEmpty {
      verText = "Dream Skin \(state.version)  ·  " + state.updateErrorMessage
      verColor = .systemOrange
    } else if hasUpdate {
      verText = "Dream Skin \(state.version)  ·  " + t("Update available: ", "可更新至 ") + state.availableUpdate
      verColor = .controlAccentColor
    } else {
      verText = "Dream Skin \(state.version)"
      verColor = .labelColor
    }
    let verLabel = NSTextField(labelWithString: verText)
    verLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
    verLabel.textColor = verColor
    verLabel.lineBreakMode = .byTruncatingTail

    let updBtnTitle: String
    if hasReady {
      updBtnTitle = t("Restart & Install", "重启并更新")
    } else if state.updateVerifying {
      updBtnTitle = t("Verifying…", "校验中…")
    } else if let progress = state.updateDownloadProgress {
      updBtnTitle = t("Downloading \(Int((progress * 100).rounded()))%", "下载中 \(Int((progress * 100).rounded()))%")
    } else if state.checkingUpdates {
      updBtnTitle = t("Checking…", "检查中…")
    } else {
      updBtnTitle = t("Check for Updates…", "检查更新…")
    }
    let updBtn = NSButton(title: updBtnTitle, target: self, action: #selector(buttonTapped(_:)))
    updBtn.bezelStyle = .rounded
    if hasReady { updBtn.contentTintColor = .controlAccentColor }
    updBtn.isEnabled = !state.busy && !state.checkingUpdates && state.updateDownloadProgress == nil && !state.updateVerifying
    updBtn.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-updates")
    updBtn.setAccessibilityIdentifier("theme-library.settings-updates")
    buttonActions[updBtn] = hasReady ? .installReadyUpdate : .checkUpdates
    addRow(label: t("Version", "当前版本"), primary: verLabel, trailing: updBtn, to: &versionSpec)

    let autoDlCheck = NSButton(
      checkboxWithTitle: t("Automatically download & verify updates in background (SHA-256)", "发现新版本时后台自动下载并校验 SHA-256，就绪后提示重启更新"),
      target: self, action: #selector(buttonTapped(_:))
    )
    autoDlCheck.font = .systemFont(ofSize: 12.5)
    autoDlCheck.state = state.autoDownloadUpdates ? .on : .off
    autoDlCheck.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-auto-download")
    autoDlCheck.setAccessibilityIdentifier("theme-library.settings-auto-download")
    buttonActions[autoDlCheck] = .toggleAutoDownloadUpdates
    addRow(label: t("Auto Download", "后台自动下载"), primary: autoDlCheck, to: &versionSpec)

    let folderContainer = FlippedSectionView()
    let themesBtn = NSButton(title: t("Themes Folder…", "主题文件夹…"), target: self, action: #selector(buttonTapped(_:)))
    themesBtn.bezelStyle = .rounded
    buttonActions[themesBtn] = .openThemes
    let imagesBtn = NSButton(title: t("Images Folder…", "图片文件夹…"), target: self, action: #selector(buttonTapped(_:)))
    imagesBtn.bezelStyle = .rounded
    buttonActions[imagesBtn] = .openImages
    let webBtn = NSButton(title: t("DreamSkin.cc ↗", "访问官网 ↗"), target: self, action: #selector(buttonTapped(_:)))
    webBtn.bezelStyle = .rounded
    buttonActions[webBtn] = .openWebsite
    for b in [themesBtn, imagesBtn, webBtn] { folderContainer.addSubview(b) }
    addRow(label: t("Local Folders", "本地目录"), primary: folderContainer, to: &versionSpec)
    cardSpecs.append(versionSpec)

    // Card 4: Engine Maintenance & Uninstall
    var maintSpec = makeCardSpec(t("Engine & Maintenance", "引擎维护与卸载"), symbol: "wrench.and.screwdriver")

    let repairBtn = NSButton(
      title: state.needsEngineInstall ? t("Install Engine…", "安装引擎…") : t("Repair Engine…", "修复引擎…"),
      target: self, action: #selector(buttonTapped(_:))
    )
    repairBtn.bezelStyle = .rounded
    repairBtn.isEnabled = !state.busy
    repairBtn.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-repair")
    repairBtn.setAccessibilityIdentifier("theme-library.settings-repair")
    buttonActions[repairBtn] = .installEngine
    let repairHint = NSTextField(labelWithString: t("Reinstalls the local skin engine if applying themes fails.", "应用主题异常时可一键修复换肤引擎。"))
    repairHint.font = .systemFont(ofSize: 11.5)
    repairHint.textColor = .secondaryLabelColor
    addRow(label: t("Skin Engine", "换肤引擎"), primary: repairHint, trailing: repairBtn, to: &maintSpec)

    if state.hasLegacyMenu {
      let legacyBtn = NSButton(title: t("Disable Old SwiftBar…", "停用旧 SwiftBar…"), target: self, action: #selector(buttonTapped(_:)))
      legacyBtn.bezelStyle = .rounded
      legacyBtn.isEnabled = !state.busy
      buttonActions[legacyBtn] = .disableLegacyMenu
      let legacyHint = NSTextField(labelWithString: t("Remove legacy SwiftBar plugin entry.", "移除旧版 SwiftBar 菜单栏插件。"))
      legacyHint.font = .systemFont(ofSize: 11.5)
      legacyHint.textColor = .secondaryLabelColor
      addRow(label: t("Legacy Menu", "旧版菜单"), primary: legacyHint, trailing: legacyBtn, to: &maintSpec)
    }

    let restoreBtn = NSButton(title: t("Restore & Uninstall…", "恢复并卸载…"), target: self, action: #selector(buttonTapped(_:)))
    restoreBtn.bezelStyle = .rounded
    restoreBtn.contentTintColor = .systemRed
    restoreBtn.isEnabled = !state.busy
    restoreBtn.identifier = NSUserInterfaceItemIdentifier("theme-library.settings-restore")
    restoreBtn.setAccessibilityIdentifier("theme-library.settings-restore")
    buttonActions[restoreBtn] = .restoreUninstall
    let restoreHint = NSTextField(labelWithString: t("Restores Codex original look and removes Dream Skin.", "恢复 Codex 原貌并卸载 Dream Skin。"))
    restoreHint.font = .systemFont(ofSize: 11.5)
    restoreHint.textColor = .secondaryLabelColor
    addRow(label: t("Uninstall", "恢复与卸载"), primary: restoreHint, trailing: restoreBtn, to: &maintSpec)
    cardSpecs.append(maintSpec)

    for spec in cardSpecs { doc.addSubview(spec.card) }
  }

  private func makeCardSpec(_ title: String, symbol: String) -> SettingsCardSpec {
    let card = RoundedCardBox()
    let icon = NSImageView()
    if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
      icon.image = img
      icon.contentTintColor = .controlAccentColor
    }
    card.addSubview(icon)

    let heading = NSTextField(labelWithString: title)
    heading.font = .systemFont(ofSize: 13, weight: .semibold)
    heading.textColor = .labelColor
    card.addSubview(heading)

    return SettingsCardSpec(card: card, icon: icon, heading: heading, rows: [])
  }

  private func addRow(label: String, primary: NSView, trailing: NSButton? = nil, to spec: inout SettingsCardSpec) {
    let lbl = NSTextField(labelWithString: label)
    lbl.font = .systemFont(ofSize: 12.5)
    lbl.textColor = .labelColor
    spec.card.addSubview(lbl)
    spec.card.addSubview(primary)
    if let trailing { spec.card.addSubview(trailing) }
    spec.rows.append(SettingsRow(label: lbl, primary: primary, trailing: trailing))
  }

  private func makeThemePicker(selectedID: String, action: Selector, id: String) -> NSPopUpButton {
    let picker = NSPopUpButton()
    picker.addItem(withTitle: t("Keep current", "保持当前"))
    picker.lastItem?.representedObject = ""
    for choice in state.themes {
      picker.addItem(withTitle: choice.name)
      picker.lastItem?.representedObject = choice.id
      if choice.id == selectedID { picker.select(picker.lastItem) }
    }
    picker.target = self
    picker.action = action
    picker.identifier = NSUserInterfaceItemIdentifier("theme-library.\(id)")
    picker.setAccessibilityIdentifier("theme-library.\(id)")
    return picker
  }

  override func layout() {
    super.layout()
    scroll.frame = bounds
    let w = max(320, bounds.width)
    let pad: CGFloat = 22
    let cardW = min(760, max(280, w - pad * 2))
    let startX = floor((w - cardW) / 2)
    let rowH: CGFloat = 38
    var y: CGFloat = 18

    for spec in cardSpecs {
      spec.icon.frame = NSRect(x: 16, y: 14, width: 15, height: 15)
      spec.heading.frame = NSRect(x: 37, y: 12, width: cardW - 52, height: 18)
      var ry: CGFloat = 40
      for row in spec.rows {
        let labelW: CGFloat = 132
        let ctrlX = 16 + labelW + 10
        let ctrlMaxW = max(120, cardW - ctrlX - 16)
        row.label.frame = NSRect(x: 16, y: ry + 9, width: labelW, height: 18)

        if let trailing = row.trailing {
          let bw = max(108, ceil(trailing.intrinsicContentSize.width) + 12)
          trailing.frame = NSRect(x: cardW - 16 - bw, y: ry + 5, width: bw, height: 26)
          row.primary.frame = NSRect(x: ctrlX, y: ry + 10, width: max(60, trailing.frame.minX - ctrlX - 10), height: 17)
        } else if let container = row.primary as? FlippedSectionView {
          container.frame = NSRect(x: ctrlX, y: ry + 5, width: ctrlMaxW, height: 26)
          var bx: CGFloat = 0
          for sub in container.subviews {
            let bw = max(92, ceil(sub.intrinsicContentSize.width) + 10)
            sub.frame = NSRect(x: bx, y: 0, width: bw, height: 26)
            bx += bw + 8
          }
        } else if row.primary is NSPopUpButton {
          row.primary.frame = NSRect(x: ctrlX, y: ry + 6, width: min(240, ctrlMaxW), height: 25)
        } else {
          row.primary.frame = NSRect(x: ctrlX, y: ry + 8, width: ctrlMaxW, height: 20)
        }
        ry += rowH
      }
      spec.card.frame = NSRect(x: startX, y: y, width: cardW, height: ry + 8)
      y += ry + 20
    }
    doc.frame = NSRect(x: 0, y: 0, width: w, height: max(bounds.height, y + 16))
  }

  @objc private func languageChanged(_ sender: NSPopUpButton) {
    if let raw = sender.selectedItem?.representedObject as? String { onAction?(.language(raw)) }
  }
  @objc private func clientAppearanceChanged(_ sender: NSPopUpButton) {
    if let raw = sender.selectedItem?.representedObject as? String { onAction?(.clientAppearance(raw)) }
  }
  @objc private func lightThemeChanged(_ sender: NSPopUpButton) {
    if let id = sender.selectedItem?.representedObject as? String { onAction?(.setLightTheme(id)) }
  }
  @objc private func darkThemeChanged(_ sender: NSPopUpButton) {
    if let id = sender.selectedItem?.representedObject as? String { onAction?(.setDarkTheme(id)) }
  }
  @objc private func buttonTapped(_ sender: NSButton) {
    if let action = buttonActions[sender] { onAction?(action) }
  }
}
