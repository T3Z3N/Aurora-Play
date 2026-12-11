#!/usr/bin/env bash
# Downloads the YouTube helpers bundled into the app and checks their SHA-256 checksums:
#   yt-dlp  (standalone macOS build, https://github.com/yt-dlp/yt-dlp, Unlicense)
#   deno    (JavaScript runtime yt-dlp needs for YouTube, https://github.com/denoland/deno, MIT)
# Usage: scripts/fetch-helpers.sh <output-dir>
# Pin versions with YTDLP_VERSION=2026.12.06 / DENO_VERSION=v2.9.9 (default: latest releases).
set -euo pipefail

OUT="${1:?usage: fetch-helpers.sh <output-dir>}"
YTDLP_VERSION="${YTDLP_VERSION:-latest}"
DENO_VERSION="${DENO_VERSION:-latest}"
mkdir -p "$OUT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

release_url() { # repo version asset
  if [[ "$2" == latest ]]; then echo "https://github.com/$1/releases/latest/download/$3"
  else echo "https://github.com/$1/releases/download/$2/$3"; fi
}
fetch() { curl -fsSL --retry 4 --retry-delay 3 -o "$2" "$1"; }
verify() { # file expected-sha256
  local actual
  actual="$(shasum -a 256 "$1" | cut -d' ' -f1)"
  [[ -n "$2" && "$actual" == "$2" ]] || { echo "Checksum mismatch for $1 (expected '$2', got '$actual')" >&2; exit 1; }
}

echo "==> Downloading yt-dlp ($YTDLP_VERSION)"
fetch "$(release_url yt-dlp/yt-dlp "$YTDLP_VERSION" yt-dlp_macos)" "$WORK/yt-dlp"
fetch "$(release_url yt-dlp/yt-dlp "$YTDLP_VERSION" SHA2-256SUMS)" "$WORK/yt-dlp.sums"
verify "$WORK/yt-dlp" "$(awk '$2 == "yt-dlp_macos" { print $1 }' "$WORK/yt-dlp.sums")"
install -m 755 "$WORK/yt-dlp" "$OUT/yt-dlp"

echo "==> Downloading deno ($DENO_VERSION)"
fetch "$(release_url denoland/deno "$DENO_VERSION" deno-aarch64-apple-darwin.zip)" "$WORK/deno.zip"
fetch "$(release_url denoland/deno "$DENO_VERSION" deno-aarch64-apple-darwin.zip.sha256sum)" "$WORK/deno.sum"
verify "$WORK/deno.zip" "$(awk 'NR == 1 { print tolower($1) }' "$WORK/deno.sum")"
unzip -q -o "$WORK/deno.zip" -d "$WORK/deno"
install -m 755 "$WORK/deno/deno" "$OUT/deno"

fetch "https://raw.githubusercontent.com/denoland/deno/${DENO_VERSION/latest/main}/LICENSE.md" "$OUT/deno-LICENSE.txt"
fetch "$(release_url yt-dlp/yt-dlp "$YTDLP_VERSION" LICENSE)" "$OUT/yt-dlp-LICENSE.txt" 2>/dev/null \
  || fetch "https://raw.githubusercontent.com/yt-dlp/yt-dlp/master/LICENSE" "$OUT/yt-dlp-LICENSE.txt"

"$OUT/yt-dlp" --version > "$OUT/yt-dlp.version"
"$OUT/deno" --version | head -1
echo "yt-dlp $(cat "$OUT/yt-dlp.version")"
