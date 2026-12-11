#!/usr/bin/env bash
# Packages build/Aurora Play.app into dist/AuroraPlay-<version>-arm64.dmg
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="build/Aurora Play.app"
DMG="dist/AuroraPlay-$VERSION-arm64.dmg"
[ -d "$APP" ] || { echo "Run scripts/build-app.sh first"; exit 1; }

mkdir -p dist
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/READ ME FIRST.txt" <<TXT
Aurora Play $VERSION — free, open-source media player for Apple Silicon Macs.

1. Drag "Aurora Play" onto the Applications folder.
2. The first time you open it, macOS may say it can't verify the developer
   (the app is free and not notarized by Apple). To open it anyway:
   - Open System Settings > Privacy & Security, scroll down and click "Open Anyway", or
   - In Terminal run:  xattr -dr com.apple.quarantine "/Applications/Aurora Play.app"

Source code and license (GPL-3.0): see the project's GitHub page.
TXT

rm -f "$DMG"
hdiutil create -volname "Aurora Play $VERSION" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DMG"
rm -rf "$STAGE"
shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "Created $DMG"
