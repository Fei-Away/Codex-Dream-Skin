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

### Anchored preview cards (#469)

On the same signed macOS build with engine 1.5.23 and uploaded-theme alpha,
the app's existing `role="dialog"` / `popover="hint"` host contains a fixed
`data-anchor-positioning` card. Opening that existing node with its native
`showPopover()` API reproduces the containing-block error: its external anchor
is at `[60, 255, 272, 30]`, but the card is at `[2, 0, 320, 58.5]`.
Disabling only the host's backdrop filter moves the card to
`[334, 255, 320, 58.5]`; restoring the filter restores the error.

The candidate keeps the public `dialog` part on the host and moves only its
backdrop filter to the anchored card. The default 24px filter and a validated
community `blur(8px) saturate(1.2)` filter both retain the correct position.
The community value is preserved with uploaded alpha enabled or disabled;
without either alpha or an authored filter, the card remains unfiltered.
Card dimensions, text color, background color and content length are unchanged.
The same-layer host reset is necessary because a community `!important` filter
otherwise outranks an unlayered reset and reproduces the error.

A second comparison focuses the app's actual `interestfor` trigger and confirms
that native focus interest opens the card without calling `showPopover()`.
The same before, candidate and restored positions are reproduced through that
activation path. A later native pointer comparison moves the mouse over the
bottom-row `interestfor` trigger through CDP without focusing it or calling
`showPopover()`. With `:hover`, `:interest-source` and `:popover-open` confirmed,
the card moves from `[2, 0, 320, 34.5]` to `[334, 782, 320, 34.5]` under the
default, alpha-off and both community-filter cases, and returns to the origin
after removing the candidate styles. Colors, dimensions, content length and
public part placement remain unchanged. Moving the pointer away closes the
card. Windows native candidate acceptance remains outstanding.
Temporary styles, root alpha, focus and popover state were restored after each
comparison. The candidate does not relocate public theme parts or change native
trigger, focus or positioning declarations.

Private before/after captures and structural probe results are retained locally
and excluded from Git because real app windows can contain private content.
Checks must continue to reject a missing required header; changing the selector
must not turn an unrecognized shell into a successful render.

The available renderer loads through CDP without a dedicated profile change;
the discovery failure in #448 was not reproduced. No speculative profile
workaround, CSP relaxation or reduced readiness check is included.

Native UI automation refused access to `com.openai.codex` for safety reasons.
Home navigation was subsequently performed by the maintainer, with results
recorded below. Native file-picker interaction, Windows smoke tests and the
original reporter builds still require separate acceptance. Portable legacy
renderer fixtures remain part of the regression suite.

## Initial local checks (superseded by final checks below)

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

## Visual follow-up (local preview, pending user acceptance)

Comparison with the README Gothic home image identified additional drift in
current Work conversations. The sidebar navigation resets its emphasis token
locally, making the mode wordmark dark even with a fixed dark theme. The new
assistant div had only an outline rather than the legacy article's surface.
The Markdown root now exposes `data-markdown-text-style="assistant-message"`;
the selector retains the older `_markdown` alias alongside that observed anchor.

The shared renderer now separates implicit surface opacity from art scrims:
public surfaces keep default 30% transparency, while authored art gradients
retain their spatial stops unless theme alpha or local user transparency is
explicit. Explicit user transparency still overrides both. The reply surface
uses the existing article palette, border and blur; navigation emphasis uses
the theme foreground at the native override boundary.

All 182 portable tests pass after these changes. Local conversation captures
confirm readable mode text and the subdued reply surface. This does not prove
home-page parity with the README: the reference is a home page, the inspected
renderer is a conversation, and its ambient task mode intentionally darkens art.
This was an intermediate local preview. The later home, composer and backing
checks below supersede its limited route coverage; native interaction acceptance
is still separate.

## Continuous wallpaper scrim follow-up

The user-observed vertical seam and titlebar band were reproduced with the
Violet community theme. Sidebar, main and the out-of-main titlebar painted
independent translucent gradients; on full-bleed threads the titlebar gradient
also overlapped main. Wide wallpapers now compose a single fixed viewport
scrim over the image on body. Existing home/full/ambient/banner gates choose
the scrim; native panels reveal that paint and titlebar decoration is removed.
Non-wide, task-off and generic fallback layouts retain their existing behavior.
Authored Safe CSS surfaces, cards, composer and personal alpha remain intact.

