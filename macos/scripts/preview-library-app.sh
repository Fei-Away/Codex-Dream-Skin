#!/bin/bash
set -euo pipefail

repository="$(cd "$(dirname "$0")/../.." && pwd)"
preview_root="$repository/.local-evidence/native-main-window/preview"
preview_app="$preview_root/Dream Skin Preview.app"
preview_build="$(mktemp -d /private/tmp/dreamskin-preview-build.XXXXXX)"
trap 'rm -rf "$preview_build"' EXIT
rm -rf "$preview_app/Contents/Resources/themes"
mkdir -p "$preview_app/Contents/MacOS" "$preview_app/Contents/Resources/themes"
sdk="$(xcrun --show-sdk-path)"
sources="$repository/macos/menubar-app/Sources"
/usr/bin/swiftc -sdk "$sdk" -parse-as-library -emit-module -emit-library -static \
  -module-name DreamSkinCore "$sources"/DreamSkinCore/*.swift \
  -emit-module-path "$preview_build/DreamSkinCore.swiftmodule" -o "$preview_build/libDreamSkinCore.a"
/usr/bin/swiftc -sdk "$sdk" -parse-as-library -I "$preview_build" -L "$preview_build" -lDreamSkinCore \
  "$sources/CodexDreamSkinMenuBar/ThemeLibraryWindowController.swift" \
  "$sources/CodexDreamSkinMenuBar/PartStyleInspectorCardView.swift" \
  "$sources/CodexDreamSkinMenuBar/SidebarExtraViews.swift" \
  "$sources/CodexDreamSkinMenuBar/ClientSettingsWindowController.swift" \
  "$sources/CodexDreamSkinMenuBar/AppearanceSettings.swift" \
  "$repository/macos/tests/native-library-preview.swift" -o "$preview_app/Contents/MacOS/DreamSkinPreview"
# Only copy the non-portrait architectural fallback preset; never bundle portrait presets into preview resources.
cp -R "$repository/macos/presets/preset-gothic-void-crusade" \
  "$preview_app/Contents/Resources/themes/preset-gothic-void-crusade"
cp "$repository/runtime/appearance-presets.json" "$preview_app/Contents/Resources/appearance-presets.json"
cat > "$preview_app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DreamSkinPreview</string>
<key>CFBundleIdentifier</key><string>cc.dreamskin.isolated-library-preview</string>
<key>CFBundleName</key><string>Dream Skin Preview</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$preview_app"
if [[ "${1:-}" == "--smoke" ]]; then
  "$preview_app/Contents/MacOS/DreamSkinPreview" --smoke
elif [[ "${1:-}" == "--capture-local" ]]; then
  "$preview_app/Contents/MacOS/DreamSkinPreview" --capture-local "${2:-}"
else
  open "$preview_app"
fi
