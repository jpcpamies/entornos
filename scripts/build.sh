#!/bin/bash
# Development build: compiles Entornos.app for this Mac and installs it in /Applications.
# For a downloadable build, use scripts/release.sh.
# Usage: scripts/build.sh [--no-install]
set -euo pipefail
cd "$(dirname "$0")/.."

# The folder ends in .noindex so Spotlight and the Apps launcher never list this copy next to the installed one.
APP="build.noindex/Entornos.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Sparkle (updates) is linked from Contents/Frameworks; scripts/sparkle.sh fetches it once.
SPARKLE=$(scripts/sparkle.sh)
swiftc -swift-version 5 -O -target "$(uname -m)-apple-macos13.0" -F "$SPARKLE" -framework Sparkle \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks src/app/*.swift -o "$APP/Contents/MacOS/Entornos"
cp src/Info.plist "$APP/Contents/"
mkdir "$APP/Contents/Frameworks"
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"

# Icon (the family style: white tile, lilac→blue shape, glass details; see icon.swift)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/AppIcon.iconset"
swiftc -swift-version 5 src/icon.swift -o "$TMP/icon"
"$TMP/icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

# Sign with the local self-signed identity (login keychain) so the signature's designated requirement stays the
# same across rebuilds, and macOS keeps the Accessibility permission. Falls back to ad hoc.
IDENTITY="Jordi Local Code Signing"
if ! security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  echo "warning: '$IDENTITY' not found, signing ad-hoc" >&2
  IDENTITY="-"
fi
# Inside out: Sparkle's helpers, then the framework, then the app (never --deep).
SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
codesign --force --sign "$IDENTITY" "$SPK/XPCServices/Installer.xpc"
codesign --force --sign "$IDENTITY" --preserve-metadata=entitlements "$SPK/XPCServices/Downloader.xpc"
codesign --force --sign "$IDENTITY" "$SPK/Autoupdate"
codesign --force --sign "$IDENTITY" "$SPK/Updater.app"
codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true

if [ "${1:-}" = "--no-install" ]; then
  echo "Built: $APP"
  exit 0
fi
rm -rf "/Applications/Entornos.app"
cp -R "$APP" /Applications/
touch "/Applications/Entornos.app"
"$LSREGISTER" -f "/Applications/Entornos.app"
echo "Installed: /Applications/Entornos.app"
