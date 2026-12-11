import CryptoKit
import Foundation

public enum SafeCSSPart: String, CaseIterable, Equatable, Hashable, Sendable {
  case root = "root"
  case navRail = "nav-rail"
  case sidebar = "sidebar"
  case sidebarItem = "sidebar-item"
  case header = "header"
  case main = "main"
  case home = "home"
  case homeHero = "home-hero"
  case projectList = "project-list"
  case thread = "thread"
  case message = "message"
  case codeBlock = "code-block"
  case toolCard = "tool-card"
  case composer = "composer"
  case composerContext = "composer-context"
  case composerToolbar = "composer-toolbar"
  case button = "button"
  case popover = "popover"
  case dialog = "dialog"

  public func title(chinese: Bool) -> String {
    switch self {
    case .root: return chinese ? "根页面" : "Root"
    case .navRail: return chinese ? "图标导航栏" : "Navigation Rail"
    case .sidebar: return chinese ? "左侧栏" : "Sidebar"
    case .sidebarItem: return chinese ? "侧栏会话项" : "Sidebar Item"
    case .header: return chinese ? "顶栏" : "Header"
    case .main: return chinese ? "主内容区" : "Main Area"
    case .home: return chinese ? "首页容器" : "Home"
    case .homeHero: return chinese ? "首页主视觉" : "Home Hero"
    case .projectList: return chinese ? "项目列表" : "Project List"
    case .thread: return chinese ? "会话容器" : "Thread"
    case .message: return chinese ? "消息卡片" : "Message"
    case .codeBlock: return chinese ? "代码块" : "Code Block"
    case .toolCard: return chinese ? "工具卡片" : "Tool Card"
    case .composer: return chinese ? "输入框" : "Composer"
    case .composerContext: return chinese ? "输入上下文栏" : "Composer Context Bar"
    case .composerToolbar: return chinese ? "输入工具栏" : "Composer Toolbar"
    case .button: return chinese ? "按钮／胶囊" : "Button / Pill"
    case .popover: return chinese ? "弹出菜单／浮层" : "Popover / Menu"
    case .dialog: return chinese ? "弹窗浮层" : "Dialog"
    }
  }

  public var symbolName: String {
    switch self {
    case .root: return "macwindow"
    case .navRail: return "sidebar.squares.left"
    case .sidebar: return "sidebar.left"
    case .sidebarItem: return "list.bullet"
    case .header: return "rectangle.topthird.inset.filled"
    case .main: return "rectangle.inset.filled"
    case .home: return "house"
    case .homeHero: return "sparkles"
    case .projectList: return "folder"
    case .thread: return "text.alignleft"
    case .message: return "bubble.left.and.bubble.right"
    case .codeBlock: return "chevron.left.forwardslash.chevron.right"
    case .toolCard: return "wrench.and.screwdriver"
    case .composer: return "keyboard"
    case .composerContext: return "menubar.dock.rectangle"
    case .composerToolbar: return "slider.horizontal.3"
    case .button: return "capsule"
    case .popover: return "rectangle.stack"
    case .dialog: return "macwindow.on.rectangle"
    }
  }

  public func shortTitle(chinese: Bool) -> String {
    switch self {
    case .root: return chinese ? "根页面" : "Root"
    case .navRail: return chinese ? "图标栏" : "Nav Rail"
    case .sidebar: return chinese ? "左侧栏" : "Sidebar"
    case .sidebarItem: return chinese ? "侧栏项" : "List Item"
    case .header: return chinese ? "顶栏" : "Header"
    case .main: return chinese ? "主内容区" : "Main"
    case .home: return chinese ? "首页" : "Home"
    case .homeHero: return chinese ? "首页主视觉" : "Hero"
    case .projectList: return chinese ? "项目列表" : "Projects"
    case .thread: return chinese ? "会话区" : "Thread"
    case .message: return chinese ? "消息卡片" : "Message"
    case .codeBlock: return chinese ? "代码块" : "Code"
    case .toolCard: return chinese ? "工具卡片" : "Tool Card"
    case .composer: return chinese ? "输入框" : "Composer"
    case .composerContext: return chinese ? "上下文栏" : "Context Bar"
    case .composerToolbar: return chinese ? "工具栏" : "Toolbar"
    case .button: return chinese ? "按钮胶囊" : "Button"
    case .popover: return chinese ? "弹出菜单" : "Popover"
    case .dialog: return chinese ? "弹窗" : "Dialog"
    }
  }
}

