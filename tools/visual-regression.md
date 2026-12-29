# Synthetic renderer screenshot regression

`node tools/visual-regression.mjs` runs the real generated macOS and Windows
renderer payloads and CSS against repository-authored synthetic DOM, compares
24 PNGs with `tools/visual-baselines`, and exits nonzero on a visual or structural
failure. It needs Node 22+ and an existing Chrome/Chromium; it installs nothing.
Use `--browser "/absolute/path/to/chrome"` if the built-in locations do not match.

The checked-in images are initial synthetic seeds for review in the integration
PR. They were captured with Chrome 158.0.8127.108 on macOS arm64 (Darwin 27.2.0).
Both platform payloads run in that **same isolated browser**: the Windows images
exercise Windows CSS, not Windows fonts, native window chrome, or a Windows app.
This is a regression guard, not proof of native compatibility or contrast quality.

## Inputs and privacy

`visual-fixtures.mjs` is the only DOM/text input. Its small tree schema permits
only enumerated tags, attribute names and values, exact reviewed class names,
and exact fictional strings of at most 128 UTF-16 code units. Unknown text,
attributes, URLs, script nodes, extra fields and excessive depth/size fail
before HTML generation, launching a browser or writing output. Long CJK/emoji
copy is an explicit reviewed literal, not arbitrary captured text. Adding a
new label requires reviewing its literal in this source and the resulting PNGs.

The runner creates and deletes its own temporary browser profile and uses a
private CDP pipe. It never attaches to an existing tab, signed-in browser,
Codex process, conversation, workspace or native application. The pages contain
no scripts or network resources; CSP and blocked URL patterns prevent external
page resources. The wallpaper is a fixed in-memory SVG. No capture tool is
invoked and no raw production DOM fixture is imported. Browser background
networking is disabled; this is not a general OS network sandbox.

Before capture, the runner waits for fonts and the renderer's artwork analysis,
then two paint frames. Device scale is 1, color profile is sRGB, locale is en-US,
reduced motion is requested, and fixture animation, transitions and carets are
suppressed. Font glyph pixels, browser version, OS version and architecture are
recorded; incompatible baseline environments fail rather than silently passing.

## Bounded matrix and assertions

Each row runs in light and dark with **both generated platform payloads**:

| Route | Widths (height 800) | Safe area / task mode |
| --- | --- | --- |
| Home | 320, 1280 | left/ambient, center/banner |
| Thread | 768, 1920 | right/full, none/ambient |
| Settings | 320, 1280 | center/ambient, left/banner |

This is a pairwise slice, not the full route × appearance × four-width matrix.
Every capture checks the installed marker, loaded artwork, route and shell,
L0/L1 scope, visible sidebar/main/content, composer on Home/Thread, and absence
of horizontal document overflow. Route scope and passing case names are read
from the existing `fixtures/renderer-readiness.json`; selector resolution comes
from the generated renderer rather than a copied selector list.

A pixel changes when **any RGBA channel differs by more than 16/255**. The image
fails when **more than 0.1% of pixels change**. There are no masked regions or
per-case threshold overrides. PNGs are decoded in the isolated browser, so no
image comparison library is required. Outputs in
`.local-evidence/visual-regression/` contain current PNGs, a JSON report and
highlighted `*.diff.png` files for failures. A reused output directory removes
stale diff images for cases that now pass. PNG hashes bind baseline images to
the manifest; source hashes show which generated CSS/payload produced them.

Run the ordinary tests and the optional actual-browser negative controls:

```sh
node --test tools/capture-dom-fixture.test.mjs tools/visual-regression.test.mjs
DREAM_SKIN_VISUAL_BROWSER_TESTS=1 node --test tools/visual-regression.test.mjs
node tools/sync-runtime-assets.mjs --check
node tools/visual-regression.mjs
```

For the optional test, `DREAM_SKIN_TEST_BROWSER` may name an existing executable.
It verifies identical screenshots match exactly, deliberate color inversion
fails pixel comparison and produces a diff, and hidden/offscreen composers,
horizontal overflow and a hidden main surface fail before snapshot acceptance.
It uses one browser and a few isolated synthetic pages, not the full matrix.

## Reviewing an update

Default comparison never changes the checked-in baseline. Generate a candidate
in a **new directory** with an explicit review reason:

```sh
node tools/visual-regression.mjs --update \
  --candidate .local-evidence/visual-candidate-new \
  --reason "Explain the intended renderer change and affected surfaces"
node tools/visual-regression.mjs \
  --baseline .local-evidence/visual-candidate-new \
  --out .local-evidence/visual-candidate-repeat
```

The update refuses an existing candidate directory, a missing reason, or output
inside the reviewed baseline. It writes a candidate manifest only after every
render invariant passes. Review the fixture literal/schema changes, CSS and
payload source hashes, the old/new PNGs and changed pixel report; do not accept
an unexpected surface disappearance, overflow or unreadable controls by
updating snapshots. Verify a second run against the candidate before replacing
only the intended PNGs and manifest in `tools/visual-baselines` in a reviewed PR.
Browser/OS/font upgrades require a separately reviewed environment candidate.
Keep generated reports and failure evidence local. Review reasons must contain
only public change context.

## Issue #282 boundaries

The v1.5.26 privacy allowlist capture slice is reused unchanged. This runner adds
an executable synthetic screenshot/diff slice. It does not close #282: full
route/viewport coverage, shared failure-state DOM with #277 (hidden/detached
pages, native-window states and payload identity mismatches), and independent
macOS/Windows native smoke remain outside this patch. The small visual checks
are screenshot acceptance checks, not a replacement for the production
shared readiness contract. CI integration is unchanged.
