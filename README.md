<h1 align="center">Aurora Play</h1>

<p align="center">
  A free, open-source media player for Apple Silicon Macs.<br>
  Plays almost anything, with the controls you expect from a full-featured desktop player.
</p>

<p align="center">
  <a href="https://github.com/T3Z3N/Aurora-Play/releases/latest"><b>⬇️ Download the latest DMG</b></a>
  ·
  <a href="#install">Install</a>
  ·
  <a href="#features">Features</a>
  ·
  <a href="#build-from-source">Build from source</a>
</p>

---

## Why Aurora Play?

Aurora Play is a native macOS app, written in Swift and built only for Apple Silicon (M1, M2, M3, M4 and newer). It targets the latest macOS releases and uses the [mpv](https://mpv.io) playback engine, which is built on [FFmpeg](https://ffmpeg.org), so it plays nearly every audio and video format without extra codec packs.

It's free forever: no ads, no tracking, no accounts, and the full source code is here under the GPL-3.0 license.

## Features

**Playback**
- Plays MKV, MP4, AVI, MOV, WebM, FLV, WMV, TS/M2TS, VOB, OGG, FLAC, MP3, AAC, Opus, WAV, ALAC and many more
- Hardware-accelerated decoding with Apple VideoToolbox (H.264, HEVC, VP9, AV1 where supported)
- HDR and 4K/8K video
- Speed control from 0.25x to 4x, with pitch correction
- Frame-by-frame stepping (forward and backward)
- A-B repeat, loop one item, loop playlist
- Go to an exact time; jump to 10%–90% with number keys
- Resumes each file where you left off

**YouTube and web video**
- Search YouTube inside the app (⌘Y) and play or queue results, or paste any YouTube video, Shorts or playlist link
- Works out of the box: [yt-dlp](https://github.com/yt-dlp/yt-dlp) and the [Deno](https://deno.com) runtime it needs are bundled
- No YouTube ads, because the video is streamed directly
- Choose the maximum quality (up to 4K, or audio only)
- Optional sign-in using your Safari, Chrome, Brave, Firefox, Edge or Arc login for age-restricted, members-only and private videos (off by default)
- **Settings → Update YouTube Support** fetches the latest yt-dlp when YouTube changes something
- Also plays videos from the [many other sites yt-dlp supports](https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md)

**Playlists**
- Open files, whole folders, or M3U/PLS playlists
- Drag and drop onto the player (hold Option to add instead of replace)
- Reorder by dragging, remove, shuffle, clear, show in Finder

**Subtitles**
- Embedded and external subtitles: SRT, ASS/SSA (full styling), WebVTT, PGS/SUP, VobSub, and more
- Automatically loads matching subtitle files next to the video
- Subtitle delay, size and position; secondary subtitle track (e.g. two languages at once)
- Preferred subtitle and audio languages

**Audio**
- Audio track switching, add an external audio track
- 10-band equalizer with presets and preamp
- Volume up to 200%, volume normalization
- Audio delay (lip-sync) adjustment
- Choose the output device and channel layout (stereo, mono, 5.1, 7.1)

**Video**
- Video track switching
- Brightness, contrast, saturation, gamma, hue
- Aspect ratio override, zoom, rotation, horizontal and vertical flip, deinterlacing
- Half, normal, double size, fit to screen, fullscreen, float on top
- Screenshots (with or without subtitles)

**Network streams**
- HTTP(S), HLS (.m3u8), DASH, RTSP, RTMP, SMB, FTP
- Web video pages (YouTube and others) when [yt-dlp](https://github.com/yt-dlp/yt-dlp) is installed: `brew install yt-dlp`

**Mac-native**
- Native menus, Open Recent, Finder "Open With", media info window, dark interface
- Statistics overlay for codec, bitrate and dropped frames

## Install

1. Download `AuroraPlay-x.y.z-arm64.dmg` from the [latest release](https://github.com/T3Z3N/Aurora-Play/releases/latest) (under **Assets**).
2. Open the DMG and drag **Aurora Play** onto **Applications**.
3. Open Aurora Play. The first time, macOS may say it can't verify the developer, because the app is free and isn't notarized with a paid Apple Developer account. Allow it once in either of these ways:
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**, or
   - Run this in Terminal:
     ```sh
     xattr -dr com.apple.quarantine "/Applications/Aurora Play.app"
     ```

**Requirements:** a Mac with Apple Silicon (M1 or later) and a recent macOS (the minimum version is listed on each release). Intel Macs are not supported.

To make it your default player: right-click any video in Finder → **Get Info** → **Open with: Aurora Play** → **Change All…**

The [full install guide](docs/INSTALL.md) covers checksums, updating, uninstalling and troubleshooting.

## Keyboard shortcuts

| Key | Action |
|---|---|
| Space | Play / pause |
| ← / → | Seek 5 s (Shift: 1 min, Option: 1 s) |
| ↑ / ↓ | Volume |
| F / Esc | Fullscreen / exit fullscreen |
| M | Mute |
| [ / ] / = | Slower / faster / normal speed |
| N / P | Next / previous |
| V / B | Cycle subtitle / audio track |
| G / H | Subtitle delay −/+ 100 ms |
| J / K | Audio delay −/+ 100 ms |
| L | A-B loop |
| . / , | Next / previous frame |
| S | Screenshot |
| A / R / Z / X | Aspect ratio / rotate / zoom in / zoom out |
| D | Deinterlace |
| T / I | Show time / statistics |
| 0–9 | Jump to 0%–90% |
| ⌘O / ⌘U / ⌘L / ⌘E / ⌘I | Open file / open stream / playlist / effects / media info |
| ⌘Y / ⇧⌘Y | Search YouTube / open a YouTube link |

The full list is under **Help → Keyboard Shortcuts**.

## Build from source

You need an Apple Silicon Mac with the Xcode command line tools and [Homebrew](https://brew.sh).

```sh
brew install mpv pkgconf
git clone https://github.com/T3Z3N/Aurora-Play.git
cd Aurora-Play

swift run -Xcc -I/opt/homebrew/include -Xlinker -L/opt/homebrew/lib   # development build
./scripts/build-app.sh        # build "build/Aurora Play.app" with libraries bundled
./scripts/make-dmg.sh         # package it into dist/AuroraPlay-<version>-arm64.dmg
```

Every push is built by GitHub Actions on an Apple Silicon runner. Pushing a tag like `v0.2.0` publishes a release with the DMG attached.

### Project layout

```
Sources/AuroraPlay/   Swift app (AppKit + SwiftUI)
  Player.swift          libmpv wrapper and playback state
  VideoView.swift       OpenGL video rendering via the libmpv render API
  PlayerWindowController.swift, ControlBarView.swift, Panels.swift, MainMenu.swift
Sources/CMPV/         C module map for libmpv
scripts/              build, icon, library bundling and DMG scripts
```

## Roadmap

- [x] Core player with the features above
- [x] YouTube search and playback, optional browser sign-in
- [ ] Picture in Picture
- [ ] Subtitle downloads (OpenSubtitles)
- [ ] Localization
- [ ] Signed and notarized builds

## Contributing

Bug reports, feature requests and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for the development setup, and open an [issue](https://github.com/T3Z3N/Aurora-Play/issues/new/choose) first for large changes. Changes are listed in the [CHANGELOG](CHANGELOG.md).

## License

Aurora Play is free software, released under the [GNU General Public License v3.0 or later](LICENSE). You can use, study, share and modify it.

The DMG bundles [mpv](https://github.com/mpv-player/mpv) and [FFmpeg](https://ffmpeg.org) libraries (and their dependencies) built by Homebrew. Those projects are licensed under the GPL/LGPL; their source code is available from their project pages.

Aurora Play is an independent project and isn't affiliated with VideoLAN, the mpv project, or Apple.
