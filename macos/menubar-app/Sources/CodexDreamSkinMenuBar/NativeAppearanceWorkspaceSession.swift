import Foundation
import DreamSkinCore

/// One opening baseline for the inline workspace. Disk writes occur only in save.
@MainActor
final class NativeAppearanceWorkspaceSession {
  typealias Entry = ThemeTransparencyPreferences.Entry
  typealias Profiles = ThemeTransparencyPreferences.AppearanceProfiles
  typealias TransportFactory = (Entry, @escaping (Entry) throws -> Void,
                                @escaping (String?) -> Void) throws -> InWindowAppearanceSession

  private var store: InMemoryAppearanceEdit
  private var cssStore: ThemeSafeCSSStore?
  private var transport: InWindowAppearanceSession?
  private let makeTransport: TransportFactory?
  private let validateTarget: () throws -> Void
  private var pendingProfiles: Profiles?
  private var transportFailure: String?
  private var ended = false
  private var saving = false
  private var livePreviewEnabled: Bool
  private var pendingPreview: Entry?
  private var pendingCSSPreview: String?
  private var previewCompletions: [(Result<Void, Error>) -> Void] = []
  private var cssPreviewCompletions: [(Result<Void, Error>) -> Void] = []
  private var previewInFlight = false
  private var previewGeneration = 0
  private var transportGeneration = 0
  var onPickedPart: ((String?) -> Void)?

  var initialDraft: Entry { store.initialDraft }
  var initialProfiles: Profiles { store.initialProfiles }
  var initialSafeCSS: String { cssStore?.initialCSS ?? "" }
  var supportsLivePreview: Bool { makeTransport != nil && livePreviewEnabled }
  var previewFailure: String? { transportFailure }
  var isPreviewConnected: Bool { transport?.isReadyForControls == true && transportFailure == nil }
  var isPreviewPending: Bool { previewInFlight }

  init(url: URL, themeID: String,
       presets: [ThemeTransparencyPreferences.AppearancePreset: Entry],
       validateTarget: @escaping () throws -> Void = {},
       makeTransport: TransportFactory? = nil, livePreviewEnabled: Bool = true,
       cssStore: ThemeSafeCSSStore? = nil) throws {
    store = try InMemoryAppearanceEdit(url: url, themeID: themeID, presets: presets)
    self.cssStore = cssStore
    self.makeTransport = makeTransport
    self.livePreviewEnabled = livePreviewEnabled
    self.validateTarget = validateTarget
  }

  func setLivePreviewEnabled(_ enabled: Bool) {
    guard livePreviewEnabled != enabled else { return }
    livePreviewEnabled = enabled
    if !enabled {
      cancelPreviewWork()
      retireTransport()
    }
    transportFailure = nil
  }

  func preview(_ entry: Entry) throws {
    guard !ended, !saving else { throw CocoaError(.userCancelled) }
    try validateTarget()
    guard supportsLivePreview else { return }
    try ensureTransport()
    do {
      try transport?.preview(entry)
    } catch {
      transportFailure = "The appearance preview disconnected. Retry to reconnect."
      throw error
    }
  }

  func save(_ entry: Entry, profiles: Profiles, safeCSS: String? = nil) throws {
    guard !ended, !saving, !previewInFlight else { throw CocoaError(.userCancelled) }
    try validateTarget()
    saving = true
    defer { saving = false; pendingProfiles = nil }
    let cssChanged = safeCSS != nil && safeCSS != initialSafeCSS
    if let safeCSS, cssChanged {
      guard cssStore != nil else { throw ThemeSafeCSSError.ioFailed("Safe CSS storage is unavailable.") }
      try cssStore?.save(safeCSS)
    }
    if supportsLivePreview {
      // If theme.css changed, the live watcher will refresh the revision; save preferences cleanly.
      let prefsChanged = entry != initialDraft || profiles != initialProfiles
      if prefsChanged {
        try ensureTransport()
        pendingProfiles = profiles
        try transport?.save(entry)
        transport?.cancelAndWait()
        transport = nil
        transportFailure = nil
      } else if cssChanged {
        // Retire preview transport so the saved theme.css revision takes over cleanly
        transport?.cancelAndWait()
        transport = nil
        transportFailure = nil
      }
    } else {
      try store.save(entry, profiles: profiles)
    }
  }

