import Foundation

public struct StatusSnapshot: Equatable, Sendable {
  public var session: String
  public var operation: String
  public var operationMessage: String
  public var port: Int
  public var injectorAlive: Bool
  public var cdpOK: Bool
  public var codexRunning: Bool
  public var themeID: String
  public var themeName: String
  public var appliedThemeID: String
  public var appliedThemeName: String

  public init(
    session: String = "unknown",
    operation: String = "",
    operationMessage: String = "",
    port: Int = 9341,
    injectorAlive: Bool = false,
    cdpOK: Bool = false,
    codexRunning: Bool = false,
    themeID: String = "",
    themeName: String = "",
    appliedThemeID: String = "",
    appliedThemeName: String = ""
  ) {
    self.session = session
    self.operation = operation
    self.operationMessage = operationMessage
    self.port = port
    self.injectorAlive = injectorAlive
    self.cdpOK = cdpOK
    self.codexRunning = codexRunning
    self.themeID = themeID
    self.themeName = themeName
    self.appliedThemeID = appliedThemeID
    self.appliedThemeName = appliedThemeName
  }

  public init?(jsonData: Data) {
    guard let object = try? JSONSerialization.jsonObject(with: jsonData),
          let value = object as? [String: Any] else {
      return nil
    }
    session = value["session"] as? String ?? "unknown"
    operation = value["operation"] as? String ?? ""
    operationMessage = value["operationMessage"] as? String ?? ""
    if let number = value["port"] as? NSNumber {
      port = number.intValue
    } else if let text = value["port"] as? String, let parsed = Int(text) {
      port = parsed
    } else {
      port = 9341
    }
    injectorAlive = value["injectorAlive"] as? Bool ?? false
    cdpOK = value["cdpOk"] as? Bool ?? false
    codexRunning = value["codexRunning"] as? Bool ?? false
    themeID = value["themeId"] as? String ?? ""
    themeName = value["themeName"] as? String ?? ""
    appliedThemeID = value["appliedThemeId"] as? String ?? ""
    appliedThemeName = value["appliedThemeName"] as? String ?? ""
  }

  public var busy: Bool {
    operation == "applying" || operation == "pausing"
  }

  public var isReadyForCommunityApply: Bool {
    session == "active"
      && operation.isEmpty
      && injectorAlive
      && cdpOK
      && codexRunning
      && !themeID.isEmpty
      && themeID == appliedThemeID
      && themeID.range(
        of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#,
        options: .regularExpression
      ) != nil
  }

  public var isReadyForAppearancePreview: Bool {
    var status = self
    if status.operation == "success" { status.operation = "" }
    return status.isReadyForCommunityApply
  }

  /// A shared reason for offline editing. Nil means a live handshake may be attempted.
  public func appearancePreviewUnavailableReason(for editingThemeID: String, chinese: Bool, previewConnected: Bool = false) -> String? {
    func text(_ en: String, _ zh: String) -> String { chinese ? zh : en }
    if busy { return text("A theme operation is in progress. Your draft is kept.", "正在处理主题操作，草稿已保留。") }
    if !codexRunning {
      return text("Codex is not running. You can edit and save locally; open Codex to preview.",
                  "Codex 未启动。可离线编辑并保存，打开 Codex 后才能预览。")
    }
    if session == "paused" || session == "off" {
      return text("Skin is paused. You can save locally; resume it to preview.",
                  "皮肤已暂停。可离线保存，恢复皮肤后才能预览。")
    }
    if themeID != editingThemeID || (!appliedThemeID.isEmpty && appliedThemeID != editingThemeID) {
      return text("This theme is not applied. Changes are saved to this theme only; apply it to preview.",
                  "此主题尚未应用。修改仅保存到此主题，应用后才能预览。")
    }
    if session == "stale" || session == "unknown" || operation == "failed" {
      return text("The theme could not be verified. Your draft is kept; reapply the theme to reconnect.",
                  "主题状态未通过确认。草稿已保留，请重新应用主题后连接。")
    }
    if !isReadyForAppearancePreview && !previewConnected {
      return text("Codex is open, but live preview is unavailable. Your draft can be saved locally; reapply the theme to reconnect.",
                  "Codex 已打开，但实时预览不可用。可离线保存，请重新应用主题后连接。")
    }
    return nil
  }

  public var title: String {
    if operation == "applying" { return "Skin 应用中" }
    if operation == "pausing" { return "Skin 暂停中" }
    switch session {
    case "active": return operation == "failed" ? "Skin ON · 操作失败" : "Skin ON"
    case "off", "paused": return operation == "failed" ? "Skin OFF · 操作失败" : "Skin OFF"
    default: return "Skin 异常"
    }
  }
}
