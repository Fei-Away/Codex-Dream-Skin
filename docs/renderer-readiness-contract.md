# Shared renderer readiness contract

Issue #277 requires one renderer-readiness contract for macOS and Windows. The
v1.5.26 extraction moved assessment into `runtime/renderer-readiness.mjs`, but
retained platform policy branches and separate DOM probes. The follow-up uses
that same module for both the renderer probe and pure signals-to-verdict
assessment. Platform injectors retain CDP transport, target identity checks,
native-window queries/error classification and their existing bounded retries.

`rendererReadinessExpression()` builds one probe from the packaged selector
contract. Both injectors execute it through `Runtime.evaluate`, then pass the
observations and normalized native-window status to `assessRendererReadiness()`.
The shared source is copied to both packaged `assets/` directories by the
existing runtime synchronization tool.

| Signal | Shared rule |
| --- | --- |
| Document | `visibilityState` is `visible` and `document.hidden` is false. |
| Viewport | Finite width/height, at least 320 × 240, at most 65536 per dimension. |
| Nodes | Connected, CSS visible, nonzero rectangle intersecting the viewport; inactive cached pages are excluded. Hidden Home identity markers may still identify their visible parent. |
| Structure | Complete L1 shell/sidebar or registered main/input parts. L0 is allowed only for settings with a visible settings anchor. Home cannot use the L0 exception. |
| Home | Visible identified Home surface and hero or registered main fallback; visible composer fully inside the viewport, using the registered composer only when the native composer is absent. |
| Suggestions | Zero cards is valid. Every visible card must have a visible label with the themed color. A missing presence flag cannot bypass observed cards. |
| Payload | Installed marker, current client version, actual stylesheet, no business-class pollution, and exact requested theme/revision when supplied. |
| Overflow | Horizontal overflow fails; vertical scrolling is allowed. |
| Native window | A ready window or specifically classified unsupported API is required. Unknown errors and minimized windows fail. Unsupported API cannot bypass document, viewport, structure or payload checks. |

Both platform results expose the same `readiness` object, including `pass`,
individual `*Pass` values and `failedChecks`. For example, a wrong requested
revision yields `failedChecks: ["payloadPass"]`; horizontal overflow yields
`["overflowPass"]`. Native probe details remain in `nativeWindow`, so its
platform-specific failure reason is still available. Existing macOS `checks`
and Windows `homeComposerPass` fields remain available to callers.

`tools/fixtures/renderer-readiness.json` keeps the original 62 assessment
scenarios and removes platform-specific expected outcomes. Both production
adapters must now return the same verdict and diagnostics for every scenario.
Its additional DOM scenarios run both actual `verifySession()` entry points
against isolated DOM objects, covering settings/Home/thread, hidden, detached,
offscreen and inactive nodes, Home input clipping, visibility, viewport,
overflow, stylesheet/payload mismatch and native API fallback/failure. Existing
active-page, suggestion-color, retry, target identity and transport tests remain
part of the regression suite.

These are executable isolated regressions, not screenshots or live official-app
acceptance. Closing #277 still requires macOS and Windows smoke evidence for the
final candidate: Home, a thread, settings, exact theme/revision verification and
the unsupported-window fallback when available. The change does not fix or
prove a fix for the failure-time race reported in #374; retry scheduling is
unchanged. Loopback CDP, external-theme validation and official app binaries are
outside this change and keep their existing boundaries.
