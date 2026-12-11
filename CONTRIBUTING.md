# Contributing to Aurora Play

Thanks for helping! Aurora Play is a free, open-source (GPL-3.0) media player for Apple Silicon Macs.

## Reporting bugs and requesting features

Use [GitHub Issues](https://github.com/T3Z3N/Aurora-Play/issues/new/choose). For bugs, include:
- Aurora Play version (**Aurora Play → About**)
- macOS version and Mac model (e.g. MacBook Air M2)
- The file type or stream URL type, and the steps to reproduce

## Development setup

Requirements: Apple Silicon Mac, Xcode or the Xcode command line tools, [Homebrew](https://brew.sh).

```sh
brew install mpv pkgconf
git clone https://github.com/T3Z3N/Aurora-Play.git
cd Aurora-Play
swift run -Xcc -I/opt/homebrew/include -Xlinker -L/opt/homebrew/lib AuroraPlay /path/to/video.mkv
```

You can also open `Package.swift` in Xcode.

To build the full app bundle and DMG exactly as CI does:

```sh
./scripts/build-app.sh
./scripts/make-dmg.sh
```

## Code overview

| File | Purpose |
|---|---|
| `Sources/AuroraPlay/Player.swift` | libmpv wrapper: options, commands, property observation, playback state |
| `Sources/AuroraPlay/VideoView.swift` | Renders video through the libmpv OpenGL render API |
| `Sources/AuroraPlay/PlayerWindowController.swift` | Main window, auto-hiding controls, drag and drop, window sizing |
| `Sources/AuroraPlay/ControlBarView.swift` | SwiftUI on-screen controls |
| `Sources/AuroraPlay/Panels.swift` | Playlist, effects/equalizer, media info, settings windows |
| `Sources/AuroraPlay/MainMenu.swift` | Menu bar and context menu |
| `Sources/AuroraPlay/KeyboardShortcuts.swift` | Single-key shortcuts |
| `scripts/` | Build, icon, library bundling and DMG scripts |

## Pull requests

1. Fork the repo and create a branch from `main`.
2. Keep changes focused; one feature or fix per PR.
3. Make sure `./scripts/build-app.sh` succeeds. CI builds every PR on an Apple Silicon runner.
4. Describe what you changed and how you tested it.

By contributing, you agree that your contributions are licensed under the GPL-3.0-or-later.

## Releasing (maintainers)

1. Update `CHANGELOG.md`.
2. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`
3. GitHub Actions builds the DMG and publishes the release automatically.