  func previewSafeCSSAsync(_ css: String, completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      guard !ended, !saving else { throw CocoaError(.userCancelled) }
      try validateTarget()
      guard supportsLivePreview else { completion(.success(())); return }
      pendingCSSPreview = css
      cssPreviewCompletions.append(completion)
      guard !previewInFlight else { return }
      previewInFlight = true
      let generation = previewGeneration
      ensureTransportAsync { [weak self] result in
        guard let self, generation == self.previewGeneration else { return }
        switch result {
        case .success: self.drainPendingPreviews(generation: generation)
        case .failure(let error): self.finishPreview(.failure(error))
        }
      }
    } catch { completion(.failure(error)) }
  }

  func setPickModeAsync(_ active: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      guard !ended, !saving else { throw CocoaError(.userCancelled) }
      try validateTarget()
      guard supportsLivePreview else { completion(.failure(CocoaError(.userCancelled))); return }
      let generation = previewGeneration
      ensureTransportAsync { [weak self] result in
        guard let self, generation == self.previewGeneration else { return }
        switch result {
        case .success:
          guard let transport = self.transport else { completion(.failure(CocoaError(.fileWriteUnknown))); return }
          transport.setPickMode(active, completion: completion)
        case .failure(let error):
          completion(.failure(error))
        }
      }
    } catch { completion(.failure(error)) }
  }

  func highlightPartAsync(_ part: String?, completion: @escaping (Result<Void, Error>) -> Void = { _ in }) {
    guard !ended, !saving, supportsLivePreview, !previewInFlight,
          let transport, transport.isReadyForControls else {
      completion(.success(()))
      return
    }
    transport.highlightPart(part, completion: completion)
  }

  func end() {
    ended = true
    cancelPreviewWork()
    retireTransport()
  }

  /// Keep UI events free while connecting and applying. Slider bursts retain only
  /// the newest draft; all callers complete after that draft has been acknowledged.
  func previewAsync(_ entry: Entry, completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      guard !ended, !saving else { throw CocoaError(.userCancelled) }
      try validateTarget()
      guard supportsLivePreview else { completion(.success(())); return }
      pendingPreview = entry
      previewCompletions.append(completion)
      guard !previewInFlight else { return }
      previewInFlight = true
      let generation = previewGeneration
      ensureTransportAsync { [weak self] result in
        guard let self, generation == self.previewGeneration else { return }
        switch result {
        case .success: self.drainPendingPreviews(generation: generation)
        case .failure(let error): self.finishPreview(.failure(error))
        }
      }
    } catch { completion(.failure(error)) }
  }

  private func drainPendingPreviews(generation: Int) {
    guard generation == previewGeneration, let transport else { return }
    if let entry = pendingPreview {
      pendingPreview = nil
      transport.preview(entry) { [weak self] result in
        guard let self, generation == self.previewGeneration else { return }
        switch result {
        case .failure(let error):
          self.transportFailure = "The appearance preview disconnected. Retry to reconnect."
          self.finishPreview(.failure(error))
        case .success:
          if self.pendingPreview != nil || self.pendingCSSPreview != nil {
            self.drainPendingPreviews(generation: generation)
          } else {
            self.finishPreview(.success(()))
          }
        }
      }
      return
    }
    if let css = pendingCSSPreview {
      pendingCSSPreview = nil
      transport.previewCss(css) { [weak self] result in
        guard let self, generation == self.previewGeneration else { return }
        switch result {
        case .failure(let error):
          if error is ThemeSafeCSSError {
            // Validation error does not disconnect transport; deliver error only to CSS callbacks
            let cssCallbacks = self.cssPreviewCompletions
            self.cssPreviewCompletions.removeAll()
            cssCallbacks.forEach { $0(.failure(error)) }
            if self.pendingPreview != nil || self.pendingCSSPreview != nil {
              self.drainPendingPreviews(generation: generation)
            } else {
              self.finishPreview(.success(()))
            }
          } else {
            self.transportFailure = "The appearance preview disconnected. Retry to reconnect."
            self.finishPreview(.failure(error))
          }
        case .success:
          if self.pendingPreview != nil || self.pendingCSSPreview != nil {
            self.drainPendingPreviews(generation: generation)
          } else {
            self.finishPreview(.success(()))
          }
        }
      }
      return
    }
    finishPreview(.success(()))
  }

  private func finishPreview(_ result: Result<Void, Error>) {
    previewInFlight = false
    pendingPreview = nil
    pendingCSSPreview = nil
    let callbacks = previewCompletions
    previewCompletions.removeAll()
    let cssCallbacks = cssPreviewCompletions
    cssPreviewCompletions.removeAll()
    callbacks.forEach { $0(result) }
    cssCallbacks.forEach { $0(result) }
  }

  private func cancelPreviewWork() {
    previewGeneration += 1
    finishPreview(.failure(CocoaError(.userCancelled)))
  }

  private func retireTransport() {
    transportGeneration += 1
    let old = transport
    transport = nil
    old?.cancel()
  }

  private func ensureTransportAsync(completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      if transportFailure != nil { retireTransport(); transportFailure = nil }
      if transport == nil {
        transport = try newTransport()
        try transport?.start()
      }
      guard let transport else { throw CocoaError(.fileWriteUnknown) }
      transport.waitUntilReady { [weak self] result in
        if case .failure = result {
          self?.transportFailure = "The appearance preview disconnected. Retry to reconnect."
        }
        completion(result)
      }
    } catch {
      retireTransport()
      transportFailure = "The appearance preview disconnected. Retry to reconnect."
      completion(.failure(error))
    }
  }

  private func newTransport() throws -> InWindowAppearanceSession {
    guard let makeTransport else { throw CocoaError(.fileWriteUnknown) }
    transportGeneration += 1
    let generation = transportGeneration
    let session = try makeTransport(store.initialDraft, { [weak self] entry in
      guard let self, !self.ended, self.saving, let profiles = self.pendingProfiles else {
        throw CocoaError(.userCancelled)
      }
      try self.validateTarget()
      try self.store.save(entry, profiles: profiles)
    }, { [weak self] error in
      guard let self, generation == self.transportGeneration else { return }
      self.transportFailure = error
    })
    session.onPickedPart = { [weak self] part in
      guard let self, generation == self.transportGeneration else { return }
      self.onPickedPart?(part)
    }
    return session
  }

  private func ensureTransport() throws {
    if transportFailure != nil {
      // Reconnect transport only: keep the original persistence baseline and draft.
      transport?.cancelAndWait()
      transport = nil
      transportFailure = nil
    }
    guard transport == nil, makeTransport != nil else { return }
    let session = try newTransport()
    transport = session
    do {
      try session.start()
      try session.waitUntilReady()
    } catch {
      session.cancelAndWait()
      transport = nil
      transportFailure = "The appearance preview disconnected. Retry to reconnect."
      throw error
    }
  }
}
