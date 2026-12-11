## Aurora Play for Apple Silicon Macs

**Download:** `AuroraPlay-*-arm64.dmg` below.

### What's new in 0.2.0: YouTube
- **Search YouTube** inside the app with **⌘Y** (File → Search YouTube…), then double-click a result to play it or right-click to add it to the playlist
- **Paste a YouTube link** with **⇧⌘Y**: videos, Shorts and playlists all work
- Nothing extra to install: yt-dlp and Deno are bundled, and no YouTube ads play
- **Settings → YouTube & Web Video**: maximum quality (up to 4K, or audio only), optional sign-in with your browser's YouTube login (off by default), and **Update YouTube Support** for when YouTube changes something

### Install
1. Open the DMG and drag **Aurora Play** onto **Applications**.
2. First launch: macOS may block the app because it isn't notarized. Open **System Settings → Privacy & Security** and click **Open Anyway**, or run
   `xattr -dr com.apple.quarantine "/Applications/Aurora Play.app"`

Requires an Apple Silicon Mac (M1 or later). See the README for the full feature list and keyboard shortcuts.
