import AppKit
import DreamSkinCore

/// Edits one theme's settings and sends valid drafts to the live preview as controls change.
@MainActor
final class AppearanceSettings: NSObject, NSTextFieldDelegate {
  typealias Preferences = ThemeTransparencyPreferences
  typealias Entry = Preferences.Entry
  typealias Overrides = Preferences.AppearanceOverrides
  typealias Preset = Preferences.AppearancePreset
  typealias Profiles = Preferences.AppearanceProfiles
  typealias Shell = Preferences.AppearanceShell

  private enum Choice: Equatable {
    case custom
    case preset(Preset)
    case profile(String)
  }

  private struct ColorRow {
    let key: WritableKeyPath<Overrides, String?>
    let fallback: String
    let toggle: NSButton
    let well: NSColorWell
  }

  private struct NumberRow {
    let read: (Entry) -> Double?
    let write: (inout Entry, Double?) -> Void
    let fallback: Double
    let isAreaTransparency: Bool
    let keepsTransparency: Bool
    let slider: NSSlider
    let input: NSTextField
  }

  private final class FormDocument: NSView {
    override var isFlipped: Bool { true }
  }

  private let chinese: Bool
  private let authored: Entry
  private let presets: [Preset: Entry]
  private let preview: (Entry) throws -> Void
  private let save: (Entry, Profiles) throws -> Void
  private let document = FormDocument()
  private let presetPicker = NSPopUpButton()
  private let shellPicker = NSPopUpButton()
  private let status = NSTextField(labelWithString: "")
  private let transparencyEnabled = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private let followTheme = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private var draft: Entry
  private var profiles: Profiles
  private var colors: [ColorRow] = []
  private var numbers: [NumberRow] = []
  private var formHeight: CGFloat = 0
  private let formWidth: CGFloat = 470
  private var suppressNumberEditing = false

  /// Loads a detached profile library and migrates previously saved preset edits within the editor.
  init(draft: Entry, authored: Entry, presets: [Preset: Entry], profiles: Profiles, chinese: Bool,
       preview: @escaping (Entry) throws -> Void, save: @escaping (Entry, Profiles) throws -> Void) {
    self.draft = draft
    self.authored = authored
    self.presets = presets
    self.profiles = profiles
    self.chinese = chinese
    self.preview = preview
    self.save = save
    super.init()
    if let preset = draft.appearancePreset {
      self.profiles.selected = nil
      if draft.appearancePresetEditable == true, let template = presets[preset],
         draft.profileSettings != template, profiles.profiles.count < Profiles.limit {
        // Older builds stored edits under the built-in ID. Keep that snapshot even if the next save selects another preset.
        let name = self.profiles.suggestedName(profileBaseName(preset))
        self.draft = draft.profileSettings
        self.profiles.profiles[name] = self.draft
        self.profiles.selected = name
      }
    }
  }

  /// Runs the editor until committed or canceled, retaining live edits after a canceled name prompt.
  func edit() -> Bool {
    let alert = NSAlert()
    alert.messageText = label("Appearance settings", "外观设置")
    alert.informativeText = label("Changes preview live. Edited built-in presets are saved as custom profiles.",
                                 "改动实时预览。修改内置预设后可另存为自定义方案。")
    alert.addButton(withTitle: label("Save", "保存"))
    alert.addButton(withTitle: label("Cancel", "取消"))
    alert.accessoryView = makeForm()
    loadControls()
    if presets.isEmpty {
      showStatus(label("Presets are unavailable. Custom settings are still editable.",
                       "暂时无法读取预设，仍可编辑自定义设置。"), error: true)
    }

    let panel = NSColorPanel.shared
    let wasModal = panel.worksWhenModal
    panel.worksWhenModal = true
    defer {
      colors.forEach { $0.well.deactivate() }
      panel.orderOut(nil)
      panel.worksWhenModal = wasModal
    }

    while alert.runModal() == .alertFirstButtonReturn {
      alert.window.makeFirstResponder(nil)
      if applyControls(), saveDraft() { return true }
    }
    return false
  }

