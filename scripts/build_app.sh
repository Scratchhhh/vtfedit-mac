#!/usr/bin/env bash
#
# Builds VTFEditMac in release mode and assembles a double-clickable
# VTFEdit.app bundle under ./dist.
#
# Usage: ./scripts/build_app.sh
#
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="VTFEdit"
EXECUTABLE="VTFEditMac"
BUNDLE_ID="com.vtfeditmac.app"
VERSION="0.1.0"
DIST="dist"
APP="$DIST/$APP_NAME.app"

echo "==> Building release binary…"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)"

echo "==> Assembling $APP …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"

cp "$BIN_PATH/$EXECUTABLE" "$APP/Contents/MacOS/$APP_NAME"

echo "==> Generating app icon…"
./scripts/make_icon.sh
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>VTFEdit for Mac</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Valve Texture Format</string>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>vtf</string>
            </array>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
        </dict>
    </array>
</dict>
</plist>
PLIST

# Ad-hoc code signature so Gatekeeper lets the local build run.
echo "==> Ad-hoc signing…"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || \
    echo "    (codesign skipped — app will still run locally)"

echo "==> Done: $APP"
echo "    Launch with: open \"$APP\""