public enum SafeCSSState: String, CaseIterable, Equatable, Hashable, Sendable {
  case normal = ""
  case hover = "hover"
  case focusVisible = "focus-visible"

  public func title(chinese: Bool) -> String {
    switch self {
    case .normal: return chinese ? "默认" : "Default"
    case .hover: return chinese ? "悬停 :hover" : "Hover"
    case .focusVisible: return chinese ? "聚焦 :focus" : "Focus"
    }
  }

  public func selector(for part: SafeCSSPart) -> String {
    rawValue.isEmpty ? "[data-ds-part=\"\(part.rawValue)\"]" : "[data-ds-part=\"\(part.rawValue)\"]:\(rawValue)"
  }
}

public enum PartShadowPreset: String, CaseIterable, Equatable, Sendable {
  case inherited = ""
  case none = "none"
  case soft = "soft"
  case elevated = "elevated"
  case glow = "glow"

  public func title(chinese: Bool) -> String {
    switch self {
    case .inherited: return chinese ? "跟随主题" : "Theme default"
    case .none: return chinese ? "无阴影" : "None"
    case .soft: return chinese ? "柔和阴影" : "Soft"
    case .elevated: return chinese ? "立体浮起" : "Elevated"
    case .glow: return chinese ? "微光描边" : "Glow"
    }
  }

  public var cssValue: String? {
    switch self {
    case .inherited: return nil
    case .none: return "none"
    case .soft: return "0 4px 16px rgba(0, 0, 0, 0.18)"
    case .elevated: return "0 12px 32px rgba(0, 0, 0, 0.32)"
    case .glow: return "0 0 0 1px rgba(255, 255, 255, 0.16), 0 8px 24px rgba(0, 0, 0, 0.24)"
    }
  }

  public static func matching(cssValue: String?) -> PartShadowPreset {
    guard let raw = cssValue?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
      return .inherited
    }
    if raw == "none" { return .none }
    for preset in [PartShadowPreset.soft, .elevated, .glow] {
      if preset.cssValue?.lowercased() == raw { return preset }
    }
    return .inherited
  }
}

public struct PartStyleDraft: Equatable, Sendable {
  public var backgroundColor: String?
  public var backgroundAlpha: Double?
  public var textColor: String?
  public var opacity: Double?
  public var blur: Double?
  public var borderRadius: Double?
  public var borderWidth: Double?
  public var borderColor: String?
  public var shadow: PartShadowPreset
  public var fontSize: Double?
  public var fontWeight: Int?

  public init(
    backgroundColor: String? = nil,
    backgroundAlpha: Double? = nil,
    textColor: String? = nil,
    opacity: Double? = nil,
    blur: Double? = nil,
    borderRadius: Double? = nil,
    borderWidth: Double? = nil,
    borderColor: String? = nil,
    shadow: PartShadowPreset = .inherited,
    fontSize: Double? = nil,
    fontWeight: Int? = nil
  ) {
    self.backgroundColor = backgroundColor
    self.backgroundAlpha = backgroundAlpha
    self.textColor = textColor
    self.opacity = opacity
    self.blur = blur
    self.borderRadius = borderRadius
    self.borderWidth = borderWidth
    self.borderColor = borderColor
    self.shadow = shadow
    self.fontSize = fontSize
    self.fontWeight = fontWeight
  }

  public var isEmpty: Bool {
    backgroundColor == nil && textColor == nil && opacity == nil && blur == nil
      && borderRadius == nil && borderWidth == nil && borderColor == nil
      && shadow == .inherited && fontSize == nil && fontWeight == nil
  }
}

