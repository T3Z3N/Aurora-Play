#!/usr/bin/env bash
# Builds "Aurora Play.app" (Apple Silicon) into ./build
# Requires: Xcode command line tools, Homebrew `mpv` and `pkgconf`.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
APP_NAME="Aurora Play"
APP="build/$APP_NAME.app"

BREW_PREFIX="$(brew --prefix 2>/dev/null || echo /opt/homebrew)"
MPV_PREFIX="$(brew --prefix mpv 2>/dev/null || echo "$BREW_PREFIX")"
export PKG_CONFIG_PATH="$MPV_PREFIX/lib/pkgconfig:$BREW_PREFIX/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
echo "==> libmpv: $(pkg-config --modversion mpv 2>&1 || true) at $MPV_PREFIX"

# Pass include/library paths explicitly so the build works even when SwiftPM's pkg-config lookup fails.
SWIFT_FLAGS=(-c release --arch arm64
  -Xcc "-I$MPV_PREFIX/include" -Xcc "-I$BREW_PREFIX/include"
  -Xlinker "-L$MPV_PREFIX/lib" -Xlinker "-L$BREW_PREFIX/lib")

echo "==> Compiling (arm64, release)"
swift build "${SWIFT_FLAGS[@]}"
BIN_DIR="$(swift build "${SWIFT_FLAGS[@]}" --show-bin-path)"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/AuroraPlay" "$APP/Contents/MacOS/AuroraPlay"

# Minimum macOS = whatever the bundled Homebrew libraries were built for.
MIN_MACOS="$(sw_vers -productVersion | cut -d. -f1).0"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" -e "s/__MIN_MACOS__/$MIN_MACOS/" \
  Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"

echo "==> Generating icon"
./scripts/make-icon.sh "$APP/Contents/Resources/AppIcon.icns"

echo "==> Bundling libmpv and FFmpeg libraries"
python3 scripts/bundle-dylibs.py "$APP"

echo "==> Ad-hoc code signing"
find "$APP/Contents/Frameworks" -name '*.dylib' -print0 | xargs -0 -n 20 codesign --force --sign - --timestamp=none
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> Smoke test: the app binary loads all its libraries"
"$APP/Contents/MacOS/AuroraPlay" --aurora-selftest

echo "Built $APP ($VERSION, min macOS $MIN_MACOS)"
