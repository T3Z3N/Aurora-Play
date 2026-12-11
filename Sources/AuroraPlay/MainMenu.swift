import AppKit

@MainActor
enum MainMenu {
    private static func key(_ code: Int) -> String { String(Character(UnicodeScalar(code)!)) }
    static let left = key(NSLeftArrowFunctionKey)
    static let right = key(NSRightArrowFunctionKey)
    static let up = key(NSUpArrowFunctionKey)
    static let down = key(NSDownArrowFunctionKey)

    private static func item(_ title: String, _ action: Selector?, _ key: String = "",
                             _ mods: NSEvent.ModifierFlags = [.command], target: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = mods
        item.target = target
        return item
    }

    private static func submenu(_ title: String, id: String? = nil, delegate: NSMenuDelegate? = nil, items: [NSMenuItem] = []) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        if let id { menu.identifier = NSUserInterfaceItemIdentifier(id) }
        menu.delegate = delegate
        items.forEach { menu.addItem($0) }
        parent.submenu = menu
        return parent
    }

    static func build(delegate d: AppDelegate) -> NSMenu {
        let main = NSMenu()
        func i(_ title: String, _ action: Selector, _ key: String = "", _ mods: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
            item(title, action, key, mods, target: d)
        }

        // App
        let appMenu = submenu("Aurora Play", items: [
            i("About Aurora Play", #selector(AppDelegate.showAbout(_:))),
            i("Check for Updates…", #selector(AppDelegate.openReleases(_:))),
            .separator(),
            i("Settings…", #selector(AppDelegate.showSettings(_:)), ","),
            .separator(),
            item("Hide Aurora Play", #selector(NSApplication.hide(_:)), "h", target: nil),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], target: nil),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:)), target: nil),
            .separator(),
            item("Quit Aurora Play", #selector(NSApplication.terminate(_:)), "q", target: nil),
        ])
        main.addItem(appMenu)

        // File
        let recent = submenu("Open Recent", items: [
            item("Clear Menu", #selector(NSDocumentController.clearRecentDocuments(_:)), target: nil),
        ])
        main.addItem(submenu("File", items: [
            i("Open File…", #selector(AppDelegate.openFile(_:)), "o"),
            i("Open Folder…", #selector(AppDelegate.openFolder(_:)), "o", [.command, .shift]),
            i("Open Network Stream…", #selector(AppDelegate.openNetworkStream(_:)), "u"),
            i("Search YouTube…", #selector(AppDelegate.showYouTube(_:)), "y"),
            i("Open YouTube Link…", #selector(AppDelegate.openYouTubeLink(_:)), "y", [.command, .shift]),
            recent,
            .separator(),
            i("Add to Playlist…", #selector(AppDelegate.addToPlaylist(_:)), "o", [.command, .option]),
            i("Add Subtitle File…", #selector(AppDelegate.addSubtitleFile(_:))),
            i("Add Audio Track File…", #selector(AppDelegate.addAudioFile(_:))),
            .separator(),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w", target: nil),
        ]))

        // Edit (needed for copy/paste in text fields)
        main.addItem(submenu("Edit", items: [
            item("Undo", Selector(("undo:")), "z", target: nil),
            item("Redo", Selector(("redo:")), "z", [.command, .shift], target: nil),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x", target: nil),
            item("Copy", #selector(NSText.copy(_:)), "c", target: nil),
            item("Paste", #selector(NSText.paste(_:)), "v", target: nil),
            item("Select All", #selector(NSText.selectAll(_:)), "a", target: nil),
        ]))

        // Playback
        main.addItem(submenu("Playback", items: [
            i("Play", #selector(AppDelegate.playPause(_:)), "p"),
            i("Stop", #selector(AppDelegate.stopPlayback(_:)), "."),
            .separator(),
            i("Next", #selector(AppDelegate.next(_:)), "]"),
            i("Previous", #selector(AppDelegate.previous(_:)), "["),
            .separator(),
            i("Jump Forward", #selector(AppDelegate.jumpForward(_:)), right),
            i("Jump Backward", #selector(AppDelegate.jumpBackward(_:)), left),
            i("Jump Forward 1 Minute", #selector(AppDelegate.jumpForwardLong(_:)), right, [.command, .shift]),
            i("Jump Backward 1 Minute", #selector(AppDelegate.jumpBackwardLong(_:)), left, [.command, .shift]),
            i("Go to Time…", #selector(AppDelegate.goToTime(_:)), "j"),
            .separator(),
            submenu("Speed", items: [
                i("Faster", #selector(AppDelegate.faster(_:)), "=", [.command, .option]),
                i("Slower", #selector(AppDelegate.slower(_:)), "-", [.command, .option]),
                i("Normal Speed", #selector(AppDelegate.normalSpeed(_:)), "0", [.command, .option]),
                .separator(),
                submenu("Set Speed", id: "speeds", delegate: d),
            ]),
            .separator(),
            i("A-B Loop", #selector(AppDelegate.abLoop(_:)), "l", [.command, .option]),
            i("Loop Current Item", #selector(AppDelegate.toggleLoopFile(_:)), "r", [.command, .option]),
            i("Loop Playlist", #selector(AppDelegate.toggleLoopPlaylist(_:)), "r", [.command, .shift]),
            i("Shuffle Playlist", #selector(AppDelegate.shuffle(_:))),
            .separator(),
            i("Next Frame", #selector(AppDelegate.nextFrame(_:)), right, [.command, .option]),
            i("Previous Frame", #selector(AppDelegate.previousFrame(_:)), left, [.command, .option]),
        ]))

        // Audio
        main.addItem(submenu("Audio", items: [
            i("Volume Up", #selector(AppDelegate.volumeUp(_:)), up),
            i("Volume Down", #selector(AppDelegate.volumeDown(_:)), down),
            i("Mute", #selector(AppDelegate.toggleMute(_:)), down, [.command, .option]),
            .separator(),
            submenu("Audio Track", id: "audioTracks", delegate: d),
            submenu("Audio Device", id: "audioDevices", delegate: d),
            submenu("Channels", id: "channels", delegate: d),
            .separator(),
            i("Increase Audio Delay", #selector(AppDelegate.audioDelayUp(_:))),
            i("Decrease Audio Delay", #selector(AppDelegate.audioDelayDown(_:))),
            i("Reset Audio Delay", #selector(AppDelegate.audioDelayReset(_:))),
            .separator(),
            i("Equalizer & Effects…", #selector(AppDelegate.showEffects(_:)), "e"),
        ]))

        // Video
        main.addItem(submenu("Video", items: [
            i("Enter Fullscreen", #selector(AppDelegate.toggleFullscreen(_:)), "f", [.command, .control]),
            i("Float on Top", #selector(AppDelegate.toggleFloatOnTop(_:)), "t", [.command, .option]),
            .separator(),
            i("Half Size", #selector(AppDelegate.halfSize(_:)), "1"),
            i("Normal Size", #selector(AppDelegate.normalSize(_:)), "2"),
            i("Double Size", #selector(AppDelegate.doubleSize(_:)), "3"),
            i("Fit to Screen", #selector(AppDelegate.fitToScreen(_:)), "4"),
            .separator(),
            submenu("Video Track", id: "videoTracks", delegate: d),
            submenu("Aspect Ratio", id: "aspects", delegate: d),
            i("Rotate 90°", #selector(AppDelegate.rotate(_:))),
            i("Zoom In", #selector(AppDelegate.zoomIn(_:)), "+", [.command, .shift]),
            i("Zoom Out", #selector(AppDelegate.zoomOut(_:)), "_", [.command, .shift]),
            i("Reset Zoom", #selector(AppDelegate.zoomReset(_:))),
            i("Deinterlace", #selector(AppDelegate.toggleDeinterlace(_:))),
            i("Video Adjustments…", #selector(AppDelegate.showEffects(_:))),
            .separator(),
            i("Take Screenshot", #selector(AppDelegate.screenshot(_:)), "s", [.command, .option]),
            i("Take Screenshot Without Subtitles", #selector(AppDelegate.screenshotNoSubs(_:)), "s", [.command, .option, .shift]),
            .separator(),
            i("Hardware Decoding", #selector(AppDelegate.toggleHardwareDecoding(_:))),
            i("Show Statistics", #selector(AppDelegate.toggleStats(_:))),
        ]))

        // Subtitles
        main.addItem(submenu("Subtitles", items: [
            submenu("Subtitle Track", id: "subTracks", delegate: d),
            i("Add Subtitle File…", #selector(AppDelegate.addSubtitleFile(_:))),
            i("Show / Hide Subtitles", #selector(AppDelegate.toggleSubtitleVisibility(_:))),
            .separator(),
            i("Increase Subtitle Delay", #selector(AppDelegate.subDelayUp(_:))),
            i("Decrease Subtitle Delay", #selector(AppDelegate.subDelayDown(_:))),
            i("Reset Subtitle Delay", #selector(AppDelegate.subDelayReset(_:))),
            .separator(),
            i("Bigger Text", #selector(AppDelegate.subBigger(_:))),
            i("Smaller Text", #selector(AppDelegate.subSmaller(_:))),
            i("Reset Text Size", #selector(AppDelegate.subSizeReset(_:))),
        ]))

        // Window
        let windowMenu = submenu("Window", items: [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", target: nil),
            item("Zoom", #selector(NSWindow.performZoom(_:)), target: nil),
            .separator(),
            i("Player", #selector(AppDelegate.showPlayerWindow(_:)), "0"),
            i("Playlist", #selector(AppDelegate.togglePlaylist(_:)), "l"),
            i("Audio & Video Effects", #selector(AppDelegate.showEffects(_:)), "e", [.command, .shift]),
            i("Media Information", #selector(AppDelegate.showMediaInfo(_:)), "i"),
            .separator(),
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)), target: nil),
        ])
        main.addItem(windowMenu)
        NSApp.windowsMenu = windowMenu.submenu

        // Help
        let helpMenu = submenu("Help", items: [
            i("Keyboard Shortcuts", #selector(AppDelegate.showShortcuts(_:)), "/", [.command, .shift]),
            i("Aurora Play on GitHub", #selector(AppDelegate.openWebsite(_:))),
            i("Report an Issue…", #selector(AppDelegate.reportIssue(_:))),
        ])
        main.addItem(helpMenu)
        NSApp.helpMenu = helpMenu.submenu

        return main
    }

    static func contextMenu(delegate d: AppDelegate) -> NSMenu {
        let menu = NSMenu()
        func i(_ title: String, _ action: Selector) -> NSMenuItem { item(title, action, "", [], target: d) }
        let items: [NSMenuItem] = [
            i("Play", #selector(AppDelegate.playPause(_:))),
            i("Stop", #selector(AppDelegate.stopPlayback(_:))),
            i("Next", #selector(AppDelegate.next(_:))),
            i("Previous", #selector(AppDelegate.previous(_:))),
            .separator(),
            i("Open File…", #selector(AppDelegate.openFile(_:))),
            i("Open Network Stream…", #selector(AppDelegate.openNetworkStream(_:))),
            i("Search YouTube…", #selector(AppDelegate.showYouTube(_:))),
            .separator(),
            submenu("Audio Track", id: "audioTracks", delegate: d),
            submenu("Subtitle Track", id: "subTracks", delegate: d),
            submenu("Video Track", id: "videoTracks", delegate: d),
            submenu("Aspect Ratio", id: "aspects", delegate: d),
            submenu("Speed", id: "speeds", delegate: d),
            .separator(),
            i("Enter Fullscreen", #selector(AppDelegate.toggleFullscreen(_:))),
            i("Float on Top", #selector(AppDelegate.toggleFloatOnTop(_:))),
            i("Take Screenshot", #selector(AppDelegate.screenshot(_:))),
            .separator(),
            i("Playlist", #selector(AppDelegate.togglePlaylist(_:))),
            i("Audio & Video Effects", #selector(AppDelegate.showEffects(_:))),
            i("Media Information", #selector(AppDelegate.showMediaInfo(_:))),
        ]
        items.forEach { menu.addItem($0) }
        return menu
    }
}
