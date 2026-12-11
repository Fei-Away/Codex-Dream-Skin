import Foundation
import CoreFoundation
import Darwin
import DreamSkinCore

@MainActor
final class InWindowAppearanceSession {
  typealias Entry = ThemeTransparencyPreferences.Entry

  private let script: URL
  private let themeID: String
  private let entry: Entry
  private let language: String
  private let nativeControls: Bool
  private var requestID = 0
  private var pendingRequest: Int?
  private var pendingKind: String?
  private var saveReceived = false
  private var controlResult: Bool?
  private var saveFailure: Error?
  private var controlMessage: String?
  private var waiting = false
  var onPickedPart: ((String?) -> Void)?
  private static let maximumControlLineBytes = 280 * 1024
  private var readyCompletion: ((Result<Void, Error>) -> Void)?
  private var controlCompletion: ((Result<Void, Error>) -> Void)?
  private var readyWaitDeadline: DispatchWorkItem?
  private var controlWaitDeadline: DispatchWorkItem?
  private let onSave: (Entry) throws -> Void
  private let onFinish: (String?) -> Void
  private var process: Process?
  private var input: FileHandle?
  private var buffer = Data()
  private var started = false
  private var ready = false
  private var finishing = false
  private var receivedTerminal = false
  private var outputEnded = false
  private var exitStatus: Int32?
  private var cancelled = false
  private var completed = false
  private var failure: String?
  private var deadline: DispatchWorkItem?
  private var terminationDeadline: DispatchWorkItem?
  private var killDeadline: DispatchWorkItem?
  nonisolated private static let maximumLineBytes = 16 * 1024

  init(script: URL, themeID: String, entry: Entry, language: String, nativeControls: Bool = false,
       onSave: @escaping (Entry) throws -> Void, onFinish: @escaping (String?) -> Void) {
    self.nativeControls = nativeControls
    self.script = script
    self.themeID = themeID
    self.entry = entry
    self.language = language
    self.onSave = onSave
    self.onFinish = onFinish
  }

  private var sessionError: String {
    language == "zh" ? "外观编辑器已断开。请重新打开后重试。"
      : "The appearance editor disconnected. Reopen it and try again."
  }

  private var saveError: String {
    language == "zh" ? "外观未能保存。请检查当前主题后重试。"
      : "The appearance could not be saved. Check the active theme and try again."
  }

  var isReadyForControls: Bool { ready && !finishing && !completed && !cancelled && failure == nil }

