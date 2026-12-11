#!/usr/bin/env bash
# Builds "Aurora Play.app" (Apple Silicon) into ./build
# Requires: Xcode command line tools, Homebrew `mpv` and `pkgconf`.
# Set BUNDLE_YOUTUBE=0 to leave out the bundled yt-dlp and deno (YouTube then needs Homebrew yt-dlp).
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

if [[ "${BUNDLE_YOUTUBE:-1}" != 0 ]]; then
  HELPERS_CACHE=".build/helpers"
  if [[ ! -x "$HELPERS_CACHE/yt-dlp" || ! -x "$HELPERS_CACHE/deno" || -n "${REFRESH_HELPERS:-}" ]]; then
    ./scripts/fetch-helpers.sh "$HELPERS_CACHE"
  fi
  echo "==> Bundling yt-dlp $(cat "$HELPERS_CACHE/yt-dlp.version") and deno for YouTube playback"
  mkdir -p "$APP/Contents/Helpers"
  cp "$HELPERS_CACHE/yt-dlp" "$HELPERS_CACHE/deno" "$APP/Contents/Helpers/"
  mkdir -p "$APP/Contents/Resources/ThirdParty"
  cp "$HELPERS_CACHE/yt-dlp-LICENSE.txt" "$HELPERS_CACHE/deno-LICENSE.txt" "$APP/Contents/Resources/ThirdParty/"
  /usr/libexec/PlistBuddy -c "Add :AuroraYtDlpVersion string $(cat "$HELPERS_CACHE/yt-dlp.version")" "$APP/Contents/Info.plist"
fi

echo "==> Generating icon"
./scripts/make-icon.sh "$APP/Contents/Resources/AppIcon.icns"

echo "==> Bundling libmpv and FFmpeg libraries"
python3 scripts/bundle-dylibs.py "$APP"

echo "==> Ad-hoc code signing"
# Helpers keep their publishers' signatures when valid; otherwise sign them ad hoc.
for helper in "$APP/Contents/Helpers"/*; do
  [[ -f "$helper" ]] || continue
  codesign --verify --strict "$helper" 2>/dev/null || codesign --force --sign - --timestamp=none "$helper"
done
find "$APP/Contents/Frameworks" -name '*.dylib' -print0 | xargs -0 -n 20 codesign --force --sign - --timestamp=none
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> Smoke test: the app binary loads all its libraries"
"$APP/Contents/MacOS/AuroraPlay" --aurora-selftest
if [[ -d "$APP/Contents/Helpers" ]]; then
  echo "==> Smoke test: bundled YouTube helpers run"
  echo "yt-dlp $("$APP/Contents/Helpers/yt-dlp" --version)"
  "$APP/Contents/Helpers/deno" --version | head -1
fi

echo "Built $APP ($VERSION, min macOS $MIN_MACOS)"
