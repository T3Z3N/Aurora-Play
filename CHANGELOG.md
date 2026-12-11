# Changelog

All notable changes to Aurora Play are listed here.

## [0.2.0] - 2026-12-11

- YouTube: search YouTube inside the app (File → Search YouTube…, ⌘Y) and play or queue results
- YouTube: open video, Shorts and playlist links (File → Open YouTube Link…, ⇧⌘Y)
- yt-dlp and the Deno JavaScript runtime are now bundled, so YouTube works without Homebrew
- Settings: maximum YouTube quality, optional sign-in with your browser's YouTube login, and Update YouTube Support
- Fix: settings now apply on the very first launch

## [0.1.0] - 2026-12-11

First public version.

- Native Apple Silicon app (Swift, AppKit, SwiftUI) using the mpv/FFmpeg engine
- Plays nearly all audio and video formats, with VideoToolbox hardware decoding
- Playlists, folders, drag and drop, reorder, shuffle, loop, A-B repeat
- Subtitles: embedded and external, delay, size, position, secondary track
- Audio and video track selection, external audio tracks, audio device and channels
- 10-band equalizer with presets, preamp and volume normalization
- Video adjustments: brightness, contrast, saturation, gamma, hue, aspect, zoom, rotate, flip, deinterlace
- Speed 0.25x to 4x, frame stepping, go to time, resume playback
- Network streams (HTTP, HLS, RTSP, RTMP, SMB, FTP) and web videos via yt-dlp
- Screenshots, media information, statistics overlay, float on top
- VLC-style keyboard shortcuts
- DMG installer built by GitHub Actions
