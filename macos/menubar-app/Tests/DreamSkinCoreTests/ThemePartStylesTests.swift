import Foundation
import XCTest
@testable import DreamSkinCore

final class ThemePartStylesTests: XCTestCase {
  func testSafeCSSDocumentRoundTripsAndPreservesAuthoredDeclarations() throws {
    let initial = """
    [data-ds-part="root"] {
      background-color: var(--ds-theme-color-background);
    }

    [data-ds-part="composer"] {
      --ds-theme-accent: #ff00aa;
      border-radius: 14px;
      box-shadow: 0 4px 16px rgba(0, 0, 0, 0.18);
    }
    """
    var doc = try XCTUnwrap(SafeCSSDocument.parse(initial))
    let rootDraft = doc.draft(for: .root, state: .normal)
    XCTAssertNil(rootDraft.backgroundColor)
    let composerDraft = doc.draft(for: .composer, state: .normal)
    XCTAssertEqual(composerDraft.borderRadius, 14)
    XCTAssertEqual(composerDraft.shadow, .soft)

    var updated = composerDraft
    updated.borderRadius = 20
    updated.backgroundColor = "#1A2233"
    updated.backgroundAlpha = 80
    updated.borderWidth = 2
    updated.borderColor = "#38BDF8"
    updated.blur = 12
    updated.fontSize = 15
    updated.fontWeight = 600
    doc.apply(updated, to: .composer, state: .normal)

    let serialized = doc.serialize()
    XCTAssertTrue(serialized.contains("--ds-theme-accent: #ff00aa;"))
    XCTAssertTrue(serialized.contains("background-color: var(--ds-theme-color-background);"))
    XCTAssertTrue(serialized.contains("border-radius: 20px;"))
    XCTAssertTrue(serialized.contains("rgba(26, 34, 51, 0.8)"))
    XCTAssertTrue(serialized.contains("border-width: 2px;"))
    XCTAssertTrue(serialized.contains("border-color: #38bdf8;"))
    XCTAssertTrue(serialized.contains("backdrop-filter: blur(12px);"))
    XCTAssertTrue(serialized.contains("font-size: 15px;"))
    XCTAssertTrue(serialized.contains("font-weight: 600;"))

    let reparsed = try XCTUnwrap(SafeCSSDocument.parse(serialized))
    XCTAssertEqual(reparsed.draft(for: .composer, state: .normal), updated)
  }

  func testSafeCSSDocumentSupportsHoverAndFocusVisibleStatesAndRemoval() throws {
    var doc = try XCTUnwrap(SafeCSSDocument.parse(""))
    var hoverDraft = PartStyleDraft()
    hoverDraft.opacity = 90
    hoverDraft.textColor = "#F8FAFC"
    doc.apply(hoverDraft, to: .message, state: .hover)

    var focusDraft = PartStyleDraft()
    focusDraft.borderWidth = 1
    focusDraft.borderColor = "#60A5FA"
    doc.apply(focusDraft, to: .composer, state: .focusVisible)

    let css = doc.serialize()
    XCTAssertTrue(css.contains("[data-ds-part=\"message\"]:hover"))
    XCTAssertTrue(css.contains("opacity: 0.9;"))
    XCTAssertTrue(css.contains("color: #f8fafc;"))
    XCTAssertTrue(css.contains("[data-ds-part=\"composer\"]:focus-visible"))

    doc.removeRule(for: .message, state: .hover)
    XCTAssertFalse(doc.serialize().contains("[data-ds-part=\"message\"]:hover"))
    XCTAssertTrue(doc.serialize().contains("[data-ds-part=\"composer\"]:focus-visible"))
  }

