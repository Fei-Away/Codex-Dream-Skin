import AppKit
import DreamSkinCore

/// Per-part visual customization state compared against the theme's last-saved Safe CSS baseline.
enum PartCustomizationStatus: Equatable {
  case none
  case saved
  case modified
}

/// Compact flat tile representing one registered Codex DOM part (`[data-ds-part="..."]`).
@MainActor
private final class PartTileButton: NSControl {
  let part: SafeCSSPart
  var onClick: ((SafeCSSPart) -> Void)?

  var titleText: String = "" { didSet { needsDisplay = true } }
  var status: PartCustomizationStatus = .none {
    didSet { if oldValue != status { needsDisplay = true } }
  }
  var isSelectedTile: Bool = false {
    didSet { if oldValue != isSelectedTile { needsDisplay = true } }
  }
  private var hovered = false {
    didSet { if oldValue != hovered { needsDisplay = true } }
  }
  private var trackingAreaRef: NSTrackingArea?

  override var isFlipped: Bool { true }
  override func isAccessibilityElement() -> Bool { true }

  init(part: SafeCSSPart) {
    self.part = part
    super.init(frame: .zero)
    wantsLayer = true
    identifier = NSUserInterfaceItemIdentifier("theme-library.part-tile.\(part.rawValue)")
    setAccessibilityIdentifier("theme-library.part-tile.\(part.rawValue)")
    setAccessibilityRole(.button)
  }

  required init?(coder: NSCoder) { nil }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingAreaRef { removeTrackingArea(existing) }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingAreaRef = area
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }

  override func mouseUp(with event: NSEvent) {
    guard isEnabled else { return }
    let pt = convert(event.locationInWindow, from: nil)
    if bounds.contains(pt) {
      onClick?(part)
    }
  }

  override func accessibilityPerformPress() -> Bool {
    guard isEnabled else { return false }
    onClick?(part)
    return true
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let rect = bounds.insetBy(dx: 0.75, dy: 0.75)
    let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)

    // Fill
    let fill: NSColor
    if isSelectedTile {
      fill = NSColor.controlAccentColor.withAlphaComponent(dark ? 0.24 : 0.13)
    } else if status == .modified {
      fill = NSColor.systemOrange.withAlphaComponent(dark ? 0.14 : 0.08)
    } else if status == .saved {
      fill = NSColor.systemGreen.withAlphaComponent(dark ? 0.13 : 0.07)
    } else if hovered {
      fill = dark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.045)
    } else {
      fill = dark ? NSColor.white.withAlphaComponent(0.035) : NSColor.black.withAlphaComponent(0.022)
    }
    fill.setFill()
    path.fill()

    // Stroke
    let stroke: NSColor
    let lineW: CGFloat
    if isSelectedTile {
      stroke = NSColor.controlAccentColor.withAlphaComponent(0.90)
      lineW = 1.4
    } else if status == .modified {
      stroke = NSColor.systemOrange.withAlphaComponent(dark ? 0.55 : 0.45)
      lineW = 1.0
    } else if status == .saved {
      stroke = NSColor.systemGreen.withAlphaComponent(dark ? 0.50 : 0.40)
      lineW = 1.0
    } else {
      stroke = dark ? NSColor.white.withAlphaComponent(0.10) : NSColor.black.withAlphaComponent(0.09)
      lineW = 0.8
    }
    stroke.setStroke()
    path.lineWidth = lineW
    path.stroke()

    // Left SF Symbol icon
    let iconSize: CGFloat = 13
    let iconX: CGFloat = 8
    let iconY = floor((bounds.height - iconSize) / 2)
    if let img = NSImage(systemSymbolName: part.symbolName, accessibilityDescription: nil) {
      let config = NSImage.SymbolConfiguration(pointSize: 11, weight: isSelectedTile ? .semibold : .regular)
      let styled = img.withSymbolConfiguration(config) ?? img
      let tint: NSColor = isSelectedTile ? .controlAccentColor
        : (status == .saved ? .systemGreen : (status == .modified ? .systemOrange : .secondaryLabelColor))
      let tinted = NSImage(size: styled.size, flipped: false) { r in
        styled.draw(in: r)
        tint.set()
        r.fill(using: .sourceAtop)
        return true
      }
      tinted.draw(in: NSRect(x: iconX, y: iconY, width: iconSize, height: iconSize))
    }

    // Right status indicator: green checkmark for saved, amber dot for unsaved modified
    let badgeSpace: CGFloat = status == .none ? 6 : 20
    if status == .saved {
      if let check = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil) {
        let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
        let styled = check.withSymbolConfiguration(cfg) ?? check
        let tinted = NSImage(size: styled.size, flipped: false) { r in
          styled.draw(in: r)
          NSColor.systemGreen.set()
          r.fill(using: .sourceAtop)
          return true
        }
        tinted.draw(in: NSRect(x: bounds.width - 18, y: floor((bounds.height - 12) / 2), width: 12, height: 12))
      }
    } else if status == .modified {
      let dot = NSBezierPath(ovalIn: NSRect(x: bounds.width - 14, y: floor((bounds.height - 7) / 2), width: 7, height: 7))
      NSColor.systemOrange.setFill()
      dot.fill()
    }

    // Label
    let textX = iconX + iconSize + 5
    let textW = max(16, bounds.width - textX - badgeSpace)
    let para = NSMutableParagraphStyle()
    para.lineBreakMode = .byTruncatingTail
    let font = NSFont.systemFont(ofSize: 11.5, weight: isSelectedTile ? .semibold : .medium)
    let color: NSColor = isEnabled
      ? (isSelectedTile ? .labelColor : .labelColor.withAlphaComponent(0.88))
      : .disabledControlTextColor
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: color,
      .paragraphStyle: para,
    ]
    let nsTitle = titleText as NSString
    let measuredH = ceil(nsTitle.size(withAttributes: attrs).height)
    nsTitle.draw(in: NSRect(x: textX, y: floor((bounds.height - measuredH) / 2), width: textW, height: measuredH),
                 withAttributes: attrs)
  }
}

/// Visual + raw Safe CSS inspector for per-part Codex styling (`[data-ds-part="..."]`).
/// Displays all 19 registered parts as a scannable flat tile grid with Saved (green check)
/// and Unsaved (amber dot) indicators, click-to-highlight in Codex, and Safe-CSS-bounded controls.
@MainActor
final class PartStyleInspectorCardView: NSView, NSTextViewDelegate {
  var onSafeCSSChanged: ((String) -> Void)?
  var onStartPick: (() -> Void)?
  var onCancelPick: (() -> Void)?
  var onSelectPart: ((SafeCSSPart) -> Void)?
  var onHeightChanged: (() -> Void)?

  private var chinese = false
  private var liveAvailable = false
  private var busy = false
  private var picking = false
  private var selectedPart: SafeCSSPart = .composer
  private var selectedState: SafeCSSState = .normal
  private var savedSafeCSS = ""
  private var currentSafeCSS = ""
  private var savedDocument: SafeCSSDocument = SafeCSSDocument()
  private var document: SafeCSSDocument = SafeCSSDocument()
  private var parseable = true
  private var advancedExpanded = false
  private var showCustomizedOnly = false
  private var suppressControlEvents = false