All 182 portable Node tests pass. A detached DOM matrix in the actual Chromium
renderer passes 32 combinations of home/thread, retained inactive home,
ambient/banner/full/off and wide/non-wide. Current community conversation
captures and computed paints verify the shared wallpaper for Violet and
Indoor. Morning Mist intentionally paints sidebar/header in its authored CSS;
those validated author declarations are preserved. This does not claim native
menu, slider, Settings or multi-page interaction acceptance.

The local menu app and deployed engine were updated with source-matching
payloads and previous copies retained. Pause/resume and all three saved-theme
switches verify on the installed engine. No public release was made.

## Work home and composer compatibility follow-up

The observed Work home has `[data-rail-home-surface="home"]` and a
`[role="main"]` below `main[data-app-shell-main-surface]`, with no legacy
`home-icon`. A separate optional selector identifies this structure without
applying the legacy home first-child layout rules. Runtime scope, public home
parts, both platform live verifiers and selector Doctor now recognize it.
Only the obsolete icon/ancestor readiness pair can be satisfied by this
complete alternative; required shell, sidebar, header and home CSS anchors
remain checked. Retained inactive pages are excluded.

After the maintainer navigated to New Chat, the live macOS renderer reports
`baseState=home`, `level=L1`, no missing required anchors, visible native
sidebar/composer/hero and no horizontal or vertical document overflow. Selector
Doctor independently reports the Work route satisfying the legacy pair.
Legacy routes, inactive Work routes and missing required header behavior have
portable regression coverage. Windows verifier behavior is fixture-tested;
this is not Windows native acceptance.

Community home screenshots revealed another functional mismatch: Work's
`ComposerLayoutBody-…` no longer matches `_ComposerLayoutBody_`. Its opaque
native dark background covered the public theme surface, including the user's
opacity, and made a light theme's dark input text unreadable. The existing
transparent inner-body rule now also matches `[data-composer-body]` inside the
public composer. Legacy matching and native control geometry are preserved.

The final shared assets pass 184 portable Node tests, synchronization and
both payload checks. Direct arm64 menu-app build succeeds. The macOS shell
suite initially exited during its signed-runtime switch fixture; a diagnostic
rerun completed its switch, runtime-state, config and Doctor checks. Its
existing native SwiftPM/XCTest skip remains because this host has only CLT;
no test gates were removed. Native Windows PowerShell tests remain unavailable.

The final build is installed locally; bundle and deployed engine payloads
match source bytes. Morning Mist, Indoor and Violet each pass on the actual
Work home using the installed engine, with transparent native inner composer
bodies and no document overflow. Screenshot inspection confirms Morning Mist's
input surface now follows its light palette. Repeated preference-file → watcher
→ renderer checks at 0/60/100% transparency produce alpha 1/.4/0; the original
Violet theme and personal 60% setting are restored. Installed Doctor with
`--require-live` passes. Native menu/slider/file-picker/Settings interaction
remains unverified because the available UI tool cannot operate these surfaces;
the file-based transparency check is not a native slider interaction test.
No public release is claimed.

## Remaining right-only backing layer (user screenshot follow-up)

The user's next screenshot exposed an omitted native surface. A live scan of
large painted elements found `[data-app-shell-surface-backing]` covering only
the right main region (x=340, width=940 at a 1280px viewport), with
`rgba(98,95,115,.4)` above the shared wallpaper. Thus the earlier variable-only
transparency test did not prove that final compositing had no additional veil.
The optional backing anchor now shares the active-only transparent paint rule
with the native window backdrop; no geometry, stacking or input behavior changes.

The updated local bundle and engine match source. All 184 portable tests,
synchronization and both payload checks pass; arm64 rebuild succeeds. Live
watcher checks now inspect actual backing paint as well as alpha: at 0/60/100%
the shared body scrim has alpha 1/.4/0 and the right backing remains transparent.
The prior theme and personal preference bytes are restored. This addresses the
extra right-only veil; the single intended global scrim still follows the user's
setting. No public release was made.

## Final candidate checks — 2026-12-07

A read-only review found an attribute-observation gap in the new Work home
support: changing only `data-rail-home-surface` on a reused DOM did not refresh
scope or public home parts. The subtree observer now subscribes to that
attribute. The regression delivers mutations through the actual configured
attribute filter instead of directly calling `ensure`; it failed before the
fix and passes afterward for both platform payloads. This is a fixture-proven
navigation case, not a claim that the exact event sequence was reproduced in
the official app.