/// Non-destructive parser/serializer for Safe CSS `[data-ds-part="..."]` rules.
/// Preserves existing author declarations (such as `var(--ds-theme-color-*)`) when
/// updating individual visual properties.
public struct SafeCSSDocument: Equatable, Sendable {
  public struct Declaration: Equatable, Sendable {
    public var property: String
    public var value: String

    public init(property: String, value: String) {
      self.property = property
      self.value = value
    }
  }

  public struct Rule: Equatable, Sendable {
    public var part: SafeCSSPart
    public var state: SafeCSSState
    public var declarations: [Declaration]

    public init(part: SafeCSSPart, state: SafeCSSState, declarations: [Declaration]) {
      self.part = part
      self.state = state
      self.declarations = declarations
    }
  }

  public var rules: [Rule]

  public init(rules: [Rule] = []) {
    self.rules = rules
  }

  public static let fallbackCSS = "[data-ds-part=\"root\"] {\n  background-color: var(--ds-theme-color-background);\n}\n"

  /// Parse standard Safe CSS rules. Returns nil if the input contains syntax outside
  /// simple `[data-ds-part="..."](:state)? { prop: val; }` blocks so raw edits are never corrupted.
  public static func parse(_ source: String) -> SafeCSSDocument? {
    let stripped = stripComments(source)
    let chars = Array(stripped)
    var index = 0
    var rules: [Rule] = []

    func skipWS() {
      while index < chars.count && chars[index].isWhitespace { index += 1 }
    }

    while true {
      skipWS()
      if index >= chars.count { break }
      let selStart = index
      while index < chars.count && chars[index] != "{" {
        if chars[index] == "}" { return nil }
        index += 1
      }
      guard index < chars.count else { return nil }
      let selectorRaw = String(chars[selStart..<index]).trimmingCharacters(in: .whitespacesAndNewlines)
      guard let (part, state) = parseSelector(selectorRaw) else { return nil }
      index += 1 // skip '{'
      let bodyStart = index
      while index < chars.count && chars[index] != "}" {
        if chars[index] == "{" { return nil }
        index += 1
      }
      guard index < chars.count else { return nil }
      let bodyRaw = String(chars[bodyStart..<index])
      index += 1 // skip '}'

      var declarations: [Declaration] = []
      for rawDecl in bodyRaw.split(separator: ";") {
        let trimmed = rawDecl.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }
        guard let colon = trimmed.firstIndex(of: ":") else { return nil }
        let prop = trimmed[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let val = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prop.isEmpty, !val.isEmpty else { return nil }
        declarations.append(Declaration(property: prop, value: val))
      }
      if !declarations.isEmpty {
        if let existingIdx = rules.firstIndex(where: { $0.part == part && $0.state == state }) {
          for decl in declarations {
            if let dIdx = rules[existingIdx].declarations.firstIndex(where: { $0.property == decl.property }) {
              rules[existingIdx].declarations[dIdx] = decl
            } else {
              rules[existingIdx].declarations.append(decl)
            }
          }
        } else {
          rules.append(Rule(part: part, state: state, declarations: declarations))
        }
      }
    }
    return SafeCSSDocument(rules: rules)
  }

  public func customizedParts() -> Set<SafeCSSPart> {
    Set(rules.filter { !$0.declarations.isEmpty && !isDefaultRootBoilerplate($0) }.map(\.part))
  }

  public func partSignature(for part: SafeCSSPart) -> String {
    rules
      .filter { $0.part == part && !$0.declarations.isEmpty && !isDefaultRootBoilerplate($0) }
      .sorted { $0.state.rawValue < $1.state.rawValue }
      .map { rule in
        let decls = rule.declarations.map { "\($0.property):\($0.value)" }.joined(separator: ";")
        return "\(rule.state.rawValue){\(decls)}"
      }
      .joined(separator: "|")
  }