  // Top summary + filter + pick bar
  private let summaryLabel = NSTextField(labelWithString: "")
  private let filterSegment = NSSegmentedControl()
  private let pickButton = NSButton(title: "", target: nil, action: nil)

  // Flat part tiles + hidden synchronized popup for accessibility/test compatibility
  private var partTiles: [SafeCSSPart: PartTileButton] = [:]
  private let emptyFilterLabel = NSTextField(labelWithString: "")
  private let partPicker = NSPopUpButton()

  // Selected part header strip (between grid and controls)
  private let headerDivider = NSView()
  private let selectedIcon = NSImageView()
  private let selectedTitleLabel = NSTextField(labelWithString: "")
  private let selectedStatusBadge = NSTextField(labelWithString: "")
  private let highlightButton = NSButton(title: "", target: nil, action: nil)
  private let resetPartButton = NSButton(title: "", target: nil, action: nil)
  private let selectedDetailHint = NSTextField(labelWithString: "")

  // State selector row
  private let stateLabel = NSTextField(labelWithString: "")
  private let stateSegment = NSSegmentedControl()

  // Visual style controls (strictly bounded to Safe CSS legal values)
  private let bgToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private let bgHexLabel = NSTextField(labelWithString: "")
  private let bgWell = NSColorWell()

  private let bgAlphaLabel = NSTextField(labelWithString: "")
  private let bgAlphaSlider = NSSlider(value: 100, minValue: 0, maxValue: 100, target: nil, action: nil)
  private let bgAlphaValue = NSTextField(labelWithString: "")

  private let textToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private let textHexLabel = NSTextField(labelWithString: "")
  private let textWell = NSColorWell()

  // Safe CSS legal opacity range is 0.65..1.0 (65%..100%)
  private let opacityLabel = NSTextField(labelWithString: "")
  private let opacitySlider = NSSlider(value: 100, minValue: 65, maxValue: 100, target: nil, action: nil)
  private let opacityValue = NSTextField(labelWithString: "")
  private let opacityClear = NSButton(title: "×", target: nil, action: nil)

  private let blurLabel = NSTextField(labelWithString: "")
  private let blurSlider = NSSlider(value: 0, minValue: 0, maxValue: 30, target: nil, action: nil)
  private let blurValue = NSTextField(labelWithString: "")
  private let blurClear = NSButton(title: "×", target: nil, action: nil)

  private let radiusLabel = NSTextField(labelWithString: "")
  private let radiusSlider = NSSlider(value: 0, minValue: 0, maxValue: 28, target: nil, action: nil)
  private let radiusValue = NSTextField(labelWithString: "")
  private let radiusClear = NSButton(title: "×", target: nil, action: nil)

  private let borderLabel = NSTextField(labelWithString: "")
  private let borderWidthSlider = NSSlider(value: 0, minValue: 0, maxValue: 4, target: nil, action: nil)
  private let borderWidthValue = NSTextField(labelWithString: "")
  private let borderColorToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private let borderColorWell = NSColorWell()

  private let shadowLabel = NSTextField(labelWithString: "")
  private let shadowPicker = NSPopUpButton()

  private let fontLabel = NSTextField(labelWithString: "")
  private let fontSizeSlider = NSSlider(value: 14, minValue: 12, maxValue: 20, target: nil, action: nil)
  private let fontSizeValue = NSTextField(labelWithString: "")
  private let fontSizeClear = NSButton(title: "×", target: nil, action: nil)
  private let fontWeightPicker = NSPopUpButton()

  // Collapsible raw Safe CSS editor
  private let advancedToggle = NSButton(title: "", target: nil, action: nil)
  private let cssScroll = NSScrollView()
  private let cssTextView = NSTextView()
  private let insertTemplateButton = NSButton(title: "", target: nil, action: nil)
  private let applyCSSButton = NSButton(title: "", target: nil, action: nil)
  private let validationLabel = NSTextField(labelWithString: "")

  private let rowH: CGFloat = 38
  private let tileH: CGFloat = 32
  private let tileGap: CGFloat = 6

