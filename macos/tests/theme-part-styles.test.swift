import Foundation

private func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
  if try !condition() {
    throw NSError(domain: "ThemePartStylesChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }
}

@main
enum ThemePartStylesChecks {
  static func main() throws {
    // 1. SafeCSSDocument parse + round-trip + preserve authored var() declarations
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
    guard var doc = SafeCSSDocument.parse(initial) else {
      throw NSError(domain: "ThemePartStylesChecks", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to parse initial Safe CSS"])
    }
    let rootDraft = doc.draft(for: .root, state: .normal)
    try require(rootDraft.backgroundColor == nil, "var() background must remain unset in visual draft")
    let composerDraft = doc.draft(for: .composer, state: .normal)
    try require(composerDraft.borderRadius == 14 && composerDraft.shadow == .soft, "Initial composer radius/shadow parsed")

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
    try require(serialized.contains("--ds-theme-accent: #ff00aa;"), "Preserves custom property")
    try require(serialized.contains("background-color: var(--ds-theme-color-background);"), "Preserves authored root var()")
    try require(serialized.contains("border-radius: 20px;"), "Writes updated radius")
    try require(serialized.contains("rgba(26, 34, 51, 0.8)"), "Writes rgba background")
    try require(serialized.contains("border-width: 2px;") && serialized.contains("border-color: #38bdf8;"), "Writes border properties")
    try require(serialized.contains("backdrop-filter: blur(12px);"), "Writes backdrop-filter")
    try require(serialized.contains("font-size: 15px;") && serialized.contains("font-weight: 600;"), "Writes font size/weight")

    guard let reparsed = SafeCSSDocument.parse(serialized) else {
      throw NSError(domain: "ThemePartStylesChecks", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to reparse serialized Safe CSS"])
    }
    let roundTripped = reparsed.draft(for: .composer, state: .normal)
    try require(roundTripped == updated, "Round-trip draft must match updated values: \(roundTripped) vs \(updated)")

    // 2. Pseudo states (:hover, :focus-visible) and rule removal
    guard var stateDoc = SafeCSSDocument.parse("") else {
      throw NSError(domain: "ThemePartStylesChecks", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to parse empty Safe CSS"])
    }
    var hoverDraft = PartStyleDraft()
    hoverDraft.opacity = 90
    hoverDraft.textColor = "#F8FAFC"
    stateDoc.apply(hoverDraft, to: .message, state: .hover)
    var focusDraft = PartStyleDraft()
    focusDraft.borderWidth = 1
    focusDraft.borderColor = "#60A5FA"
    stateDoc.apply(focusDraft, to: .composer, state: .focusVisible)
    let stateCSS = stateDoc.serialize()
    try require(stateCSS.contains("[data-ds-part=\"message\"]:hover"), "Writes :hover selector")
    try require(stateCSS.contains("[data-ds-part=\"composer\"]:focus-visible"), "Writes :focus-visible selector")
    stateDoc.removeRule(for: .message, state: .hover)
    try require(!stateDoc.serialize().contains(":hover") && stateDoc.serialize().contains(":focus-visible"), "Removes only targeted state rule")

    // 3. ThemeSafeCSSStore validation, active mirroring, fallback, conflict, and symlink rejection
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
        throw ThemeSafeCSSError.invalid("Disallowed CSS")
      }
    }
    var rejectedInvalid = false
    do {
      try store.save("body { background: url(https://evil.test/x); }")
    } catch ThemeSafeCSSError.invalid {
      rejectedInvalid = true
    }
    try require(rejectedInvalid, "Invalid CSS must fail closed")
    try require(try String(contentsOf: savedCSS, encoding: .utf8) == initialCSS, "Failed save must not touch saved theme.css")

    let nextCSS = "[data-ds-part=\"composer\"] {\n  border-radius: 18px;\n}\n"
    try store.save(nextCSS)
    try require(try String(contentsOf: savedCSS, encoding: .utf8) == nextCSS, "Valid save writes saved theme.css")
    try require(try String(contentsOf: activeCSS, encoding: .utf8) == nextCSS, "Valid save mirrors to active theme/theme.css")

    try store.save("   \n ")
    let fallbackDisk = try String(contentsOf: savedCSS, encoding: .utf8)
    try require(fallbackDisk.contains("[data-ds-part=\"root\"]"), "Empty CSS falls back to non-empty root rule")

    let externalCSS = "[data-ds-part=\"sidebar\"] {\n  opacity: 0.75;\n}\n"
    try externalCSS.write(to: savedCSS, atomically: true, encoding: .utf8)
    var caughtConflict = false
    do {
      try store.save(nextCSS)
    } catch ThemeSafeCSSError.conflict {
      caughtConflict = true
    }
    try require(caughtConflict, "Concurrent disk change must throw conflict")
    try require(try String(contentsOf: savedCSS, encoding: .utf8) == externalCSS, "Conflict must not overwrite external edit")

    // Inactive theme must NOT touch active theme/theme.css
    let betaDir = temp.appendingPathComponent("themes/beta", isDirectory: true)
    try FileManager.default.createDirectory(at: betaDir, withIntermediateDirectories: true)
    try "[data-ds-part=\"root\"] { color: #ffffff; }\n".write(to: betaDir.appendingPathComponent("theme.css"), atomically: true, encoding: .utf8)
    let activeBeforeBeta = try String(contentsOf: activeCSS, encoding: .utf8)
    var betaStore = try ThemeSafeCSSStore(stateRoot: temp, themeID: "beta", validateCSS: { _ in })
    try betaStore.save("[data-ds-part=\"header\"] {\n  border-radius: 12px;\n}\n")
    try require(try String(contentsOf: activeCSS, encoding: .utf8) == activeBeforeBeta, "Inactive theme save must not touch active theme/theme.css")

    // Symlink target must be rejected
    let outside = temp.appendingPathComponent("outside.css")
    try "/* outside */".write(to: outside, atomically: true, encoding: .utf8)
    let symDir = temp.appendingPathComponent("themes/sym", isDirectory: true)
    try FileManager.default.createDirectory(at: symDir, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: symDir.appendingPathComponent("theme.css"), withDestinationURL: outside)
    var rejectedSymlink = false
    do {
      _ = try ThemeSafeCSSStore(stateRoot: temp, themeID: "sym", validateCSS: { _ in })
    } catch {
      rejectedSymlink = true
    }
    try require(rejectedSymlink, "Symlink theme.css must be rejected")

    print("PASS: theme part styles document round-trip, validation, conflict, active mirroring and symlink checks")
  }
}
