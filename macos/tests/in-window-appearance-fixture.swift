import Foundation
import AppKit
import DreamSkinCore

@main
struct InWindowAppearanceFixture {
  @MainActor
  static func main() async throws {
    let arguments = CommandLine.arguments
    let script = URL(fileURLWithPath: arguments[1])
    let mode = arguments[2]
    let url = URL(fileURLWithPath: arguments[3])
    var original = ThemeTransparencyPreferences()
    original.themes["fixture"] = .init(transparency: 11)
    original.themes["unrelated"] = .init(transparency: 77)
    try original.write(to: url)
    let baseline = try Data(contentsOf: url)
    if mode == "workspace-async" || mode == "workspace-async-disconnect" || mode == "workspace-async-cancel" {
      try await runAsyncWorkspace(script: script, mode: mode, url: url, baseline: baseline)
      return
    }
    if mode == "native-main-queue-save" {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        DispatchQueue.main.async {
          do {
            try runNative(script: script, mode: mode, url: url, baseline: baseline)
            continuation.resume()
          } catch { continuation.resume(throwing: error) }
        }
      }
      return
    }
    if mode.hasPrefix("workspace-") {
      try runWorkspace(script: script, mode: mode, url: url, baseline: baseline)
      return
    }
    if mode.hasPrefix("native-") {
      try runNative(script: script, mode: mode, url: url, baseline: baseline)
      return
    }
    var saves = 0
    var completions = 0
    var session: InWindowAppearanceSession?
    let error: String? = try await withCheckedThrowingContinuation { continuation in
      session = InWindowAppearanceSession(script: script, themeID: "fixture", entry: .init(), language: "en", onSave: { entry in
        MainActor.preconditionIsolated()
        saves += 1
        if saves == 1 { precondition(try! Data(contentsOf: url) == baseline) }
        if mode == "reject" && saves == 1 {
          throw NSError(domain: "private", code: 1, userInfo: [NSLocalizedDescriptionKey: "/private/secret/preferences.json"])
        }
        var preferences = try ThemeTransparencyPreferences.read(from: url)
        preferences.themes["fixture"] = entry.isEmpty ? nil : entry
        try preferences.write(to: url)
      }, onFinish: { error in
        MainActor.preconditionIsolated()
        completions += 1
        continuation.resume(returning: error)
      })
      do { try session?.start() } catch { continuation.resume(throwing: error) }
      if mode == "cancel" {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { session?.cancel() }
      }
    }
    withExtendedLifetime(session) {}
    let preferences = try ThemeTransparencyPreferences.read(from: url)
    precondition(preferences.themes["unrelated"] == original.themes["unrelated"])
    let result: [String: Any] = ["saves": saves, "completions": completions, "error": error as Any? ?? NSNull(),
      "transparency": preferences.themes["fixture"]?.transparency as Any? ?? NSNull(),
      "unchanged": try Data(contentsOf: url) == baseline]
    let bytes = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
    print(String(decoding: bytes, as: UTF8.self))
  }
  @MainActor
  static func runNative(script: URL, mode: String, url: URL, baseline: Data) throws {
    var store = try InMemoryAppearanceEdit(url: url, themeID: "fixture")
    var saves = 0
    var completions = 0
    let session = InWindowAppearanceSession(script: script, themeID: "fixture", entry: .init(),
      language: "en", nativeControls: true, onSave: { entry in
        saves += 1
        try store.save(entry)
      }, onFinish: { _ in completions += 1 })
    try session.start()
    try session.waitUntilReady()
    var failed = false
    do {
      if mode.hasPrefix("native-modal-") {
        _ = NSApplication.shared
        let editor = AppearanceSettings(draft: store.initialDraft, authored: .init(transparency: 30),
          presets: [:], profiles: .init(), chinese: false,
          preview: { try session.preview($0) }, save: { entry, _ in try session.save(entry) })
        var callbackError: Error?
        let timer = Timer(timeInterval: 0.1, repeats: false) { _ in
          MainActor.assumeIsolated {
            do {
              guard let root = NSApp.modalWindow?.contentView else { throw CocoaError(.fileReadUnknown) }
              func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
              let controls = descendants(root)
              let slider = controls.compactMap { $0 as? NSSlider }.first { $0.accessibilityLabel() == "Global / other backgrounds" }!
              slider.doubleValue = 42
              _ = slider.sendAction(slider.action!, to: slider.target)
              precondition(try! Data(contentsOf: url) == baseline)
              if mode == "native-modal-conflict" {
                var external = try ThemeTransparencyPreferences.read(from: url)
                external.themes["fixture"] = .init(transparency: 66)
                try external.write(to: url)
              }
              let buttons = controls.compactMap { $0 as? NSButton }
              let title = mode == "native-modal-cancel" ? "Cancel" : "Save"
              buttons.first { $0.title == title }!.performClick(nil)
              if mode == "native-modal-conflict" {
                precondition(NSApp.modalWindow != nil)
                precondition(controls.compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Settings changed elsewhere") })
                failed = true
                buttons.first { $0.title == "Cancel" }!.performClick(nil)
              }
            } catch { callbackError = error; NSApp.stopModal(withCode: .cancel) }
          }
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        precondition(editor.edit() == (mode == "native-modal-save"))
        if let callbackError { throw callbackError }
      } else {
      try session.preview(.init(transparency: 42))
      precondition(try! Data(contentsOf: url) == baseline)
      if mode == "native-conflict" {
        var external = try ThemeTransparencyPreferences.read(from: url)
        external.themes["fixture"] = .init(transparency: 66)
        try external.write(to: url)
      }
      if mode == "native-save" || mode == "native-conflict" || mode == "native-main-queue-save" { try session.save(.init(transparency: 42)) }
      }
    } catch { failed = true }
    session.cancelAndWait()
    precondition(completions == 1)
    let preferences = try ThemeTransparencyPreferences.read(from: url)
    precondition(preferences.themes["unrelated"]?.transparency == 77)
    let result: [String: Any] = ["saves": saves, "completions": completions,
      "transparency": preferences.themes["fixture"]?.transparency as Any? ?? NSNull(),
      "failed": failed, "unchanged": try Data(contentsOf: url) == baseline]
    print(String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self))
  }

  @MainActor
  static func runAsyncWorkspace(script: URL, mode: String, url: URL, baseline: Data) async throws {
    let session = try NativeAppearanceWorkspaceSession(url: url, themeID: "fixture", presets: [:],
      makeTransport: { initial, save, finish in
        InWindowAppearanceSession(script: script, themeID: "fixture", entry: initial,
          language: "en", nativeControls: true, onSave: save, onFinish: finish)
      })
    var ticks = 0
    var callbacks = 0
    let ticker = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in
      MainActor.assumeIsolated { ticks += 1 }
    }
    defer { ticker.invalidate(); session.end() }
    let failure: Bool = await withCheckedContinuation { continuation in
      DispatchQueue.main.async {
        let started = Date()
        let completion: (Result<Void, Error>) -> Void = { result in
          callbacks += 1
          if callbacks == 3 {
            if case .failure = result { continuation.resume(returning: true) }
            else { continuation.resume(returning: false) }
          }
        }
        session.previewAsync(.init(transparency: 42), completion: completion)
        session.previewAsync(.init(transparency: 48), completion: completion)
        session.previewAsync(.init(transparency: 49), completion: completion)
        precondition(Date().timeIntervalSince(started) < 0.1, "Preview dispatch must not wait for ready/ACK")
        if mode == "workspace-async-cancel" {
          let end = Date()
          session.end()
          precondition(Date().timeIntervalSince(end) < 0.1, "Closing while connecting must not block")
        }
      }
    }
    precondition(callbacks == 3)
    precondition(try! Data(contentsOf: url) == baseline)
    if mode == "workspace-async" {
      precondition(!failure && ticks >= 3 && session.isPreviewConnected,
        "Delayed ready/ACK must leave main run loop responsive")
      try session.save(.init(transparency: 49), profiles: .init())
    } else { precondition(failure) }
    let prefs = try ThemeTransparencyPreferences.read(from: url)
    precondition(prefs.themes["unrelated"]?.transparency == 77)
    print(String(decoding: try JSONSerialization.data(withJSONObject: [
      "transparency": prefs.themes["fixture"]?.transparency as Any? ?? NSNull(),
      "failed": failure, "unchanged": try Data(contentsOf: url) == baseline
    ]), as: UTF8.self))
  }

  @MainActor
  static func runWorkspace(script: URL, mode: String, url: URL, baseline: Data) throws {
    if mode == "workspace-offline" {
      let session = try NativeAppearanceWorkspaceSession(url: url, themeID: "fixture", presets: [:])
      try session.preview(.init(transparency: 42))
      precondition(try! Data(contentsOf: url) == baseline)
      try session.save(.init(transparency: 42), profiles: .init())
      session.end()
      var rejected = false
      do { try session.save(.init(transparency: 44), profiles: .init()) } catch { rejected = true }
      precondition(rejected)
      let prefs = try ThemeTransparencyPreferences.read(from: url)
      precondition(prefs.themes["unrelated"]?.transparency == 77)
      print("{\"transparency\":42,\"failed\":false,\"unchanged\":false}")
      return
    }
    var attempts = 0
    let session = try NativeAppearanceWorkspaceSession(url: url, themeID: "fixture", presets: [:],
      makeTransport: { initial, save, finish in
        attempts += 1
        let transportScript = mode == "workspace-retry" && attempts == 1
          ? URL(fileURLWithPath: script.path + ".first") : script
        return InWindowAppearanceSession(script: transportScript, themeID: "fixture", entry: initial, language: "en",
                                  nativeControls: true, onSave: save, onFinish: finish)
      }, livePreviewEnabled: mode != "workspace-transitions")
    if mode == "workspace-transitions" {
      precondition(!session.supportsLivePreview)
      try session.preview(.init(transparency: 35))
      precondition(attempts == 0)
      session.setLivePreviewEnabled(true)
      try session.preview(.init(transparency: 42))
      precondition(attempts == 1 && session.isPreviewConnected)
      session.setLivePreviewEnabled(false)
      precondition(!session.isPreviewConnected && !session.supportsLivePreview)
      try session.save(.init(transparency: 47), profiles: .init())
      precondition(try! ThemeTransparencyPreferences.read(from: url).themes["fixture"]?.transparency == 47)
      session.setLivePreviewEnabled(true)
      try session.preview(.init(transparency: 49))
      precondition(attempts == 2)
      try session.save(.init(transparency: 49), profiles: .init())
      session.end()
      precondition(try! ThemeTransparencyPreferences.read(from: url).themes["unrelated"]?.transparency == 77)
      print("{\"transparency\":49,\"failed\":false,\"unchanged\":false}")
      return
    }
    if mode == "workspace-retry" {
      var firstFailed = false
      do { try session.preview(.init(transparency: 42)) } catch { firstFailed = true }
      precondition(firstFailed)
      try session.preview(.init(transparency: 49))
      precondition(try! Data(contentsOf: url) == baseline)
      var external = try ThemeTransparencyPreferences.read(from: url)
      external.themes["fixture"] = .init(transparency: 66)
      try external.write(to: url)
    }
    var failed = false
    do {
      try session.preview(.init(transparency: 42))
      if mode != "workspace-retry" { precondition(try! Data(contentsOf: url) == baseline) }
      if mode == "workspace-conflict" {
        var external = try ThemeTransparencyPreferences.read(from: url)
        external.themes["fixture"] = .init(transparency: 66)
        try external.write(to: url)
      }
      if mode == "workspace-save" || mode == "workspace-conflict" || mode == "workspace-retry" {
        var profiles = ThemeTransparencyPreferences.AppearanceProfiles()
        profiles.profiles["Work"] = .init(transparency: 42)
        profiles.selected = "Work"
        try session.save(.init(transparency: 42), profiles: profiles)
        profiles.profiles["Work"] = .init(transparency: 48)
        try session.preview(.init(transparency: 48))
        precondition(try! ThemeTransparencyPreferences.read(from: url).themes["fixture"]?.transparency == 42)
        try session.save(.init(transparency: 48), profiles: profiles)
      }
    } catch { failed = true }
    session.end()
    let prefs = try ThemeTransparencyPreferences.read(from: url)
    precondition(prefs.themes["unrelated"]?.transparency == 77)
    if mode == "workspace-save" { precondition(prefs.appearanceProfiles?["fixture"]?.selected == "Work") }
    print(String(decoding: try JSONSerialization.data(withJSONObject: [
      "transparency": prefs.themes["fixture"]?.transparency as Any? ?? NSNull(),
      "failed": failed, "unchanged": try Data(contentsOf: url) == baseline
    ]), as: UTF8.self))
  }

}