  override var isFlipped: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    buildViews()
  }

  required init?(coder: NSCoder) { nil }

  private func text(_ en: String, _ zh: String) -> String { chinese ? zh : en }

  private func tagID(_ view: NSView, _ id: String) {
    view.identifier = NSUserInterfaceItemIdentifier(id)
    view.setAccessibilityIdentifier(id)
  }

  private func buildViews() {
    summaryLabel.font = .systemFont(ofSize: 12, weight: .medium)
    summaryLabel.textColor = .secondaryLabelColor
    summaryLabel.lineBreakMode = .byTruncatingTail
    tagID(summaryLabel, "theme-library.part-summary")

    filterSegment.segmentCount = 2
    filterSegment.trackingMode = .selectOne
    filterSegment.controlSize = .small
    filterSegment.selectedSegment = 0
    filterSegment.target = self
    filterSegment.action = #selector(filterChanged)
    tagID(filterSegment, "theme-library.part-filter")

    pickButton.bezelStyle = .rounded
    pickButton.controlSize = .small
    pickButton.image = NSImage(systemSymbolName: "cursorarrow.rays", accessibilityDescription: nil)
    pickButton.imagePosition = .imageLeading
    pickButton.target = self
    pickButton.action = #selector(pickButtonClicked)
    tagID(pickButton, "theme-library.part-pick")

    // Hidden synchronized popup so automated/AX lookups for theme-library.part-picker keep working
    partPicker.controlSize = .small
    partPicker.target = self
    partPicker.action = #selector(partPickerChanged)
    partPicker.isHidden = true
    tagID(partPicker, "theme-library.part-picker")

    emptyFilterLabel.font = .systemFont(ofSize: 12)
    emptyFilterLabel.textColor = .tertiaryLabelColor
    emptyFilterLabel.alignment = .center
    emptyFilterLabel.isHidden = true

    for part in SafeCSSPart.allCases {
      let tile = PartTileButton(part: part)
      tile.onClick = { [weak self] clickedPart in
        self?.handleTileClicked(clickedPart)
      }
      partTiles[part] = tile
      addSubview(tile)
    }

    headerDivider.wantsLayer = true
    selectedIcon.imageScaling = .scaleProportionallyDown
    selectedTitleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
    selectedTitleLabel.lineBreakMode = .byTruncatingTail
    selectedStatusBadge.font = .systemFont(ofSize: 11, weight: .semibold)
    selectedStatusBadge.alignment = .center
    selectedStatusBadge.wantsLayer = true
    selectedStatusBadge.layer?.cornerRadius = 5
    selectedStatusBadge.layer?.masksToBounds = true
    tagID(selectedStatusBadge, "theme-library.part-selected-status")

    highlightButton.bezelStyle = .rounded
    highlightButton.controlSize = .small
    highlightButton.image = NSImage(systemSymbolName: "scope", accessibilityDescription: nil)
    highlightButton.imagePosition = .imageLeading
    highlightButton.target = self
    highlightButton.action = #selector(highlightCurrentPartClicked)
    tagID(highlightButton, "theme-library.part-highlight")

    resetPartButton.bezelStyle = .rounded
    resetPartButton.controlSize = .small
    resetPartButton.target = self
    resetPartButton.action = #selector(resetCurrentPart)
    tagID(resetPartButton, "theme-library.part-reset")

    selectedDetailHint.font = .systemFont(ofSize: 11.5)
    selectedDetailHint.textColor = .secondaryLabelColor
    selectedDetailHint.lineBreakMode = .byTruncatingTail
    tagID(selectedDetailHint, "theme-library.part-detail-hint")

    stateLabel.font = .systemFont(ofSize: 12.5)
    stateSegment.segmentCount = SafeCSSState.allCases.count
    stateSegment.trackingMode = .selectOne
    stateSegment.controlSize = .small
    stateSegment.target = self
    stateSegment.action = #selector(stateSegmentChanged)
    tagID(stateSegment, "theme-library.part-state")

    func configureColorRow(_ toggle: NSButton, _ hex: NSTextField, _ well: NSColorWell, defaultHex: String, id: String) {
      toggle.font = .systemFont(ofSize: 12.5)
      toggle.target = self
      toggle.action = #selector(visualControlChanged)
      tagID(toggle, "theme-library.part-\(id)-toggle")

      hex.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
      hex.textColor = .tertiaryLabelColor
      hex.alignment = .right

      well.colorWellStyle = .minimal
      if #available(macOS 14.0, *) { well.supportsAlpha = false }
      well.color = Self.parseHex(defaultHex)
      well.isEnabled = false
      well.target = self
      well.action = #selector(visualControlChanged)
      tagID(well, "theme-library.part-\(id)-well")
    }

    configureColorRow(bgToggle, bgHexLabel, bgWell, defaultHex: "#1E222B", id: "bg")
    configureColorRow(textToggle, textHexLabel, textWell, defaultHex: "#F4F5F7", id: "text")

    func configureSlider(_ label: NSTextField, _ slider: NSSlider, _ value: NSTextField, _ clear: NSButton?, id: String) {
      label.font = .systemFont(ofSize: 12.5)
      label.lineBreakMode = .byTruncatingTail
      slider.isContinuous = true
      slider.target = self
      slider.action = #selector(visualSliderChanged(_:))
      tagID(slider, "theme-library.part-\(id)-slider")
      value.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
      value.textColor = .secondaryLabelColor
      value.alignment = .right
      if let clear {
        clear.bezelStyle = .inline
        clear.isBordered = false
        clear.title = "×"
        clear.font = .systemFont(ofSize: 12, weight: .semibold)
        clear.contentTintColor = .tertiaryLabelColor
        clear.target = self
        clear.action = #selector(clearSliderProperty(_:))
        clear.isHidden = true
      }
    }

    configureSlider(bgAlphaLabel, bgAlphaSlider, bgAlphaValue, nil, id: "bg-alpha")
    bgAlphaSlider.tag = 1
    configureSlider(opacityLabel, opacitySlider, opacityValue, opacityClear, id: "opacity")
    opacitySlider.tag = 2; opacityClear.tag = 2
    configureSlider(blurLabel, blurSlider, blurValue, blurClear, id: "blur")
    blurSlider.tag = 3; blurClear.tag = 3
    configureSlider(radiusLabel, radiusSlider, radiusValue, radiusClear, id: "radius")
    radiusSlider.tag = 4; radiusClear.tag = 4
    configureSlider(borderLabel, borderWidthSlider, borderWidthValue, nil, id: "border-width")
    borderWidthSlider.tag = 5

    borderColorToggle.font = .systemFont(ofSize: 12)
    borderColorToggle.target = self
    borderColorToggle.action = #selector(visualControlChanged)
    borderColorWell.colorWellStyle = .minimal
    if #available(macOS 14.0, *) { borderColorWell.supportsAlpha = false }
    borderColorWell.color = Self.parseHex("#4A9EFF")
    borderColorWell.isEnabled = false
    borderColorWell.target = self
    borderColorWell.action = #selector(visualControlChanged)

    shadowLabel.font = .systemFont(ofSize: 12.5)
    shadowPicker.controlSize = .small
    shadowPicker.target = self
    shadowPicker.action = #selector(visualControlChanged)
    tagID(shadowPicker, "theme-library.part-shadow")

    configureSlider(fontLabel, fontSizeSlider, fontSizeValue, fontSizeClear, id: "font-size")
    fontSizeSlider.tag = 6; fontSizeClear.tag = 6
    fontWeightPicker.controlSize = .small
    fontWeightPicker.target = self
    fontWeightPicker.action = #selector(visualControlChanged)
    tagID(fontWeightPicker, "theme-library.part-font-weight")

    advancedToggle.isBordered = false
    advancedToggle.alignment = .left
    advancedToggle.font = .systemFont(ofSize: 12, weight: .semibold)
    advancedToggle.target = self
    advancedToggle.action = #selector(toggleAdvancedCSS)
    tagID(advancedToggle, "theme-library.part-advanced-css")

    cssTextView.isRichText = false
    cssTextView.isAutomaticQuoteSubstitutionEnabled = false
    cssTextView.isAutomaticDashSubstitutionEnabled = false
    cssTextView.isAutomaticTextReplacementEnabled = false
    cssTextView.isAutomaticSpellingCorrectionEnabled = false
    cssTextView.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
    cssTextView.textContainerInset = NSSize(width: 6, height: 6)
    cssTextView.isVerticallyResizable = true
    cssTextView.isHorizontallyResizable = false
    cssTextView.autoresizingMask = [.width]
    tagID(cssTextView, "theme-library.part-css-editor")

    cssScroll.documentView = cssTextView
    cssScroll.hasVerticalScroller = true
    cssScroll.autohidesScrollers = true
    cssScroll.borderType = .bezelBorder
    cssScroll.isHidden = true

    insertTemplateButton.bezelStyle = .rounded
    insertTemplateButton.controlSize = .small
    insertTemplateButton.target = self
    insertTemplateButton.action = #selector(insertCurrentPartTemplate)
    insertTemplateButton.isHidden = true

    applyCSSButton.bezelStyle = .rounded
    applyCSSButton.controlSize = .small
    applyCSSButton.target = self
    applyCSSButton.action = #selector(applyAdvancedCSSText)
    applyCSSButton.isHidden = true
    tagID(applyCSSButton, "theme-library.part-apply-css")

    validationLabel.font = .systemFont(ofSize: 11.5)
    validationLabel.textColor = .secondaryLabelColor
    validationLabel.lineBreakMode = .byTruncatingTail
    validationLabel.isHidden = true
    tagID(validationLabel, "theme-library.part-css-status")

    for view: NSView in [
      summaryLabel, filterSegment, pickButton, partPicker, emptyFilterLabel,
      headerDivider, selectedIcon, selectedTitleLabel, selectedStatusBadge, highlightButton, resetPartButton, selectedDetailHint,
      stateLabel, stateSegment,
      bgToggle, bgHexLabel, bgWell,
      bgAlphaLabel, bgAlphaSlider, bgAlphaValue,
      textToggle, textHexLabel, textWell,
      opacityLabel, opacitySlider, opacityValue, opacityClear,
      blurLabel, blurSlider, blurValue, blurClear,
      radiusLabel, radiusSlider, radiusValue, radiusClear,
      borderLabel, borderWidthSlider, borderWidthValue, borderColorToggle, borderColorWell,
      shadowLabel, shadowPicker,
      fontLabel, fontSizeSlider, fontSizeValue, fontSizeClear, fontWeightPicker,
      advancedToggle, cssScroll, insertTemplateButton, applyCSSButton, validationLabel,
    ] {
      addSubview(view)
    }
  }

  // MARK: - Public API

  func load(
    safeCSS: String,
    savedSafeCSS: String? = nil,
    chinese: Bool,
    liveAvailable: Bool,
    busy: Bool,
    picking: Bool,
    preserveSelection: Bool
  ) {
    self.chinese = chinese
    self.liveAvailable = liveAvailable
    self.busy = busy
    self.picking = picking
    self.currentSafeCSS = safeCSS
    if let savedSafeCSS {
      self.savedSafeCSS = savedSafeCSS
      self.savedDocument = SafeCSSDocument.parse(savedSafeCSS) ?? SafeCSSDocument()
    }

    if !preserveSelection {
      selectedPart = .composer
      selectedState = .normal
      showCustomizedOnly = false
      filterSegment.selectedSegment = 0
      validationLabel.stringValue = ""
      validationLabel.isHidden = true
    }

    if let parsed = SafeCSSDocument.parse(safeCSS) {
      document = parsed
      parseable = true
    } else {
      document = SafeCSSDocument()
      parseable = false
    }

    if cssTextView.string != safeCSS {
      cssTextView.string = safeCSS
    }

    rebuildLocalizedCopy()
    refreshTileGrid()
    syncControlsFromDocument()
    needsLayout = true
    needsDisplay = true
  }

  func selectPart(_ part: SafeCSSPart, notifyHighlight: Bool = false) {
    selectedPart = part
    if showCustomizedOnly && partStatus(for: part) == .none {
      showCustomizedOnly = false
      filterSegment.selectedSegment = 0
    }
    refreshTileGrid()
    syncControlsFromDocument()
    needsLayout = true
    onHeightChanged?()
    if notifyHighlight {
      onSelectPart?(part)
    }
  }

  func setPickingState(_ active: Bool) {
    picking = active
    updatePickButtonTitle()
    needsLayout = true
  }

  func setValidationFeedback(_ message: String?, isError: Bool) {
    if let message, !message.isEmpty {
      validationLabel.stringValue = message
      validationLabel.textColor = isError ? .systemRed : .secondaryLabelColor
      validationLabel.isHidden = false
    } else {
      validationLabel.stringValue = ""
      validationLabel.isHidden = true
    }
    needsLayout = true
    onHeightChanged?()
  }

  func modifiedPartsList() -> [SafeCSSPart] {
    SafeCSSPart.allCases.filter { partStatus(for: $0) == .modified }
  }

  func partStatus(for part: SafeCSSPart) -> PartCustomizationStatus {
    let draftSig = document.partSignature(for: part)
    let savedSig = savedDocument.partSignature(for: part)
    if draftSig != savedSig {
      return .modified
    }
    return draftSig.isEmpty ? .none : .saved
  }

  private func visibleParts() -> [SafeCSSPart] {
    if !showCustomizedOnly { return SafeCSSPart.allCases }
    return SafeCSSPart.allCases.filter { partStatus(for: $0) != .none }
  }

  private func tileColumns(for width: CGFloat) -> Int {
    let innerW = max(200, width - 28)
    if innerW >= 540 { return 4 }
    if innerW >= 370 { return 3 }
    return 2
  }

  func preferredHeight(for width: CGFloat) -> CGFloat {
    let visible = visibleParts()
    let cols = tileColumns(for: width)
    let tileRows = max(1, Int(ceil(Double(max(1, visible.count)) / Double(cols))))
    let topBarH: CGFloat = 38
    let gridH: CGFloat = CGFloat(tileRows) * tileH + CGFloat(max(0, tileRows - 1)) * tileGap + 12
    let selectedHeaderH: CGFloat = 60
    let visualRows: CGFloat = 10 // state + 9 visual rows
    var h: CGFloat = topBarH + gridH + selectedHeaderH + visualRows * rowH + 38
    if advancedExpanded {
      h += 156 + 34
    }
    if !validationLabel.isHidden {
      h += 24
    }
    return h
  }

  // MARK: - Drawing & Layout

  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let fill = dark ? NSColor.white.withAlphaComponent(0.05) : NSColor.controlBackgroundColor
    let border = dark ? NSColor.white.withAlphaComponent(0.11) : NSColor.black.withAlphaComponent(0.08)
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
    fill.setFill()
    path.fill()
    border.setStroke()
    path.lineWidth = 1
    path.stroke()

    let sepColor = dark ? NSColor.white.withAlphaComponent(0.06) : NSColor.black.withAlphaComponent(0.05)
    sepColor.setFill()
    let firstVisualY = visualRowsStartY()
    for i in 1..<10 {
      let y = firstVisualY + CGFloat(i) * rowH
      NSRect(x: 16, y: y, width: bounds.width - 32, height: 1).fill()
    }
  }

  private func gridTopY() -> CGFloat { 42 }

  private func gridHeight(for width: CGFloat) -> CGFloat {
    let visible = visibleParts()
    let cols = tileColumns(for: width)
    let rows = max(1, Int(ceil(Double(max(1, visible.count)) / Double(cols))))
    return CGFloat(rows) * tileH + CGFloat(max(0, rows - 1)) * tileGap
  }

  private func selectedHeaderStartY() -> CGFloat {
    gridTopY() + gridHeight(for: bounds.width) + 12
  }

  private func visualRowsStartY() -> CGFloat {
    selectedHeaderStartY() + 60
  }

  override func layout() {
    super.layout()
    let w = bounds.width
    let pad: CGFloat = 14
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    headerDivider.layer?.backgroundColor = (dark ? NSColor.white.withAlphaComponent(0.10) : NSColor.black.withAlphaComponent(0.08)).cgColor

    // 1. Top summary + filter + pick bar
    let pickW = max(106, ceil(pickButton.intrinsicContentSize.width) + 12)
    pickButton.frame = NSRect(x: w - pad - pickW, y: 8, width: pickW, height: 24)
    let filterW = max(120, ceil(filterSegment.intrinsicContentSize.width) + 8)
    filterSegment.frame = NSRect(x: pickButton.frame.minX - 8 - filterW, y: 8, width: filterW, height: 24)
    summaryLabel.frame = NSRect(x: pad, y: 12, width: max(60, filterSegment.frame.minX - pad - 8), height: 16)

    // Hidden popup (kept valid frame 0 so it never visually interferes)
    partPicker.frame = .zero

    // 2. Flat mini-card grid
    let visible = visibleParts()
    let visibleSet = Set(visible)
    let cols = tileColumns(for: w)
    let innerW = max(200, w - pad * 2)
    let tileW = floor((innerW - tileGap * CGFloat(cols - 1)) / CGFloat(cols))
    let gTop = gridTopY()

    for part in SafeCSSPart.allCases {
      partTiles[part]?.isHidden = !visibleSet.contains(part)
    }
    if visible.isEmpty {
      emptyFilterLabel.isHidden = false
      emptyFilterLabel.frame = NSRect(x: pad, y: gTop + 6, width: innerW, height: 20)
    } else {
      emptyFilterLabel.isHidden = true
      for (idx, part) in visible.enumerated() {
        let row = idx / cols
        let col = idx % cols
        let x = pad + CGFloat(col) * (tileW + tileGap)
        let y = gTop + CGFloat(row) * (tileH + tileGap)
        partTiles[part]?.frame = NSRect(x: x, y: y, width: tileW, height: tileH)
      }
    }

    // 3. Selected part header strip
    let shY = selectedHeaderStartY()
    headerDivider.frame = NSRect(x: pad, y: shY, width: innerW, height: 1)

    let resetW = max(72, ceil(resetPartButton.intrinsicContentSize.width) + 8)
    resetPartButton.frame = NSRect(x: w - pad - resetW, y: shY + 10, width: resetW, height: 22)
    let hlW = max(84, ceil(highlightButton.intrinsicContentSize.width) + 10)
    highlightButton.frame = NSRect(x: resetPartButton.frame.minX - 6 - hlW, y: shY + 10, width: hlW, height: 22)

    selectedIcon.frame = NSRect(x: pad, y: shY + 13, width: 16, height: 16)
    let titleText = selectedTitleLabel.stringValue as NSString
    let titleW = min(max(80, highlightButton.frame.minX - selectedIcon.frame.maxX - 80),
                     ceil(titleText.size(withAttributes: [.font: selectedTitleLabel.font!]).width) + 6)
    selectedTitleLabel.frame = NSRect(x: selectedIcon.frame.maxX + 6, y: shY + 12, width: titleW, height: 18)

    let badgeW = max(52, ceil((selectedStatusBadge.stringValue as NSString)
      .size(withAttributes: [.font: selectedStatusBadge.font!]).width) + 14)
    selectedStatusBadge.frame = NSRect(
      x: min(selectedTitleLabel.frame.maxX + 6, highlightButton.frame.minX - 6 - badgeW),
      y: shY + 12, width: badgeW, height: 18
    )
    selectedDetailHint.frame = NSRect(x: pad, y: shY + 35, width: innerW, height: 16)

    // 4. Visual rows
    let startY = visualRowsStartY()
    func rowY(_ idx: Int) -> CGFloat { startY + CGFloat(idx) * rowH }
    let labelW = min(140, max(104, floor(w * 0.28)))

    // Row 0: State selector
    stateLabel.frame = NSRect(x: pad, y: rowY(0) + 10, width: labelW, height: 18)
    let segW = min(w - pad * 2 - labelW - 10, 260)
    stateSegment.frame = NSRect(x: w - pad - segW, y: rowY(0) + 7, width: segW, height: 24)

    // Row 1: Background color
    bgToggle.frame = NSRect(x: pad, y: rowY(1) + 9, width: max(120, w - 134), height: 20)
    bgWell.frame = NSRect(x: w - pad - 34, y: rowY(1) + 7, width: 34, height: 24)
    bgHexLabel.frame = NSRect(x: bgWell.frame.minX - 68, y: rowY(1) + 11, width: 62, height: 16)

    func layoutSliderRow(_ idx: Int, _ label: NSTextField, _ slider: NSSlider, _ val: NSTextField, _ clear: NSButton?) {
      let y = rowY(idx)
      label.frame = NSRect(x: pad, y: y + 10, width: labelW, height: 18)
      let clearW: CGFloat = (clear != nil && !(clear!.isHidden)) ? 18 : 0
      let valW: CGFloat = 52
      if let clear {
        clear.frame = NSRect(x: w - pad - clearW, y: y + 9, width: clearW, height: 20)
      }
      val.frame = NSRect(x: w - pad - clearW - valW, y: y + 11, width: valW, height: 16)
      let sx = label.frame.maxX + 10
      slider.frame = NSRect(x: sx, y: y + 7, width: max(70, val.frame.minX - 8 - sx), height: 24)
    }

    // Row 2: Background alpha
    layoutSliderRow(2, bgAlphaLabel, bgAlphaSlider, bgAlphaValue, nil)

    // Row 3: Text color
    textToggle.frame = NSRect(x: pad, y: rowY(3) + 9, width: max(120, w - 134), height: 20)
    textWell.frame = NSRect(x: w - pad - 34, y: rowY(3) + 7, width: 34, height: 24)
    textHexLabel.frame = NSRect(x: textWell.frame.minX - 68, y: rowY(3) + 11, width: 62, height: 16)

    // Rows 4..6: Opacity (65-100%), Blur (0-30px), Radius (0-28px)
    layoutSliderRow(4, opacityLabel, opacitySlider, opacityValue, opacityClear)
    layoutSliderRow(5, blurLabel, blurSlider, blurValue, blurClear)
    layoutSliderRow(6, radiusLabel, radiusSlider, radiusValue, radiusClear)

    // Row 7: Border width + color
    let by = rowY(7)
    borderLabel.frame = NSRect(x: pad, y: by + 10, width: min(92, labelW), height: 18)
    borderColorWell.frame = NSRect(x: w - pad - 34, y: by + 7, width: 34, height: 24)
    let bcToggleW: CGFloat = chinese ? 52 : 58
    borderColorToggle.frame = NSRect(x: borderColorWell.frame.minX - 6 - bcToggleW, y: by + 9, width: bcToggleW, height: 20)
    borderWidthValue.frame = NSRect(x: borderColorToggle.frame.minX - 44, y: by + 11, width: 40, height: 16)
    let bsx = borderLabel.frame.maxX + 8
    borderWidthSlider.frame = NSRect(x: bsx, y: by + 7, width: max(56, borderWidthValue.frame.minX - 6 - bsx), height: 24)

    // Row 8: Shadow preset
    shadowLabel.frame = NSRect(x: pad, y: rowY(8) + 10, width: labelW, height: 18)
    shadowPicker.frame = NSRect(x: w - pad - 156, y: rowY(8) + 7, width: 156, height: 24)

    // Row 9: Font size + weight
    let fy = rowY(9)
    fontLabel.frame = NSRect(x: pad, y: fy + 10, width: min(92, labelW), height: 18)
    let fwW: CGFloat = 104
    fontWeightPicker.frame = NSRect(x: w - pad - fwW, y: fy + 7, width: fwW, height: 24)
    let fClearW: CGFloat = fontSizeClear.isHidden ? 0 : 18
    fontSizeClear.frame = NSRect(x: fontWeightPicker.frame.minX - 6 - fClearW, y: fy + 9, width: fClearW, height: 20)
    fontSizeValue.frame = NSRect(x: fontSizeClear.frame.minX - 44, y: fy + 11, width: 42, height: 16)
    let fsx = fontLabel.frame.maxX + 8
    fontSizeSlider.frame = NSRect(x: fsx, y: fy + 7, width: max(56, fontSizeValue.frame.minX - 6 - fsx), height: 24)

    // Advanced Safe CSS section
    var y = startY + 10 * rowH + 8
    advancedToggle.frame = NSRect(x: pad, y: y, width: w - pad * 2, height: 22)
    y += 26

    if advancedExpanded {
      cssScroll.isHidden = false
      insertTemplateButton.isHidden = false
      applyCSSButton.isHidden = false
      cssScroll.frame = NSRect(x: pad, y: y, width: w - pad * 2, height: 148)
      cssTextView.frame = NSRect(x: 0, y: 0, width: max(100, cssScroll.contentSize.width), height: max(148, cssTextView.frame.height))
      y += 154
      let tplW = max(124, ceil(insertTemplateButton.intrinsicContentSize.width) + 8)
      insertTemplateButton.frame = NSRect(x: pad, y: y, width: tplW, height: 24)
      let appW = max(92, ceil(applyCSSButton.intrinsicContentSize.width) + 12)
      applyCSSButton.frame = NSRect(x: w - pad - appW, y: y, width: appW, height: 24)
      y += 30
    } else {
      cssScroll.isHidden = true
      insertTemplateButton.isHidden = true
      applyCSSButton.isHidden = true
    }

    if !validationLabel.isHidden {
      validationLabel.frame = NSRect(x: pad, y: y + 2, width: w - pad * 2, height: 18)
    }
  }

  // MARK: - Localization & Synchronization

  private func rebuildLocalizedCopy() {
    updatePickButtonTitle()
    highlightButton.title = text("Highlight", "高亮定位")
    highlightButton.toolTip = text("Flash all matching elements of this part in Codex",
                                   "在 Codex 中闪烁高亮当前部件命中的所有区域")
    resetPartButton.title = text("Reset Part", "重置此部件")
    emptyFilterLabel.stringValue = text("No customized parts yet — pick a part or edit any style below.",
                                        "暂无已配置部件 — 切换到「全部」或点击「在 Codex 点选」开始编辑。")
    stateLabel.stringValue = text("State", "交互状态")
    for (idx, state) in SafeCSSState.allCases.enumerated() {
      stateSegment.setLabel(state.title(chinese: chinese), forSegment: idx)
    }
    bgToggle.title = text("Part background color", "部件背景色")
    bgAlphaLabel.stringValue = text("Background opacity", "背景不透明度")
    textToggle.title = text("Part text color", "部件文字颜色")
    opacityLabel.stringValue = text("Overall opacity", "整体不透明度")
    opacitySlider.toolTip = text("Safe CSS allows 65%–100% opacity so controls remain visible",
                                 "Safe CSS 允许范围 65%–100%，避免误把控件隐藏")
    blurLabel.stringValue = text("Backdrop blur", "毛玻璃模糊")
    radiusLabel.stringValue = text("Corner radius", "圆角半径")
    borderLabel.stringValue = text("Border", "边框")
    borderColorToggle.title = text("Color", "颜色")
    shadowLabel.stringValue = text("Drop shadow", "阴影效果")
    fontLabel.stringValue = text("Font", "字号与字重")
    insertTemplateButton.title = text("Insert Part Template", "插入当前部件模板")
    applyCSSButton.title = text("Preview Code", "应用代码预览")
    let arrow = advancedExpanded ? "▾ " : "▸ "
    advancedToggle.title = arrow + text("Advanced Safe CSS Code (34 allowed properties)", "高级 Safe CSS 代码（34 项白名单属性）")

    let selectedShadow = shadowPicker.indexOfSelectedItem
    shadowPicker.removeAllItems()
    for preset in PartShadowPreset.allCases {
      shadowPicker.addItem(withTitle: preset.title(chinese: chinese))
    }
    shadowPicker.selectItem(at: max(0, min(selectedShadow, shadowPicker.numberOfItems - 1)))

    let selectedWeight = fontWeightPicker.indexOfSelectedItem
    fontWeightPicker.removeAllItems()
    fontWeightPicker.addItems(withTitles: [
      text("Default", "默认字重"),
      text("Regular (400)", "常规 400"),
      text("Medium (500)", "中等 500"),
      text("Semibold (600)", "半粗 600"),
      text("Bold (700)", "粗体 700"),
    ])
    fontWeightPicker.selectItem(at: max(0, min(selectedWeight, fontWeightPicker.numberOfItems - 1)))
  }

  private func updatePickButtonTitle() {
    if picking {
      pickButton.title = text("Cancel Pick", "取消点选")
    } else {
      pickButton.title = text("Pick in Codex", "在 Codex 点选")
    }
  }

  private func refreshTileGrid() {
    var savedCount = 0
    var modifiedCount = 0

    // Keep hidden popup synchronized for compatibility
    partPicker.removeAllItems()
    for part in SafeCSSPart.allCases {
      let st = partStatus(for: part)
      if st == .saved { savedCount += 1 }
      else if st == .modified { modifiedCount += 1 }

      if let tile = partTiles[part] {
        tile.titleText = part.shortTitle(chinese: chinese)
        tile.status = st
        tile.isSelectedTile = (part == selectedPart)
        tile.isEnabled = !busy
        let statusStr: String
        switch st {
        case .saved: statusStr = text("Saved", "已保存")
        case .modified: statusStr = text("Unsaved edit", "待保存")
        case .none: statusStr = text("Default", "默认")
        }
        tile.setAccessibilityLabel("\(part.title(chinese: chinese)) (\(part.rawValue))")
        tile.setAccessibilityValue(statusStr)
        tile.toolTip = "\(part.title(chinese: chinese)) (\(part.rawValue)) · \(statusStr)\n" +
          text("Click to edit & highlight in Codex", "点击编辑并在 Codex 中高亮定位")
      }

      let mark = st == .saved ? " ✓" : (st == .modified ? " ●" : "")
      partPicker.addItem(withTitle: "\(part.title(chinese: chinese)) (\(part.rawValue))\(mark)")
      partPicker.lastItem?.representedObject = part.rawValue
    }
    if let idx = SafeCSSPart.allCases.firstIndex(of: selectedPart) {
      partPicker.selectItem(at: idx)
    }

    let customizedTotal = savedCount + modifiedCount
    filterSegment.setLabel(text("All (\(SafeCSSPart.allCases.count))", "全部 (\(SafeCSSPart.allCases.count))"), forSegment: 0)
    filterSegment.setLabel(text("Edited (\(customizedTotal))", "已配置 (\(customizedTotal))"), forSegment: 1)

    if modifiedCount > 0 && savedCount > 0 {
      summaryLabel.stringValue = text(
        "✓ \(savedCount) saved · ● \(modifiedCount) unsaved",
        "✓ 已保存 \(savedCount) 项 · ● 待保存 \(modifiedCount) 项"
      )
      summaryLabel.textColor = .labelColor
    } else if modifiedCount > 0 {
      summaryLabel.stringValue = text(
        "● \(modifiedCount) unsaved part edit(s) — click Save below",
        "● 待保存 \(modifiedCount) 项修改 — 点击底部「保存」生效"
      )
      summaryLabel.textColor = .systemOrange
    } else if savedCount > 0 {
      summaryLabel.stringValue = text(
        "✓ \(savedCount) customized part(s) saved · click any card to highlight",
        "✓ 已保存 \(savedCount) 项部件样式 · 点击卡片可在 Codex 高亮"
      )
      summaryLabel.textColor = .systemGreen
    } else {
      summaryLabel.stringValue = text(
        "Click any card to edit & highlight it in Codex",
        "点击任意卡片编辑并在 Codex 中高亮对应区域"
      )
      summaryLabel.textColor = .secondaryLabelColor
    }

    updateSelectedPartHeader()
  }

  private func updateSelectedPartHeader() {
    let st = partStatus(for: selectedPart)
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    if let img = NSImage(systemSymbolName: selectedPart.symbolName, accessibilityDescription: nil) {
      selectedIcon.image = img
      selectedIcon.contentTintColor = .controlAccentColor
    }
    selectedTitleLabel.stringValue = "\(selectedPart.title(chinese: chinese)) (\(selectedPart.rawValue))"

    switch st {
    case .saved:
      selectedStatusBadge.stringValue = text("✓ Saved", "✓ 已保存")
      selectedStatusBadge.textColor = .systemGreen
      selectedStatusBadge.layer?.backgroundColor = NSColor.systemGreen.withAlphaComponent(dark ? 0.20 : 0.12).cgColor
    case .modified:
      selectedStatusBadge.stringValue = text("● Unsaved", "● 待保存")
      selectedStatusBadge.textColor = .systemOrange
      selectedStatusBadge.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(dark ? 0.22 : 0.14).cgColor
    case .none:
      selectedStatusBadge.stringValue = text("Default", "跟随主题")
      selectedStatusBadge.textColor = .secondaryLabelColor
      selectedStatusBadge.layer?.backgroundColor = (dark ? NSColor.white : NSColor.black).withAlphaComponent(0.06).cgColor
    }

    let tags = document.summaryTags(for: selectedPart, state: selectedState, chinese: chinese)
    if !tags.isEmpty {
      selectedDetailHint.stringValue = text("Active: ", "当前样式：") + tags.joined(separator: " · ")
      selectedDetailHint.textColor = .secondaryLabelColor
    } else if selectedPart == .homeHero {
      selectedDetailHint.stringValue = text(
        "Styles colors, size & card look. Built-in Codex headline text cannot be rewritten via CSS.",
        "可调文字颜色/字号/背景；「我们要构建什么？」为 Codex 原生文案，样式不能改字。"
      )
      selectedDetailHint.textColor = .tertiaryLabelColor
    } else {
      selectedDetailHint.stringValue = text(
        "No custom styles on this state yet — adjust any control below to preview live.",
        "当前状态尚未自定义 — 拖动下方参数即可在 Codex 实时预览。"
      )
      selectedDetailHint.textColor = .tertiaryLabelColor
    }
  }

  private func updateInteractiveEnablement() {
    updatePickButtonTitle()
    pickButton.isEnabled = !busy && liveAvailable
    pickButton.toolTip = liveAvailable
      ? text("Click any part in Codex to edit its styles (Tab for parent layer, ⌥+Click to open menus)",
             "在 Codex 窗口中点击任意部件直接调样式（Tab 切换上层容器，⌥+点击可正常展开菜单）")
      : text("Connect live Codex preview to pick parts directly", "连接实时预览后可在 Codex 窗口中直接点选部件")
    highlightButton.isEnabled = !busy && liveAvailable
    resetPartButton.isEnabled = !busy && parseable && !document.partSignature(for: selectedPart).isEmpty
    filterSegment.isEnabled = !busy
    partPicker.isEnabled = !busy
    stateSegment.isEnabled = !busy && parseable
    let visualEnabled = !busy && parseable
    for control: NSControl in [
      bgToggle, bgAlphaSlider, textToggle, opacitySlider, blurSlider, radiusSlider,
      borderWidthSlider, borderColorToggle, shadowPicker, fontSizeSlider, fontWeightPicker
    ] {
      control.isEnabled = visualEnabled
    }
    bgWell.isEnabled = visualEnabled && bgToggle.state == .on
    // Keep bgAlphaSlider enabled so users can drag it directly to activate & fade part background
    bgAlphaSlider.isEnabled = visualEnabled
    textWell.isEnabled = visualEnabled && textToggle.state == .on
    borderColorWell.isEnabled = visualEnabled && borderColorToggle.state == .on
    insertTemplateButton.isEnabled = !busy
    applyCSSButton.isEnabled = !busy
  }

  private func syncControlsFromDocument() {
    suppressControlEvents = true
    defer { suppressControlEvents = false }

    if let stateIdx = SafeCSSState.allCases.firstIndex(of: selectedState) {
      stateSegment.selectedSegment = stateIdx
    }

    let draft = document.draft(for: selectedPart, state: selectedState)

    if let bg = draft.backgroundColor {
      bgToggle.state = .on
      bgWell.color = Self.parseHex(bg)
      bgHexLabel.stringValue = bg.uppercased()
      let alpha = Int((draft.backgroundAlpha ?? 100).rounded())
      bgAlphaSlider.doubleValue = Double(alpha)
      bgAlphaValue.stringValue = "\(alpha)%"
    } else {
      bgToggle.state = .off
      bgHexLabel.stringValue = text("Theme", "主题")
      bgAlphaSlider.doubleValue = 100
      bgAlphaValue.stringValue = text("Theme", "默认")
    }

    if let tc = draft.textColor {
      textToggle.state = .on
      textWell.color = Self.parseHex(tc)
      textHexLabel.stringValue = tc.uppercased()
    } else {
      textToggle.state = .off
      textHexLabel.stringValue = text("Theme", "主题")
    }

    if let op = draft.opacity {
      let clamped = max(65, min(100, op))
      opacitySlider.doubleValue = clamped
      opacityValue.stringValue = "\(Int(clamped.rounded()))%"
      opacityClear.isHidden = false
    } else {
      opacitySlider.doubleValue = 100
      opacityValue.stringValue = text("Theme", "默认")
      opacityClear.isHidden = true
    }

    if let bl = draft.blur {
      blurSlider.doubleValue = bl
      blurValue.stringValue = "\(Int(bl.rounded()))px"
      blurClear.isHidden = false
    } else {
      blurSlider.doubleValue = 0
      blurValue.stringValue = text("Theme", "默认")
      blurClear.isHidden = true
    }

    if let rad = draft.borderRadius {
      radiusSlider.doubleValue = rad
      radiusValue.stringValue = "\(Int(rad.rounded()))px"
      radiusClear.isHidden = false
    } else {
      radiusSlider.doubleValue = 0
      radiusValue.stringValue = text("Theme", "默认")
      radiusClear.isHidden = true
    }

    if let bw = draft.borderWidth {
      borderWidthSlider.doubleValue = bw
      borderWidthValue.stringValue = "\(Int(bw.rounded()))px"
    } else {
      borderWidthSlider.doubleValue = 0
      borderWidthValue.stringValue = text("Theme", "默认")
    }

    if let bc = draft.borderColor {
      borderColorToggle.state = .on
      borderColorWell.color = Self.parseHex(bc)
    } else {
      borderColorToggle.state = .off
    }

    if let shIdx = PartShadowPreset.allCases.firstIndex(of: draft.shadow) {
      shadowPicker.selectItem(at: shIdx)
    }

    if let fs = draft.fontSize {
      fontSizeSlider.doubleValue = fs
      fontSizeValue.stringValue = "\(Int(fs.rounded()))px"
      fontSizeClear.isHidden = false
    } else {
      fontSizeSlider.doubleValue = 14
      fontSizeValue.stringValue = text("Theme", "默认")
      fontSizeClear.isHidden = true
    }

    let weights = [0, 400, 500, 600, 700]
    let wIdx = weights.firstIndex(of: draft.fontWeight ?? 0) ?? 0
    fontWeightPicker.selectItem(at: wIdx)

    updateSelectedPartHeader()
    updateInteractiveEnablement()
    needsLayout = true
  }

  private func commitVisualDraft(_ mutate: (inout PartStyleDraft) -> Void) {
    guard !suppressControlEvents, parseable else { return }
    var draft = document.draft(for: selectedPart, state: selectedState)
    mutate(&draft)
    document.apply(draft, to: selectedPart, state: selectedState)
    let serialized = document.serialize()
    currentSafeCSS = serialized
    cssTextView.string = serialized
    refreshTileGrid()
    syncControlsFromDocument()
    validationLabel.stringValue = ""
    validationLabel.isHidden = true
    onSafeCSSChanged?(serialized)
  }

  // MARK: - Actions

  private func handleTileClicked(_ part: SafeCSSPart) {
    selectedPart = part
    refreshTileGrid()
    syncControlsFromDocument()
    needsLayout = true
    onSelectPart?(part)
  }

  @objc private func filterChanged() {
    showCustomizedOnly = (filterSegment.selectedSegment == 1)
    refreshTileGrid()
    needsLayout = true
    onHeightChanged?()
  }

  @objc private func partPickerChanged() {
    guard !suppressControlEvents,
          let raw = partPicker.selectedItem?.representedObject as? String,
          let part = SafeCSSPart(rawValue: raw) else { return }
    handleTileClicked(part)
  }

  @objc private func highlightCurrentPartClicked() {
    onSelectPart?(selectedPart)
  }

  @objc private func stateSegmentChanged() {
    guard !suppressControlEvents,
          SafeCSSState.allCases.indices.contains(stateSegment.selectedSegment) else { return }
    selectedState = SafeCSSState.allCases[stateSegment.selectedSegment]
    syncControlsFromDocument()
  }

  @objc private func pickButtonClicked() {
    if picking {
      onCancelPick?()
    } else {
      onStartPick?()
    }
  }

  @objc private func resetCurrentPart() {
    guard parseable else { return }
    for state in SafeCSSState.allCases {
      document.removeRule(for: selectedPart, state: state)
    }
    let serialized = document.serialize()
    currentSafeCSS = serialized
    cssTextView.string = serialized
    refreshTileGrid()
    syncControlsFromDocument()
    setValidationFeedback(
      text("Reset styles for “\(selectedPart.title(chinese: false))”.",
           "已清除「\(selectedPart.title(chinese: true))」的自定义样式。"),
      isError: false
    )
    onSafeCSSChanged?(serialized)
  }

  @objc private func visualControlChanged() {
    commitVisualDraft { draft in
      if bgToggle.state == .on {
        draft.backgroundColor = Self.hexString(bgWell.color)
        draft.backgroundAlpha = bgAlphaSlider.doubleValue.rounded()
      } else {
        draft.backgroundColor = nil
        draft.backgroundAlpha = nil
      }
      draft.textColor = textToggle.state == .on ? Self.hexString(textWell.color) : nil
      draft.borderColor = borderColorToggle.state == .on ? Self.hexString(borderColorWell.color) : nil
      if draft.borderColor != nil && draft.borderWidth == nil {
        draft.borderWidth = 1
      }
      let shIdx = shadowPicker.indexOfSelectedItem
      if PartShadowPreset.allCases.indices.contains(shIdx) {
        draft.shadow = PartShadowPreset.allCases[shIdx]
      }
      let weights: [Int?] = [nil, 400, 500, 600, 700]
      let wIdx = fontWeightPicker.indexOfSelectedItem
      if weights.indices.contains(wIdx) {
        draft.fontWeight = weights[wIdx]
      }
    }
  }

  @objc private func visualSliderChanged(_ sender: NSSlider) {
    let val = sender.doubleValue.rounded()
    commitVisualDraft { draft in
      switch sender.tag {
      case 1: // bg alpha: auto-enable background color so dragging always gives immediate feedback
        if draft.backgroundColor == nil {
          draft.backgroundColor = Self.hexString(bgWell.color)
        }
        draft.backgroundAlpha = val
      case 2:
        draft.opacity = max(65, min(100, val))
      case 3:
        draft.blur = max(0, min(30, val))
      case 4:
        draft.borderRadius = max(0, min(28, val))
      case 5:
        draft.borderWidth = val > 0 ? min(4, val) : nil
      case 6:
        draft.fontSize = max(12, min(20, val))
      default:
        break
      }
    }
  }

  @objc private func clearSliderProperty(_ sender: NSButton) {
    commitVisualDraft { draft in
      switch sender.tag {
      case 2: draft.opacity = nil
      case 3: draft.blur = nil
      case 4: draft.borderRadius = nil
      case 6: draft.fontSize = nil
      default: break
      }
    }
  }

  @objc private func toggleAdvancedCSS() {
    advancedExpanded.toggle()
    let arrow = advancedExpanded ? "▾ " : "▸ "
    advancedToggle.title = arrow + text("Advanced Safe CSS Code (34 allowed properties)", "高级 Safe CSS 代码（34 项白名单属性）")
    needsLayout = true
    onHeightChanged?()
  }

  @objc private func insertCurrentPartTemplate() {
    let selector = selectedState.selector(for: selectedPart)
    let snippet = "\n\(selector) {\n  border-radius: 12px;\n}\n"
    let existing = cssTextView.string.trimmingCharacters(in: .whitespacesAndNewlines)
    cssTextView.string = existing.isEmpty ? snippet.trimmingCharacters(in: .whitespacesAndNewlines) + "\n" : existing + "\n" + snippet
  }

  @objc private func applyAdvancedCSSText() {
    let raw = cssTextView.string
    currentSafeCSS = raw
    if let parsed = SafeCSSDocument.parse(raw) {
      document = parsed
      parseable = true
      refreshTileGrid()
      syncControlsFromDocument()
    } else {
      parseable = false
      updateInteractiveEnablement()
    }
    onSafeCSSChanged?(raw)
  }

  // MARK: - Color Helpers

  private static func parseHex(_ hex: String) -> NSColor {
    var clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.hasPrefix("#") { clean.removeFirst() }
    guard clean.count == 6, let val = UInt32(clean, radix: 16) else { return .controlAccentColor }
    let r = CGFloat((val >> 16) & 0xFF) / 255.0
    let g = CGFloat((val >> 8) & 0xFF) / 255.0
    let b = CGFloat(val & 0xFF) / 255.0
    return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
  }

  private static func hexString(_ color: NSColor) -> String {
    let rgb = color.usingColorSpace(.sRGB) ?? color
    let r = Int((rgb.redComponent * 255).rounded())
    let g = Int((rgb.greenComponent * 255).rounded())
    let b = Int((rgb.blueComponent * 255).rounded())
    return String(format: "#%02X%02X%02X", min(255, max(0, r)), min(255, max(0, g)), min(255, max(0, b)))
  }
}