  public func summaryTags(for part: SafeCSSPart, state: SafeCSSState, chinese: Bool) -> [String] {
    let d = draft(for: part, state: state)
    var tags: [String] = []
    if let bg = d.backgroundColor {
      let a = Int((d.backgroundAlpha ?? 100).rounded())
      tags.append(a < 100 ? "\(chinese ? "背景" : "BG") \(bg) \(a)%" : "\(chinese ? "背景" : "BG") \(bg)")
    }
    if let tc = d.textColor { tags.append("\(chinese ? "文字" : "Text") \(tc)") }
    if let op = d.opacity { tags.append("\(chinese ? "不透明度" : "Opacity") \(Int(op.rounded()))%") }
    if let bl = d.blur { tags.append("\(chinese ? "模糊" : "Blur") \(Int(bl.rounded()))px") }
    if let rd = d.borderRadius { tags.append("\(chinese ? "圆角" : "Radius") \(Int(rd.rounded()))px") }
    if let bw = d.borderWidth { tags.append("\(chinese ? "边框" : "Border") \(Int(bw.rounded()))px") }
    if d.shadow != .inherited { tags.append(d.shadow.title(chinese: chinese)) }
    if let fs = d.fontSize { tags.append("\(Int(fs.rounded()))px") }
    if let fw = d.fontWeight { tags.append("W\(fw)") }
    return tags
  }

  private func isDefaultRootBoilerplate(_ rule: Rule) -> Bool {
    guard rule.part == .root, rule.state == .normal, rule.declarations.count == 1 else { return false }
    let decl = rule.declarations[0]
    return decl.property == "background-color"
      && decl.value.trimmingCharacters(in: .whitespacesAndNewlines) == "var(--ds-theme-color-background)"
  }

  public func draft(for part: SafeCSSPart, state: SafeCSSState) -> PartStyleDraft {
    guard let rule = rules.first(where: { $0.part == part && $0.state == state }) else {
      return PartStyleDraft()
    }
    func value(_ prop: String) -> String? {
      rule.declarations.last(where: { $0.property == prop })?.value
    }
    var out = PartStyleDraft()
    if let bg = value("background-color"), let parsed = Self.parseColor(bg) {
      out.backgroundColor = parsed.hex
      out.backgroundAlpha = parsed.alpha
    }
    if let color = value("color"), let parsed = Self.parseColor(color) {
      out.textColor = parsed.hex
    }
    if let op = value("opacity"), let num = Double(op), (0...1).contains(num) {
      out.opacity = (num * 100).rounded()
    }
    if let bf = value("backdrop-filter"), let px = Self.parseBlurPx(bf) {
      out.blur = px
    }
    if let br = value("border-radius"), let px = Self.parsePx(br) {
      out.borderRadius = px
    }
    if let bw = value("border-width"), let px = Self.parsePx(bw) {
      out.borderWidth = px
    }
    if let bc = value("border-color"), let parsed = Self.parseColor(bc) {
      out.borderColor = parsed.hex
    }
    out.shadow = PartShadowPreset.matching(cssValue: value("box-shadow"))
    if let fs = value("font-size"), let px = Self.parsePx(fs) {
      out.fontSize = px
    }
    if let fw = value("font-weight"), let w = Int(fw), [400, 500, 600, 700].contains(w) {
      out.fontWeight = w
    }
    return out
  }

