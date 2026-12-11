import AppKit

/// Single-key shortcuts for the player window (VLC-style).
/// Command-key shortcuts live in the main menu.
@MainActor
enum KeyboardShortcuts {
    static let reference: [(String, String)] = [
        ("Space", "Play / Pause"),
        ("← / →", "Seek backward / forward (Shift: 1 min, Option: 1 s)"),
        ("↑ / ↓", "Volume up / down"),
        ("F", "Toggle fullscreen"),
        ("Esc", "Exit fullscreen"),
        ("M", "Mute"),
        ("[ / ]", "Slower / faster"),
        ("=", "Normal speed"),
        ("N / P", "Next / previous in playlist"),
        ("V", "Cycle subtitle track"),
        ("B", "Cycle audio track"),
        ("G / H", "Subtitle delay -/+ 100 ms"),
        ("J / K", "Audio delay -/+ 100 ms"),
        ("L", "A-B loop (press for A, again for B, again to clear)"),
        (". / ,", "Next / previous frame"),
        ("S", "Screenshot"),
        ("A", "Cycle aspect ratio"),
        ("R", "Rotate video"),
        ("Z / X", "Zoom in / out"),
        ("D", "Toggle deinterlacing"),
        ("T / I", "Show time / show statistics"),
        ("1 – 9", "Jump to 10% – 90%"),
        ("0", "Jump to start"),
    ]

    private static let aspectCycle = ["no", "16:9", "4:3", "21:9", "2.35:1", "1.85:1", "1:1"]
    private static var aspectIndex = 0

    static func handle(_ event: NSEvent, window: NSWindow) -> Bool {
        let player = Player.shared
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if mods.contains(.command) || mods.contains(.control) { return false }

        let step = Preferences.seekStep
        if let special = event.specialKey {
            switch special {
            case .leftArrow:
                player.seek(by: mods.contains(.shift) ? -60 : mods.contains(.option) ? -1 : -step); return true
            case .rightArrow:
                player.seek(by: mods.contains(.shift) ? 60 : mods.contains(.option) ? 1 : step); return true
            case .upArrow: player.changeVolume(by: 5); return true
            case .downArrow: player.changeVolume(by: -5); return true
            default: break
            }
        }

        guard let chars = event.charactersIgnoringModifiers?.lowercased(), let c = chars.first else { return false }
        switch c {
        case " ": player.togglePause()
        case "f": window.toggleFullScreen(nil)
        case "m": player.toggleMute()
        case "[": player.slower()
        case "]": player.faster()
        case "=": player.setSpeed(1)
        case "n": player.next()
        case "p": player.previous()
        case "v": player.cycleSubtitles()
        case "b": player.cycleAudio()
        case "g": player.adjustSubDelay(-0.1)
        case "h": player.adjustSubDelay(0.1)
        case "j": player.adjustAudioDelay(-0.1)
        case "k": player.adjustAudioDelay(0.1)
        case "l": player.abLoop()
        case ".": player.frameStep(forward: true)
        case ",": player.frameStep(forward: false)
        case "s": player.screenshot()
        case "a":
            aspectIndex = (aspectIndex + 1) % aspectCycle.count
            let value = aspectCycle[aspectIndex]
            player.setAspect(value)
            player.showText("Aspect ratio: \(value == "no" ? "Default" : value)")
        case "r": player.rotate()
        case "z": player.zoom(by: 0.1)
        case "x": player.zoom(by: -0.1)
        case "d":
            player.toggleDeinterlace()
            player.showText("Deinterlace: \(player.getFlag("deinterlace") == true ? "on" : "off")")
        case "t": player.showProgress()
        case "i": player.command(["script-binding", "stats/display-stats-toggle"])
        case "0"..."9":
            if let digit = Double(String(c)), player.duration > 0 {
                player.seek(to: player.duration * digit / 10)
            }
        default: return false
        }
        return true
    }
}
