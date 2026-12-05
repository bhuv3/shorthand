#!/bin/bash
# Builds Shorthand.app. Run `./build.sh install` to also copy it to ~/Applications and open it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/Shorthand.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Shorthand "$APP/Contents/MacOS/Shorthand"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Shorthand</string>
    <key>CFBundleDisplayName</key><string>Shorthand</string>
    <key>CFBundleIdentifier</key><string>local.shorthand.app</string>
    <key>CFBundleExecutable</key><string>Shorthand</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature unless SIGN_ID names a real identity. With ad-hoc signing,
# macOS forgets the Input Monitoring and Accessibility permissions every time you rebuild.
codesign --force --sign "${SIGN_ID:--}" --identifier local.shorthand.app "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    DEST="$HOME/Applications"
    mkdir -p "$DEST"
    pkill -x Shorthand 2>/dev/null || true
    rm -rf "$DEST/Shorthand.app"
    cp -R "$APP" "$DEST/"
    open "$DEST/Shorthand.app"
    echo "Installed to $DEST/Shorthand.app"
fi
