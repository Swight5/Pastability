#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BIN_PATH="$PROJECT_DIR/.build/release/Pastability"
APP_BUNDLE="${INSTALL_DIR:-/Applications}/Pastability.app"

# Always build, so an older binary is never packaged by mistake.
(cd "$PROJECT_DIR" && swift build -c release --product Pastability)

# Quit the running app before replacing it. Building into another folder leaves it alone.
if [[ -z "${INSTALL_DIR:-}" ]]; then
  pkill -x Pastability 2>/dev/null || true
  sleep 0.3
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/Pastability"
chmod +x "$APP_BUNDLE/Contents/MacOS/Pastability"

cp "$PROJECT_DIR/logo-kit/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$PROJECT_DIR/logo-kit/MenuBarIcon.png" "$APP_BUNDLE/Contents/Resources/MenuBarIcon.png"
cp "$PROJECT_DIR/logo-kit/MenuBarIcon@2x.png" "$APP_BUNDLE/Contents/Resources/MenuBarIcon@2x.png"

printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"

cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Pastability</string>
    <key>CFBundleExecutable</key>
    <string>Pastability</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.pastability.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Pastability</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>5.0.0</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleVersion</key>
    <string>7</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSDesktopFolderUsageDescription</key>
    <string>Pastability watches screenshots saved to your Desktop so you can search their text and paste them instantly.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>Pastability saves automatic local clipboard backups in your Documents folder.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Pastability watches screenshots saved to your Downloads folder so you can search and paste them later.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Everything stays on your Mac.</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP_BUNDLE"
touch "$APP_BUNDLE"
echo "Installed $APP_BUNDLE successfully."
