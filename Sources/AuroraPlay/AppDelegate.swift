import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum AppInfo {
    static let name = "Aurora Play"
    static let repoURL = URL(string: "https://github.com/T3Z3N/Aurora-Play")!
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    static private(set) weak var shared: AppDelegate?

    private(set) var windowController: PlayerWindowController!
    private lazy var playlistPanel = PanelController(title: "Playlist", rootView: PlaylistView(), autosave: "AuroraPlaylist")
    private lazy var effectsPanel = PanelController(title: "Audio & Video Effects", rootView: EffectsView(), autosave: "AuroraEffects")
    private lazy var infoPanel = PanelController(title: "Media Information", rootView: MediaInfoView(), autosave: "AuroraInfo")
    private lazy var settingsPanel = PanelController(title: "Aurora Play Settings", rootView: SettingsView(), autosave: "AuroraSettings", utility: false)
    private lazy var youtubePanel = PanelController(title: "YouTube", rootView: YouTubeView(), autosave: "AuroraYouTube", utility: false, resizable: true)
    private lazy var shortcutsPanel = PanelController(title: "Keyboard Shortcuts", rootView: ShortcutsView(), autosave: "AuroraShortcuts")

    private let player = Player.shared

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    // MARK: App lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()
        NSApp.mainMenu = MainMenu.build(delegate: self)
        windowController = PlayerWindowController()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        windowController.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Files passed on the command line (useful for `open -a` and testing).
        let args = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-") }
        if !args.isEmpty {
            player.open(args.compactMap { $0.contains("://") ? URL(string: $0) : URL(fileURLWithPath: $0) })
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        windowController?.showWindow(nil)
        player.open(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { windowController.showWindow(nil) }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        windowController.contentViewRef.videoView.videoLayer.uninit()
        player.shutdown()
    }

    // MARK: Open

    @objc func openFile(_ sender: Any?) { openFiles(append: false) }
    @objc func addToPlaylist(_ sender: Any?) { openFiles(append: true) }

    func openFiles(append: Bool) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.title = append ? "Add to Playlist" : "Open Media"
        guard panel.runModal() == .OK else { return }
        windowController.showWindow(nil)
        player.open(panel.urls, append: append)
    }

    @objc func openFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.title = "Open Folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        windowController.showWindow(nil)
        player.open([url])
    }

    @objc func openNetworkStream(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Open Network Stream"
        alert.informativeText = "Enter a URL: http(s), HLS (.m3u8), RTSP, RTMP, FTP, SMB, or a YouTube or other web video page."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 24))
        field.placeholderString = "https://example.com/stream.m3u8"
        if let clip = NSPasteboard.general.string(forType: .string), clip.contains("://"), !clip.contains("\n") {
            field.stringValue = clip.trimmingCharacters(in: .whitespaces)
        }
        alert.accessoryView = field
        alert.addButton(withTitle: "Open")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text) else { return }
        windowController.showWindow(nil)
        player.open([url])
    }

    @objc func showYouTube(_ sender: Any?) {
        youtubePanel.showWindow(nil)
        youtubePanel.window?.makeKeyAndOrderFront(nil)
    }

    @objc func openYouTubeLink(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Open YouTube Link"
        alert.informativeText = "Paste a YouTube video, Shorts or playlist link."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 24))
        field.placeholderString = "https://www.youtube.com/watch?v=…"
        if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           clip.lowercased().contains("youtu"), !clip.contains("\n") {
            field.stringValue = clip
        }
        alert.accessoryView = field
        alert.addButton(withTitle: "Play")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = YouTubeSearchModel.linkURL(from: text) else { NSSound.beep(); return }
        YouTubeSearchModel.shared.play(url: url, append: false)
        if !WebVideo.isAvailable { showYouTube(nil) }
    }

    @objc func addSubtitleFile(_ sender: Any?) {
        guard player.hasMedia else { NSSound.beep(); return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.title = "Add Subtitle File"
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach { player.addSubtitle($0) }
    }

    @objc func addAudioFile(_ sender: Any?) {
        guard player.hasMedia else { NSSound.beep(); return }
        let panel = NSOpenPanel()
        panel.title = "Add Audio Track"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        player.addAudioTrack(url)
    }

    // MARK: Playback

    @objc func playPause(_ sender: Any?) {
        if player.idle && player.playlist.isEmpty { openFile(nil) } else { player.togglePause() }
    }
    @objc func stopPlayback(_ sender: Any?) { player.stop() }
    @objc func next(_ sender: Any?) { player.next() }
    @objc func previous(_ sender: Any?) { player.previous() }
    @objc func jumpForward(_ sender: Any?) { player.seek(by: Preferences.seekStep * 2) }
    @objc func jumpBackward(_ sender: Any?) { player.seek(by: -Preferences.seekStep * 2) }
    @objc func jumpForwardLong(_ sender: Any?) { player.seek(by: 60) }
    @objc func jumpBackwardLong(_ sender: Any?) { player.seek(by: -60) }
    @objc func faster(_ sender: Any?) { player.faster() }
    @objc func slower(_ sender: Any?) { player.slower() }
    @objc func normalSpeed(_ sender: Any?) { player.setSpeed(1) }
    @objc func setSpeedFromMenu(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? Double { player.setSpeed(v) }
    }
    @objc func toggleLoopFile(_ sender: Any?) { player.toggleLoopFile() }
    @objc func toggleLoopPlaylist(_ sender: Any?) { player.toggleLoopPlaylist() }
    @objc func shuffle(_ sender: Any?) { player.shufflePlaylist() }
    @objc func abLoop(_ sender: Any?) { player.abLoop() }
    @objc func nextFrame(_ sender: Any?) { player.frameStep(forward: true) }
    @objc func previousFrame(_ sender: Any?) { player.frameStep(forward: false) }

    @objc func goToTime(_ sender: Any?) {
        guard player.hasMedia else { return }
        let alert = NSAlert()
        alert.messageText = "Go to Time"
        alert.informativeText = "Enter a time like 1:23:45, 12:30 or 90 (seconds)."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.stringValue = formatTime(player.position)
        alert.accessoryView = field
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parts = field.stringValue.split(separator: ":").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty else { return }
        let seconds = parts.reduce(0) { $0 * 60 + $1 }
        player.seek(to: seconds)
    }

    // MARK: Audio

    @objc func volumeUp(_ sender: Any?) { player.changeVolume(by: 5) }
    @objc func volumeDown(_ sender: Any?) { player.changeVolume(by: -5) }
    @objc func toggleMute(_ sender: Any?) { player.toggleMute() }
    @objc func audioDelayUp(_ sender: Any?) { player.adjustAudioDelay(0.1) }
    @objc func audioDelayDown(_ sender: Any?) { player.adjustAudioDelay(-0.1) }
    @objc func audioDelayReset(_ sender: Any?) { player.setDouble("audio-delay", 0); player.showText("Audio delay: 0 ms") }
    @objc func selectTrackFromMenu(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any], let type = info["type"] as? String else { return }
        player.selectTrack(type: type, id: info["id"] as? Int)
    }
    @objc func selectAudioDevice(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String { player.setString("audio-device", name) }
    }
    @objc func setAudioChannels(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? String { player.setString("audio-channels", value) }
    }

    // MARK: Video

    @objc func toggleFullscreen(_ sender: Any?) { windowController.window?.toggleFullScreen(nil) }
    @objc func toggleFloatOnTop(_ sender: Any?) {
        guard let window = windowController.window else { return }
        window.level = window.level == .floating ? .normal : .floating
    }
    @objc func halfSize(_ sender: Any?) { windowController.resize(toVideoScale: 0.5) }
    @objc func normalSize(_ sender: Any?) { windowController.resize(toVideoScale: 1) }
    @objc func doubleSize(_ sender: Any?) { windowController.resize(toVideoScale: 2) }
    @objc func fitToScreen(_ sender: Any?) { windowController.fitToScreen() }
    @objc func setAspectFromMenu(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String { VideoAdjustments.shared.aspect = v }
    }
    @objc func rotate(_ sender: Any?) {
        let adj = VideoAdjustments.shared
        adj.rotation = (adj.rotation + 90) % 360
    }
    @objc func zoomIn(_ sender: Any?) { VideoAdjustments.shared.zoom += 0.1 }
    @objc func zoomOut(_ sender: Any?) { VideoAdjustments.shared.zoom -= 0.1 }
    @objc func zoomReset(_ sender: Any?) { VideoAdjustments.shared.zoom = 0; player.resetZoom() }
    @objc func toggleDeinterlace(_ sender: Any?) { VideoAdjustments.shared.deinterlace.toggle() }
    @objc func screenshot(_ sender: Any?) { player.screenshot() }
    @objc func screenshotNoSubs(_ sender: Any?) { player.screenshot(includeSubtitles: false) }
    @objc func toggleHardwareDecoding(_ sender: Any?) {
        let enabled = !Preferences.hardwareDecoding
        UserDefaults.standard.set(enabled, forKey: Preferences.Key.hardwareDecoding)
        player.setHardwareDecoding(enabled)
        player.showText("Hardware decoding \(enabled ? "on" : "off")")
    }
    @objc func toggleStats(_ sender: Any?) { player.command(["script-binding", "stats/display-stats-toggle"]) }

    // MARK: Subtitles

    @objc func subDelayUp(_ sender: Any?) { player.adjustSubDelay(0.1) }
    @objc func subDelayDown(_ sender: Any?) { player.adjustSubDelay(-0.1) }
    @objc func subDelayReset(_ sender: Any?) { player.setDouble("sub-delay", 0); player.showText("Subtitle delay: 0 ms") }
    @objc func subBigger(_ sender: Any?) { player.adjustSubScale(0.1) }
    @objc func subSmaller(_ sender: Any?) { player.adjustSubScale(-0.1) }
    @objc func subSizeReset(_ sender: Any?) { player.setDouble("sub-scale", 1) }
    @objc func toggleSubtitleVisibility(_ sender: Any?) { player.command(["cycle", "sub-visibility"]) }

    // MARK: Windows

    @objc func togglePlaylist(_ sender: Any?) { playlistPanel.toggle() }
    @objc func showEffects(_ sender: Any?) { effectsPanel.toggle() }
    @objc func showMediaInfo(_ sender: Any?) { infoPanel.toggle() }
    @objc func showSettings(_ sender: Any?) { settingsPanel.showWindow(nil); settingsPanel.window?.makeKeyAndOrderFront(nil) }
    @objc func showShortcuts(_ sender: Any?) { shortcutsPanel.toggle() }
    @objc func showPlayerWindow(_ sender: Any?) { windowController.showWindow(nil) }

    @objc func showAbout(_ sender: Any?) {
        let credits = NSAttributedString(
            string: "A free, open-source media player for Apple Silicon Macs.\n"
                + "Licensed under the GNU GPL v3. Playback powered by mpv and FFmpeg.",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: AppInfo.name,
            .credits: credits,
        ])
    }

    @objc func openWebsite(_ sender: Any?) { NSWorkspace.shared.open(AppInfo.repoURL) }
    @objc func openReleases(_ sender: Any?) { NSWorkspace.shared.open(AppInfo.repoURL.appendingPathComponent("releases")) }
    @objc func reportIssue(_ sender: Any?) { NSWorkspace.shared.open(AppInfo.repoURL.appendingPathComponent("issues/new")) }

    // MARK: Dynamic menus

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let id = menu.identifier?.rawValue else { return }
        menu.removeAllItems()
        switch id {
        case "audioTracks": fillTrackMenu(menu, type: "audio")
        case "videoTracks": fillTrackMenu(menu, type: "video")
        case "subTracks": fillTrackMenu(menu, type: "sub")
        case "audioDevices":
            let current = player.getString("audio-device") ?? "auto"
            for device in player.audioDevices() {
                let item = NSMenuItem(title: device.description, action: #selector(selectAudioDevice(_:)), keyEquivalent: "")
                item.representedObject = device.name
                item.state = device.name == current ? .on : .off
                menu.addItem(item)
            }
        case "speeds":
            for s in Player.speedSteps {
                let item = NSMenuItem(title: String(format: "%gx", s), action: #selector(setSpeedFromMenu(_:)), keyEquivalent: "")
                item.representedObject = s
                item.state = abs(player.speed - s) < 0.001 ? .on : .off
                menu.addItem(item)
            }
        case "aspects":
            let current = VideoAdjustments.shared.aspect
            for (title, value) in [("Default", "no"), ("16:9", "16:9"), ("4:3", "4:3"), ("21:9", "21:9"), ("2.35:1", "2.35:1"),
                                   ("2.39:1", "2.39:1"), ("1.85:1", "1.85:1"), ("16:10", "16:10"), ("5:4", "5:4"), ("1:1", "1:1")] {
                let item = NSMenuItem(title: title, action: #selector(setAspectFromMenu(_:)), keyEquivalent: "")
                item.representedObject = value
                item.state = value == current ? .on : .off
                menu.addItem(item)
            }
        case "channels":
            let current = player.getString("audio-channels") ?? "auto-safe"
            for (title, value) in [("Automatic", "auto-safe"), ("Stereo", "stereo"), ("Mono", "mono"), ("5.1", "5.1"), ("7.1", "7.1")] {
                let item = NSMenuItem(title: title, action: #selector(setAudioChannels(_:)), keyEquivalent: "")
                item.representedObject = value
                item.state = value == current ? .on : .off
                menu.addItem(item)
            }
        default: break
        }
    }

    private func fillTrackMenu(_ menu: NSMenu, type: String) {
        let tracks = player.tracks(of: type)
        let off = NSMenuItem(title: "Off", action: #selector(selectTrackFromMenu(_:)), keyEquivalent: "")
        off.representedObject = ["type": type]
        off.state = tracks.contains { $0.selected } ? .off : .on
        menu.addItem(off)
        for track in tracks {
            let item = NSMenuItem(title: track.displayName, action: #selector(selectTrackFromMenu(_:)), keyEquivalent: "")
            item.representedObject = ["type": type, "id": track.id] as [String: Any]
            item.state = track.selected ? .on : .off
            menu.addItem(item)
        }
    }

    func contextMenu() -> NSMenu { MainMenu.contextMenu(delegate: self) }

    // MARK: Validation

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(playPause(_:)):
            item.title = player.hasMedia && !player.paused ? "Pause" : "Play"
        case #selector(toggleMute(_:)):
            item.state = player.muted ? .on : .off
        case #selector(toggleLoopFile(_:)):
            item.state = player.loopFile ? .on : .off
        case #selector(toggleLoopPlaylist(_:)):
            item.state = player.loopPlaylist ? .on : .off
        case #selector(toggleFloatOnTop(_:)):
            item.state = windowController.window?.level == .floating ? .on : .off
        case #selector(toggleDeinterlace(_:)):
            item.state = VideoAdjustments.shared.deinterlace ? .on : .off
        case #selector(toggleHardwareDecoding(_:)):
            item.state = Preferences.hardwareDecoding ? .on : .off
        case #selector(toggleFullscreen(_:)):
            item.title = windowController.window?.styleMask.contains(.fullScreen) == true ? "Exit Fullscreen" : "Enter Fullscreen"
        case #selector(stopPlayback(_:)), #selector(jumpForward(_:)), #selector(jumpBackward(_:)),
             #selector(jumpForwardLong(_:)), #selector(jumpBackwardLong(_:)), #selector(abLoop(_:)),
             #selector(nextFrame(_:)), #selector(previousFrame(_:)), #selector(goToTime(_:)),
             #selector(screenshot(_:)), #selector(screenshotNoSubs(_:)), #selector(addSubtitleFile(_:)),
             #selector(addAudioFile(_:)), #selector(halfSize(_:)), #selector(normalSize(_:)),
             #selector(doubleSize(_:)):
            return player.hasMedia
        case #selector(next(_:)), #selector(previous(_:)), #selector(shuffle(_:)):
            return player.playlist.count > 1
        default: break
        }
        return true
    }
}