  func start() throws {
    guard !started, !completed, !themeID.isEmpty, themeID.count <= 256,
          !themeID.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0)
            || $0.properties.generalCategory == .format }), ["en", "zh"].contains(language) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let rawEntry = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entry))
    _ = try Self.decodeEntry(rawEntry)
    var initial: [String: Any] = ["themeID": themeID, "entry": rawEntry, "language": language]
    if nativeControls { initial["controlMode"] = "native" }
    let bytes = try Self.encodeLine(initial)
    let child = Process()
    let stdin = Pipe()
    let stdout = Pipe()
    let stderr = Pipe()
    child.executableURL = URL(fileURLWithPath: "/bin/bash")
    child.arguments = [script.path]
    child.currentDirectoryURL = script.deletingLastPathComponent()
    var environment = ProcessInfo.processInfo.environment
    environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin"
    environment["LC_ALL"] = "en_US.UTF-8"
    environment["DREAMSKIN_LANG"] = language
    child.environment = environment
    child.standardInput = stdin
    child.standardOutput = stdout
    child.standardError = stderr
    child.terminationHandler = { [weak self] child in
      Self.deliverOnMainRunLoop {
        self?.exitStatus = child.terminationStatus
        self?.completeIfExited()
      }
    }
    try child.run()
    started = true
    process = child
    input = stdin.fileHandleForWriting
    DispatchQueue.global(qos: .utility).async {
      let handle = stderr.fileHandleForReading
      defer { try? handle.close() }
      while let data = try? Self.readChunk(from: handle), !data.isEmpty {}
    }
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let handle = stdout.fileHandleForReading
      defer { try? handle.close() }
      do {
        while let data = try Self.readChunk(from: handle), !data.isEmpty {
          let delivery = DispatchSemaphore(value: 0)
          var keepReading = false
          Self.deliverOnMainRunLoop {
            keepReading = self?.consume(data) ?? false
            delivery.signal()
          }
          delivery.wait()
          if !keepReading { break }
        }
      } catch {}
      Self.deliverOnMainRunLoop { self?.didEndOutput() }
    }
    do {
      try input?.write(contentsOf: bytes)
    } catch {
      fail()
    }
    scheduleDeadline(seconds: 60)
  }

  // Deliver pipe events through the run loop as well as ordinary AppKit dispatch.
  // A legacy synchronous save can be invoked inside a main-queue block; dispatching
  // its ACK back to that same queue would starve until the save times out.
  private nonisolated static func deliverOnMainRunLoop(_ body: @escaping @MainActor () -> Void) {
    CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
      MainActor.assumeIsolated { body() }
    }
    CFRunLoopWakeUp(CFRunLoopGetMain())
  }

  func waitUntilReady(completion: @escaping (Result<Void, Error>) -> Void) {
    guard readyCompletion == nil, !waiting else { completion(.failure(CocoaError(.fileWriteUnknown))); return }
    if ready && !completed && !cancelled && failure == nil { completion(.success(())); return }
    guard started, !completed, !cancelled, failure == nil else {
      completion(.failure(CocoaError(.fileWriteUnknown))); return
    }
    readyCompletion = completion
    let deadline = DispatchWorkItem { [weak self] in self?.fail() }
    readyWaitDeadline = deadline
    DispatchQueue.main.asyncAfter(deadline: .now() + 35, execute: deadline)
  }

  func preview(_ entry: Entry, completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      try prepareControl("preview", entry: entry)
      controlCompletion = completion
      let deadline = DispatchWorkItem { [weak self] in self?.fail() }
      controlWaitDeadline = deadline
      DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: deadline)
    } catch { completion(.failure(error)) }
  }

  func previewCss(_ css: String, completion: @escaping (Result<Void, Error>) -> Void) {
    sendRawControl(kind: "preview-css", payload: ["css": css], maxBytes: Self.maximumControlLineBytes, completion: completion)
  }

  func setPickMode(_ active: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    sendRawControl(kind: "pick", payload: ["active": active], maxBytes: Self.maximumLineBytes, completion: completion)
  }

  func highlightPart(_ part: String?, completion: @escaping (Result<Void, Error>) -> Void) {
    sendRawControl(kind: "highlight", payload: ["part": part ?? NSNull()], maxBytes: Self.maximumLineBytes, completion: completion)
  }

  private func sendRawControl(kind: String, payload: [String: Any], maxBytes: Int, completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      guard nativeControls, ready, !finishing, !completed, !cancelled, !waiting, pendingRequest == nil,
            let input else { throw CocoaError(.fileWriteUnknown) }
      requestID += 1
      pendingRequest = requestID
      pendingKind = kind
      saveReceived = false
      controlResult = nil
      saveFailure = nil
      controlMessage = nil
      var frame = payload
      frame["kind"] = kind
      frame["id"] = requestID
      let bytes = try Self.encodeLine(frame, limit: maxBytes)
      do {
        try input.write(contentsOf: bytes)
      } catch { clearPendingControl(); throw error }
      controlCompletion = completion
      let deadline = DispatchWorkItem { [weak self] in self?.fail() }
      controlWaitDeadline = deadline
      DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: deadline)
    } catch { completion(.failure(error)) }
  }

  private func resolveAsyncWaits() {
    let failed = failure != nil || cancelled || completed
    if let callback = readyCompletion, ready || failed {
      readyCompletion = nil
      readyWaitDeadline?.cancel()
      readyWaitDeadline = nil
      callback(failed ? .failure(CocoaError(.fileWriteUnknown)) : .success(()))
    }
    if let callback = controlCompletion, controlResult != nil || failed {
      controlCompletion = nil
      controlWaitDeadline?.cancel()
      controlWaitDeadline = nil
      let err: Error = saveFailure ?? controlMessage.map { ThemeSafeCSSError.invalid($0) } ?? CocoaError(.fileWriteUnknown)
      let result: Result<Void, Error> = !failed && controlResult == true
        ? .success(()) : .failure(err)
      clearPendingControl()
      callback(result)
    }
  }

  private func clearPendingControl() {
    pendingRequest = nil
    pendingKind = nil
    controlResult = nil
    saveFailure = nil
    controlMessage = nil
  }

  // Existing controls use throwing synchronous callbacks. Pump only the run loop while
  // awaiting a bounded transport ACK; never report a queued request as a preview/save.
  func waitUntilReady() throws {
    try waitForResponse(seconds: 35) { self.ready }
  }

  func preview(_ entry: Entry) throws { try sendControl("preview", entry: entry) }
  func save(_ entry: Entry) throws { try sendControl("save", entry: entry) }

  private func prepareControl(_ kind: String, entry: Entry) throws {
    guard nativeControls, ready, !finishing, !completed, !cancelled, !waiting, pendingRequest == nil,
          let input else { throw CocoaError(.fileWriteUnknown) }
    let raw = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entry))
    _ = try Self.decodeEntry(raw)
    requestID += 1
    pendingRequest = requestID
    pendingKind = kind
    saveReceived = false
    controlResult = nil
    saveFailure = nil
    do {
      try input.write(contentsOf: Self.encodeLine(["kind": kind, "id": requestID, "entry": raw]))
    } catch { clearPendingControl(); throw error }
  }

  private func sendControl(_ kind: String, entry: Entry) throws {
    try prepareControl(kind, entry: entry)
    defer { clearPendingControl() }
    try waitForResponse(seconds: 15) { self.controlResult != nil }
    guard controlResult == true else { throw saveFailure ?? CocoaError(.fileWriteUnknown) }
  }

  private func waitForResponse(seconds: Double, until predicate: () -> Bool) throws {
    guard !waiting else { throw CocoaError(.fileWriteUnknown) }
    waiting = true
    defer { waiting = false }
    let end = Date().addingTimeInterval(seconds)
    while !predicate() && !completed && !cancelled && failure == nil && Date() < end {
      RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
    guard predicate(), failure == nil, !cancelled else {
      fail()
      throw CocoaError(.fileWriteUnknown)
    }
  }

  func cancelAndWait() {
    cancel()
    let end = Date().addingTimeInterval(6)
    while !completed && Date() < end {
      RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
  }

  func cancel() {
    guard !completed else { return }
    cancelled = true
    resolveAsyncWaits()
    if !started {
      completed = true
      onFinish(nil)
      return
    }
    stopProcess()
  }

  private static func encodeLine(_ object: [String: Any], limit: Int = maximumLineBytes) throws -> Data {
    var data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    guard !data.isEmpty, data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
    data.append(10)
    return data
  }

  private nonisolated static func readChunk(from handle: FileHandle) throws -> Data? {
    var data = Data(count: 4096)
    let count = data.withUnsafeMutableBytes { bytes in
      Darwin.read(handle.fileDescriptor, bytes.baseAddress, bytes.count)
    }
    if count < 0 {
      if errno == EINTR { return try readChunk(from: handle) }
      throw CocoaError(.fileReadUnknown)
    }
    if count == 0 { return nil }
    data.count = count
    return data
  }

  private static func decodeEntry(_ value: Any) throws -> Entry {
    guard let raw = value as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
    return try ThemeTransparencyPreferences.decodeAppearanceEntry(from: JSONSerialization.data(withJSONObject: raw))
  }

  private func consume(_ data: Data) -> Bool {
    guard !completed, !cancelled else { return false }
    for byte in data {
      if byte == 10 {
        guard !buffer.isEmpty, String(data: buffer, encoding: .utf8) != nil else { fail(); return false }
        let line = buffer
        buffer.removeAll(keepingCapacity: true)
        do { try receive(line); resolveAsyncWaits() } catch { fail(); return false }
      } else {
        guard buffer.count < Self.maximumLineBytes else { fail(); return false }
        buffer.append(byte)
      }
    }
    return true
  }

  private func receive(_ data: Data) throws {
    guard !receivedTerminal, let message = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let kind = message["kind"] as? String else { throw CocoaError(.fileReadCorruptFile) }
    switch kind {
    case "ready":
      guard !ready, !finishing, Set(message.keys) == ["kind"] else { throw CocoaError(.fileReadCorruptFile) }
      ready = true
      scheduleDeadline(seconds: 30 * 60)
    case "control-result":
      let keys = Set(message.keys)
      guard nativeControls, ready, !finishing,
            (keys == ["kind", "id", "saved"] || keys == ["kind", "id", "saved", "message"]),
            let number = message["id"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
            let id = message["id"] as? Int, id == pendingRequest, controlResult == nil,
            let boolean = message["saved"] as? NSNumber, CFGetTypeID(boolean) == CFBooleanGetTypeID(),
            let saved = message["saved"] as? Bool else { throw CocoaError(.fileReadCorruptFile) }
      if let detail = message["message"] {
        guard let text = detail as? String, text.count <= 240 else { throw CocoaError(.fileReadCorruptFile) }
        controlMessage = text
      }
      controlResult = saved
    case "picked":
      guard nativeControls, ready, !finishing, Set(message.keys) == ["kind", "part"],
            let part = message["part"] as? String, SafeCSSPart(rawValue: part) != nil else {
        throw CocoaError(.fileReadCorruptFile)
      }
      let cb = onPickedPart
      DispatchQueue.main.async { cb?(part) }
    case "pick-cancelled":
      guard nativeControls, ready, !finishing, Set(message.keys) == ["kind"] else {
        throw CocoaError(.fileReadCorruptFile)
      }
      let cb = onPickedPart
      DispatchQueue.main.async { cb?(nil) }
    case "save":
      guard (!nativeControls || (pendingKind == "save" && !saveReceived)), ready, !finishing, Set(message.keys) == ["kind", "entry"], let value = message["entry"] else {
        throw CocoaError(.fileReadCorruptFile)
      }
      saveReceived = true
      let draft = try Self.decodeEntry(value)
      let result: [String: Any]
      do {
        try onSave(draft)
        result = ["kind": "save-result", "saved": true]
      } catch let error as ThemeTransparencyPreferences.AppearancePreview.Conflict {
        saveFailure = error
        result = ["kind": "save-result", "saved": false, "message": language == "zh"
          ? "外观设置已在其他位置更改。请取消并重新打开编辑器，以载入最新设置。"
          : "Appearance changed elsewhere. Cancel and reopen the editor to load the latest settings."]
      } catch {
        saveFailure = error
        result = ["kind": "save-result", "saved": false, "message": saveError]
      }
      guard let input else { throw CocoaError(.fileWriteUnknown) }
      try input.write(contentsOf: Self.encodeLine(result))
    case "finishing":
      guard ready, !finishing, Set(message.keys) == ["kind"] else { throw CocoaError(.fileReadCorruptFile) }
      finishing = true
      scheduleDeadline(seconds: 5)
    case "finished":
      guard ready, finishing, Set(message.keys) == ["kind"] else { throw CocoaError(.fileReadCorruptFile) }
      receivedTerminal = true
    case "error":
      guard Set(message.keys) == ["kind", "message"], let detail = message["message"] as? String,
            detail.count <= 240, !detail.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0)
              || $0.properties.generalCategory == .format }) else { throw CocoaError(.fileReadCorruptFile) }
      failure = sessionError
      receivedTerminal = true
      finishing = true
      scheduleDeadline(seconds: 5)
    default:
      throw CocoaError(.fileReadCorruptFile)
    }
  }

  private func scheduleDeadline(seconds: Double) {
    deadline?.cancel()
    let work = DispatchWorkItem { [weak self] in self?.fail() }
    deadline = work
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
  }

  private func fail() {
    guard !completed else { return }
    failure = sessionError
    resolveAsyncWaits()
    stopProcess()
  }

  private func stopProcess() {
    finishing = true
    deadline?.cancel()
    try? input?.close()
    input = nil
    guard terminationDeadline == nil else { return }
    let terminate = DispatchWorkItem { [weak self] in
      guard let self, let process = self.process, process.isRunning else { return }
      process.terminate()
      let force = DispatchWorkItem { [weak self] in
        guard let process = self?.process, process.isRunning else { return }
        Darwin.kill(process.processIdentifier, SIGKILL)
      }
      self.killDeadline = force
      DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: force)
    }
    terminationDeadline = terminate
    DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: terminate)
  }

  private func didEndOutput() {
    outputEnded = true
    if !cancelled && (!buffer.isEmpty || !receivedTerminal) { fail() }
    completeIfExited()
  }

  private func completeIfExited() {
    guard !completed, outputEnded, let exitStatus else { return }
    completed = true
    resolveAsyncWaits()
    deadline?.cancel()
    terminationDeadline?.cancel()
    killDeadline?.cancel()
    try? input?.close()
    input = nil
    process?.terminationHandler = nil
    process = nil
    onFinish(cancelled ? nil : (failure ?? (exitStatus == 0 && receivedTerminal ? nil : sessionError)))
  }

  deinit {
    readyWaitDeadline?.cancel()
    controlWaitDeadline?.cancel()
    deadline?.cancel()
    terminationDeadline?.cancel()
    killDeadline?.cancel()
    try? input?.close()
    if let process, process.isRunning { process.terminate() }
  }
}
