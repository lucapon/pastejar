#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/PasteJar"

APP="build/PasteJar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PasteJar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" Resources/Info.plist)
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
    codesign --force --sign "$CODESIGN_IDENTITY" "$APP"
else
    # Con la firma ad-hoc il requisito predefinito è il cdhash, che cambia a ogni build
    # e fa perdere il permesso Accessibilità: lo leghiamo invece al bundle identifier.
    codesign --force --sign - -r="designated => identifier \"$BUNDLE_ID\"" "$APP"
fi

if [[ "${1:-}" == "install" ]]; then
    pkill -x PasteJar || true
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/PasteJar.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/PasteJar.app"
    echo "Installata in ~/Applications/PasteJar.app"
else
    echo "App creata in $APP"
fi