  public mutating func apply(_ draft: PartStyleDraft, to part: SafeCSSPart, state: SafeCSSState) {
    var existingDecls = rules.first(where: { $0.part == part && $0.state == state })?.declarations ?? []
    let managedProps: Set<String> = [
      "background-color", "color", "opacity", "backdrop-filter",
      "border-radius", "border-width", "border-style", "border-color",
      "box-shadow", "font-size", "font-weight"
    ]

    func setOrRemove(_ prop: String, _ newValue: String?, preserveUnparseable: ((String) -> Bool)? = nil) {
      if let newValue {
        if let idx = existingDecls.firstIndex(where: { $0.property == prop }) {
          existingDecls[idx].value = newValue
        } else {
          existingDecls.append(Declaration(property: prop, value: newValue))
        }
      } else {
        existingDecls.removeAll { decl in
          guard decl.property == prop else { return false }
          if let preserve = preserveUnparseable, preserve(decl.value) { return false }
          return true
        }
      }
    }

    // Preserve authored var(--ds-theme-*) declarations when visual control is unset
    let isVarToken: (String) -> Bool = { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("var(") }

    if let hex = draft.backgroundColor {
      let alpha = min(100, max(0, draft.backgroundAlpha ?? 100))
      if alpha < 100, let rgb = Self.hexToRGB(hex) {
        let a = Self.formatAlpha(alpha / 100.0)
        setOrRemove("background-color", "rgba(\(rgb.0), \(rgb.1), \(rgb.2), \(a))")
      } else {
        setOrRemove("background-color", hex.lowercased())
      }
    } else {
      setOrRemove("background-color", nil, preserveUnparseable: isVarToken)
    }

    setOrRemove("color", draft.textColor?.lowercased(), preserveUnparseable: isVarToken)
    setOrRemove("opacity", draft.opacity.map { Self.formatAlpha(min(1.0, max(0.65, $0 / 100.0))) })
    setOrRemove("backdrop-filter", draft.blur.map { "blur(\(min(30, max(0, Int($0.rounded()))))px)" })
    setOrRemove("border-radius", draft.borderRadius.map { "\(min(28, max(0, Int($0.rounded()))))px" })

    if let bw = draft.borderWidth {
      let widthPx = min(4, max(0, Int(bw.rounded())))
      setOrRemove("border-width", "\(widthPx)px")
      setOrRemove("border-style", widthPx > 0 ? "solid" : "none")
    } else {
      setOrRemove("border-width", nil)
      if draft.borderColor == nil { setOrRemove("border-style", nil) }
    }
    setOrRemove("border-color", draft.borderColor?.lowercased(), preserveUnparseable: isVarToken)

    if let shadowVal = draft.shadow.cssValue {
      setOrRemove("box-shadow", shadowVal)
    } else {
      setOrRemove("box-shadow", nil, preserveUnparseable: { PartShadowPreset.matching(cssValue: $0) == .inherited })
    }

    setOrRemove("font-size", draft.fontSize.map { "\(min(20, max(12, Int($0.rounded()))))px" })
    setOrRemove("font-weight", draft.fontWeight.map(String.init))

    _ = managedProps
    if let idx = rules.firstIndex(where: { $0.part == part && $0.state == state }) {
      if existingDecls.isEmpty {
        rules.remove(at: idx)
      } else {
        rules[idx].declarations = existingDecls
      }
    } else if !existingDecls.isEmpty {
      rules.append(Rule(part: part, state: state, declarations: existingDecls))
    }
  }

  public mutating func removeRule(for part: SafeCSSPart, state: SafeCSSState) {
    rules.removeAll { $0.part == part && $0.state == state }
  }

  public func serialize() -> String {
    guard !rules.isEmpty else { return "" }
    return rules.map { rule in
      let body = rule.declarations.map { "  \($0.property): \($0.value);" }.joined(separator: "\n")
      return "\(rule.state.selector(for: rule.part)) {\n\(body)\n}"
    }.joined(separator: "\n\n") + "\n"
  }

  // MARK: - Helpers

  private static func stripComments(_ source: String) -> String {
    var out = ""
    let chars = Array(source)
    var i = 0
    while i < chars.count {
      if i + 1 < chars.count && chars[i] == "/" && chars[i + 1] == "*" {
        i += 2
        while i + 1 < chars.count && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
        i += 2
      } else {
        out.append(chars[i])
        i += 1
      }
    }
    return out
  }

  private static func parseSelector(_ raw: String) -> (SafeCSSPart, SafeCSSState)? {
    guard raw.hasPrefix("[data-ds-part=\"") else { return nil }
    let afterPrefix = raw.dropFirst("[data-ds-part=\"".count)
    guard let closeQuote = afterPrefix.firstIndex(of: "\"") else { return nil }
    let partName = String(afterPrefix[..<closeQuote])
    guard let part = SafeCSSPart(rawValue: partName) else { return nil }
    let rest = String(afterPrefix[afterPrefix.index(after: closeQuote)...])
    if rest == "]" { return (part, .normal) }
    if rest.hasPrefix("]:") {
      let stateRaw = String(rest.dropFirst(2))
      guard let state = SafeCSSState(rawValue: stateRaw), state != .normal else { return nil }
      return (part, state)
    }
    return nil
  }

