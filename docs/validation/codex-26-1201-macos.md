# Codex 26.1201 compatibility validation

## Scope and environment

Maintainer validation on macOS with the signed official `com.openai.codex` app,
version `26.1201.41126`, and its signed bundled Node `v24.22.3`.
The comparison uses the v1.5.21 source and the Gothic Void Crusade preset.
Only the project's existing loopback CDP injection path was used. No official
bundle, signature, authentication data or Codex configuration was changed.

## Reproduced regressions

### Titlebar verification (#453 / #473)

The live titlebar matches `header[data-app-shell-titlebar]` and none of the
three previous header alternatives. The original renderer reports `L0`,
`missingL1: ["header-tint"]`, `structurePass: false` and exits with code 2.
Adding the new attribute to the existing selector restores `L1`, an empty
`missingL1` list and `pass: true`; the composer and sidebar remain visible,
with no horizontal document overflow.

The additive selector was contributed in
[PR #456](https://github.com/Fei-Away/Codex-Dream-Skin/pull/456), whose author
reported live Windows validation on `26.1117.3838.0`.
This macOS validation does not replace Windows native acceptance.

### Decoded wallpaper hidden by native paint (#472)

The wallpaper successfully decodes to 2560 by 1440 pixels, the body has the
expected wallpaper background, and the app CSP explicitly permits blob images.
Nevertheless, the wallpaper is hidden. A native `.macos-window-backdrop` body
child has opaque paint, fixed positioning and `z-index: -1`, covering the body
wallpaper painted on the canvas.

Setting only its background to transparent while the skin is active restores
visible artwork. The permanent fix uses the shared selector contract, is
optional L2, and leaves geometry, stacking and pointer handling unchanged.
The same scoped rule is generated for both platforms; absent backdrops do not
become a compatibility requirement.

After removing the skin, the backdrop's original opaque paint returns. Its
fixed positioning, `z-index: -1` and full-window rectangle are unchanged before,
during and after the patch.

This reproduces the symptom from
[#472](https://github.com/Fei-Away/Codex-Dream-Skin/issues/472) on the current app.
The reporter's `26.1120.41243` build and custom theme have not been retested;
the root cause on that exact environment remains unconfirmed.

## Evidence and remaining acceptance

Private before/after captures and structural probe results are retained locally
and excluded from Git because real app windows can contain private content.
Checks must continue to reject a missing required header; changing the selector
must not turn an unrecognized shell into a successful render.

The available renderer loads through CDP without a dedicated profile change;
the discovery failure in #448 was not reproduced. No speculative profile
workaround, CSP relaxation or reduced readiness check is included.

Native UI automation refused access to `com.openai.codex` for safety reasons.
Home navigation, native file-picker import, Windows smoke tests and the original
reporter builds therefore require separate acceptance. Portable legacy renderer
fixtures remain part of the regression suite.

## Local checks

- All 182 portable Node tests pass across macOS, Windows and tools.
- Shared asset synchronization, selector provenance, and both platform payload
  checks pass.
- A detached DOM probe in the actual app Chromium matches all four new/legacy
  titlebar forms; a non-header with the new attribute and a plain header fail.
- The macOS shell suite passes its shell/JavaScript checks and signed-runtime
  switch fixture, then fails at its final Doctor call because this machine has
  no deployed active theme (`theme/theme.json`). No assertions or failed cases
  were disabled. This is not a passing full-suite result.
- Native SwiftPM/XCTest is unavailable with this machine's CommandLineTools-only
  installation, and native PowerShell tests require Windows CI.
