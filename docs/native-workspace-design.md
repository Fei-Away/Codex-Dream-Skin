# Native theme library and in-window appearance editing

Dream Skin's native application is the main place to manage themes. Current work focuses on the native library's layout, visual hierarchy and interactions first; visual acceptance is still pending. Menu-bar and tray controls remain quick entry points. Work on the optional editor inside Codex is paused; its existing implementation is preserved, but its entry is hidden until it receives separate acceptance.

## Current native layout

The macOS window opens at 1040 × 700 with an 800 × 520 minimum content size. Gemini4 directly replaced the rejected gallery/side-inspector layout. A unified toolbar carries session status, Open Codex, Pause or Resume, and a More menu. The selected theme occupies the upper section: a large uncropped wallpaper alongside its title, exact state, metadata and actions. The saved-theme gallery below uses three columns, increasing to four at wider sizes. A visible accent ring means browsing selection; separate badges identify configured or confirmed applied themes.

Wallpaper cards use 16:10 covers, rounded artwork and titles below the image. The selected wallpaper has a small preview label. Neutral surfaces and controls adapt to light and dark appearance. Applied status requires renderer confirmation; paused, busy, failed and disconnected states cannot acquire that badge from configuration alone. The settings window groups General and Updates & Maintenance. Appearance uses a separate native modal window with a fixed profile bar, grouped scrollable controls and fixed Save, Cancel and Save As actions.

Apply is the primary action for an unapplied selection. For a verified applied theme, Appearance becomes primary and Reapply stays secondary. Deletion belongs in the selected theme's More menu, with a native confirmation sheet and Cancel as its default. Folder and external links belong in the toolbar's More menu. The import menu includes New from image; its existing no-apply script mode now writes directly to the saved library rather than overwriting the configured theme directory.

Arrow keys browse without applying, Command-O imports, Command-Return applies, and Command-comma opens appearance for the selected configured theme. Busy operations disable writes while preserving browsing. Empty, missing-artwork and failure states explain the next useful action inline. Full names remain available in tooltips when space is limited.

Windows keeps the same hierarchy within its current capabilities: saved wallpaper previews, precise Configured labeling, one Appearance action and secondary deletion. Importing and switching remain in the tray. Its narrow layout gives remaining space to the preview instead of forcing a fixed image height that clips other controls.

## Product decisions

- Lead with saved-theme thumbnails and a selected-theme detail pane. A thumbnail previews the wallpaper, not a captured Codex interface.
- Browsing a theme changes only the selection. Import adds a validated ZIP to the library and selects the result without applying it. Applying always requires an explicit action.
- Distinguish the browsed theme, the configured theme, and the renderer-confirmed applied theme. Paused, disconnected and failed states must not say that a theme is applied.
- Keep native appearance settings and named profiles available. Users do not need the in-window editor to manage appearance.
- Offer in-window editing only for a verified, currently applied theme. Explicitly enter and leave this mode; ordinary use has no persistent editing toolbar or click interception.
- Pick mode selects registered sidebar, message and composer parts. Interaction mode releases interception so real navigation, hover and composer focus can be tried. Global controls are a separate choice.
- Use existing preference fields: regional and focused transparency, composer blur, existing global colors and overlay. Do not invent sidebar/message blur or wallpaper-position overrides.

## Existing implementation and deferred editor design

The macOS AppKit application gets a single reusable library window. Its actions call the existing import, theme-switch, deletion, pause and appearance operations, sharing their busy state. Reopening the application focuses this window; closing it keeps menu-bar service running.

The shared renderer owns a temporary Shadow DOM editing panel, registered-part picking, an in-memory draft and complete cleanup. Draft changes use the same appearance computation as persisted preferences. Cancelling, losing the renderer or replacing the injected state discards the old session. A separate interaction mode never forces a composer focus state.

The native application is the sole preference writer. A dedicated, bounded, line-oriented subprocess connection transports appearance data through the existing verified CDP path. The renderer may propose an appearance entry or cancel; it cannot choose paths, scripts, theme IDs or other operations. The host binds each request to its original theme, payload revision and edit token. Tokens reject stale messages; they are not represented as authentication against the page.

Saving validates the existing schema and compares the original preference entry/profile baseline before the native atomic write. Unrelated theme preferences and named profiles remain intact; an edited named profile becomes unselected rather than being overwritten. The panel reports success only after the native host acknowledges the write. A rejected save retains the draft and explains the conflict. New edit previews never write preference files.

Windows receives a thumbnail library/detail view around its existing native appearance and deletion actions. Import and switching remain in the existing tray while PowerShell files are frozen. The window explains this boundary and does not show nonfunctional Apply/Import or in-window-edit actions. No C# to PowerShell bridge is introduced.

## Delivery and acceptance

Complete and verify the native library first. Continue the shared editing session and native save connection only after this stage. Improve the Windows library within its existing capabilities. This work does not change client versions or publish a release on its own.

Verify selection/import without application; confirmed-status labeling; bounded thumbnail reads; draft preview without disk writes; cancel/cleanup; schema and stale-message rejection; native save with unrelated preferences preserved; conflicting external changes; and normal interaction/focus. Run relevant Swift/Node checks, shared runtime synchronization and both payload checks. Windows compilation/native checks remain explicitly pending when unavailable locally. Isolated production-code execution is acceptable under the project's existing GUI-tool fallback policy and must not be called native official-client acceptance.

## Discussion outcome

Gemini4 Neon supplied the native library structure and existing-operation reuse. Gemini4 Carbon supplied contextual editing against the real window. GPT-6 Astra (6a) challenged the missing memory-draft/save connection, unavailable per-part blur fields and Windows parity claims. This plan combines those findings and makes the missing production connections part of the implementation.

For the current visual revision, Neon proposed the gallery and fixed inspector, semantic light/dark surfaces and quieter menus. Carbon challenged equal-weight buttons, unaccepted editor visibility, image import side effects, paused-state dead ends and minimum-size clipping. The implemented native layout combines those findings without expanding injection features.
