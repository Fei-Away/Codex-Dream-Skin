import AppKit
import CryptoKit
import DreamSkinCore
import ServiceManagement
import UniformTypeIdentifiers
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
  private enum CommunityRollbackRetention {
    case preserved(URL)
    case retainedInOperationRoot(URL)
    case unavailable

    var requiresOperationRoot: Bool {
      if case .retainedInOperationRoot = self { return true }
      return false
    }
  }

  private let fileManager = FileManager.default
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let menu = NSMenu()
  private var snapshot = StatusSnapshot()
  private var menuTracking = false
  private var statusRefreshRunning = false
  private var operationInFlight = false
  private var engineInstallInFlight = false
  private var pendingEngineUpgradeWhenCodexCloses = false
  private var themeRecoveryInFlight = false
  private var libraryWindow: ThemeLibraryWindowController?
  private var settingsWindow: ClientSettingsWindowController?
  private var libraryNotice = ""
  private var librarySelectionID: String?
  private var inWindowAppearanceSession: InWindowAppearanceSession?
  private var appearanceWorkspace: NativeAppearanceWorkspaceSession?
  private var appearanceWorkspaceThemeID: String?
  private var appearanceTool: AppearanceSettings?
  private var appearanceToolSession: NativeAppearanceWorkspaceSession?
  private var appearanceToolThemeID: String?
  private var pendingCommunityVersionID: String?
  private var communityBaselineThemeID = ""
  private var communityStageMessage = ""
  private var refreshTimer: Timer?
  private var refreshCadence: StatusRefreshCadence?
  private var pendingRefreshAfterCurrent = false
  private var pendingRefreshDeep = false
  private var workspaceObservers: [NSObjectProtocol] = []
  private var appWindowObservers: [NSObjectProtocol] = []
  private var stateDirectoryWatchSource: DispatchSourceFileSystemObject?
  private var themeDirectoryWatchSource: DispatchSourceFileSystemObject?
  private var lastStateDirectoryStamp: StateDirectoryStamp?
  private var pendingEventRefreshWorkItem: DispatchWorkItem?
  private var updateCheckTimer: Timer?
  private var appearanceObserver: NSKeyValueObservation?
  private var lastObservedDarkMode: Bool?
  private var availableUpdate: (version: String, releaseURL: String)?
  private var updateCheckInFlight = false
  private lazy var communityHTTP = BoundedCommunityHTTPClient(
    userAgent: "CodexDreamSkin/\(appVersion)"
  )
  private let requiredEngineRelativePaths = [
    "VERSION",
    "assets/dream-skin.css",
    "assets/portal-hero.png",
    "assets/renderer-inject.js",
    "assets/safe-css-policy.json",
    "assets/safe-css-validator.mjs",
    "assets/selectors.json",
    "assets/theme-package-validator.mjs",
    "assets/theme-preferences.mjs",
    "assets/appearance-presets.json",
    "assets/theme.json",
    "presets/preset-gothic-void-crusade/background.jpg",
    "presets/preset-gothic-void-crusade/theme.json",
    "scripts/apply-from-menubar-macos.sh",
    "scripts/apply-community-theme-macos.sh",
    "scripts/check-update-macos.sh",
    "scripts/common-macos.sh",
    "scripts/customize-theme-macos.sh",
    "scripts/doctor-macos.sh",
    "scripts/edit-appearance-macos.sh",
    "scripts/extract-theme-zip-macos.sh",
    "scripts/image-metadata.mjs",
    "scripts/import-theme-zip-macos.sh",
    "scripts/injector.mjs",
    "scripts/install-dream-skin-macos.sh",
    "scripts/load-image-theme-macos.sh",
    "scripts/localization-macos.sh",
    "scripts/pause-dream-skin-macos.sh",
    "scripts/publish-theme-import.mjs",
    "scripts/recover-theme-imports-macos.sh",
    "scripts/restore-dream-skin-macos.sh",
    "scripts/snapshot-active-theme-macos.sh",
    "scripts/snapshot-theme-zip.mjs",
    "scripts/stage-theme.mjs",
    "scripts/start-dream-skin-macos.sh",
    "scripts/status-dream-skin-macos.sh",
    "scripts/switch-theme-macos.sh",
    "scripts/theme-content-fingerprint.mjs",
    "scripts/theme-switch-lock-macos.sh",
    "scripts/theme-config.mjs",
    "scripts/validate-safe-css-file.mjs",
    "scripts/verify-dream-skin-macos.sh",
    "scripts/write-theme.mjs"
  ]

  private var homeURL: URL {
    fileManager.homeDirectoryForCurrentUser
  }

  private var installedEngineURL: URL {
    // Local development apps run their matching bundled engine without replacing
    // the user's installed engine. Theme and preference paths remain unchanged.
    if Bundle.main.object(forInfoDictionaryKey: "DreamSkinDevelopmentBuild") as? Bool == true,
       let bundledEngineURL {
      return bundledEngineURL
    }
    return homeURL.appendingPathComponent(".codex/codex-dream-skin-studio", isDirectory: true)
  }

  private var stateRootURL: URL {
    homeURL.appendingPathComponent(
      "Library/Application Support/CodexDreamSkinStudio",
      isDirectory: true
    )
  }

  private var themesURL: URL {
    stateRootURL.appendingPathComponent("themes", isDirectory: true)
  }

  private var imagesURL: URL {
    stateRootURL.appendingPathComponent("images", isDirectory: true)
  }

  private var bundledEngineURL: URL? {
    Bundle.main.resourceURL?.appendingPathComponent("engine", isDirectory: true)
  }

  private var appVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
  }

  private var selectedLanguage: DreamSkinLanguage {
    get { DreamSkinLanguage.stored() }
    set {
      UserDefaults.standard.set(newValue.rawValue, forKey: DreamSkinLanguage.defaultsKey)
      configureApplicationMenu()
    }
  }

  private var autoSwitchAppearance: Bool {
    get { UserDefaults.standard.bool(forKey: "DreamSkinAutoSwitchAppearance") }
    set { UserDefaults.standard.set(newValue, forKey: "DreamSkinAutoSwitchAppearance") }
  }

  private var autoSwitchLightThemeID: String {
    get { UserDefaults.standard.string(forKey: "DreamSkinAutoSwitchLightThemeID") ?? "" }
    set { UserDefaults.standard.set(newValue, forKey: "DreamSkinAutoSwitchLightThemeID") }
  }

  private var autoSwitchDarkThemeID: String {
    get { UserDefaults.standard.string(forKey: "DreamSkinAutoSwitchDarkThemeID") ?? "" }
    set { UserDefaults.standard.set(newValue, forKey: "DreamSkinAutoSwitchDarkThemeID") }
  }

  private var clientAppearance: String {
    get {
      let raw = UserDefaults.standard.string(forKey: "DreamSkinClientAppearance") ?? "system"
      return ["system", "light", "dark"].contains(raw) ? raw : "system"
    }
    set { UserDefaults.standard.set(newValue, forKey: "DreamSkinClientAppearance") }
  }

  private var autoDownloadUpdates: Bool {
    get {
      if UserDefaults.standard.object(forKey: "DreamSkinAutoDownloadUpdates") == nil { return true }
      return UserDefaults.standard.bool(forKey: "DreamSkinAutoDownloadUpdates")
    }
    set { UserDefaults.standard.set(newValue, forKey: "DreamSkinAutoDownloadUpdates") }
  }

  private lazy var updateManager: BackgroundUpdateManager = {
    let manager = BackgroundUpdateManager(stateRoot: stateRootURL)
    manager.onStateChanged = { [weak self] state in
      guard let self else { return }
      self.updateClientSettings()
      self.rebuildMenu()
      if case .ready(let version, _, _) = state {
        let readyKey = "lastNotifiedReadyUpdateVersion"
        if UserDefaults.standard.string(forKey: readyKey) != version {
          UserDefaults.standard.set(version, forKey: readyKey)
          self.postUpdateReadyNotification(version: version)
        }
      }
    }
    return manager
  }()

  private func applyClientAppearance() {
    switch clientAppearance {
    case "light": NSApp.appearance = NSAppearance(named: .aqua)
    case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
    default: NSApp.appearance = nil
    }
  }

  private var copy: DreamSkinCopy {
    DreamSkinCopy(language: selectedLanguage)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    applyClientAppearance()
    configureApplicationMenu()
    configureStatusItem()
    ensureUserDirectories()
    cleanupStalePrivateOperationDirectories()
    migrateLegacySwiftBarIfNeeded()
    installBundledEngineIfNeeded(force: false)
    installStatusRefreshObservers()
    refreshStatus(deep: true)
    updateRefreshCadence()
    UNUserNotificationCenter.current().delegate = self
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
      // Silent either way: an update banner is a courtesy, not something worth
      // nagging a user who declined notifications to re-enable.
    }
    updateCheckTimer = Timer.scheduledTimer(
      withTimeInterval: 24 * 60 * 60,
      repeats: true
    ) { [weak self] _ in
      Task { @MainActor [weak self] in self?.performBackgroundUpdateCheck() }
    }
    // Fire once shortly after launch instead of waiting a full day for the
    // first check.
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
      self?.performBackgroundUpdateCheck()
    }
    lastObservedDarkMode = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    appearanceObserver = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
      Task { @MainActor [weak self] in self?.handleSystemAppearanceChange() }
    }
    showThemeLibrary()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    showThemeLibrary()
    return true
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  func applicationWillTerminate(_ notification: Notification) {
    appearanceObserver?.invalidate()
    appearanceToolSession?.end()
    appearanceWorkspace?.end()
    inWindowAppearanceSession?.cancel()
    pendingEventRefreshWorkItem?.cancel()
    pendingEventRefreshWorkItem = nil
    stateDirectoryWatchSource?.cancel()
    stateDirectoryWatchSource = nil
    themeDirectoryWatchSource?.cancel()
    themeDirectoryWatchSource = nil
    for observer in workspaceObservers {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    workspaceObservers.removeAll()
    for observer in appWindowObservers {
      NotificationCenter.default.removeObserver(observer)
    }
    appWindowObservers.removeAll()
    refreshTimer?.invalidate()
    refreshTimer = nil
    refreshCadence = nil
    updateCheckTimer?.invalidate()
    communityHTTP.invalidate()
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if let tool = appearanceTool, tool.isOpen {
      tool.requestClose { accepted in sender.reply(toApplicationShouldTerminate: accepted) }
      return .terminateLater
    }
    guard !operationInFlight, !engineInstallInFlight, !themeRecoveryInFlight, !snapshot.busy else {
      showError(
        title: copy.text(.busyTitle),
        message: copy.text(.busyMessage)
      )
      return .terminateCancel
    }
    if let libraryWindow, libraryWindow.hasUnsavedAppearanceDraft {
      libraryWindow.confirmApplicationTermination { shouldTerminate in
        sender.reply(toApplicationShouldTerminate: shouldTerminate)
      }
      return .terminateLater
    }
    return .terminateNow
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard urls.count == 1,
          let versionID = CommunityThemeContract.versionID(from: urls[0]) else {
      showError(
        title: copy.text(.invalidLinkTitle),
        message: copy.text(.invalidLinkMessage)
      )
      return
    }
    beginCommunityThemeApply(versionID: versionID)
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    rebuildMenu()
    refreshStatus()
  }

  func menuWillOpen(_ menu: NSMenu) {
    menuTracking = true
  }

  func menuDidClose(_ menu: NSMenu) {
    menuTracking = false
    DispatchQueue.main.async { [weak self] in self?.rebuildMenu() }
  }

  private func configureApplicationMenu() {
    let chinese = copy.resolvedLanguage == .chinese
    let main = NSMenu()

    let applicationItem = NSMenuItem()
    let applicationMenu = NSMenu(title: "Dream Skin")
    let about = NSMenuItem(title: chinese ? "关于 Dream Skin" : "About Dream Skin",
                           action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    applicationMenu.addItem(about)
    applicationMenu.addItem(.separator())
    let settingsItem = NSMenuItem(title: chinese ? "设置…" : "Settings…",
                                  action: #selector(showClientSettings), keyEquivalent: ",")
    settingsItem.target = self
    applicationMenu.addItem(settingsItem)
    applicationMenu.addItem(.separator())
    applicationMenu.addItem(NSMenuItem(title: chinese ? "隐藏 Dream Skin" : "Hide Dream Skin",
      action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
    applicationMenu.addItem(.separator())
    let quitItem = NSMenuItem(title: chinese ? "退出 Dream Skin" : "Quit Dream Skin",
                              action: #selector(quit), keyEquivalent: "q")
    quitItem.target = self
    applicationMenu.addItem(quitItem)
    applicationItem.submenu = applicationMenu
    main.addItem(applicationItem)

    let fileItem = NSMenuItem()
    let fileMenu = NSMenu(title: chinese ? "文件" : "File")
    let importZipMenu = NSMenuItem(title: chinese ? "导入主题包 (.zip)…" : "Import Theme ZIP…",
                                   action: #selector(chooseThemeArchive), keyEquivalent: "o")
    importZipMenu.target = self
    fileMenu.addItem(importZipMenu)
    let importImgMenu = NSMenuItem(title: chinese ? "从图片新建主题…" : "New Theme from Image…",
                                   action: #selector(newThemeFromImageSaveOnly), keyEquivalent: "n")
    importImgMenu.keyEquivalentModifierMask = [.command, .shift]
    importImgMenu.target = self
    fileMenu.addItem(importImgMenu)
    fileMenu.addItem(.separator())
    let saveAppearanceMenu = NSMenuItem(title: chinese ? "保存外观修改" : "Save Appearance",
                                        action: #selector(menuSaveAppearance), keyEquivalent: "s")
    saveAppearanceMenu.target = self
    fileMenu.addItem(saveAppearanceMenu)
    fileMenu.addItem(.separator())
    let exportMenu = NSMenuItem(title: chinese ? "导出所选主题 (.zip)…" : "Export Selected Theme…",
                                action: #selector(menuExportSelectedTheme), keyEquivalent: "e")
    exportMenu.keyEquivalentModifierMask = [.command, .shift]
    exportMenu.target = self
    fileMenu.addItem(exportMenu)
    let openFolderMenu = NSMenuItem(title: chinese ? "打开主题文件夹" : "Open Themes Folder",
                                    action: #selector(openThemesFolder), keyEquivalent: "")
    openFolderMenu.target = self
    fileMenu.addItem(openFolderMenu)
    fileMenu.addItem(.separator())
    fileMenu.addItem(NSMenuItem(title: chinese ? "关闭窗口" : "Close Window",
      action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
    fileItem.submenu = fileMenu
    main.addItem(fileItem)

    let editItem = NSMenuItem()
    let editMenu = NSMenu(title: chinese ? "编辑" : "Edit")
    for (english, translated, action, key) in [
      ("Undo", "撤销", "undo:", "z"), ("Cut", "剪切", "cut:", "x"),
      ("Copy", "复制", "copy:", "c"), ("Paste", "粘贴", "paste:", "v"),
      ("Select All", "全选", "selectAll:", "a")
    ] {
      editMenu.addItem(NSMenuItem(title: chinese ? translated : english,
                                  action: Selector(action), keyEquivalent: key))
    }
    editItem.submenu = editMenu
    main.addItem(editItem)

    let themeItem = NSMenuItem()
    let themeMenu = NSMenu(title: chinese ? "主题" : "Theme")
    let applyMenu = NSMenuItem(title: chinese ? "应用所选主题" : "Apply Selected Theme",
                               action: #selector(menuApplySelectedTheme), keyEquivalent: "\r")
    applyMenu.target = self
    themeMenu.addItem(applyMenu)
    let appearanceMenu = NSMenuItem(title: chinese ? "外观与方案" : "Appearance & Profiles",
                                    action: #selector(menuOpenSelectedAppearance), keyEquivalent: "e")
    appearanceMenu.target = self
    themeMenu.addItem(appearanceMenu)
    let toolMenu = NSMenuItem(title: chinese ? "独立外观工具窗…" : "Appearance Tool Window…",
                             action: #selector(editAppearance), keyEquivalent: "")
    toolMenu.target = self
    themeMenu.addItem(toolMenu)
    let codexEditMenu = NSMenuItem(title: chinese ? "在 Codex 中点选调试…" : "Edit in Codex…",
                                   action: #selector(menuEditInCodex), keyEquivalent: "")
    codexEditMenu.target = self
    themeMenu.addItem(codexEditMenu)
    let quickLookMenu = NSMenuItem(title: chinese ? "放大预览壁纸" : "Quick Look Wallpaper",
                                   action: #selector(triggerLibraryQuickLook), keyEquivalent: "")
    quickLookMenu.target = self
    themeMenu.addItem(quickLookMenu)
    themeMenu.addItem(.separator())
    let renameMenu = NSMenuItem(title: chinese ? "重命名主题…" : "Rename Theme…",
                                action: #selector(menuRenameSelectedTheme), keyEquivalent: "")
    renameMenu.target = self
    themeMenu.addItem(renameMenu)
    let revealMenu = NSMenuItem(title: chinese ? "在访达中显示" : "Show in Finder",
                                action: #selector(menuRevealSelectedTheme), keyEquivalent: "r")
    revealMenu.keyEquivalentModifierMask = [.command, .shift]
    revealMenu.target = self
    themeMenu.addItem(revealMenu)
    themeMenu.addItem(.separator())
    let deleteMenu = NSMenuItem(title: chinese ? "移到废纸篓…" : "Move to Trash…",
                                action: #selector(menuDeleteSelectedTheme), keyEquivalent: "\u{08}")
    deleteMenu.target = self
    themeMenu.addItem(deleteMenu)
    themeItem.submenu = themeMenu
    main.addItem(themeItem)

    let viewItem = NSMenuItem()
    let viewMenu = NSMenu(title: chinese ? "显示" : "View")
    let myThemesMenu = NSMenuItem(title: chinese ? "我的主题" : "My Themes",
                                  action: #selector(menuShowMyThemes), keyEquivalent: "1")
    myThemesMenu.target = self
    viewMenu.addItem(myThemesMenu)
    viewMenu.addItem(.separator())
    let galleryMenu = NSMenuItem(title: chinese ? "主题广场 ↗" : "Theme Gallery ↗",
                                 action: #selector(openThemeGallery), keyEquivalent: "")
    galleryMenu.target = self
    viewMenu.addItem(galleryMenu)
    let studioMenu = NSMenuItem(title: chinese ? "在线 Studio ↗" : "Online Studio ↗",
                                action: #selector(openOnlineStudio), keyEquivalent: "")
    studioMenu.target = self
    viewMenu.addItem(studioMenu)
    viewMenu.addItem(.separator())
    let findMenu = NSMenuItem(title: chinese ? "搜索主题…" : "Search Themes…",
                              action: #selector(focusLibrarySearch), keyEquivalent: "f")
    findMenu.target = self
    viewMenu.addItem(findMenu)
    viewItem.submenu = viewMenu
    main.addItem(viewItem)

    let windowItem = NSMenuItem()
    let windowMenu = NSMenu(title: chinese ? "窗口" : "Window")
    let libraryItem = NSMenuItem(title: chinese ? "主题库" : "Theme Library",
                                 action: #selector(showThemeLibrary), keyEquivalent: "")
    libraryItem.target = self
    windowMenu.addItem(libraryItem)
    windowMenu.addItem(NSMenuItem(title: chinese ? "最小化" : "Minimize",
      action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
    windowItem.submenu = windowMenu
    main.addItem(windowItem)

    NSApp.mainMenu = main
    NSApp.windowsMenu = windowMenu
  }

  private func configureStatusItem() {
    menu.delegate = self
    menu.autoenablesItems = false
    statusItem.menu = menu
    guard let button = statusItem.button else { return }
    // 菜单栏模板剪影：与 dreamskin.cc favicon 同源的品牌 mark
    // （圆角方描边 + 墨色对角半区）。模板图仅黑 + 透明，青点在
    // 此尺寸下省略，避免糊成噪点。
    let mark = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
      let inset = rect.insetBy(dx: 1, dy: 1)
      let rounded = NSBezierPath(roundedRect: inset, xRadius: 5.2, yRadius: 5.2)
      NSColor.black.setStroke()
      rounded.lineWidth = 1.4
      rounded.stroke()
      NSGraphicsContext.current?.saveGraphicsState()
      rounded.addClip()
      let diagonal = NSBezierPath()
      diagonal.move(to: NSPoint(x: inset.minX, y: inset.maxY))
      diagonal.line(to: NSPoint(x: inset.maxX, y: inset.minY))
      diagonal.line(to: NSPoint(x: inset.maxX, y: inset.maxY))
      diagonal.close()
      NSColor.black.setFill()
      diagonal.fill()
      NSGraphicsContext.current?.restoreGraphicsState()
      return true
    }
    mark.isTemplate = true
    mark.accessibilityDescription = "Codex Dream Skin"
    button.image = mark
    button.toolTip = "Codex Dream Skin"
    rebuildMenu()
  }

  private func ensureUserDirectories() {
    for directory in [stateRootURL, themesURL, imagesURL] {
      do {
        try fileManager.createDirectory(
          at: directory,
          withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700]
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
      } catch {
        showError(title: copy.text(.prepareDirectoryTitle), message: error.localizedDescription)
        break
      }
    }
  }

  private func cleanupStalePrivateOperationDirectories() {
    let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
    let allowedPrefixes = [".community-apply-", ".theme-switch.", ".theme-import-work."]
    let rootPath = stateRootURL.standardizedFileURL.path + "/"
    guard let entries = try? fileManager.contentsOfDirectory(
      at: stateRootURL,
      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
      options: []
    ) else { return }

    for entry in entries {
      let name = entry.lastPathComponent
      guard name != ".theme-switch.lock",
            allowedPrefixes.contains(where: name.hasPrefix),
            entry.standardizedFileURL.path.hasPrefix(rootPath),
            let values = try? entry.resourceValues(
              forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]
            ),
            values.isDirectory == true,
            values.isSymbolicLink != true,
            let modified = values.contentModificationDate,
            modified < cutoff else { continue }
      if name.hasPrefix(".community-apply-"),
         (try? CommunityRecovery.validatedRollbackSnapshot(
           operationRoot: entry,
           stateRoot: stateRootURL,
           fileManager: fileManager
         )) != nil {
        continue
      }
      do {
        try fileManager.removeItem(at: entry)
      } catch {
        NSLog("[DreamSkin] stale private operation cleanup failed for %@: %@", name, error.localizedDescription)
      }
    }
  }

  private func rebuildMenu() {
    updateThemeLibrary()
    updateClientSettings()
    // Status polling must not replace an NSMenu custom view during slider tracking.
    guard !menuTracking else { return }
    menu.removeAllItems()
    addActionItem(copy.resolvedLanguage == .chinese ? "打开主题库…" : "Open Theme Library…",
                  action: #selector(showThemeLibrary))
    menu.addItem(.separator())
    addDisabledItem(copy.statusTitle(session: snapshot.session, operation: snapshot.operation))
    if !snapshot.appliedThemeName.isEmpty && snapshot.session == "active" {
      addDisabledItem(copy.format(.appliedTheme, cleanMenuText(snapshot.appliedThemeName)))
    }
    if !snapshot.themeName.isEmpty && snapshot.themeName != snapshot.appliedThemeName {
      addDisabledItem(copy.format(.selectedThemePending, cleanMenuText(snapshot.themeName)))
    } else if snapshot.appliedThemeName.isEmpty && !snapshot.themeName.isEmpty {
      addDisabledItem(copy.format(.selectedTheme, cleanMenuText(snapshot.themeName)))
    }
    addDisabledItem(copy.text(snapshot.codexRunning ? .codexOpen : .codexClosed))
    if !snapshot.operationMessage.isEmpty {
      addDisabledItem(cleanMenuText(snapshot.operationMessage))
    }
    if !communityStageMessage.isEmpty {
      addDisabledItem(cleanMenuText(communityStageMessage))
    }
    addDisabledItem(copy.format(.version, appVersion))

    menu.addItem(.separator())
    if let availableUpdate {
      addActionItem(
        copy.format(.newVersion, availableUpdate.version),
        action: #selector(openAvailableUpdate)
      )
      menu.addItem(.separator())
    }
    let busy = operationInFlight || engineInstallInFlight || themeRecoveryInFlight || snapshot.busy
    let needsEngineInstall = engineNeedsInstall()

    let applyTitle: String
    switch snapshot.session {
    case "active": applyTitle = copy.text(.reapply)
    case "stale", "unknown": applyTitle = copy.text(.repairApply)
    default: applyTitle = copy.text(.apply)
    }
    addActionItem(applyTitle, action: #selector(applySkin), enabled: !busy)
    if snapshot.session == "active" || snapshot.session == "applying" {
      addActionItem(copy.text(.pause), action: #selector(pauseSkin), enabled: !busy)
    }
    addActionItem(copy.text(.openChatGPT), action: #selector(openCodex), enabled: !busy)

    menu.addItem(.separator())
    addThemeMenu(enabled: !busy)
    addLinksMenu()

    menu.addItem(.separator())
    addLanguageMenu()
    let loginItem = addActionItem(copy.text(.loginAtStartup), action: #selector(toggleLoginItem))
    loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    addMaintenanceMenu(enabled: !busy, needsEngineInstall: needsEngineInstall)

    menu.addItem(.separator())
    addActionItem(copy.text(.quit), action: #selector(quit), enabled: !busy)
  }

  @objc private func showThemeLibrary() {
    if libraryWindow == nil {
      let controller = ThemeLibraryWindowController(themesRoot: themesURL) { [weak self] action in
        self?.handleLibraryAction(action)
      }
      controller.appearanceHost = self
      controller.onSettingsAction = { [weak self] action in
        self?.handleClientSettingsAction(action)
      }
      libraryWindow = controller
    }
    updateThemeLibrary()
    libraryWindow?.showWindow(nil)
    libraryWindow?.window?.makeKeyAndOrderFront(nil)
    activateForUserInteraction()
    updateRefreshCadence()
    scheduleEventDrivenStatusRefresh(deep: true)
  }

  @objc private func focusLibrarySearch() {
    showThemeLibrary()
    libraryWindow?.focusSearch()
  }

  @objc private func menuShowMyThemes() {
    showThemeLibrary()
    libraryWindow?.showMyThemesSection()
  }

  @objc private func menuShowDiscover() {
    showThemeLibrary()
    libraryWindow?.showDiscoverSectionFromMenu()
  }

  @objc private func menuApplySelectedTheme() {
    libraryWindow?.applySelectedFromMenu()
  }

  @objc private func menuOpenSelectedAppearance() {
    showThemeLibrary()
    libraryWindow?.openAppearanceForSelectedOrConfigured()
  }

  @objc private func menuSaveAppearance() {
    libraryWindow?.saveAppearanceFromMenu()
  }

  @objc private func menuEditInCodex() {
    libraryWindow?.openEditInCodexFromMenu()
  }

  @objc private func menuRenameSelectedTheme() {
    libraryWindow?.renameSelectedFromMenu()
  }

  @objc private func menuExportSelectedTheme() {
    libraryWindow?.exportSelectedFromMenu()
  }

  @objc private func menuRevealSelectedTheme() {
    libraryWindow?.revealSelectedFromMenu()
  }

  @objc private func menuDeleteSelectedTheme() {
    libraryWindow?.deleteSelectedFromMenu()
  }

  @objc private func openActiveThemeAppearanceInLibrary() {
    showThemeLibrary()
    if let active = activeAppearanceTheme()?.id {
      libraryWindow?.openAppearanceInWindow(for: active)
    } else {
      libraryWindow?.openAppearanceForSelectedOrConfigured()
    }
  }

  @objc private func triggerLibraryQuickLook() {
    libraryWindow?.openQuickLookForSelected()
  }

  @objc private func newThemeFromImageSaveOnly() {
    pickBackgroundImage(saveOnly: true)
  }

  private func updateThemeLibrary() {
    guard let libraryWindow else { return }
    libraryWindow.update(themes: savedThemes(), snapshot: snapshot,
                         busy: operationInFlight || engineInstallInFlight || themeRecoveryInFlight || snapshot.busy,
                         chinese: copy.resolvedLanguage == .chinese,
                         notice: communityStageMessage.isEmpty ? libraryNotice : communityStageMessage,
                         selectID: librarySelectionID)
    librarySelectionID = nil
    updateClientSettings()
  }

  private func handleLibraryAction(_ action: ThemeLibraryWindowController.Action) {
    switch action {
    case .openThemesFolder: openThemesFolder(); return
    case .openGallery: openThemeGallery(); return
    case .openGalleryPopular:
      if let url = URL(string: "https://dreamskin.cc/gallery?sort=popular") { NSWorkspace.shared.open(url) }
      return
    case .openGalleryRecent:
      if let url = URL(string: "https://dreamskin.cc/gallery?sort=recent") { NSWorkspace.shared.open(url) }
      return
    case .openStudio: openOnlineStudio(); return
    case .openThemeSource(let url):
      if let safe = SavedThemeOption.validatedCommunityURL(url.absoluteString) { NSWorkspace.shared.open(safe) }
      return
    case .revealInFinder(let id):
      revealThemeInFinder(id: id); return
    case .settings: showClientSettings(); return
    default: break
    }
    guard !operationInFlight, !engineInstallInFlight, !themeRecoveryInFlight, !snapshot.busy else { return }
    libraryNotice = ""
    switch action {
    case .apply(let id):
      libraryWindow?.showMyThemesSection()
      switchTheme(id: id)
    case .importZIP: chooseThemeArchive()
    case .importZIPFile(let url): importThemeArchive(url)
    case .chooseBackground: pickBackgroundImage(saveOnly: true)
    case .importImageFile(let url): importBackgroundImage(url, saveOnly: true)
    case .appearance: editAppearance()
    case .editInCodex:
      startUnifiedPartPickingInCodex()
    case .delete(let id): deleteTheme(id: id)
    case .rename(let id, let newName): renameTheme(id: id, to: newName)
    case .exportZIP(let id): exportThemeArchive(id: id, openStudioAfter: false)
    case .exportAndSubmitToStudio(let id): exportThemeArchive(id: id, openStudioAfter: true)
    case .pause:
      libraryWindow?.showMyThemesSection()
      pauseSkin()
    case .openCodex: openCodex()
    case .recoverCurrentTheme: recoverCurrentThemeToLibrary()
    case .openThemesFolder, .openGallery, .openGalleryPopular, .openGalleryRecent,
         .openStudio, .openThemeSource, .revealInFinder, .settings: break
    }
  }

  @objc private func showClientSettings() {
    showThemeLibrary()
    updateClientSettings()
    libraryWindow?.showSettingsSection()
  }

  private func updateClientSettings() {
    let choices = savedThemes().map { ClientSettingsWindowController.ThemeChoice(id: $0.id, name: $0.name) }
    var dlProgress: Double? = nil
    var verifying = false
    var readyVer = ""
    var updateErr = ""
    switch updateManager.state {
    case .idle, .installing: break
    case .downloading(_, let p): dlProgress = p
    case .verifying: verifying = true
    case .ready(let v, _, _): readyVer = v
    case .failed(_, let msg): updateErr = msg
    }
    let state = ClientSettingsWindowController.State(
      chinese: copy.resolvedLanguage == .chinese,
      language: selectedLanguage.rawValue,
      clientAppearance: clientAppearance,
      loginEnabled: SMAppService.mainApp.status == .enabled,
      busy: operationInFlight || engineInstallInFlight || themeRecoveryInFlight || snapshot.busy,
      checkingUpdates: updateCheckInFlight,
      needsEngineInstall: engineNeedsInstall(),
      hasLegacyMenu: !legacyPluginURLs().isEmpty,
      version: appVersion,
      availableUpdate: availableUpdate?.version ?? "",
      autoDownloadUpdates: autoDownloadUpdates,
      updateDownloadProgress: dlProgress,
      updateVerifying: verifying,
      readyUpdateVersion: readyVer,
      updateErrorMessage: updateErr,
      autoSwitchAppearance: autoSwitchAppearance,
      lightThemeID: autoSwitchLightThemeID,
      darkThemeID: autoSwitchDarkThemeID,
      themes: choices
    )
    settingsWindow?.update(state)
    libraryWindow?.updateSettings(state)
  }

  private func handleClientSettingsAction(_ action: ClientSettingsWindowController.Action) {
    switch action {
    case .language(let raw):
      guard let language = DreamSkinLanguage(rawValue: raw) else { return }
      selectedLanguage = language
      communityStageMessage = ""
      refreshStatus()
      rebuildMenu()
    case .clientAppearance(let raw):
      guard ["system", "light", "dark"].contains(raw) else { return }
      clientAppearance = raw
      applyClientAppearance()
      updateClientSettings()
    case .loginAtStartup: toggleLoginItem(); updateClientSettings()
    case .toggleAutoDownloadUpdates:
      autoDownloadUpdates.toggle()
      updateClientSettings()
      if autoDownloadUpdates, let pending = availableUpdate?.version {
        updateManager.prepareUpdateInBackground(rawVersion: pending)
      }
    case .installReadyUpdate:
      installReadyUpdateWithDraftGuard()
    case .toggleAutoSwitchAppearance:
      autoSwitchAppearance.toggle()
      updateClientSettings()
      if autoSwitchAppearance { handleSystemAppearanceChange(force: true) }
    case .setLightTheme(let id):
      autoSwitchLightThemeID = id
      updateClientSettings()
      if autoSwitchAppearance { handleSystemAppearanceChange(force: true) }
    case .setDarkTheme(let id):
      autoSwitchDarkThemeID = id
      updateClientSettings()
      if autoSwitchAppearance { handleSystemAppearanceChange(force: true) }
    case .openThemes: openThemesFolder()
    case .openImages: openImagesFolder()
    case .openWebsite: openDreamSkinWebsite()
    case .checkUpdates:
      guard !operationInFlight, !updateCheckInFlight else { return }
      checkForUpdates()
    case .installEngine, .restoreUninstall, .disableLegacyMenu:
      guard !operationInFlight, !engineInstallInFlight, !themeRecoveryInFlight, !snapshot.busy else { return }
      switch action {
      case .installEngine: reinstallEngine()
      case .restoreUninstall: restoreAndUninstall()
      case .disableLegacyMenu: disableLegacySwiftBarFromMenu()
      default: break
      }
    }
  }

  private func handleSystemAppearanceChange(force: Bool = false) {
    let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    if !force && lastObservedDarkMode == isDark { return }
    lastObservedDarkMode = isDark
    guard autoSwitchAppearance, !operationInFlight, !engineInstallInFlight,
          !themeRecoveryInFlight, !snapshot.busy, snapshot.session == "active" else { return }
    let targetID = isDark ? autoSwitchDarkThemeID : autoSwitchLightThemeID
    guard !targetID.isEmpty, targetID != snapshot.themeID,
          appearanceWorkspace == nil,
          savedThemes().contains(where: { $0.id == targetID }) else { return }
    switchTheme(id: targetID)
  }

  private func startUnifiedPartPickingInCodex() {
    let targetID = snapshot.appliedThemeID.isEmpty ? activeAppearanceTheme()?.id ?? "" : snapshot.appliedThemeID
    guard !targetID.isEmpty else { return }
    showThemeLibrary()
    libraryWindow?.startPartPickingInCodex(for: targetID)
  }

  private func editAppearanceInCodex() {
    guard snapshot.isReadyForCommunityApply,
          let theme = activeAppearanceTheme(), theme.id == snapshot.appliedThemeID,
          let script = installedScript(named: "edit-appearance-macos.sh") else { return }
    let chinese = copy.resolvedLanguage == .chinese
    do {
      var session = try InMemoryAppearanceEdit(url: transparencyPreferencesURL, themeID: theme.id,
                                             presets: appearancePresets())
      var saved = false
      let editor = InWindowAppearanceSession(script: script, themeID: theme.id, entry: session.initialDraft,
                                           language: chinese ? "zh" : "en") { [weak self] entry in
        guard let self, self.activeAppearanceTheme()?.id == theme.id,
              self.snapshot.isReadyForCommunityApply, self.snapshot.appliedThemeID == theme.id else {
          throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged
        }
        try session.save(entry)
        saved = true
      } onFinish: { [weak self] error in
        guard let self else { return }
        self.inWindowAppearanceSession = nil
        self.operationInFlight = false
        self.libraryNotice = error ?? (saved
          ? (chinese ? "外观已保存。" : "Appearance saved.")
          : (chinese ? "已结束窗口内调整。" : "In-window editing ended."))
        self.refreshStatus()
        self.rebuildMenu()
      }
      operationInFlight = true
      libraryNotice = chinese ? "正在 Codex 中调整，请在编辑面板保存或取消。"
        : "Editing in Codex. Save or cancel in the editing panel."
      inWindowAppearanceSession = editor
      rebuildMenu()
      try editor.start()
      reactivateCodexBeforeTransaction()
    } catch {
      inWindowAppearanceSession = nil
      operationInFlight = false
      libraryNotice = chinese ? "无法开始窗口内调整。请确认主题已应用后重试。"
        : "Could not start in-window editing. Apply the theme and try again."
      rebuildMenu()
    }
  }

  private func addThemeMenu(enabled: Bool) {
    let root = NSMenuItem(title: copy.text(.themeMenu), action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: copy.text(.themeMenu))
    submenu.autoenablesItems = false
    addActionItem(copy.text(.changeBackground), action: #selector(chooseBackgroundImage), enabled: enabled, to: submenu)
    addActionItem(copy.text(.importZip), action: #selector(chooseThemeArchive), enabled: enabled, to: submenu)
    addSavedThemesMenu(enabled: enabled, to: submenu)
    addDeleteThemesMenu(enabled: enabled, to: submenu)
    submenu.addItem(.separator())
    addActionItem(copy.resolvedLanguage == .chinese ? "外观与方案…" : "Appearance & Profiles…",
                  action: #selector(openActiveThemeAppearanceInLibrary), enabled: enabled, to: submenu)
    addActionItem(copy.resolvedLanguage == .chinese ? "独立外观工具窗…" : "Appearance Tool Window…",
                  action: #selector(editAppearance), enabled: enabled || appearanceTool != nil, to: submenu)
    submenu.addItem(.separator())
    addActionItem(copy.text(.openThemes), action: #selector(openThemesFolder), to: submenu)
    addActionItem(copy.text(.openImages), action: #selector(openImagesFolder), to: submenu)
    root.submenu = submenu
    menu.addItem(root)
  }

  private var transparencyPreferencesURL: URL {
    stateRootURL.appendingPathComponent("theme-preferences.json")
  }

  private func activeAppearanceTheme() -> (id: String, authored: ThemeTransparencyPreferences.Entry)? {
    let url = stateRootURL.appendingPathComponent("theme/theme.json")
    guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? handle.close() }
    guard let data = try? handle.read(upToCount: 1_048_577), data.count <= 1_048_576,
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let id = object["id"] as? String, !id.isEmpty else { return nil }
    let colors = object["colors"] as? [String: Any]
    return (id, .init(transparency: Double(authoredThemeTransparency(panel: colors?["panel"] as? String))))
  }

  private func appearancePresets() -> [ThemeTransparencyPreferences.AppearancePreset: ThemeTransparencyPreferences.Entry] {
    for engine in [bundledEngineURL, installedEngineURL].compactMap({ $0 }) {
      let url = engine.appendingPathComponent("assets/appearance-presets.json")
      if let presets = try? ThemeTransparencyPreferences.readAppearancePresets(from: url) { return presets }
    }
    return [:]
  }

  @MainActor
  @objc private func editAppearance() {
    if let tool = appearanceTool, tool.isOpen {
      tool.toolWindow?.makeKeyAndOrderFront(nil)
      activateForUserInteraction()
      return
    }
    guard !operationInFlight, !engineInstallInFlight, !themeRecoveryInFlight, !snapshot.busy,
          let theme = activeAppearanceTheme() else { return }
    // Resolve the existing inline draft before handing the renderer to a second editor.
    if let libraryWindow, libraryWindow.isEditingAppearance {
      libraryWindow.leaveAppearanceForToolWindow { [weak self] in self?.editAppearance() }
      return
    }
    let chinese = copy.resolvedLanguage == .chinese
    let presets = appearancePresets()
    let initialOfflineReason = appearancePreviewUnavailableReason(for: theme.id, chinese: chinese)
    let live = initialOfflineReason == nil
    do {
      func makeSession() throws -> NativeAppearanceWorkspaceSession {
        let offlineReason = self.appearancePreviewUnavailableReason(for: theme.id, chinese: chinese)
        let factory: NativeAppearanceWorkspaceSession.TransportFactory?
        if offlineReason == nil || self.appearanceEngineUnavailableReason(chinese: chinese) == nil,
           let script = installedScript(named: "edit-appearance-macos.sh") {
          factory = { entry, save, finish in
            InWindowAppearanceSession(script: script, themeID: theme.id, entry: entry,
              language: chinese ? "zh" : "en", nativeControls: true, onSave: save, onFinish: finish)
          }
        } else { factory = nil }
        return try NativeAppearanceWorkspaceSession(url: transparencyPreferencesURL, themeID: theme.id,
          presets: presets, validateTarget: { [weak self] in
            guard let self, self.savedThemes().contains(where: { $0.id == theme.id }) else {
              throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged
            }
          }, makeTransport: factory, livePreviewEnabled: offlineReason == nil && factory != nil)
      }
      let session = try makeSession()
      appearanceToolSession = session
      appearanceToolThemeID = theme.id
      let editor = AppearanceSettings(draft: session.initialDraft, authored: theme.authored,
        presets: presets, profiles: session.initialProfiles, chinese: chinese, preview: { [weak self] entry in
          guard let self, let session = self.appearanceToolSession else { throw CocoaError(.userCancelled) }
          do {
            if session.supportsLivePreview && !session.isPreviewConnected {
              self.reactivateCodexBeforeTransaction()
            }
            try session.preview(entry)
            self.appearanceTool?.updateConnectionStatus(session.isPreviewConnected ? .live : .offline)
          } catch {
            self.appearanceTool?.updateConnectionStatus(.disconnected(chinese
              ? "预览连接已断开，草稿已保留。" : "Preview disconnected. Your draft is kept."))
            throw error
          }
        }, save: { [weak self] entry, profiles in
          guard let self, let session = self.appearanceToolSession else { throw CocoaError(.userCancelled) }
          try session.save(entry, profiles: profiles)
        })
      editor.onPreviewAsync = { [weak self] entry, completion in
        guard let self, let workspace = self.appearanceToolSession else {
          completion(.failure(CocoaError(.userCancelled))); return
        }
        if workspace.supportsLivePreview && !workspace.isPreviewConnected && !workspace.isPreviewPending {
          self.ensureCodexVisibleForPreview(forceActivate: workspace.previewFailure != nil)
        }
        workspace.previewAsync(entry) { [weak self] result in
          if case .success = result {
            self?.appearanceTool?.updateConnectionStatus(workspace.isPreviewConnected ? .live : .offline)
          }
          completion(result)
        }
      }
      appearanceTool = editor
      editor.onOpenCodex = { [weak self] in self?.openCodexFromAppearanceTool() }
      editor.updateOfflineContext(initialOfflineReason,
                                  canOpenCodex: !snapshot.codexRunning)
      operationInFlight = true
      editor.showToolWindow(.init(themeName: snapshot.themeName,
        connectionStatus: live ? .reconnecting : .offline, onReload: { [weak self] in
          guard let self else { throw CocoaError(.userCancelled) }
          let next = try makeSession()
          self.appearanceToolSession?.end()
          self.appearanceToolSession = next
          return .init(draft: next.initialDraft, profiles: next.initialProfiles,
                       connectionStatus: self.appearancePreviewUnavailableReason(for: theme.id, chinese: chinese) == nil ? .reconnecting : .offline)
        }, onClose: { [weak self] _ in
          guard let self else { return }
          self.appearanceToolSession?.end()
          self.appearanceToolSession = nil
          self.appearanceTool = nil
          self.appearanceToolThemeID = nil
          self.operationInFlight = false
          self.refreshStatus()
          self.rebuildMenu()
        }))
      rebuildMenu()
      activateForUserInteraction()
    } catch {
      appearanceToolSession?.end()
      appearanceToolSession = nil
      appearanceTool = nil
      appearanceToolThemeID = nil
      operationInFlight = false
      showError(title: chinese ? "无法打开外观工具窗" : "Could not open appearance tool",
                message: chinese ? "请检查当前主题和本地设置后重试。" : "Check the current theme and local settings, then retry.")
    }
  }

  private func addLinksMenu() {
    let root = NSMenuItem(title: copy.text(.linksMenu), action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: copy.text(.linksMenu))
    submenu.autoenablesItems = false
    addActionItem(copy.text(.gallery), action: #selector(openThemeGallery), to: submenu)
    addActionItem(copy.text(.studio), action: #selector(openOnlineStudio), to: submenu)
    addActionItem(copy.text(.openSite), action: #selector(openDreamSkinWebsite), to: submenu)
    root.submenu = submenu
    menu.addItem(root)
  }

  private func addMaintenanceMenu(enabled: Bool, needsEngineInstall: Bool) {
    let root = NSMenuItem(title: copy.text(.maintenanceMenu), action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: copy.text(.maintenanceMenu))
    submenu.autoenablesItems = false
    if engineInstallInFlight {
      addDisabledItem(copy.text(.installingEngine), to: submenu)
    } else {
      addActionItem(
        copy.text(needsEngineInstall ? .installEngine : .repairEngine),
        action: #selector(reinstallEngine),
        enabled: enabled,
        to: submenu
      )
    }
    addActionItem(
      copy.text(.checkUpdate),
      action: #selector(checkForUpdates),
      enabled: !operationInFlight && !updateCheckInFlight,
      to: submenu
    )
    if !legacyPluginURLs().isEmpty {
      addActionItem(copy.text(.disableSwiftBar), action: #selector(disableLegacySwiftBarFromMenu), to: submenu)
    }
    submenu.addItem(.separator())
    addActionItem(
      copy.text(.restoreUninstall),
      action: #selector(restoreAndUninstall),
      enabled: enabled,
      to: submenu
    )
    root.submenu = submenu
    menu.addItem(root)
  }

  private func addLanguageMenu() {
    let root = NSMenuItem(title: copy.text(.languageMenu), action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: copy.text(.languageMenu))
    submenu.autoenablesItems = false
    for language in DreamSkinLanguage.allCases {
      let item = addActionItem(
        language.displayName,
        action: #selector(selectLanguage(_:)),
        to: submenu
      )
      item.representedObject = language.rawValue
      item.state = language == selectedLanguage ? .on : .off
    }
    root.submenu = submenu
    menu.addItem(root)
  }

  @objc private func selectLanguage(_ sender: NSMenuItem) {
    guard let raw = sender.representedObject as? String,
          let language = DreamSkinLanguage(rawValue: raw) else { return }
    selectedLanguage = language
    communityStageMessage = ""
    refreshStatus()
    rebuildMenu()
  }

  @discardableResult
  private func addActionItem(
    _ title: String,
    action: Selector,
    enabled: Bool = true,
    to destination: NSMenu? = nil
  ) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    item.isEnabled = enabled
    (destination ?? menu).addItem(item)
    return item
  }

  private func addDisabledItem(_ title: String, to destination: NSMenu? = nil) {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    (destination ?? menu).addItem(item)
  }

  private func addSavedThemesMenu(enabled: Bool, to destination: NSMenu? = nil) {
    let root = NSMenuItem(title: copy.text(.savedThemes), action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: copy.text(.savedThemes))
    submenu.autoenablesItems = false
    let themes = savedThemes()
    if themes.isEmpty {
      addDisabledItem(copy.text(.noSavedThemes), to: submenu)
    } else {
      for theme in themes {
        let item = addActionItem(
          theme.name,
          action: #selector(switchSavedTheme(_:)),
          enabled: enabled,
          to: submenu
        )
        item.representedObject = theme.id
        if theme.id == snapshot.themeID {
          item.state = .on
        }
      }
    }
    root.submenu = submenu
    (destination ?? menu).addItem(root)
  }

  private func addDeleteThemesMenu(enabled: Bool, to destination: NSMenu) {
    let chinese = copy.resolvedLanguage == .chinese
    let title = chinese ? "删除已保存主题…" : "Delete saved theme…"
    let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: title)
    submenu.autoenablesItems = false
    let themes = savedThemes()
    if themes.isEmpty {
      addDisabledItem(copy.text(.noSavedThemes), to: submenu)
    } else {
      let activeID = activeAppearanceTheme()?.id ?? snapshot.themeID
      for theme in themes {
        let active = theme.id.caseInsensitiveCompare(activeID) == .orderedSame
          || theme.id.caseInsensitiveCompare(snapshot.themeID) == .orderedSame
        let suffix = active ? (chinese ? "（使用中）" : " (in use)") : ""
        let item = addActionItem(theme.name + suffix, action: #selector(deleteSavedTheme(_:)),
                                 enabled: enabled && !active, to: submenu)
        item.representedObject = theme.id
      }
      submenu.addItem(.separator())
      addDisabledItem(chinese ? "使用中的主题需先切换" : "Switch away before deleting the active theme", to: submenu)
    }
    root.submenu = submenu
    destination.addItem(root)
  }

  @objc private func deleteSavedTheme(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    deleteTheme(id: id)
  }

  private func deleteTheme(id: String) {
    guard !operationInFlight, !engineInstallInFlight, !themeRecoveryInFlight, !snapshot.busy,
          let theme = savedThemes().first(where: { $0.id == id }) else { return }
    let chinese = copy.resolvedLanguage == .chinese
    operationInFlight = true
    rebuildMenu()
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = chinese ? "删除“\(theme.name)”？" : "Delete “\(theme.name)”?"
    alert.informativeText = chinese
      ? "将已保存的主题移到废纸篓，可从废纸篓恢复。原始 ZIP 文件和社区发布记录会保留。"
      : "The saved theme will move to Trash, where you can restore it. The original ZIP and community publication will be kept."
    alert.addButton(withTitle: chinese ? "取消" : "Cancel")
    alert.addButton(withTitle: chinese ? "移到废纸篓" : "Move to Trash")
    alert.buttons[1].hasDestructiveAction = true
    NSApp.activate(ignoringOtherApps: true)
    if let window = libraryWindow?.window, window.isVisible {
      alert.beginSheetModal(for: window) { [weak self] response in
        self?.finishThemeDeletion(id: id, confirmed: response == .alertSecondButtonReturn, chinese: chinese)
      }
    } else {
      finishThemeDeletion(id: id, confirmed: alert.runModal() == .alertSecondButtonReturn, chinese: chinese)
    }
  }

  private func finishThemeDeletion(id: String, confirmed: Bool, chinese: Bool) {
    defer {
      operationInFlight = false
      rebuildMenu()
    }
    guard confirmed else { return }
    do {
      try SavedThemeDeletion.moveToTrash(id: id, stateRoot: stateRootURL) { url in
        try fileManager.trashItem(at: url, resultingItemURL: nil)
      }
    } catch {
      let message: String
      switch error {
      case SavedThemeDeletionError.activeTheme:
        message = chinese ? "主题正在使用中，请先切换到其他主题。" : "This theme is in use. Switch to another theme first."
      case SavedThemeDeletionError.busy:
        message = chinese ? "另一个主题操作正在进行，请稍后重试。" : "Another theme operation is running. Try again when it finishes."
      default:
        message = chinese ? "未能将主题移到废纸篓。请检查主题文件夹和权限后重试。" : "Could not move the theme to Trash. Check the theme folder and its permissions, then try again."
      }
      showError(title: chinese ? "无法删除主题" : "Could not delete theme", message: message)
    }
  }

  private func savedThemes() -> [SavedThemeOption] {
    let entries: [URL]
    do {
      entries = try fileManager.contentsOfDirectory(
        at: themesURL,
        includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
        options: [.skipsHiddenFiles]
      )
    } catch {
      NSLog(
        "[DreamSkin] savedThemes: list %@ failed: %@",
        themesURL.path, String(describing: error)
      )
      return []
    }
    // 包含性判断必须用 canonicalPath：用户记录的 home 大小写可能与磁盘目录
    // 不一致（如 NFSHomeDirectory=/Users/Fei、磁盘实际为 /Users/fei），
    // 字符串前缀比较会把全部主题误拒成 rejected["root"]。
    let canonicalRoot =
      (((try? themesURL.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath)
        ?? themesURL.standardizedFileURL.path) + "/"
    var rejected: [String: Int] = [:]
    let options: [SavedThemeOption] = entries.compactMap { directory in
      let id = directory.lastPathComponent
      guard id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil else {
        rejected["name", default: 0] += 1
        return nil
      }
      guard let values = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
            values.isDirectory == true,
            values.isSymbolicLink != true else {
        rejected["kind", default: 0] += 1
        return nil
      }
      let entryPath =
        ((try? directory.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath)
          ?? directory.standardizedFileURL.path
      guard entryPath.hasPrefix(canonicalRoot) else {
        rejected["root", default: 0] += 1
        return nil
      }
      let configURL = directory.appendingPathComponent("theme.json")
      guard let data = try? Data(contentsOf: configURL, options: [.mappedIfSafe]),
            data.count <= 1_048_576 else {
        rejected["read", default: 0] += 1
        return nil
      }
      guard let object = try? JSONSerialization.jsonObject(with: data),
            let value = object as? [String: Any] else {
        rejected["json", default: 0] += 1
        return nil
      }
      let rawName = value["name"] as? String ?? id
      let rawAuthor = value["author"] as? String ?? value["authorDisplayName"] as? String
      let rawVersion = value["version"] as? String
      let rawSource = value["sourceUrl"] as? String ?? value["promoUrl"] as? String
      let rawTagline = value["tagline"] as? String
      return SavedThemeOption(
        id: id,
        name: cleanMenuText(rawName),
        author: SavedThemeOption.validatedDisplayText(rawAuthor, maximum: 60),
        version: SavedThemeOption.validatedDisplayText(rawVersion, maximum: 32),
        sourceURL: SavedThemeOption.validatedCommunityURL(rawSource),
        tagline: SavedThemeOption.validatedDisplayText(rawTagline, maximum: 120)
      )
    }
    let deduplicated = deduplicatedSavedThemes(options, currentThemeID: snapshot.themeID).sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
    // 空列表或有拒收时落一条统一日志：`log show --predicate 'process ==
    // "CodexDreamSkinMenuBar"'` 可直接定位是哪一层过滤把主题吃掉了。
    if options.isEmpty || !rejected.isEmpty {
      NSLog(
        "[DreamSkin] savedThemes: %d entries -> %d themes at %@ rejected=%@",
        entries.count, options.count, themesURL.path, String(describing: rejected)
      )
    }
    return deduplicated
  }

  private func cleanMenuText(_ source: String) -> String {
    let filtered = source.unicodeScalars.map { scalar -> Character in
      CharacterSet.controlCharacters.contains(scalar) || scalar == "|" ? " " : Character(scalar)
    }
    let value = String(filtered).trimmingCharacters(in: .whitespacesAndNewlines)
    return String(value.prefix(120))
  }

  private func installStatusRefreshObservers() {
    let workspaceCenter = NSWorkspace.shared.notificationCenter
    let codexNotifications: [NSNotification.Name] = [
      NSWorkspace.didLaunchApplicationNotification,
      NSWorkspace.didTerminateApplicationNotification,
    ]
    for name in codexNotifications {
      let observer = workspaceCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard app?.bundleIdentifier == "com.openai.codex" else { return }
        Task { @MainActor [weak self] in
          self?.scheduleEventDrivenStatusRefresh(deep: true)
        }
      }
      workspaceObservers.append(observer)
    }

    let appCenter = NotificationCenter.default
    appWindowObservers.append(
      appCenter.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
        Task { @MainActor [weak self] in
          self?.updateRefreshCadence()
          self?.scheduleEventDrivenStatusRefresh(deep: true)
        }
      }
    )
    appWindowObservers.append(
      appCenter.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
        Task { @MainActor [weak self] in
          self?.updateRefreshCadence()
        }
      }
    )
    appWindowObservers.append(
      appCenter.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
        DispatchQueue.main.async {
          Task { @MainActor [weak self] in
            self?.updateRefreshCadence()
          }
        }
      }
    )

    lastStateDirectoryStamp = StateDirectoryStamp.capture(stateRoot: stateRootURL, fileManager: fileManager)
    stateDirectoryWatchSource = makeDirectoryWatchSource(for: stateRootURL)
    let themeDirectoryURL = stateRootURL.appendingPathComponent("theme", isDirectory: true)
    if fileManager.fileExists(atPath: themeDirectoryURL.path) {
      themeDirectoryWatchSource = makeDirectoryWatchSource(for: themeDirectoryURL, isThemeDirectory: true)
    }
  }

  private func makeDirectoryWatchSource(for directoryURL: URL, isThemeDirectory: Bool = false) -> DispatchSourceFileSystemObject? {
    let fd = open(directoryURL.path, O_EVTONLY)
    guard fd >= 0 else { return nil }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd,
      eventMask: [.write, .rename, .extend, .delete, .attrib],
      queue: .main
    )
    source.setEventHandler { [weak self, weak source] in
      guard let self else { return }
      if isThemeDirectory, let flags = source?.data, flags.contains(.delete) || flags.contains(.rename) {
        self.themeDirectoryWatchSource?.cancel()
        self.themeDirectoryWatchSource = nil
      }
      self.handleStateDirectoryChange()
    }
    source.setCancelHandler {
      close(fd)
    }
    source.resume()
    return source
  }

  private func handleStateDirectoryChange() {
    if themeDirectoryWatchSource == nil {
      let themeDirectoryURL = stateRootURL.appendingPathComponent("theme", isDirectory: true)
      if fileManager.fileExists(atPath: themeDirectoryURL.path) {
        themeDirectoryWatchSource = makeDirectoryWatchSource(for: themeDirectoryURL, isThemeDirectory: true)
      }
    }
    let nextStamp = StateDirectoryStamp.capture(stateRoot: stateRootURL, fileManager: fileManager)
    guard nextStamp != lastStateDirectoryStamp else { return }
    lastStateDirectoryStamp = nextStamp
    scheduleEventDrivenStatusRefresh(deep: true)
  }

  private func scheduleEventDrivenStatusRefresh(deep: Bool) {
    pendingRefreshDeep = pendingRefreshDeep || deep
    pendingEventRefreshWorkItem?.cancel()
    let workItem = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.pendingEventRefreshWorkItem = nil
      let runDeep = self.pendingRefreshDeep
      self.pendingRefreshDeep = false
      self.refreshStatus(deep: runDeep)
    }
    pendingEventRefreshWorkItem = workItem
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
  }

  private func updateRefreshCadence() {
    let next = StatusRefreshPolicy.cadence(
      appActive: NSApp.isActive,
      libraryWindowVisible: libraryWindow?.window?.isVisible == true,
      appearanceEditorOpen: appearanceTool?.isOpen == true || inWindowAppearanceSession != nil,
      busy: operationInFlight || engineInstallInFlight || themeRecoveryInFlight || snapshot.busy,
      codexRunning: snapshot.codexRunning,
      hasTransientOperation: !snapshot.operation.isEmpty
    )
    if refreshCadence == next, refreshTimer?.isValid == true { return }
    refreshTimer?.invalidate()
    refreshCadence = next
    let timer = Timer.scheduledTimer(
      timeInterval: next.intervalSeconds,
      target: self,
      selector: #selector(refreshStatusFromTimer),
      userInfo: nil,
      repeats: true
    )
    timer.tolerance = next.toleranceSeconds
    refreshTimer = timer
  }

  @objc private func refreshStatusFromTimer() {
    let deep = refreshCadence?.deep ?? true
    refreshStatus(deep: deep)
  }

  private func refreshStatus(deep: Bool = true) {
    if statusRefreshRunning {
      pendingRefreshAfterCurrent = true
      pendingRefreshDeep = pendingRefreshDeep || deep
      return
    }
    guard let script = installedScript(named: "status-dream-skin-macos.sh") else {
      return
    }
    statusRefreshRunning = true
    let stampBefore = StateDirectoryStamp.capture(stateRoot: stateRootURL, fileManager: fileManager)
    let arguments = deep ? ["--json", "--deep"] : ["--json"]
    // Cheap status intentionally reports cdpOk=false; deep probes run when Codex is active or UI is focused.
    ScriptRunner.run(script: script, arguments: arguments) { [weak self] result in
      guard let self else { return }
      self.statusRefreshRunning = false
      var discoveredRunningCodexOnShallow = false
      var stateChangedDuringRefresh = false
      if result.succeeded,
         let parsed = StatusSnapshot(jsonData: Data(result.output.utf8)) {
        discoveredRunningCodexOnShallow = !deep && parsed.codexRunning
        self.snapshot = parsed
        let stampAfter = StateDirectoryStamp.capture(stateRoot: self.stateRootURL, fileManager: self.fileManager)
        if stampAfter == stampBefore {
          self.lastStateDirectoryStamp = stampBefore
        } else {
          // A state file changed while the probe was running; do not mask it with stampAfter.
          stateChangedDuringRefresh = true
        }
        self.refreshAppearanceToolConnection()
        self.statusItem.button?.toolTip = "Codex Dream Skin · \(self.copy.statusTitle(session: parsed.session, operation: parsed.operation))"
        self.statusItem.button?.appearsDisabled = parsed.session == "unknown" || parsed.session == "stale"
        self.rebuildMenu()
        if !parsed.codexRunning,
           (self.pendingEngineUpgradeWhenCodexCloses || self.engineNeedsInstall()),
           !self.engineInstallInFlight, !self.operationInFlight, !self.themeRecoveryInFlight, !parsed.busy {
          self.pendingEngineUpgradeWhenCodexCloses = false
          self.installBundledEngineIfNeeded(force: false)
        }
      }
      self.updateRefreshCadence()
      if self.pendingRefreshAfterCurrent || discoveredRunningCodexOnShallow || stateChangedDuringRefresh {
        let followUpDeep = self.pendingRefreshDeep || discoveredRunningCodexOnShallow || stateChangedDuringRefresh
        self.pendingRefreshAfterCurrent = false
        self.pendingRefreshDeep = false
        self.refreshStatus(deep: followUpDeep)
      }
    }
  }

  private func refreshAppearanceToolConnection() {
    guard let tool = appearanceTool, let workspace = appearanceToolSession,
          let id = appearanceToolThemeID else { return }
    let reason = appearancePreviewUnavailableReason(for: id, chinese: copy.resolvedLanguage == .chinese, previewConnected: workspace.isPreviewConnected || workspace.isPreviewPending)
    workspace.setLivePreviewEnabled(reason == nil)
    tool.updateOfflineContext(reason, canOpenCodex: !snapshot.codexRunning)
    if reason != nil { tool.updateConnectionStatus(.offline) }
    else if let failure = workspace.previewFailure { tool.updateConnectionStatus(.disconnected(failure)) }
    else if workspace.isPreviewConnected { tool.updateConnectionStatus(.live) }
    else {
      tool.updateConnectionStatus(.reconnecting)
      tool.connectLivePreviewIfNeeded()
    }
  }

  private func openCodexFromAppearanceTool() {
    guard appearanceTool != nil else { return }
    // Opening Codex is non-destructive and leaves the editor's draft and baseline intact.
    guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else {
      showError(title: copy.text(.notFoundTitle), message: copy.text(.notFoundMessage))
      return
    }
    NSWorkspace.shared.openApplication(at: appURL, configuration: .init()) { [weak self] _, error in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        if let error { self.showError(title: self.copy.text(.openFailedTitle), message: error.localizedDescription) }
        self.refreshStatus()
      }
    }
  }

  @objc private func applySkin() {
    runInstalledScript(named: "apply-from-menubar-macos.sh", operation: copy.text(.apply))
  }

  @objc private func pauseSkin() {
    runInstalledScript(named: "pause-dream-skin-macos.sh", operation: copy.text(.pause))
  }

  @objc private func reinstallEngine() {
    guard !operationInFlight, !snapshot.busy else { return }
    installBundledEngineIfNeeded(force: true)
  }

  @objc private func chooseBackgroundImage() {
    pickBackgroundImage(saveOnly: false)
  }

  private func pickBackgroundImage(saveOnly: Bool) {
    let panel = NSOpenPanel()
    panel.title = copy.text(.changeBackground)
    panel.prompt = copy.resolvedLanguage == .chinese ? "选择" : "Choose"
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.png, .jpeg, .webP, .heic, .tiff]
    activateForUserInteraction()
    guard panel.runModal() == .OK, let imageURL = panel.url else { return }
    importBackgroundImage(imageURL, saveOnly: saveOnly)
  }

  private func importBackgroundImage(_ imageURL: URL, saveOnly: Bool) {
    let previousIDs = Set(savedThemes().map(\.id))
    runInstalledScript(
      named: "load-image-theme-macos.sh",
      arguments: ["--file", imageURL.path] + (saveOnly ? ["--no-apply"] : []),
      operation: copy.text(.changeBackground).replacingOccurrences(of: "…", with: "")
    ) { [weak self] in
      guard let self, saveOnly else { return }
      self.librarySelectionID = self.savedThemes().first { !previousIDs.contains($0.id) }?.id
      self.libraryNotice = self.copy.resolvedLanguage == .chinese
        ? "主题已保存。点击“应用主题”后才会更改 Codex。"
        : "Theme saved. Apply it when you are ready to change Codex."
    }
  }

  private func revealThemeInFinder(id: String) {
    guard id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil else { return }
    let candidate = themesURL.appendingPathComponent(id, isDirectory: true)
    guard candidate.resolvingSymlinksInPath().deletingLastPathComponent() == themesURL.resolvingSymlinksInPath(),
          fileManager.fileExists(atPath: candidate.path) else { return }
    NSWorkspace.shared.activateFileViewerSelecting([candidate])
  }

  private func recoverCurrentThemeToLibrary() {
    let chinese = copy.resolvedLanguage == .chinese
    do {
      let recoveredID = try SavedThemeOperations.recoverCurrentTheme(stateRoot: stateRootURL)
      librarySelectionID = recoveredID
      libraryNotice = chinese
        ? "已将当前主题保存到主题库，当前应用保持不变。"
        : "Saved the current theme to your library. The active theme remains unchanged."
      refreshStatus()
      rebuildMenu()
      updateThemeLibrary()
    } catch let error as SavedThemeOperationError {
      let message: String
      switch error {
      case .busy:
        message = chinese
          ? "另一项主题操作正在进行，请稍后重试保存当前主题。"
          : "Another theme operation is in progress. Try saving the current theme again shortly."
      case .missingArtwork:
        message = chinese
          ? "当前主题缺少可读壁纸或图片无法解码，请检查本地 theme/ 目录后重试。"
          : "The active theme is missing a readable wallpaper image. Check the local theme/ folder and retry."
      case .invalidTheme, .invalidName, .exportFailed:
        message = chinese
          ? "无法保存当前主题到主题库（可能存在同名条目、符号链接或无效配置）。当前应用保持不变，可检查后重试。"
          : "Could not save the active theme into your library (it may already exist, contain symlinks, or have an invalid config). Your active setup was not changed."
      }
      libraryNotice = message
      updateThemeLibrary()
      showError(
        title: chinese ? "无法保存当前主题到主题库" : "Could not save current theme to library",
        message: message
      )
    } catch {
      let message = chinese
        ? "保存当前主题到主题库失败，当前应用保持不变，可稍后重试。"
        : "Could not save the active theme to your library. Your active setup was not changed; try again."
      libraryNotice = message
      updateThemeLibrary()
      showError(
        title: chinese ? "无法保存当前主题到主题库" : "Could not save current theme to library",
        message: message
      )
    }
  }

  private func renameTheme(id: String, to newName: String) {
    let chinese = copy.resolvedLanguage == .chinese
    do {
      try SavedThemeOperations.rename(id: id, to: newName, stateRoot: stateRootURL)
      librarySelectionID = id
      libraryNotice = chinese ? "主题已重命名为「\(newName)」。" : "Renamed theme to “\(newName)”."
      refreshStatus()
      rebuildMenu()
    } catch {
      showError(title: chinese ? "无法重命名主题" : "Could not rename theme",
                message: chinese ? "请检查主题目录与名称后重试。" : "Check the theme directory and name, then try again.")
    }
  }

  private func exportThemeArchive(id: String, openStudioAfter: Bool) {
    let chinese = copy.resolvedLanguage == .chinese
    let themeName = savedThemes().first(where: { $0.id == id })?.name ?? id
    let panel = NSSavePanel()
    panel.title = chinese ? "导出主题包 (.zip)" : "Export Theme ZIP"
    panel.nameFieldStringValue = "\(id).zip"
    panel.allowedContentTypes = [.zip]
    panel.canCreateDirectories = true
    activateForUserInteraction()
    guard panel.runModal() == .OK, let destination = panel.url else { return }
    let entry = (try? ThemeTransparencyPreferences.read(from: transparencyPreferencesURL))?.themes[id]
    do {
      try SavedThemeOperations.exportZIP(id: id, themesRoot: themesURL, destination: destination, appearanceEntry: entry)
      libraryNotice = chinese
        ? "已导出「\(themeName)」为合规主题包：\(destination.lastPathComponent)"
        : "Exported “\(themeName)” as \(destination.lastPathComponent)."
      rebuildMenu()
      NSWorkspace.shared.activateFileViewerSelecting([destination])
      if openStudioAfter { openOnlineStudio() }
    } catch {
      showError(title: chinese ? "无法导出主题包" : "Could not export theme ZIP",
                message: chinese ? "请确认该主题包含有效壁纸和配置后重试。" : "Make sure this theme has a valid wallpaper and configuration, then try again.")
    }
  }

  @objc private func chooseThemeArchive() {
    let panel = NSOpenPanel()
    panel.title = copy.text(.importZip)
    panel.prompt = copy.resolvedLanguage == .chinese ? "导入" : "Import"
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.zip]
    activateForUserInteraction()
    guard panel.runModal() == .OK, let archiveURL = panel.url else { return }
    importThemeArchive(archiveURL)
  }

  private func beginCommunityThemeApply(versionID: String) {
    guard !operationInFlight, !snapshot.busy else {
      showError(title: copy.text(.cannotApplyTitle), message: copy.text(.cannotApplyMessage))
      return
    }
    if engineInstallInFlight {
      pendingCommunityVersionID = versionID
      return
    }
    if engineNeedsInstall() {
      pendingCommunityVersionID = versionID
      installBundledEngineIfNeeded(force: false)
      return
    }
    guard let metadataURL = CommunityThemeContract.metadataURL(for: versionID) else {
      showError(title: copy.text(.invalidLinkTitle), message: copy.text(.invalidThemeMessage))
      return
    }
    guard let statusScript = installedScript(named: "status-dream-skin-macos.sh") else {
      showError(title: copy.text(.missingEngineTitle), message: copy.text(.missingEngineCommunityMessage))
      return
    }

    operationInFlight = true
    updateCommunityStage(copy.resolvedLanguage == .chinese
      ? "正在确认当前皮肤可安全回滚…"
      : "Checking that the current skin can be safely restored…")
    ScriptRunner.run(script: statusScript, arguments: ["--json", "--deep"]) { [weak self] result in
      guard let self else { return }
      guard result.succeeded,
            let current = StatusSnapshot(jsonData: Data(result.output.utf8)),
            current.isReadyForCommunityApply else {
        self.finishThemeOperation()
        self.showError(
          title: self.copy.text(.baselineTitle),
          message: self.copy.text(.baselineMessage)
        )
        return
      }
      self.communityBaselineThemeID = current.themeID
      self.fetchCommunityThemeMetadata(versionID: versionID, metadataURL: metadataURL)
    }
  }

  private func fetchCommunityThemeMetadata(versionID: String, metadataURL: URL) {
    updateCommunityStage(copy.resolvedLanguage == .chinese
      ? "正在读取已审核主题信息…"
      : "Loading approved theme metadata…")
    communityHTTP.get(
      metadataURL,
      accept: "application/json",
      maximumBytes: 65_536
    ) { [weak self] result in
      DispatchQueue.main.async {
        guard let self else { return }
        guard case let .success(payload) = result,
              self.mediaType(of: payload.response) == "application/json",
              !payload.body.isEmpty else {
          self.finishThemeOperation()
          self.showError(
            title: self.copy.text(.readThemeTitle),
            message: self.copy.text(.readThemeMessage)
          )
          return
        }
        do {
          let decoded = try JSONDecoder().decode(CommunityThemeMetadata.self, from: payload.body)
          let metadata = try decoded.validated(expectedVersionID: versionID)
          self.confirmCommunityThemeApply(metadata)
        } catch {
          self.finishThemeOperation()
          self.showError(
            title: self.copy.text(.validationTitle),
            message: error.localizedDescription
          )
        }
      }
    }
  }

  private func confirmCommunityThemeApply(_ metadata: CommunityThemeMetadata) {
    updateCommunityStage(copy.resolvedLanguage == .chinese
      ? "等待确认：\(cleanMenuText(metadata.name))"
      : "Waiting for confirmation: \(cleanMenuText(metadata.name))")
    let size = ByteCountFormatter.string(fromByteCount: metadata.packageBytes, countStyle: .file)
    let alert = NSAlert()
    let name = cleanMenuText(metadata.name)
    let author = cleanMenuText(metadata.authorDisplayName)
    if copy.resolvedLanguage == .chinese {
      alert.messageText = "从 DreamSkin.cc 应用“\(name)”？"
      alert.informativeText = """
      作者：\(author)
      版本：\(metadata.version) · \(size)
      SHA-256：\(metadata.packageSha256)

      客户端会从固定官方 API 下载，核对完整哈希，并重新执行 ZIP、清单与 Safe CSS 校验。导入和应用前不会运行主题中的任意命令。

      如果 ChatGPT 当前没有安全调试连接，应用时会重启 ChatGPT；请先保存未发送的输入。
      """
    } else {
      alert.messageText = "Apply “\(name)” from DreamSkin.cc?"
      alert.informativeText = """
      Author: \(author)
      Version: \(metadata.version) · \(size)
      SHA-256: \(metadata.packageSha256)

      The client downloads from the fixed official API, verifies the full hash, and reruns the ZIP, manifest, and Safe CSS checks. It does not execute commands from the theme before importing or applying it.

      ChatGPT may restart if no safe debug connection is active. Save any unsent input first.
      """
    }
    alert.addButton(withTitle: copy.resolvedLanguage == .chinese ? "下载并应用" : "Download and apply")
    alert.addButton(withTitle: copy.resolvedLanguage == .chinese ? "取消" : "Cancel")
    activateForUserInteraction()
    guard alert.runModal() == .alertFirstButtonReturn else {
      finishThemeOperation()
      return
    }
    downloadCommunityTheme(metadata)
  }

  private func downloadCommunityTheme(_ metadata: CommunityThemeMetadata) {
    guard let downloadURL = CommunityThemeContract.downloadURL(for: metadata.id) else {
      finishThemeOperation()
      showError(title: copy.text(.downloadThemeTitle), message: copy.text(.downloadThemeMessage))
      return
    }
    updateCommunityStage(copy.resolvedLanguage == .chinese ? "正在下载主题包…" : "Downloading theme package…")
    communityHTTP.get(
      downloadURL,
      accept: "application/zip",
      maximumBytes: Int(metadata.packageBytes)
    ) { [weak self] result in
      guard let self else { return }
      var downloadRoot: URL?
      do {
        guard case let .success(payload) = result,
              self.mediaType(of: payload.response) == "application/zip",
              payload.response.expectedContentLength < 0
                || payload.response.expectedContentLength == metadata.packageBytes,
              payload.body.count == Int(metadata.packageBytes) else {
          throw CommunityThemeContractError.invalidPackageIdentity
        }

        let root = self.stateRootURL.appendingPathComponent(
          ".community-apply-\(UUID().uuidString)",
          isDirectory: true
        )
        downloadRoot = root
        try self.fileManager.createDirectory(
          at: root,
          withIntermediateDirectories: false,
          attributes: [.posixPermissions: 0o700]
        )
        let archiveURL = root.appendingPathComponent("theme.zip")
        guard self.fileManager.createFile(
          atPath: archiveURL.path,
          contents: payload.body,
          attributes: [.posixPermissions: 0o600]
        ) else {
          throw CommunityThemeContractError.invalidPackageIdentity
        }
        try self.fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: archiveURL.path)
        let actualHash = try self.sha256(of: archiveURL)
        guard actualHash == metadata.packageSha256 else {
          throw CommunityThemeContractError.invalidPackageIdentity
        }
        DispatchQueue.main.async {
          self.updateCommunityStage(self.copy.resolvedLanguage == .chinese
            ? "下载完成，正在执行严格导入校验…"
            : "Download complete; running strict import validation…")
          self.performThemeImport(
            archiveURL,
            cleanupRoot: root,
            applyAfterImport: true,
            communityMetadata: metadata
          )
        }
      } catch {
        if let downloadRoot {
          try? self.fileManager.removeItem(at: downloadRoot)
        }
        DispatchQueue.main.async {
          self.finishThemeOperation()
          self.showError(
            title: self.copy.text(.downloadValidationTitle),
            message: self.copy.format(.downloadValidationMessage, error.localizedDescription)
          )
        }
      }
    }
  }

  private func mediaType(of response: HTTPURLResponse) -> String {
    guard let value = response.value(forHTTPHeaderField: "Content-Type") else { return "" }
    return value.split(separator: ";", maxSplits: 1)[0]
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
  }

  private func sha256(of url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var digest = SHA256()
    while true {
      let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
      if data.isEmpty { break }
      digest.update(data: data)
    }
    return digest.finalize().map { String(format: "%02x", $0) }.joined()
  }

  private func importThemeArchive(_ archiveURL: URL) {
    guard !operationInFlight, !snapshot.busy else { return }
    operationInFlight = true
    rebuildMenu()
    performThemeImport(archiveURL)
  }

  private func performThemeImport(
    _ archiveURL: URL,
    cleanupRoot: URL? = nil,
    applyAfterImport: Bool = false,
    communityMetadata: CommunityThemeMetadata? = nil
  ) {
    guard let script = installedScript(named: "import-theme-zip-macos.sh") else {
      finishThemeOperation(cleanupRoot: cleanupRoot)
      showError(title: copy.text(.missingEngineTitle), message: copy.text(.missingEngineImportMessage))
      return
    }
    var importArguments = ["--file", archiveURL.path]
    if let communityMetadata {
      importArguments += [
        "--expected-sha256", communityMetadata.packageSha256,
        "--expected-bytes", String(communityMetadata.packageBytes)
      ]
    }
    ScriptRunner.run(script: script, arguments: importArguments) { [weak self] result in
      guard let self else { return }
      guard result.succeeded,
            let data = result.output.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let value = object as? [String: Any],
            let status = value["status"] as? String,
            let rawName = value["name"] as? String,
            let rawID = value["id"] as? String else {
        self.finishThemeOperation(cleanupRoot: cleanupRoot)
        self.showError(
          title: self.copy.text(.importFailedTitle),
          message: self.conciseOutput(result.output, fallback: self.copy.text(.invalidZipMessage))
        )
        return
      }
      let name = self.cleanMenuText(rawName)
      let id = self.cleanMenuText(rawID)
      let safeCssStatus = value["safeCssStatus"] as? String ?? "none"
      let signatureIgnored = value["signatureIgnored"] as? Bool ?? false
      let cleanupWarning = !(value["cleanupWarning"] as? String ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      if applyAfterImport {
        guard (status == "imported" || status == "duplicate"),
              safeCssStatus == "validated",
              let contentFingerprint = value["contentFingerprint"] as? String,
              contentFingerprint.range(
                of: #"^[0-9a-f]{64}$"#,
                options: .regularExpression
              ) != nil else {
          self.finishThemeOperation(cleanupRoot: cleanupRoot)
          self.showError(
            title: self.copy.text(.downloadedNotAppliedTitle),
            message: self.copy.text(.downloadedNotAppliedMessage)
          )
          return
        }
        self.captureActiveThemeThenApplyImported(
          id: id,
          name: name,
          expectedContentFingerprint: contentFingerprint,
          cleanupRoot: cleanupRoot,
          metadata: communityMetadata,
          cleanupWarning: cleanupWarning
        )
        return
      }
      if status == "duplicate" {
        var details = self.copy.format(.duplicateBase, name)
        if safeCssStatus == "validated" {
          details += self.copy.text(.duplicateCSS)
        }
        if signatureIgnored {
          details += self.copy.text(.signatureIgnored)
        }
        self.librarySelectionID = id
        self.libraryNotice = details
        self.finishThemeOperation(cleanupRoot: cleanupRoot)
        if self.libraryWindow?.window?.isVisible != true {
          self.showInfo(title: self.copy.text(.duplicateTitle), message: details)
        }
        return
      }
      let renamed = value["renamed"] as? Bool ?? false
      let replaced = value["replaced"] as? Bool ?? false
      let nameCollision = value["nameCollision"] as? Bool ?? false
      var details = replaced
        ? self.copy.format(.importedUpdated, name)
        : self.copy.format(.importedAdded, name)
      if renamed {
        details += self.copy.format(.renamed, id)
      }
      if nameCollision {
        details += self.copy.text(.nameCollision)
      }
      if safeCssStatus == "validated" {
        details += self.copy.text(.cssValidated)
      }
      if signatureIgnored {
        details += self.copy.text(.signatureIgnored)
      }
      if cleanupWarning {
        details += self.copy.text(.cleanupWarning)
      }
      self.librarySelectionID = id
      self.libraryNotice = details
      self.finishThemeOperation(cleanupRoot: cleanupRoot)
      if self.libraryWindow?.window?.isVisible != true {
        self.showInfo(title: self.copy.text(.importCompleteTitle), message: details)
      }
    }
  }

  private func captureActiveThemeThenApplyImported(
    id: String,
    name: String,
    expectedContentFingerprint: String,
    cleanupRoot: URL?,
    metadata: CommunityThemeMetadata?,
    cleanupWarning: Bool
  ) {
    guard CommunityThemeContract.isVersionID(metadata?.id ?? ""),
          id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil,
          expectedContentFingerprint.range(
            of: #"^[0-9a-f]{64}$"#,
            options: .regularExpression
          ) != nil,
          let cleanupRoot,
          !communityBaselineThemeID.isEmpty,
          let transactionScript = installedScript(named: "apply-community-theme-macos.sh") else {
      finishThemeOperation(cleanupRoot: cleanupRoot)
      showError(
        title: copy.text(.importedApplyTitle),
        message: copy.text(.importedApplyMessage)
      )
      return
    }
    reactivateCodexBeforeTransaction()
    updateCommunityStage(copy.resolvedLanguage == .chinese
      ? "正在保存当前主题、应用新主题并验证渲染…"
      : "Saving the current theme, applying the new theme, and verifying rendering…")
    ScriptRunner.run(
      script: transactionScript,
      arguments: [
        "--id", id,
        "--expect-fingerprint", expectedContentFingerprint,
        "--expect-active-id", communityBaselineThemeID,
        "--transaction-root", cleanupRoot.path
      ]
    ) { [weak self] result in
      guard let self else { return }
      let rollbackRetention = !result.succeeded && result.exitCode != 20
        ? self.preserveCommunityRollbackSnapshot(from: cleanupRoot)
        : .unavailable
      self.finishThemeOperation(
        cleanupRoot: rollbackRetention.requiresOperationRoot ? nil : cleanupRoot
      )
      if result.succeeded {
        var details = self.copy.format(.appliedMessage, name)
        if cleanupWarning {
          details += "\n" + self.copy.text(.cleanupWarning)
        }
        self.showInfo(
          title: self.copy.text(.appliedTitle),
          message: details
        )
      } else if result.exitCode == 20 {
        self.showError(
          title: self.copy.text(.rollbackTitle),
          message: self.copy.format(
            .rollbackMessage,
            self.conciseOutput(
              result.output,
              fallback: self.copy.resolvedLanguage == .chinese
                ? "新主题仍保存在主题库中。"
                : "The new theme remains in Saved themes."
            )
          )
        )
      } else {
        var details = self.conciseOutput(
          result.output,
          fallback: self.copy.resolvedLanguage == .chinese
            ? "请从已保存主题中重新选择一个主题。"
            : "Choose a theme again from Saved themes."
        )
        let title: String
        switch rollbackRetention {
        case let .preserved(recoveryURL):
          title = self.copy.resolvedLanguage == .chinese
            ? "自动恢复未完成，原主题快照已保留"
            : "Automatic recovery did not finish; original snapshot retained"
          details += self.copy.resolvedLanguage == .chinese
            ? "\n\n换肤前的精确主题快照已移入私有恢复目录：\n\(recoveryURL.path)\n该快照尚未通过恢复验证，请不要把“已保留”理解为已经恢复。"
            : "\n\nThe exact pre-apply snapshot was moved to this private recovery folder:\n\(recoveryURL.path)\nThe snapshot has not passed restore verification; retained does not mean restored."
        case let .retainedInOperationRoot(snapshotURL):
          title = self.copy.resolvedLanguage == .chinese
            ? "自动恢复未完成，快照仍在事务目录"
            : "Automatic recovery did not finish; snapshot remains in transaction folder"
          details += self.copy.resolvedLanguage == .chinese
            ? "\n\n客户端无法把快照提升到 recovery 目录，但已停止清理原事务目录，并检测到快照仍位于：\n\(snapshotURL.path)\n该快照尚未通过恢复验证，请不要继续切换主题。"
            : "\n\nThe client could not move the snapshot into the recovery folder, so it stopped cleaning the transaction folder. The snapshot remains at:\n\(snapshotURL.path)\nIt has not passed restore verification. Do not switch themes again yet."
        case .unavailable:
          title = self.copy.text(.unconfirmedTitle)
          details += self.copy.resolvedLanguage == .chinese
            ? "\n\n客户端没有确认到可保留的换肤前快照，不能承诺可自动恢复。请不要继续切换主题，并查看 Dream Skin 日志。"
            : "\n\nThe client could not confirm a retainable pre-apply snapshot, so automatic recovery cannot be promised. Do not switch themes again; check the Dream Skin logs."
        }
        self.showError(
          title: title,
          message: self.copy.format(.unconfirmedMessage, details)
        )
      }
    }
  }

  private func preserveCommunityRollbackSnapshot(from operationRoot: URL) -> CommunityRollbackRetention {
    do {
      return .preserved(
        try CommunityRecovery.preserveRollbackSnapshot(
          operationRoot: operationRoot,
          stateRoot: stateRootURL,
          fileManager: fileManager
        )
      )
    } catch {
      NSLog("[DreamSkin] rollback snapshot retention failed: %@", error.localizedDescription)
      if let snapshot = try? CommunityRecovery.validatedRollbackSnapshot(
        operationRoot: operationRoot,
        stateRoot: stateRootURL,
        fileManager: fileManager
      ) {
        return .retainedInOperationRoot(snapshot)
      }
      return .unavailable
    }
  }

  private func finishThemeOperation(cleanupRoot: URL? = nil) {
    if let cleanupRoot { try? fileManager.removeItem(at: cleanupRoot) }
    communityBaselineThemeID = ""
    communityStageMessage = ""
    operationInFlight = false
    refreshStatus()
    rebuildMenu()
  }

  private func updateCommunityStage(_ message: String) {
    communityStageMessage = message
    rebuildMenu()
  }

  @objc private func switchSavedTheme(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    switchTheme(id: id)
  }

  private func switchTheme(id: String) {
    guard id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil else {
      showError(title: copy.text(.invalidThemeTitle), message: copy.text(.invalidThemeMessage))
      return
    }
    runInstalledScript(
      named: "switch-theme-macos.sh",
      arguments: ["--id", id],
      operation: copy.resolvedLanguage == .chinese ? "切换主题" : "Switch theme",
      onSuccess: { [weak self] in self?.librarySelectionID = id }
    )
  }

  @objc private func openImagesFolder() {
    ensureUserDirectories()
    NSWorkspace.shared.open(imagesURL)
  }

  @objc private func openThemesFolder() {
    ensureUserDirectories()
    NSWorkspace.shared.open(themesURL)
  }

  @objc private func openCodex() {
    guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else {
      showError(title: copy.text(.notFoundTitle), message: copy.text(.notFoundMessage))
      return
    }
    guard !operationInFlight else { return }
    guard !engineNeedsInstall(),
          let script = installedScript(named: "start-dream-skin-macos.sh") else {
      let configuration = NSWorkspace.OpenConfiguration()
      NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, error in
        if let error {
          DispatchQueue.main.async {
            self.showError(title: self.copy.text(.openFailedTitle), message: error.localizedDescription)
          }
        }
      }
      return
    }
    operationInFlight = true
    rebuildMenu()
    ScriptRunner.run(script: script, arguments: ["--prompt-restart"]) { [weak self] result in
      guard let self else { return }
      self.operationInFlight = false
      self.refreshStatus()
      self.rebuildMenu()
      if !result.succeeded && result.exitCode != 20 {
        self.showError(
          title: self.copy.text(.openFailedTitle),
          message: self.conciseOutput(result.output, fallback: self.copy.text(.openFailedMessage))
        )
      }
    }
  }

  @objc private func openDreamSkinWebsite() {
    guard let url = URL(string: "https://dreamskin.cc") else { return }
    NSWorkspace.shared.open(url)
  }

  @objc private func openThemeGallery() {
    guard let url = URL(string: "https://dreamskin.cc/gallery") else { return }
    NSWorkspace.shared.open(url)
  }

  @objc private func openOnlineStudio() {
    guard let url = URL(string: "https://dreamskin.cc/studio") else { return }
    NSWorkspace.shared.open(url)
  }

  @objc private func checkForUpdates() {
    guard !operationInFlight, !updateCheckInFlight else { return }
    // Bundled first, unlike every other script. check-update reads its own
    // $ROOT/VERSION to report "the version you are running", and the deployed
    // engine's VERSION is not that: the engine is installed asynchronously
    // after launch and the install refuses outright while Codex is open
    // ("Close Codex before installation so config.toml cannot be rewritten").
    // Whenever that refusal sticks, the app is already the new version while
    // the engine is still the old one, so the installed script reports the old
    // number as current and the client announces an update to the very version
    // it is running. The app bundle is the only source that cannot be stale.
    guard let script = bundledScript(named: "check-update-macos.sh")
      ?? installedScript(named: "check-update-macos.sh") else {
      showError(title: copy.text(.updateMissingTitle), message: copy.text(.updateMissingMessage))
      return
    }
    operationInFlight = true
    updateCheckInFlight = true
    rebuildMenu()
    ScriptRunner.run(script: script, arguments: ["--json"]) { [weak self] result in
      guard let self else { return }
      self.operationInFlight = false
      self.updateCheckInFlight = false
      self.rebuildMenu()
      guard result.succeeded,
            let data = result.output.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let value = object as? [String: Any],
            let current = value["currentVersion"] as? String,
            let latest = value["latestVersion"] as? String,
            let available = value["updateAvailable"] as? Bool else {
        self.showError(
          title: self.copy.text(.updateFailedTitle),
          message: self.conciseOutput(result.output, fallback: self.copy.text(.updateFailedMessage))
        )
        return
      }
      if available {
        let releaseURL = (value["releaseUrl"] as? String)
          ?? "https://github.com/Fei-Away/Codex-Dream-Skin/releases/latest"
        self.availableUpdate = (version: latest, releaseURL: releaseURL)
        self.updateClientSettings()
        self.rebuildMenu()
        if case .ready(let readyV, _, _) = self.updateManager.state, readyV == latest {
          self.installReadyUpdateWithDraftGuard()
          return
        }
        let alert = NSAlert()
        alert.messageText = self.copy.format(.newVersionTitle, latest)
        alert.informativeText = self.copy.format(.newVersionMessage, current)
        let chinese = self.copy.resolvedLanguage == .chinese
        alert.addButton(withTitle: chinese ? "后台下载并校验" : "Download & Verify")
        alert.addButton(withTitle: chinese ? "打开 GitHub" : "Open GitHub")
        alert.addButton(withTitle: self.copy.text(.later))
        self.activateForUserInteraction()
        let resp = alert.runModal()
        if resp == .alertFirstButtonReturn {
          self.updateManager.prepareUpdateInBackground(rawVersion: latest)
        } else if resp == .alertSecondButtonReturn,
                  let url = URL(string: releaseURL) {
          NSWorkspace.shared.open(url)
        }
      } else {
        self.availableUpdate = nil
        self.updateManager.reset()
        self.updateClientSettings()
        self.showInfo(
          title: self.copy.text(.upToDateTitle),
          message: self.copy.format(.upToDateMessage, current)
        )
      }
    }
  }

  /// Silent counterpart to `checkForUpdates()`: runs on a timer, never shows a
  /// modal, and only surfaces a system notification the first time a given
  /// version is seen so a user who dismisses it isn't renotified every day.
  private func performBackgroundUpdateCheck() {
    guard !operationInFlight, !updateCheckInFlight,
          // Bundled first for the same reason as the manual check above: a
          // stale deployed engine must not make the app notify about itself.
          let script = bundledScript(named: "check-update-macos.sh")
            ?? installedScript(named: "check-update-macos.sh") else { return }
    updateCheckInFlight = true
    ScriptRunner.run(script: script, arguments: ["--json"]) { [weak self] result in
      guard let self else { return }
      defer { self.updateCheckInFlight = false }
      guard result.succeeded,
            let data = result.output.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let value = object as? [String: Any],
            let latest = value["latestVersion"] as? String,
            let available = value["updateAvailable"] as? Bool else {
        // A transient network/API failure here just means we try again on the
        // next timer tick; unlike the manual check, there's no button press
        // waiting on an answer, so staying quiet is correct.
        return
      }
      guard available else {
        self.availableUpdate = nil
        self.updateManager.reset()
        self.updateClientSettings()
        self.rebuildMenu()
        return
      }
      let releaseURL = (value["releaseUrl"] as? String)
        ?? "https://github.com/Fei-Away/Codex-Dream-Skin/releases/latest"
      self.availableUpdate = (version: latest, releaseURL: releaseURL)
      self.updateClientSettings()
      self.rebuildMenu()
      if self.autoDownloadUpdates {
        self.updateManager.prepareUpdateInBackground(rawVersion: latest)
        return
      }
      let lastNotifiedKey = "lastNotifiedUpdateVersion"
      guard UserDefaults.standard.string(forKey: lastNotifiedKey) != latest else { return }
      UserDefaults.standard.set(latest, forKey: lastNotifiedKey)
      self.postUpdateAvailableNotification(version: latest, releaseURL: releaseURL)
    }
  }

  private func postUpdateReadyNotification(version: String) {
    let content = UNMutableNotificationContent()
    if copy.resolvedLanguage == .chinese {
      content.title = "Codex Dream Skin \(version) 已就绪"
      content.body = "已在后台下载并通过 SHA-256 校验，点按重启即可完成更新。"
    } else {
      content.title = "Codex Dream Skin \(version) is ready"
      content.body = "Downloaded and verified (SHA-256). Click to restart and install."
    }
    content.sound = .default
    content.userInfo = ["action": "installReadyUpdate"]
    let request = UNNotificationRequest(
      identifier: "dreamskin-update-ready-\(version)",
      content: content,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(request)
  }

  private func installReadyUpdateWithDraftGuard() {
    guard case .ready(let version, _, _) = updateManager.state else {
      openAvailableUpdate()
      return
    }
    let proceed = { [weak self] in
      guard let self else { return }
      let chinese = self.copy.resolvedLanguage == .chinese
      do {
        let outcome = try self.updateManager.installReadyUpdateAndRelaunch(chinese: chinese)
        switch outcome {
        case .relaunching:
          NSApp.terminate(nil)
        case .openVerifiedDMG(let dmgURL, let reason):
          self.showInfo(
            title: chinese ? "新版 \(version) 已校验就绪" : "\(version) Verified & Ready",
            message: reason
          )
          NSWorkspace.shared.open(dmgURL)
        }
      } catch {
        self.showError(
          title: chinese ? "无法安装更新 \(version)" : "Could Not Install \(version)",
          message: error.localizedDescription
        )
      }
    }

    if let tool = appearanceTool, tool.isOpen {
      tool.requestClose { accepted in
        if accepted { proceed() }
      }
      return
    }
    if let libraryWindow, libraryWindow.hasUnsavedAppearanceDraft {
      libraryWindow.confirmApplicationTermination { accepted in
        if accepted { proceed() }
      }
      return
    }
    proceed()
  }

  private func postUpdateAvailableNotification(version: String, releaseURL: String) {
    let content = UNMutableNotificationContent()
    if copy.resolvedLanguage == .chinese {
      content.title = "Codex Dream Skin 有新版本"
      content.body = "\(version) 已发布，点按前往下载页面。"
    } else {
      content.title = "Codex Dream Skin update available"
      content.body = "\(version) is available. Click to open the download page."
    }
    content.sound = .default
    content.userInfo = ["releaseURL": releaseURL]
    let request = UNNotificationRequest(
      identifier: "dreamskin-update-\(version)",
      content: content,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(request)
  }

  @objc private func openAvailableUpdate() {
    if case .ready = updateManager.state {
      installReadyUpdateWithDraftGuard()
      return
    }
    guard let url = URL(string: availableUpdate?.releaseURL
      ?? "https://github.com/Fei-Away/Codex-Dream-Skin/releases/latest") else { return }
    NSWorkspace.shared.open(url)
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound])
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let userInfo = response.notification.request.content.userInfo
    if (userInfo["action"] as? String) == "installReadyUpdate" {
      Task { @MainActor [weak self] in self?.installReadyUpdateWithDraftGuard() }
    } else if let urlString = userInfo["releaseURL"] as? String,
              let url = URL(string: urlString) {
      DispatchQueue.main.async { NSWorkspace.shared.open(url) }
    }
    completionHandler()
  }

  @objc private func toggleLoginItem() {
    do {
      if SMAppService.mainApp.status == .enabled {
        try SMAppService.mainApp.unregister()
      } else {
        try SMAppService.mainApp.register()
      }
      rebuildMenu()
      if SMAppService.mainApp.status == .requiresApproval {
        showInfo(
          title: copy.text(.loginApprovalTitle),
          message: copy.text(.loginApprovalMessage)
        )
      }
    } catch {
      showError(
        title: copy.text(.loginStartFailedTitle),
        message: copy.format(.loginStartFailedMessage, error.localizedDescription)
      )
    }
  }

  @objc private func disableLegacySwiftBarFromMenu() {
    disableLegacySwiftBarPlugins(confirmFirst: true)
  }

  @objc private func restoreAndUninstall() {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = copy.text(.restoreConfirmTitle)
    alert.informativeText = copy.text(.restoreConfirmMessage)
    alert.addButton(withTitle: copy.text(.restoreAndUninstall))
    alert.addButton(withTitle: copy.resolvedLanguage == .chinese ? "取消" : "Cancel")
    activateForUserInteraction()
    guard alert.runModal() == .alertFirstButtonReturn else { return }

    let script = installedScript(named: "restore-dream-skin-macos.sh")
      ?? bundledScript(named: "restore-dream-skin-macos.sh")
    guard let script else {
      showError(
        title: copy.resolvedLanguage == .chinese ? "无法恢复" : "Could not restore",
        message: copy.resolvedLanguage == .chinese
          ? "恢复脚本缺失；没有删除任何文件。"
          : "The restore script is missing. No files were removed."
      )
      return
    }
    operationInFlight = true
    rebuildMenu()
    ScriptRunner.run(
      script: script,
      arguments: ["--restore-base-theme", "--restart-codex", "--uninstall"]
    ) { [weak self] result in
      guard let self else { return }
      self.operationInFlight = false
      guard result.succeeded else {
        self.rebuildMenu()
        self.showError(
          title: self.copy.text(.restoreFailedTitle),
          message: self.conciseOutput(result.output, fallback: self.copy.text(.restoreFailedMessage))
        )
        return
      }
      do {
        if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
          try SMAppService.mainApp.unregister()
        }
        if self.fileManager.fileExists(atPath: self.installedEngineURL.path) {
          try self.fileManager.removeItem(at: self.installedEngineURL)
        }
      } catch {
        self.rebuildMenu()
        self.showError(
          title: self.copy.text(.restoreCleanupFailedTitle),
          message: self.copy.format(.restoreCleanupFailedMessage, error.localizedDescription)
        )
        return
      }
      self.showInfo(
        title: self.copy.text(.restoreDoneTitle),
        message: self.copy.text(.restoreDoneMessage)
      )
      NSApp.terminate(nil)
    }
  }

  @objc private func quit() {
    guard !operationInFlight, !engineInstallInFlight, !snapshot.busy else {
      showError(
        title: copy.text(.busyTitle),
        message: copy.resolvedLanguage == .chinese
          ? "请等待当前操作完成后再退出。"
          : "Wait for the current operation to finish before quitting."
      )
      return
    }
    NSApp.terminate(nil)
  }

  private func runInstalledScript(
    named name: String,
    arguments: [String] = [],
    operation: String,
    onSuccess: (() -> Void)? = nil
  ) {
    guard !operationInFlight, !engineInstallInFlight else { return }
    if engineNeedsInstall() {
      let supportsCodexRestart = name == "apply-from-menubar-macos.sh" || name == "switch-theme-macos.sh"
      if !snapshot.codexRunning {
        upgradeBundledEngineThenRun(
          scriptName: name,
          arguments: arguments,
          operation: operation,
          onSuccess: onSuccess
        )
        return
      }
      if supportsCodexRestart {
        let chinese = copy.resolvedLanguage == .chinese
        let targetVersion = version(at: bundledEngineURL?.appendingPathComponent("VERSION"))?.description ?? appVersion
        let alert = NSAlert()
        alert.messageText = chinese
          ? "需要重启 Codex 以升级底层引擎"
          : "Restart Codex to upgrade engine"
        alert.informativeText = chinese
          ? "当前底层引擎仍为旧版，升级到 v\(targetVersion) 需要先短暂退出 Codex，升级完成后会自动重新打开并应用主题。"
          : "The installed engine is still on an older version. Upgrading to v\(targetVersion) requires quitting Codex briefly; Dream Skin will reopen it and apply your theme automatically."
        alert.addButton(withTitle: chinese ? "退出并升级" : "Quit & Upgrade")
        alert.addButton(withTitle: chinese ? "取消" : "Cancel")
        activateForUserInteraction()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        quitCodexThenUpgradeAndRun(
          scriptName: name,
          arguments: arguments,
          operation: operation,
          onSuccess: onSuccess
        )
        return
      }
    }
    executeInstalledScript(named: name, arguments: arguments, operation: operation, onSuccess: onSuccess)
  }

  private func quitCodexThenUpgradeAndRun(
    scriptName: String,
    arguments: [String],
    operation: String,
    onSuccess: (() -> Void)?
  ) {
    engineInstallInFlight = true
    rebuildMenu()
    let codexApps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex")
    for app in codexApps {
      app.terminate()
    }
    let deadline = Date().addingTimeInterval(8.0)
    func pollExit() {
      let alive = NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex")
        .contains { !$0.isTerminated }
      if !alive {
        self.engineInstallInFlight = false
        self.upgradeBundledEngineThenRun(
          scriptName: scriptName,
          arguments: arguments,
          operation: operation,
          onSuccess: onSuccess
        )
        return
      }
      if Date() >= deadline {
        self.engineInstallInFlight = false
        self.rebuildMenu()
        self.showError(
          title: self.copy.text(.installFailedTitle),
          message: self.copy.resolvedLanguage == .chinese
            ? "等待 Codex 退出超时，请先手动退出 Codex 后重试。"
            : "Timed out waiting for Codex to quit. Please close Codex manually and try again."
        )
        return
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
        pollExit()
      }
    }
    pollExit()
  }

  private func upgradeBundledEngineThenRun(
    scriptName: String,
    arguments: [String],
    operation: String,
    onSuccess: (() -> Void)?
  ) {
    guard let bundledVersion = version(at: bundledEngineURL?.appendingPathComponent("VERSION")) else {
      showError(title: copy.text(.installCorruptTitle), message: copy.text(.installVersionInvalid))
      return
    }
    if let installedVersion = version(at: installedEngineURL.appendingPathComponent("VERSION")),
       installedVersion > bundledVersion {
      showError(
        title: copy.text(.installedNewerTitle),
        message: copy.format(.installedNewerMessage, installedVersion.description, bundledVersion.description)
      )
      return
    }
    guard let installScript = bundledScript(named: "install-dream-skin-macos.sh") else {
      showError(title: copy.text(.installCorruptTitle), message: copy.text(.installMissingEngine))
      return
    }
    engineInstallInFlight = true
    rebuildMenu()
    ScriptRunner.run(
      script: installScript,
      arguments: ["--no-launchers", "--no-launch"]
    ) { [weak self] result in
      guard let self else { return }
      self.engineInstallInFlight = false
      self.rebuildMenu()
      if result.succeeded {
        self.pendingEngineUpgradeWhenCodexCloses = false
        self.executeInstalledScript(
          named: scriptName,
          arguments: arguments,
          operation: operation,
          onSuccess: onSuccess
        )
      } else {
        if self.engineNeedsInstall(),
           self.snapshot.codexRunning || result.output.localizedCaseInsensitiveContains("Close Codex") {
          self.pendingEngineUpgradeWhenCodexCloses = true
        }
        self.showError(
          title: self.copy.text(.installFailedTitle),
          message: self.conciseOutput(
            result.output,
            fallback: self.copy.text(.installFailedMessage)
          )
        )
      }
    }
  }

  private func executeInstalledScript(
    named name: String,
    arguments: [String] = [],
    operation: String,
    onSuccess: (() -> Void)? = nil
  ) {
    guard !operationInFlight else { return }
    guard let script = installedScript(named: name) else {
      showError(title: copy.text(.missingEngineTitle), message: copy.text(.missingEngineRetryMessage))
      return
    }
    operationInFlight = true
    rebuildMenu()
    ScriptRunner.run(script: script, arguments: arguments) { [weak self] result in
      guard let self else { return }
      self.operationInFlight = false
      if result.succeeded { onSuccess?() }
      self.refreshStatus()
      self.rebuildMenu()
      if !result.succeeded {
        self.showError(
          title: self.copy.operationFailed(operation),
          message: self.conciseOutput(result.output, fallback: self.copy.text(.openFailedMessage))
        )
      }
    }
  }

  private func installBundledEngineIfNeeded(force: Bool) {
    guard !engineInstallInFlight, !operationInFlight, !themeRecoveryInFlight, !snapshot.busy else { return }
    if !force && !engineNeedsInstall() {
      recoverInterruptedThemeImports { [weak self] recovered in
        guard let self else { return }
        if recovered {
          self.resumePendingCommunityApply()
        } else {
          self.pendingCommunityVersionID = nil
        }
      }
      return
    }
    guard let bundledVersion = version(at: bundledEngineURL?.appendingPathComponent("VERSION")) else {
      pendingCommunityVersionID = nil
      showError(title: copy.text(.installCorruptTitle), message: copy.text(.installVersionInvalid))
      return
    }
    if let installedVersion = version(at: installedEngineURL.appendingPathComponent("VERSION")),
       installedVersion > bundledVersion {
      pendingCommunityVersionID = nil
      showError(
        title: copy.text(.installedNewerTitle),
        message: copy.format(.installedNewerMessage, installedVersion.description, bundledVersion.description)
      )
      return
    }
    guard let script = bundledScript(named: "install-dream-skin-macos.sh") else {
      pendingCommunityVersionID = nil
      showError(title: copy.text(.installCorruptTitle), message: copy.text(.installMissingEngine))
      return
    }
    engineInstallInFlight = true
    rebuildMenu()
    ScriptRunner.run(
      script: script,
      arguments: ["--no-launchers", "--no-launch"]
    ) { [weak self] result in
      guard let self else { return }
      self.engineInstallInFlight = false
      self.rebuildMenu()
      if result.succeeded {
        self.pendingEngineUpgradeWhenCodexCloses = false
        self.refreshStatus()
        self.recoverInterruptedThemeImports { [weak self] recovered in
          guard let self else { return }
          if recovered {
            self.resumePendingCommunityApply()
          } else {
            self.pendingCommunityVersionID = nil
          }
        }
      } else {
        if self.engineNeedsInstall(),
           self.snapshot.codexRunning || result.output.localizedCaseInsensitiveContains("Close Codex") {
          self.pendingEngineUpgradeWhenCodexCloses = true
        }
        self.pendingCommunityVersionID = nil
        self.showError(
          title: self.copy.text(.installFailedTitle),
          message: self.conciseOutput(
            result.output,
            fallback: self.copy.text(.installFailedMessage)
          )
        )
      }
    }
  }

  private func recoverInterruptedThemeImports(completion: ((Bool) -> Void)? = nil) {
    guard !themeRecoveryInFlight else {
      completion?(false)
      return
    }
    guard let script = installedScript(named: "recover-theme-imports-macos.sh") else {
      showError(
        title: copy.text(.recoveryMissingTitle),
        message: copy.text(.recoveryMissingMessage)
      )
      completion?(false)
      return
    }
    themeRecoveryInFlight = true
    rebuildMenu()
    ScriptRunner.run(script: script) { [weak self] result in
      guard let self else { return }
      self.themeRecoveryInFlight = false
      if !result.succeeded {
        NSLog(
          "[DreamSkin] interrupted theme import recovery failed: %@",
          self.conciseOutput(result.output, fallback: "unknown recovery failure")
        )
        self.showError(
          title: self.copy.text(.recoveryFailedTitle),
          message: self.copy.text(.recoveryFailedMessage)
        )
      }
      self.rebuildMenu()
      completion?(result.succeeded)
    }
  }

  private func resumePendingCommunityApply() {
    guard let versionID = pendingCommunityVersionID else { return }
    pendingCommunityVersionID = nil
    DispatchQueue.main.async { [weak self] in
      self?.beginCommunityThemeApply(versionID: versionID)
    }
  }

  private func engineNeedsInstall() -> Bool {
    guard let bundled = version(at: bundledEngineURL?.appendingPathComponent("VERSION")) else {
      return true
    }
    guard let installed = version(at: installedEngineURL.appendingPathComponent("VERSION")),
          installed >= bundled else {
      return true
    }
    for relativePath in requiredEngineRelativePaths {
      let url = installedEngineURL.appendingPathComponent(relativePath)
      guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
            values.isRegularFile == true,
            values.isSymbolicLink != true else {
        return true
      }
      if relativePath.hasSuffix(".sh") && !fileManager.isExecutableFile(atPath: url.path) {
        return true
      }
    }
    return false
  }

  private func version(at url: URL?) -> SemanticVersion? {
    guard let url,
          let text = try? String(contentsOf: url, encoding: .utf8) else {
      return nil
    }
    return SemanticVersion(text)
  }

  private func installedScript(named name: String) -> URL? {
    let url = installedEngineURL.appendingPathComponent("scripts/\(name)")
    return fileManager.isExecutableFile(atPath: url.path) ? url : nil
  }

  private func bundledScript(named name: String) -> URL? {
    guard let root = bundledEngineURL else { return nil }
    let url = root.appendingPathComponent("scripts/\(name)")
    return fileManager.fileExists(atPath: url.path) ? url : nil
  }

  private func migrateLegacySwiftBarIfNeeded() {
    let defaults = UserDefaults.standard
    let promptKey = "legacySwiftBarMigrationPrompted"
    guard !defaults.bool(forKey: promptKey), !legacyPluginURLs().isEmpty else { return }
    defaults.set(true, forKey: promptKey)
    disableLegacySwiftBarPlugins(confirmFirst: true)
  }

  private func legacyPluginURLs() -> [URL] {
    var candidates = [
      stateRootURL.appendingPathComponent("menubar/codex_dream_skin.10s.sh")
    ]
    if let pluginDirectory = UserDefaults(suiteName: "com.ameba.SwiftBar")?
      .string(forKey: "PluginDirectory"), !pluginDirectory.isEmpty {
      candidates.append(
        URL(fileURLWithPath: pluginDirectory, isDirectory: true)
          .appendingPathComponent("codex_dream_skin.10s.sh")
      )
    }
    var seen = Set<String>()
    return candidates.filter {
      let path = $0.standardizedFileURL.path
      guard seen.insert(path).inserted else { return false }
      return fileManager.fileExists(atPath: path)
    }
  }

  private func disableLegacySwiftBarPlugins(confirmFirst: Bool) {
    let plugins = legacyPluginURLs()
    guard !plugins.isEmpty else { return }
    if confirmFirst {
      let alert = NSAlert()
      alert.messageText = copy.text(.legacyConfirmTitle)
      alert.informativeText = copy.text(.legacyConfirmMessage)
      alert.addButton(withTitle: copy.text(.legacyDisable))
      alert.addButton(withTitle: copy.text(.later))
      activateForUserInteraction()
      guard alert.runModal() == .alertFirstButtonReturn else { return }
    }
    var failures: [String] = []
    for plugin in plugins {
      var destination = plugin.appendingPathExtension("disabled")
      if fileManager.fileExists(atPath: destination.path) {
        destination = plugin.appendingPathExtension("disabled-\(Int(Date().timeIntervalSince1970))")
      }
      do {
        try fileManager.moveItem(at: plugin, to: destination)
      } catch {
        failures.append("\(plugin.path): \(error.localizedDescription)")
      }
    }
    if let refreshURL = URL(string: "swiftbar://refreshall") {
      NSWorkspace.shared.open(refreshURL)
    }
    if failures.isEmpty {
      showInfo(title: copy.text(.legacyDisabledTitle), message: copy.text(.legacyDisabledMessage))
    } else {
      showError(title: copy.text(.legacyPartialTitle), message: failures.joined(separator: "\n"))
    }
  }

  private func conciseOutput(_ output: String, fallback: String) -> String {
    let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return fallback }
    let lines = trimmed.split(whereSeparator: \.isNewline).suffix(8)
    return String(lines.joined(separator: "\n")).prefix(1_200).description
  }

  private func activateForUserInteraction() {
    NSApp.activate(ignoringOtherApps: true)
  }

  /// DreamSkin is an LSUIElement with no Dock icon or regular window, so
  /// macOS does not automatically return focus to Codex once this app's own
  /// alert closes. Without this, `document.visibilityState` in the Codex
  /// renderer stays "hidden" for the confirm dialog's caller, so the
  /// rollback-snapshot verification in captureActiveThemeThenApplyImported
  /// spuriously fails and cancels every community apply even though the
  /// visible theme content is correct.
  private func reactivateCodexBeforeTransaction() {
    if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") {
      let config = NSWorkspace.OpenConfiguration()
      config.activates = true
      NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in }
      return
    }
    NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex")
      .first?.activate(options: [.activateIgnoringOtherApps])
  }

  /// Unhide or deminiaturize Codex when it has no on-screen window (or when retrying
  /// after an occlusion failure), without stealing focus away from Dream Skin while
  /// Codex is already visible on screen.
  private func ensureCodexVisibleForPreview(forceActivate: Bool = false) {
    guard let codex = NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").first else {
      return
    }
    let hasOnScreenWindow: Bool = {
      guard !codex.isHidden,
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
        return false
      }
      return list.contains { info in
        (info[kCGWindowOwnerPID as String] as? pid_t) == codex.processIdentifier
          && (info[kCGWindowLayer as String] as? Int ?? -1) == 0
      }
    }()
    guard forceActivate || !hasOnScreenWindow else { return }
    reactivateCodexBeforeTransaction()
  }

  private func showInfo(title: String, message: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.addButton(withTitle: copy.text(.ok))
    activateForUserInteraction()
    alert.runModal()
  }

  private func showError(title: String, message: String) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = title
    alert.informativeText = message
    alert.addButton(withTitle: copy.text(.ok))
    activateForUserInteraction()
    alert.runModal()
  }
}

extension AppDelegate: ThemeAppearanceHost {
  private func runningEngineSkinVersion() -> SemanticVersion? {
    let url = stateRootURL.appendingPathComponent("state.json")
    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
          values.isRegularFile == true,
          values.isSymbolicLink != true,
          (values.fileSize ?? 0) <= 65_536,
          let data = try? Data(contentsOf: url),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let raw = object["skinVersion"] as? String else {
      return nil
    }
    return SemanticVersion(raw)
  }

  private func appearanceEngineUnavailableReason(chinese: Bool) -> String? {
    let bundled = version(at: bundledEngineURL?.appendingPathComponent("VERSION"))
    let bundledLabel = bundled.map { "v\($0.description)" } ?? "v\(appVersion)"
    if installedScript(named: "edit-appearance-macos.sh") == nil || engineNeedsInstall() {
      return chinese
        ? "底层引擎尚未升级到 \(bundledLabel)（需先退出一次 Codex 完成引擎更新），暂不可实时预览或拾取。你仍可在此离线编辑并保存；退出一次 Codex 后引擎会自动升级，再点击「重新应用」即可启用实时预览。"
        : "The installed engine has not upgraded to \(bundledLabel) yet (close Codex once to finish updating), so live preview and picking are unavailable. You can still edit and save offline; quit Codex once to auto-upgrade the engine, then click Reapply."
    }
    if snapshot.codexRunning, snapshot.session == "active",
       let bundled,
       let running = runningEngineSkinVersion(),
       running < bundled {
      return chinese
        ? "Codex 当前仍挂载旧版引擎（v\(running.description)），暂不可实时预览或拾取。你仍可在此离线编辑并保存；点击「重新应用」刷新到 \(bundledLabel) 后即可启用实时预览。"
        : "Codex is still running an older injected engine (v\(running.description)). You can still edit and save offline; click Reapply to refresh to \(bundledLabel) for live preview and picking."
    }
    return nil
  }

  private func appearancePreviewUnavailableReason(for editingThemeID: String, chinese: Bool, previewConnected: Bool = false) -> String? {
    if let engineReason = appearanceEngineUnavailableReason(chinese: chinese) {
      return engineReason
    }
    return snapshot.appearancePreviewUnavailableReason(
      for: editingThemeID,
      chinese: chinese,
      previewConnected: previewConnected
    )
  }

  func beginAppearanceEditing(for themeID: String) throws {
    guard savedThemes().contains(where: { $0.id == themeID }) else {
      throw CocoaError(.fileNoSuchFile)
    }
    let chinese = copy.resolvedLanguage == .chinese
    let engineReason = appearanceEngineUnavailableReason(chinese: chinese)
    let live = engineReason == nil
      && snapshot.isReadyForAppearancePreview
      && snapshot.appliedThemeID == themeID
      && activeAppearanceTheme()?.id == themeID
    let factory: NativeAppearanceWorkspaceSession.TransportFactory?
    if engineReason == nil, inWindowAppearanceSession == nil,
       let script = installedScript(named: "edit-appearance-macos.sh") {
      let language = chinese ? "zh" : "en"
      factory = { entry, save, finish in
        InWindowAppearanceSession(script: script, themeID: themeID, entry: entry,
                                  language: language, nativeControls: true,
                                  onSave: save, onFinish: finish)
      }
    } else {
      factory = nil
    }
    let cssStore = try ThemeSafeCSSStore(stateRoot: stateRootURL, themeID: themeID) { [weak self] css in
      guard let self else { throw ThemeSafeCSSError.ioFailed("Validator unavailable.") }
      try self.validateSafeCSS(css)
    }
    let workspace = try NativeAppearanceWorkspaceSession(
      url: transparencyPreferencesURL, themeID: themeID, presets: appearancePresets(),
      validateTarget: { [weak self] in
        guard let self, !self.operationInFlight,
              self.savedThemes().contains(where: { $0.id == themeID }) else {
          throw ThemeTransparencyPreferences.AppearancePreview.Conflict.preferencesChanged
        }
      }, makeTransport: factory, livePreviewEnabled: live && factory != nil, cssStore: cssStore)
    appearanceWorkspace?.end()
    appearanceWorkspace = workspace
    appearanceWorkspaceThemeID = themeID
  }

  private func validateSafeCSS(_ css: String) throws {
    guard let validatorScript = bundledScript(named: "validate-safe-css-file.mjs")
      ?? installedScript(named: "validate-safe-css-file.mjs") else {
      throw ThemeSafeCSSError.ioFailed("Safe CSS validator script is missing.")
    }
    let nodeCandidates = [
      "/Applications/ChatGPT.app/Contents/Resources/cua_node/bin/node",
      "/Applications/Codex.app/Contents/Resources/cua_node/bin/node",
      "/opt/homebrew/bin/node",
      "/usr/local/bin/node"
    ]
    guard let nodePath = nodeCandidates.first(where: { fileManager.isExecutableFile(atPath: $0) }) else {
      throw ThemeSafeCSSError.ioFailed("Node runtime unavailable to validate Safe CSS.")
    }
    let tempURL = fileManager.temporaryDirectory.appendingPathComponent("dreamskin-validate-\(UUID().uuidString).css")
    defer { try? fileManager.removeItem(at: tempURL) }
    try Data(css.utf8).write(to: tempURL, options: .atomic)
    try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tempURL.path)

    let process = Process()
    let errPipe = Pipe()
    let outPipe = Pipe()
    process.executableURL = URL(fileURLWithPath: nodePath)
    process.arguments = [validatorScript.path, tempURL.path]
    process.standardOutput = outPipe
    process.standardError = errPipe
    try process.run()
    process.waitUntilExit()
    if process.terminationStatus != 0 {
      let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
      let raw = String(data: errData, encoding: .utf8) ?? ""
      let firstLine = raw.split(whereSeparator: \.isNewline).first.map(String.init)
        ?? (copy.resolvedLanguage == .chinese ? "Safe CSS 未通过安全校验。" : "Safe CSS failed validation.")
      throw ThemeSafeCSSError.invalid(String(firstLine.prefix(200)))
    }
  }

  func endAppearanceEditing() throws {
    appearanceWorkspace?.end()
    appearanceWorkspace = nil
    appearanceWorkspaceThemeID = nil
  }

  func loadAppearance(for themeID: String) -> ThemeAppearanceWorkspaceData {
    let prefs = (try? ThemeTransparencyPreferences.read(from: transparencyPreferencesURL)) ?? .init()
    let presetMap = appearancePresets()
    var entry = prefs.themes[themeID] ?? .init()
    if let preset = entry.appearancePreset, entry.appearancePresetEditable != true, let tpl = presetMap[preset] {
      entry = tpl
      entry.appearancePreset = preset
      entry.appearancePresetEditable = true
    }
    let workspace = appearanceWorkspaceThemeID == themeID ? appearanceWorkspace : nil
    let offlineReason = appearancePreviewUnavailableReason(for: themeID,
      chinese: copy.resolvedLanguage == .chinese, previewConnected: workspace?.isPreviewConnected == true || workspace?.isPreviewPending == true)
    workspace?.setLivePreviewEnabled(offlineReason == nil)
    if let workspace { entry = workspace.initialDraft }
    let storedProfiles = workspace?.initialProfiles ?? prefs.appearanceProfiles?[themeID] ?? .init()
    let mappedProfiles = storedProfiles.profiles.mapValues(Self.appearanceValues(from:))
    let mappedPresets = Dictionary(uniqueKeysWithValues: presetMap.map { ($0.key.rawValue, Self.appearanceValues(from: $0.value)) })
    let authored = authoredTransparency(for: themeID)
    return ThemeAppearanceWorkspaceData(
      themeID: themeID,
      current: Self.appearanceValues(from: entry),
      authoredTransparency: authored,
      selectedProfile: storedProfiles.selected,
      profiles: mappedProfiles,
      presets: mappedPresets,
      isLiveTarget: workspace?.supportsLivePreview == true,
      canEditInCodex: offlineReason == nil && themeID == snapshot.appliedThemeID,
      connectionState: offlineReason != nil ? .disconnected
        : (workspace?.previewFailure.map { .previewFailed($0) }
          ?? (workspace?.isPreviewConnected == true ? .verifiedLive
            : (workspace?.supportsLivePreview == true ? .connecting : .disconnected))),
      offlineReason: offlineReason, canOpenCodex: !snapshot.codexRunning,
      safeCSS: workspace?.initialSafeCSS ?? ((try? String(contentsOf: ThemeSafeCSSStore.savedCSSURL(stateRoot: stateRootURL, themeID: themeID), encoding: .utf8)) ?? "")
    )
  }

  func previewAppearance(for themeID: String, values: ThemeAppearanceValues) throws {
    guard appearanceWorkspaceThemeID == themeID, let workspace = appearanceWorkspace else {
      throw CocoaError(.userCancelled)
    }
    if workspace.supportsLivePreview && !workspace.isPreviewConnected {
      reactivateCodexBeforeTransaction()
    }
    try workspace.preview(workspaceEntry(values, workspace: workspace))
  }

  func previewAppearanceAsync(for themeID: String, values: ThemeAppearanceValues,
                              completion: @escaping (Result<Void, Error>) -> Void) {
    guard appearanceWorkspaceThemeID == themeID, let workspace = appearanceWorkspace else {
      completion(.failure(CocoaError(.userCancelled))); return
    }
    if workspace.supportsLivePreview && !workspace.isPreviewConnected && !workspace.isPreviewPending {
      ensureCodexVisibleForPreview(forceActivate: workspace.previewFailure != nil)
    }
    workspace.previewAsync(workspaceEntry(values, workspace: workspace), completion: completion)
  }

  private func workspaceEntry(_ values: ThemeAppearanceValues,
                              workspace: NativeAppearanceWorkspaceSession) -> ThemeTransparencyPreferences.Entry {
    values == Self.appearanceValues(from: workspace.initialDraft)
      ? workspace.initialDraft : Self.preferenceEntry(from: values)
  }

  func previewSafeCSSAsync(for themeID: String, css: String, completion: @escaping (Result<Void, Error>) -> Void) {
    guard appearanceWorkspaceThemeID == themeID, let workspace = appearanceWorkspace else {
      completion(.failure(CocoaError(.userCancelled))); return
    }
    if workspace.supportsLivePreview && !workspace.isPreviewConnected && !workspace.isPreviewPending {
      ensureCodexVisibleForPreview(forceActivate: workspace.previewFailure != nil)
    }
    workspace.previewSafeCSSAsync(css, completion: completion)
  }

  func setPickPartModeAsync(for themeID: String, active: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    guard appearanceWorkspaceThemeID == themeID, let workspace = appearanceWorkspace else {
      completion(.failure(CocoaError(.userCancelled))); return
    }
    if active {
      reactivateCodexBeforeTransaction()
    }
    workspace.setPickModeAsync(active, completion: completion)
  }

  func highlightPartAsync(for themeID: String, part: SafeCSSPart?) {
    guard appearanceWorkspaceThemeID == themeID, let workspace = appearanceWorkspace else { return }
    workspace.highlightPartAsync(part?.rawValue)
  }

  func setPickedPartHandler(_ handler: ((String?) -> Void)?) {
    appearanceWorkspace?.onPickedPart = handler
  }

  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues]) throws {
    try saveAppearance(for: themeID, values: values, selectedProfile: selectedProfile, profiles: profiles, safeCSS: nil)
  }

  func saveAppearance(for themeID: String, values: ThemeAppearanceValues,
                      selectedProfile: String?, profiles: [String: ThemeAppearanceValues], safeCSS: String?) throws {
    guard appearanceWorkspaceThemeID == themeID, let workspace = appearanceWorkspace else {
      throw CocoaError(.userCancelled)
    }
    var profileSet = ThemeTransparencyPreferences.AppearanceProfiles()
    profileSet.selected = selectedProfile
    for (name, item) in profiles {
      if let original = workspace.initialProfiles.profiles[name], Self.appearanceValues(from: original) == item {
        profileSet.profiles[name] = original
      } else {
        profileSet.profiles[name] = Self.preferenceEntry(from: item).profileSettings
      }
    }
    do {
      try workspace.save(workspaceEntry(values, workspace: workspace), profiles: profileSet, safeCSS: safeCSS)
    } catch is ThemeTransparencyPreferences.AppearancePreview.Conflict {
      throw ThemeAppearanceSaveError.conflict(copy.resolvedLanguage == .chinese
        ? "外观设置已在其他位置更改。草稿已保留，请重新载入后再保存。"
        : "Appearance changed elsewhere. Your draft is kept; reload the latest settings before saving.")
    } catch ThemeSafeCSSError.conflict {
      throw ThemeAppearanceSaveError.conflict(copy.resolvedLanguage == .chinese
        ? "主题 CSS 已在其他位置更改。草稿已保留，请重新载入后再保存。"
        : "Theme CSS changed elsewhere. Your draft is kept; reload the latest settings before saving.")
    } catch let cssError as ThemeSafeCSSError {
      throw ThemeAppearanceSaveError.failed(cssError.localizedDescription)
    }
    rebuildMenu()
  }

  func copyAppearance(from sourceThemeID: String, values: ThemeAppearanceValues, to targetThemeID: String) throws {
    let prefs = try ThemeTransparencyPreferences.read(from: transparencyPreferencesURL)
    var existingProfiles = prefs.appearanceProfiles?[targetThemeID] ?? .init()
    existingProfiles.selected = nil
    var session = ThemeTransparencyPreferences.AppearancePreview(
      url: transparencyPreferencesURL, themeID: targetThemeID,
      original: prefs.themes[targetThemeID], originalProfiles: prefs.appearanceProfiles?[targetThemeID]
    )
    try session.save(Self.preferenceEntry(from: values).profileSettings, profiles: existingProfiles)
    rebuildMenu()
  }

  private func authoredTransparency(for themeID: String) -> Double {
    let url = themesURL.appendingPathComponent(themeID).appendingPathComponent("theme.json")
    guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]), data.count <= 1_048_576,
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let colors = obj["colors"] as? [String: Any] else { return 30 }
    return Double(authoredThemeTransparency(panel: colors["panel"] as? String))
  }

  private static func appearanceValues(from entry: ThemeTransparencyPreferences.Entry) -> ThemeAppearanceValues {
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

  private static func preferenceEntry(from v: ThemeAppearanceValues) -> ThemeTransparencyPreferences.Entry {
    var overrides = ThemeTransparencyPreferences.AppearanceOverrides()
    overrides.shell = v.shell.flatMap(ThemeTransparencyPreferences.AppearanceShell.init(rawValue:))
    overrides.overlayColor = v.overlayColor
    overrides.imageFocusX = v.imageFocusX
    overrides.imageFocusY = v.imageFocusY
    overrides.imageZoom = v.imageZoom
    overrides.overlayOpacity = v.overlayOpacity
    overrides.textColor = v.textColor
    overrides.mutedColor = v.mutedColor
    overrides.accentColor = v.accentColor
    overrides.caretColor = v.caretColor
    overrides.composerColor = v.composerColor
    overrides.composerBlur = v.composerBlur
    overrides.menuColor = v.menuColor
    overrides.menuTransparency = v.menuTransparency
    overrides.menuBlur = v.menuBlur
    overrides.borderOpacity = v.borderOpacity

    var surfaces = ThemeTransparencyPreferences.Surfaces()
    surfaces.sidebar = v.sidebar
    surfaces.message = v.message
    surfaces.messageFocused = v.messageFocused
    surfaces.composer = v.composer
    surfaces.composerFocused = v.composerFocused

    var entry = ThemeTransparencyPreferences.Entry()
    entry.transparency = v.globalTransparency
    entry.surfaceTransparency = surfaces.isEmpty ? nil : surfaces
    entry.transparencyEnabled = v.transparencyEnabled ? nil : false
    entry.followTheme = v.followTheme ? true : nil
    entry.appearanceOverrides = overrides.isEmpty ? nil : overrides
    if let preset = v.presetKey.flatMap(ThemeTransparencyPreferences.AppearancePreset.init(rawValue:)) {
      entry.appearancePreset = preset
      entry.appearancePresetEditable = true
    }
    return entry
  }
}