  private static func parseColor(_ raw: String) -> (hex: String, alpha: Double)? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("#") {
      let digits = String(s.dropFirst())
      if digits.count == 6, UInt32(digits, radix: 16) != nil {
        return ("#\(digits.uppercased())", 100)
      }
      if digits.count == 3, UInt32(digits, radix: 16) != nil {
        let expanded = digits.map { "\($0)\($0)" }.joined().uppercased()
        return ("#\(expanded)", 100)
      }
      if digits.count == 8, let val = UInt32(digits, radix: 16) {
        let rgb = String(digits.prefix(6)).uppercased()
        let alpha = (Double(val & 0xFF) / 255.0 * 100.0).rounded()
        return ("#\(rgb)", alpha)
      }
      return nil
    }
    let lower = s.lowercased()
    if lower.hasPrefix("rgba(") && lower.hasSuffix(")") {
      let inner = lower.dropFirst(5).dropLast()
      let parts = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
      guard parts.count == 4,
            let r = Int(parts[0]), (0...255).contains(r),
            let g = Int(parts[1]), (0...255).contains(g),
            let b = Int(parts[2]), (0...255).contains(b),
            let a = Double(parts[3]), (0...1).contains(a) else { return nil }
      return (String(format: "#%02X%02X%02X", r, g, b), (a * 100).rounded())
    }
    if lower.hasPrefix("rgb(") && lower.hasSuffix(")") {
      let inner = lower.dropFirst(4).dropLast()
      let parts = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
      guard parts.count == 3,
            let r = Int(parts[0]), (0...255).contains(r),
            let g = Int(parts[1]), (0...255).contains(g),
            let b = Int(parts[2]), (0...255).contains(b) else { return nil }
      return (String(format: "#%02X%02X%02X", r, g, b), 100)
    }
    return nil
  }

  private static func hexToRGB(_ hex: String) -> (Int, Int, Int)? {
    guard hex.hasPrefix("#"), hex.count == 7, let val = UInt32(hex.dropFirst(), radix: 16) else { return nil }
    return (Int((val >> 16) & 0xFF), Int((val >> 8) & 0xFF), Int(val & 0xFF))
  }

  private static func formatAlpha(_ alpha: Double) -> String {
    let clamped = min(1.0, max(0.0, alpha))
    let rounded = (clamped * 100).rounded() / 100
    if rounded == 0 { return "0" }
    if rounded == 1 { return "1" }
    var text = String(format: "%.2f", rounded)
    while text.hasSuffix("0") { text.removeLast() }
    if text.hasSuffix(".") { text.removeLast() }
    return text
  }

  private static func parsePx(_ raw: String) -> Double? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if s == "0" { return 0 }
    guard s.hasSuffix("px"), let n = Double(s.dropLast(2)), n >= 0 else { return nil }
    return n.rounded()
  }

  private static func parseBlurPx(_ raw: String) -> Double? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard s.hasPrefix("blur(") && s.hasSuffix(")") else { return nil }
    return parsePx(String(s.dropFirst(5).dropLast()))
  }
}

public enum ThemeSafeCSSError: LocalizedError, Equatable {
  case conflict
  case invalid(String)
  case ioFailed(String)

  public var errorDescription: String? {
    switch self {
    case .conflict:
      return "Theme CSS was changed elsewhere. Reload the latest theme before saving."
    case .invalid(let detail):
      return detail
    case .ioFailed(let detail):
      return detail
    }
  }
}

/// Baseline-tracked, fail-closed Safe CSS store for `themes/<id>/theme.css` (and staged `theme/theme.css`).
public struct ThemeSafeCSSStore {
  public static let maxBytes = 256 * 1024