  /// Builds the fixed preset toolbar and the scrollable setting groups beneath it.
  private func makeForm() -> NSView {
    let form = NSView(frame: NSRect(x: 0, y: 0, width: 502, height: 472))
    let presetLabel = NSTextField(labelWithString: label("Profile", "外观方案"))
    presetLabel.frame = NSRect(x: 0, y: 444, width: 55, height: 22)
    form.addSubview(presetLabel)
    presetPicker.frame = NSRect(x: 57, y: 444, width: 181, height: 26)
    presetPicker.setAccessibilityLabel(presetLabel.stringValue)
    buildProfileMenu()
    presetPicker.target = self
    presetPicker.action = #selector(selectPreset(_:))
    form.addSubview(presetPicker)
    let reset = NSButton(title: label("Original (transparency only)", "恢复原版（仅透明度）"),
                         target: self, action: #selector(restoreOriginal))
    reset.bezelStyle = .rounded
    reset.frame = NSRect(x: 244, y: 441, width: 223, height: 31)
    form.addSubview(reset)
    let help = NSButton(title: "", target: self, action: #selector(showResetHelp))
    help.bezelStyle = .helpButton
    help.frame = NSRect(x: 468, y: 442, width: 30, height: 30)
    help.toolTip = resetExplanation
    help.setAccessibilityLabel(resetExplanation)
    form.addSubview(help)

    addHeading(label("Wallpaper", "壁纸"))
    addColor(\.overlayColor, en: "Tint color", zh: "遮罩颜色", fallback: "#20232B")
    addAppearanceNumber(\.overlayOpacity, en: "Tint strength (%)", zh: "遮罩浓度 (%)", max: 100, fallback: 35)

    addHeading(label("Colors", "颜色"))
    let shellTitle = label("Appearance mode", "深浅外观")
    let shellRow = makeRow(title: shellTitle)
    shellPicker.frame = NSRect(x: 196, y: 3, width: 176, height: 24)
    shellPicker.setAccessibilityLabel(shellTitle)
    shellPicker.addItems(withTitles: [label("Theme default", "跟随主题"), label("Follow app", "跟随应用"),
                                      label("Light", "浅色"), label("Dark", "深色")])
    shellPicker.target = self
    shellPicker.action = #selector(changeShell)
    shellRow.addSubview(shellPicker)
    addColor(\.textColor, en: "Main text and icons", zh: "主要文字和图标", fallback: "#F4F5F7")
    addColor(\.mutedColor, en: "Status text and timestamps", zh: "状态文字和时间戳", fallback: "#D3D6DE")
    addColor(\.accentColor, en: "Accent color", zh: "强调色", fallback: "#A3E635")
    addColor(\.caretColor, en: "Input caret color", zh: "输入光标颜色", fallback: "#F4F5F7")

    addHeading(label("Glass", "玻璃样式"))
    addColor(\.composerColor, en: "Input box color", zh: "输入框颜色", fallback: "#20232B")
    addAppearanceNumber(\.composerBlur, en: "Input box blur (px)", zh: "输入框模糊 (px)", max: 60, fallback: 0)
    addColor(\.menuColor, en: "Menu color", zh: "菜单颜色", fallback: "#20232B")
    addAppearanceNumber(\.menuTransparency, en: "Menu transparency (%)", zh: "菜单透明度 (%)",
                        max: 100, fallback: 37, keepsTransparency: true)
    addAppearanceNumber(\.menuBlur, en: "Menu blur (px)", zh: "菜单模糊 (px)", max: 60, fallback: 0)
    addAppearanceNumber(\.borderOpacity, en: "Border strength (%)", zh: "边框浓度 (%)", max: 100, fallback: 0)

    addHeading(label("Area transparency (%)", "区域透明度 (%)"))
    let modeRow = makeRow()
    transparencyEnabled.title = label("Enable area transparency", "启用区域透明度")
    transparencyEnabled.frame = NSRect(x: 0, y: 4, width: 191, height: 22)
    followTheme.title = label("Follow theme for all areas", "全部跟随主题")
    followTheme.frame = NSRect(x: 197, y: 4, width: 251, height: 22)
    for button in [transparencyEnabled, followTheme] {
      button.target = self
      button.action = #selector(changeTransparencyMode)
      modeRow.addSubview(button)
    }
    addNumber(en: "Other backgrounds", zh: "其他背景", max: 100, fallback: authored.transparency ?? 37,
              isAreaTransparency: true, read: { $0.transparency }, write: { $0.transparency = $1 })
    addSurface(\.sidebar, en: "Left sidebar", zh: "左侧栏")
    addSurface(\.message, en: "Conversation card", zh: "会话卡片")
    addSurface(\.messageFocused, en: "Conversation card, selected", zh: "会话卡片（选中）", fallback: \.message)
    addSurface(\.composer, en: "Input box", zh: "输入框")
    addSurface(\.composerFocused, en: "Input box, selected", zh: "输入框（选中）", fallback: \.composer)
    document.frame = NSRect(x: 0, y: 0, width: formWidth, height: formHeight + 4)

    let scroll = NSScrollView(frame: NSRect(x: 0, y: 29, width: 502, height: 405))
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.documentView = document
    scroll.contentView.scroll(to: .zero)
    form.addSubview(scroll)

    status.frame = NSRect(x: 0, y: 1, width: 502, height: 23)
    status.lineBreakMode = .byTruncatingTail
    status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    form.addSubview(status)
    return form
  }

  /// Adds group headers and distinct menu items so display names never determine selection.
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

  /// Adds a titled group with spacing above the rows that follow it.
  private func addHeading(_ title: String) {
    formHeight += 8
    let heading = makeRow(title: title, height: 25)
    (heading.subviews.first as? NSTextField)?.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
  }

  /// Appends a fixed-height row to the flipped scroll document.
  private func makeRow(title: String? = nil, height: CGFloat = 30) -> NSView {
    let row = NSView(frame: NSRect(x: 0, y: formHeight, width: formWidth, height: height))
    formHeight += height
    if let title {
      let caption = NSTextField(labelWithString: title)
      caption.frame = NSRect(x: 0, y: 5, width: 193, height: 19)
      row.addSubview(caption)
    }
    document.addSubview(row)
    return row
  }

  /// Adds an optional RGB picker; an unchecked color uses the theme's color.
  private func addColor(_ key: WritableKeyPath<Overrides, String?>, en: String, zh: String, fallback: String) {
    let title = label(en, zh)
    let row = makeRow()
    let toggle = NSButton(checkboxWithTitle: title, target: self, action: #selector(changeColor(_:)))
    toggle.frame = NSRect(x: 0, y: 3, width: 193, height: 24)
    toggle.tag = colors.count
    row.addSubview(toggle)
    let well = NSColorWell(frame: NSRect(x: 200, y: 3, width: 68, height: 24))
    well.colorWellStyle = .minimal
    if #available(macOS 14.0, *) { well.supportsAlpha = false }
    well.setAccessibilityLabel(title)
    well.target = self
    well.action = #selector(changeColor(_:))
    well.tag = colors.count
    row.addSubview(well)
    colors.append(ColorRow(key: key, fallback: fallback, toggle: toggle, well: well))
  }

  /// Binds a number to an optional appearance override.
  private func addAppearanceNumber(_ key: WritableKeyPath<Overrides, Double?>, en: String, zh: String,
                                   max: Double, fallback: Double, keepsTransparency: Bool = false) {
    addNumber(en: en, zh: zh, max: max, fallback: fallback,
      isAreaTransparency: false, keepsTransparency: keepsTransparency,
      read: { $0.appearanceOverrides?[keyPath: key] },
      write: { entry, value in
        var overrides = entry.appearanceOverrides ?? .init()
        overrides[keyPath: key] = value
        entry.appearanceOverrides = overrides.isEmpty ? nil : overrides
      })
  }

  /// Binds an area transparency row and uses its idle value as the focused fallback when applicable.
  private func addSurface(_ key: WritableKeyPath<Preferences.Surfaces, Double?>, en: String, zh: String,
                          fallback: KeyPath<Preferences.Surfaces, Double?>? = nil) {
    let authoredValue = authored.surfaceTransparency?[keyPath: key]
      ?? fallback.flatMap { authored.surfaceTransparency?[keyPath: $0] }
    let themeValue = authoredValue.flatMap { (0...100).contains($0) ? $0 : nil } ?? 37
    addNumber(en: en, zh: zh, max: 100, fallback: themeValue, isAreaTransparency: true,
      read: { $0.surfaceTransparency?[keyPath: key] },
      write: { entry, value in
        var surfaces = entry.surfaceTransparency ?? .init()
        surfaces[keyPath: key] = value
        entry.surfaceTransparency = surfaces.isEmpty ? nil : surfaces
      })
  }

  /// Adds a bounded slider with an editable, clearable number field.
  private func addNumber(en: String, zh: String, max: Double, fallback: Double, isAreaTransparency: Bool,
                         keepsTransparency: Bool = false,
                         read: @escaping (Entry) -> Double?, write: @escaping (inout Entry, Double?) -> Void) {
    let title = label(en, zh)
    let row = makeRow(title: title)
    let slider = NSSlider(value: fallback, minValue: 0, maxValue: max,
                          target: self, action: #selector(changeSlider(_:)))
    slider.frame = NSRect(x: 197, y: 1, width: 180, height: 27)
    slider.tag = numbers.count
    slider.isContinuous = false
    slider.setAccessibilityLabel(title)
    row.addSubview(slider)
    let input = NSTextField(frame: NSRect(x: 386, y: 3, width: 81, height: 23))
    input.placeholderString = label("Default", "默认")
    input.setAccessibilityLabel(title)
    input.tag = numbers.count
    input.delegate = self
    row.addSubview(input)
    numbers.append(NumberRow(read: read, write: write, fallback: fallback, isAreaTransparency: isAreaTransparency,
                             keepsTransparency: isAreaTransparency || keepsTransparency,
                             slider: slider, input: input))
  }

  /// Displays the draft without generating a preview.
  private func loadControls() {
    suppressNumberEditing = true
    defer { suppressNumberEditing = false }
    selectCurrentPreset()
    let shell = draft.appearanceOverrides?.shell.flatMap { Shell.allCases.firstIndex(of: $0) }
    shellPicker.selectItem(at: shell.map { $0 + 1 } ?? 0)
    for row in colors {
      let value = draft.appearanceOverrides?[keyPath: row.key]
      row.toggle.state = value == nil ? .off : .on
      row.well.color = Self.color(from: value ?? row.fallback)
      row.well.isEnabled = value != nil
    }
    for row in numbers {
      let value = row.read(draft)
      row.input.stringValue = value.map(Self.numberString) ?? ""
      row.slider.doubleValue = value ?? row.fallback
    }
    transparencyEnabled.state = draft.transparencyEnabled == false ? .off : .on
    followTheme.state = draft.followTheme == true ? .on : .off
  }

  /// Reads the current native controls into an entry without touching storage.
  private func readControls(includeAppearance: Bool = true) throws -> Entry {
    var entry = draft
    entry.transparencyEnabled = transparencyEnabled.state == .off ? false : (draft.transparencyEnabled == true ? true : nil)
    entry.followTheme = followTheme.state == .on ? true : (draft.followTheme == false ? false : nil)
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
      let index = shellPicker.indexOfSelectedItem
      if index > 0 { overrides.shell = Shell.allCases[index - 1] }
    }
    entry.appearanceOverrides = overrides.isEmpty ? nil : overrides
    for row in numbers where includeAppearance || row.keepsTransparency {
      let text = row.input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if text.isEmpty {
        row.write(&entry, nil)
        continue
      }
      let maximum = row.slider.maxValue
      guard let value = Double(text), (0...maximum).contains(value) else {
        let name = row.input.accessibilityLabel() ?? ""
        throw InputError.invalid(label("\(name) must be 0–\(Int(maximum)).",
                                       "\(name)须为 0–\(Int(maximum))。"))
      }
      row.write(&entry, value)
    }
    return entry
  }

  private enum InputError: Error { case invalid(String) }

  /// Applies a valid draft and reports preview or validation failures in the form.
  @discardableResult
  private func applyControls() -> Bool {
    do {
      return apply(try readControls())
    } catch InputError.invalid(let message) {
      showStatus(message, error: true)
    } catch {
      showStatus(label("Check the entered values.", "请检查输入的数值。"), error: true)
    }
    return false
  }

  /// Updates only the live preview and keeps its values available for further edits.
  @discardableResult
  private func apply(_ entry: Entry) -> Bool {
    do {
      var updated = entry
      if updated.appearancePreset != nil, updated != draft { updated.appearancePresetEditable = true }
      try preview(updated)
      draft = updated
      showStatus(label("Preview updated", "预览已更新"))
      return true
    } catch Preferences.AppearancePreview.Conflict.preferencesChanged {
      showStatus(label("Settings changed elsewhere. Reopen this window.", "设置已在其他位置更改，请重新打开窗口。"),
                 error: true)
    } catch {
      showStatus(label("Could not update the preview. Try again.", "无法更新预览，请重试。"), error: true)
    }
    return false
  }

  /// Names modified built-ins and commits named edits directly to their existing profile.
  private func saveDraft() -> Bool {
    var entry = draft
    var library = profiles
    if let preset = entry.appearancePreset, let template = presets[preset] {
      if entry.profileSettings == template {
        // Persist the built-in identity so future catalog updates never look like user edits.
        entry = Entry(appearancePreset: preset)
      } else {
        guard library.profiles.count < Profiles.limit else {
          showStatus(label("This theme has reached its custom profile limit.", "此主题的自定义方案已达上限。"), error: true)
          return false
        }
        guard let name = requestProfileName(preset) else { return false }
        library.selected = name
        entry = entry.profileSettings
      }
    }
    if let name = library.selected { library.profiles[name] = entry }
    do {
      try save(entry, library)
      return true
    } catch Preferences.AppearancePreview.Conflict.preferencesChanged {
      showStatus(label("Settings changed elsewhere. Reopen this window.", "设置已在其他位置更改，请重新打开窗口。"),
                 error: true)
    } catch {
      showStatus(label("Could not save appearance settings. Try again.", "无法保存外观设置，请重试。"), error: true)
    }
    return false
  }

  /// Prompts for a unique display name, returning nil without changing the draft if canceled.
  private func requestProfileName(_ preset: Preset) -> String? {
    let dialog = NSAlert()
    dialog.messageText = label("Save as custom profile", "另存为自定义方案")
    dialog.informativeText = label("Enter a name for your edited preset.", "请为修改后的外观方案取名。")
    dialog.addButton(withTitle: label("Save", "保存"))
    dialog.addButton(withTitle: label("Cancel", "取消"))
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 265, height: 24))
    field.stringValue = profiles.suggestedName(profileBaseName(preset))
    field.setAccessibilityLabel(label("Profile name", "方案名称"))
    dialog.accessoryView = field
    dialog.window.initialFirstResponder = field
    while dialog.runModal() == .alertFirstButtonReturn {
      dialog.window.makeFirstResponder(nil)
      let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if Profiles.isValidName(name) && !profiles.containsName(name) { return name }
      dialog.informativeText = label("Enter a unique name of 1–64 characters without control characters.",
                                     "请输入不重复的名称，长度为 1–64 个字符，且不含控制字符。")
    }
    return nil
  }

  /// Uses the visible preset title to make a localized default profile name.
  private func profileBaseName(_ preset: Preset) -> String {
    label("\(presetTitle(preset)) Profile", "\(presetTitle(preset))方案")
  }

  /// Copies the chosen template or saved profile into controls and previews it immediately.
  @objc private func selectPreset(_ sender: NSPopUpButton) {
    guard let choice = sender.selectedItem?.representedObject as? Choice else {
      selectCurrentPreset()
      return
    }
    defer { selectCurrentPreset() }
    switch choice {
    case .preset(let preset):
      guard var template = presets[preset] else {
        showStatus(label("This preset is unavailable.", "暂时无法读取此预设。"), error: true)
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

  /// Synchronizes the popup with the current draft's identity after preview or rollback.
  private func selectCurrentPreset() {
    let choice = draft.appearancePreset.map(Choice.preset) ?? profiles.selected.map(Choice.profile) ?? .custom
    let index = presetPicker.itemArray.firstIndex { ($0.representedObject as? Choice) == choice }
    presetPicker.selectItem(at: index ?? 1)
  }

  private var resetExplanation: String {
    label("Clear colors, tint, blur, borders and preset. Keep all transparency values.",
          "清除预设、外观颜色、遮罩、模糊和边框。保留你设置的透明度。")
  }

  /// Clears appearance and detaches the selected profile while retaining the current transparency draft.
  @objc private func restoreOriginal() {
    do {
      if apply(try readControls(includeAppearance: false).profileSettings) {
        profiles.selected = nil
        loadControls()
      }
    } catch InputError.invalid(let message) {
      showStatus(message, error: true)
    } catch {
      showStatus(label("Check the transparency values.", "请检查透明度数值。"), error: true)
    }
  }

  /// Exposes the original-look button's explanation to mouse and keyboard users.
  @objc private func showResetHelp() { showStatus(resetExplanation) }

  /// Previews a picked color or removes its override when unchecked.
  @objc private func changeColor(_ sender: NSControl) {
    let row = colors[sender.tag]
    row.well.isEnabled = row.toggle.state == .on
    applyControls()
  }

  /// Previews a choice of shell palette.
  @objc private func changeShell() { applyControls() }

  /// Previews the overall follow-theme and enable-area modes.
  @objc private func changeTransparencyMode() { applyControls() }

  /// Previews slider changes on release and keeps the editable text in sync.
  @objc private func changeSlider(_ sender: NSSlider) {
    let row = numbers[sender.tag]
    sender.doubleValue = sender.doubleValue.rounded()
    row.input.stringValue = Self.numberString(sender.doubleValue)
    if row.isAreaTransparency { enableCustomTransparency() }
    applyControls()
  }

  /// Previews typed changes when a numeric field commits or loses focus.
  func controlTextDidEndEditing(_ notification: Notification) {
    guard !suppressNumberEditing, let input = notification.object as? NSTextField else { return }
    let row = numbers[input.tag]
    let text = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    let value = Double(text)
    guard !text.isEmpty || row.read(draft) != nil else { return }
    if row.isAreaTransparency && row.read(draft) != value { enableCustomTransparency() }
    if applyControls() { row.slider.doubleValue = value ?? row.fallback }
  }

  /// Direct region edits leave the global follow mode so the changed value can take effect.
  private func enableCustomTransparency() {
    transparencyEnabled.state = .on
    followTheme.state = .off
  }

  /// Displays the current preview status and keeps details available via the tooltip.
  private func showStatus(_ message: String, error: Bool = false) {
    status.stringValue = message
    status.toolTip = message
    status.textColor = error ? .systemRed : .secondaryLabelColor
  }

  /// Maps the catalog's stable IDs to localized picker titles.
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

  /// Uses the menu bar app's current locale for field labels and status text.
  private func label(_ en: String, _ zh: String) -> String { chinese ? zh : en }

  /// Displays integral presets cleanly and preserves fractional values when present.
  private static func numberString(_ number: Double) -> String {
    number.rounded() == number ? String(Int(number)) : String(number)
  }

  /// Converts a validated hex color to an opaque sRGB swatch.
  private static func color(from hex: String) -> NSColor {
    let rgb = UInt32(hex.dropFirst(), radix: 16) ?? 0
    return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                   green: CGFloat((rgb >> 8) & 255) / 255,
                   blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
}