  func testThemeSafeCSSStoreValidatesDetectsConflictsAndMirrorsActiveTheme() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("dreamskin-part-css-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }

    let savedDir = temp.appendingPathComponent("themes/alpha", isDirectory: true)
    let activeDir = temp.appendingPathComponent("theme", isDirectory: true)
    try FileManager.default.createDirectory(at: savedDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: activeDir, withIntermediateDirectories: true)

    let initialCSS = "[data-ds-part=\"root\"] {\n  background-color: var(--ds-theme-color-background);\n}\n"
    let savedCSS = savedDir.appendingPathComponent("theme.css")
    let activeCSS = activeDir.appendingPathComponent("theme.css")
    try initialCSS.write(to: savedCSS, atomically: true, encoding: .utf8)
    try initialCSS.write(to: activeCSS, atomically: true, encoding: .utf8)
    try "{\"id\":\"alpha\"}".write(to: activeDir.appendingPathComponent("theme.json"), atomically: true, encoding: .utf8)

    var store = try ThemeSafeCSSStore(stateRoot: temp, themeID: "alpha") { css in
      if css.contains("url(") || css.contains("body ") {
        throw ThemeSafeCSSError.invalid("Disallowed CSS selector or url()")
      }
    }
    XCTAssertEqual(store.initialCSS, initialCSS)

    XCTAssertThrowsError(try store.save("body { background: url(https://evil.test/x); }"))
    XCTAssertEqual(try String(contentsOf: savedCSS, encoding: .utf8), initialCSS)
    XCTAssertEqual(try String(contentsOf: activeCSS, encoding: .utf8), initialCSS)

    let nextCSS = "[data-ds-part=\"composer\"] {\n  border-radius: 18px;\n}\n"
    try store.save(nextCSS)
    XCTAssertEqual(try String(contentsOf: savedCSS, encoding: .utf8), nextCSS)
    XCTAssertEqual(try String(contentsOf: activeCSS, encoding: .utf8), nextCSS)

    try store.save("   \n  ")
    XCTAssertTrue((try String(contentsOf: savedCSS, encoding: .utf8)).contains("[data-ds-part=\"root\"]"))

    let externalCSS = "[data-ds-part=\"sidebar\"] {\n  opacity: 0.75;\n}\n"
    try externalCSS.write(to: savedCSS, atomically: true, encoding: .utf8)
    XCTAssertThrowsError(try store.save(nextCSS)) { error in
      XCTAssertEqual(error as? ThemeSafeCSSError, .conflict)
    }
    XCTAssertEqual(try String(contentsOf: savedCSS, encoding: .utf8), externalCSS)
  }

  func testThemeSafeCSSStoreRejectsSymlinkAndSkipsMirrorForInactiveTheme() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("dreamskin-part-css-sym-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }

    let savedDir = temp.appendingPathComponent("themes/beta", isDirectory: true)
    let activeDir = temp.appendingPathComponent("theme", isDirectory: true)
    try FileManager.default.createDirectory(at: savedDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: activeDir, withIntermediateDirectories: true)

    let activeOriginal = "[data-ds-part=\"root\"] { opacity: 0.9; }\n"
    try activeOriginal.write(to: activeDir.appendingPathComponent("theme.css"), atomically: true, encoding: .utf8)
    try "{\"id\":\"other-theme\"}".write(to: activeDir.appendingPathComponent("theme.json"), atomically: true, encoding: .utf8)

    let savedCSS = savedDir.appendingPathComponent("theme.css")
    try "[data-ds-part=\"root\"] { color: #ffffff; }\n".write(to: savedCSS, atomically: true, encoding: .utf8)

    var store = try ThemeSafeCSSStore(stateRoot: temp, themeID: "beta", validateCSS: { _ in })
    let betaUpdated = "[data-ds-part=\"header\"] {\n  border-radius: 12px;\n}\n"
    try store.save(betaUpdated)
    XCTAssertEqual(try String(contentsOf: savedCSS, encoding: .utf8), betaUpdated)
    XCTAssertEqual(try String(contentsOf: activeDir.appendingPathComponent("theme.css"), encoding: .utf8), activeOriginal)

    let outside = temp.appendingPathComponent("outside.css")
    try "/* outside */".write(to: outside, atomically: true, encoding: .utf8)
    let symDir = temp.appendingPathComponent("themes/sym", isDirectory: true)
    try FileManager.default.createDirectory(at: symDir, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: symDir.appendingPathComponent("theme.css"), withDestinationURL: outside)
    XCTAssertThrowsError(try ThemeSafeCSSStore(stateRoot: temp, themeID: "sym", validateCSS: { _ in }))
  }
}