  public let stateRoot: URL
  public let themeID: String
  public private(set) var initialCSS: String
  private var baselineDigest: String?
  private let validateCSS: (String) throws -> Void

  public init(
    stateRoot: URL,
    themeID: String,
    validateCSS: @escaping (String) throws -> Void
  ) throws {
    self.stateRoot = stateRoot
    self.themeID = themeID
    self.validateCSS = validateCSS
    let cssURL = Self.savedCSSURL(stateRoot: stateRoot, themeID: themeID)
    let loaded = try Self.readCSSIfPresent(at: cssURL)
    self.initialCSS = loaded?.text ?? ""
    self.baselineDigest = loaded?.digest
  }

  public static func savedCSSURL(stateRoot: URL, themeID: String) -> URL {
    stateRoot
      .appendingPathComponent("themes", isDirectory: true)
      .appendingPathComponent(themeID, isDirectory: true)
      .appendingPathComponent("theme.css", isDirectory: false)
  }

  public mutating func save(_ nextCSS: String) throws {
    if nextCSS == initialCSS { return }
    let trimmed = nextCSS.trimmingCharacters(in: .whitespacesAndNewlines)
    let toPersist = trimmed.isEmpty ? SafeCSSDocument.fallbackCSS : nextCSS
    let bytes = Data(toPersist.utf8)
    guard !bytes.isEmpty, bytes.count <= Self.maxBytes else {
      throw ThemeSafeCSSError.invalid("Safe CSS must be between 1 and \(Self.maxBytes) bytes.")
    }

    // Fail-closed validation through the shared Safe CSS contract before touching disk
    try validateCSS(toPersist)

    let savedURL = Self.savedCSSURL(stateRoot: stateRoot, themeID: themeID)
    let current = try Self.readCSSIfPresent(at: savedURL)
    if current?.digest != baselineDigest {
      throw ThemeSafeCSSError.conflict
    }

    let parentDir = savedURL.deletingLastPathComponent()
    guard FileManager.default.fileExists(atPath: parentDir.path) else {
      throw ThemeSafeCSSError.ioFailed("Saved theme folder does not exist.")
    }
    try Self.writeAtomically(bytes, to: savedURL)

    // Mirror into staged active theme/theme.css when this theme is currently staged
    let activeDir = stateRoot.appendingPathComponent("theme", isDirectory: true)
    let activeConfig = activeDir.appendingPathComponent("theme.json")
    if let data = try? Data(contentsOf: activeConfig, options: [.mappedIfSafe]),
       data.count <= 1_048_576,
       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       (obj["id"] as? String) == themeID {
      let activeCSS = activeDir.appendingPathComponent("theme.css")
      try Self.writeAtomically(bytes, to: activeCSS)
    }

    initialCSS = toPersist
    baselineDigest = Self.sha256Hex(bytes)
  }

  private static func readCSSIfPresent(at url: URL) throws -> (text: String, digest: String)? {
    let fm = FileManager.default
    var isDir: ObjCBool = false
    let exists = fm.fileExists(atPath: url.path, isDirectory: &isDir)
    if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
      throw ThemeSafeCSSError.ioFailed("theme.css must not be a symbolic link.")
    }
    guard exists else { return nil }
    guard !isDir.boolValue else {
      throw ThemeSafeCSSError.ioFailed("theme.css must be a regular file.")
    }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
    guard data.count <= maxBytes else {
      throw ThemeSafeCSSError.invalid("theme.css exceeds the 256 KiB safety limit.")
    }
    guard let text = String(data: data, encoding: .utf8) else {
      throw ThemeSafeCSSError.invalid("theme.css is not valid UTF-8.")
    }
    return (text, sha256Hex(data))
  }

  private static func writeAtomically(_ data: Data, to url: URL) throws {
    if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
      throw ThemeSafeCSSError.ioFailed("Refusing to write through symbolic link.")
    }
    try data.write(to: url, options: .atomic)
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }

  private static func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
}