- Final portable Node regression suite: **184 passed, 0 failed, 0 skipped**.
- Shared asset synchronization, selector provenance, both platform payload
  construction, six-source version consistency and whitespace checks pass.
- The macOS shell suite completes with signed-runtime theme import/switch,
  runtime-state safety, configuration round trips and Doctor passing. The only
  platform skip is the existing SwiftPM/XCTest requirement for full Xcode;
  the host has CommandLineTools. This supersedes the earlier failed shell run.
- The final source builds a universal **arm64 + x86_64** menu app and DMG using
  the installed SDK. The DMG builder mounts it read-only and verifies the
  bundle signature, version, URL scheme, icon, required runtime files, allowed
  preset and both architectures. Compilation emits a CLT compatibility-library
  warning for x86_64; successful cross-compilation is not an Intel execution
  test. Native Swift tests and runner builds still belong in repository CI.
- The candidate retains version **1.5.21** while under validation. This locally
  built DMG is a test artifact, not the public v1.5.21 artifact or a new release.
- Native access to the exact installed menu app still times out with
  `timeoutReached (-10005)`. The native ZIP chooser, menu switching and slider
  interaction are **not signed off**. Script-level import/switch/preference
  evidence must not be described as native interaction coverage.

The live app was initially closed. The project launcher opened it successfully
with the existing theme and verified loopback session. Subsequent candidate
checks correctly rejected a hidden renderer despite L1 structure and matching
payload; visibility requirements were not relaxed. The earlier visible home
and three-theme evidence remains historical, not a fresh visible-window pass.

Windows PowerShell 5.1/7, native theme manager and Setup build/static checks
must run in the candidate PR CI; no local Windows execution is claimed.
Release remains gated on CI and the outstanding native interaction smoke.
Issues #453/#473 are closure candidates only after delivery; #472 needs the
reporter's environment retest, and #448 remains unconfirmed.

## Release acceptance follow-up — 2026-12-07

The following results supersede the CI and native-interaction gaps recorded
above. Candidate commit `04abd251eec203190654171e5468497e3270e151` passed all
four CI jobs, including Windows PowerShell 5.1/7, native theme manager and
installer checks, full-Xcode Swift tests and the universal DMG build/mount
checks. Downloaded CI artifacts were checked against artifact/build digests;
the mounted macOS runtime assets match the candidate source.

On Windows 11, the CI Setup's SHA-256 was checked again after transfer to the
test machine. Testing used the official Store `OpenAI.Codex` package
`26.1201.5006.0`. Native installation and launch succeeded. The native ZIP
picker imported a compatible community pack without switching the active
theme; selecting it from Saved Themes then changed the real renderer. The
native opacity slider was exercised at 0%, 100% and Follow Theme, with visible
changes. The community website's actual one-click button completed browser
protocol authorization, native confirmation, theme application and the native
success message. Independent installed verification reported L1, visible,
the expected theme and `pass: true`, without document overflow.

A real conversation received a response through the configured provider.
Composer input/clearing, native side-pane opening, returning to New Chat and
reopening the conversation through the sidebar worked. Independent thread
verification reported L1, visible and `pass: true`. Native Full Restore
returned Codex to its official appearance, preserved the conversation, removed
the Dream Skin session state and closed the saved port (9335, zero listeners).
Reapplying through the installed launcher and native restart confirmation
restored the saved theme, retained authentication and reported a verified
loopback session. Cloud desktop hibernation temporarily interrupted that
reapply test; it completed after wake-up, without a product change.

The maintainer explicitly reported completing macOS native manual testing,
covering the menu/ZIP/switch/slider acceptance gap. This is user-reported
acceptance, distinct from the agent's earlier script-based renderer checks.
Private captures remain excluded from Git. These results validate the tested
candidate; final v1.5.22 packages must still be built from the release tag,
checked for version/payload consistency and verified publicly downloadable.
The original #472 environment and #448 discovery failure remain unconfirmed.

For v1.5.22 preparation, all 184 portable tests, shared synchronization,
selector provenance, both payload checks and six-source version checks pass.
The local universal v1.5.22 DMG builds, mounts and passes its bundle checks.
A visible one-shot v1.5.22 injection passes on the installed theme. The local
shell suite reaches its final Doctor check and exits 2: the existing installed
v1.5.21 watcher has reapplied its older payload, and the observed renderer is
hidden. The verifier correctly rejects both differences; this is not a passing
full local shell run. No assertion or test was disabled. Exact-version shell,
Swift and PowerShell checks must pass in the release PR CI before merge.
