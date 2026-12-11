import AppKit
import Combine
import SwiftUI

/// NSHostingView that never takes mouse events, so clicks reach the video underneath.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class PlayerWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        if !KeyboardShortcuts.handle(event, window: self) {
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if styleMask.contains(.fullScreen) { toggleFullScreen(nil) }
    }
}

/// Root content view: video, idle placeholder and the auto-hiding control bar.
final class PlayerContentView: NSView {
    let videoView = VideoView()
    private let idleView = PassthroughHostingView(rootView: IdleView())
    private let controlBar = NSHostingView(rootView: ControlBarView())
    private var hideTimer: Timer?
    private var trackingArea: NSTrackingArea?
    private(set) var controlsVisible = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        for v in [videoView, idleView, controlBar] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            videoView.leadingAnchor.constraint(equalTo: leadingAnchor),
            videoView.trailingAnchor.constraint(equalTo: trailingAnchor),
            videoView.topAnchor.constraint(equalTo: topAnchor),
            videoView.bottomAnchor.constraint(equalTo: bottomAnchor),

            idleView.centerXAnchor.constraint(equalTo: centerXAnchor),
            idleView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -30),

            controlBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            controlBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            controlBar.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        registerForDraggedTypes([.fileURL, .URL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    // MARK: Controls auto-hide

    func showControls() {
        hideTimer?.invalidate()
        if !controlsVisible {
            controlsVisible = true
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                controlBar.animator().alphaValue = 1
                setTitlebarAlpha(1)
            }
            NSCursor.setHiddenUntilMouseMoves(false)
        }
        hideTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideControlsIfPlaying() }
        }
    }

    func hideControlsIfPlaying() {
        let player = Player.shared
        guard player.hasMedia, !player.paused else { return }
        let mouse = convert(window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
        if controlBar.frame.contains(mouse) {
            showControls()
            return
        }
        controlsVisible = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            controlBar.animator().alphaValue = 0
            setTitlebarAlpha(0)
        }
        if window?.styleMask.contains(.fullScreen) == true {
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    private func setTitlebarAlpha(_ alpha: CGFloat) {
        guard let window, !window.styleMask.contains(.fullScreen) else { return }
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(type)?.superview?.animator().alphaValue = alpha
        }
    }

    override func mouseMoved(with event: NSEvent) { showControls() }
    override func mouseEntered(with event: NSEvent) { showControls() }
    override func mouseExited(with event: NSEvent) {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideControlsIfPlaying() }
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            window?.toggleFullScreen(nil)
        } else {
            super.mouseDown(with: event)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = AppDelegate.shared?.contextMenu() {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        let player = Player.shared
        guard player.hasMedia else { return }
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let scale: Double = event.hasPreciseScrollingDeltas ? 0.25 : 2
        if abs(dx) > abs(dy) {
            player.seek(by: Double(-dx) * scale)
        } else if dy != 0 {
            player.setVolume(player.volume + Double(dy) * scale)
            player.showText("Volume: \(Int(player.volume))%", duration: 800)
        }
        showControls()
    }

    // MARK: Drag and drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        guard let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL], !urls.isEmpty else {
            return false
        }
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let append = NSEvent.modifierFlags.contains(.option)
        Player.shared.open(sorted, append: append)
        window?.makeKeyAndOrderFront(nil)
        return true
    }
}

final class PlayerWindowController: NSWindowController, NSWindowDelegate {
    let contentViewRef = PlayerContentView()
    private var cancellables = Set<AnyCancellable>()
    private var lastVideoSize: CGSize = .zero

    init() {
        let window = PlayerWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .visible
        window.backgroundColor = .black
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.fullScreenPrimary, .managed]
        window.minSize = NSSize(width: 480, height: 270)
        window.contentView = contentViewRef
        window.title = "Aurora Play"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.setFrameAutosaveName("AuroraPlayMainWindow")
        if !window.setFrameUsingName("AuroraPlayMainWindow") { window.center() }
        super.init(window: window)
        window.delegate = self
        window.makeFirstResponder(contentViewRef)

        let player = Player.shared
        player.$title
            .receive(on: RunLoop.main)
            .sink { [weak self] title in
                guard let window = self?.window else { return }
                window.title = title.isEmpty ? "Aurora Play" : title
                if let path = player.getString("path"), !path.contains("://") {
                    window.representedURL = URL(fileURLWithPath: path)
                } else {
                    window.representedURL = nil
                }
            }
            .store(in: &cancellables)

        player.$videoSize
            .receive(on: RunLoop.main)
            .sink { [weak self] size in self?.videoSizeChanged(size) }
            .store(in: &cancellables)

        player.$paused
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.contentViewRef.showControls() }
            .store(in: &cancellables)

        player.$lastError
            .receive(on: RunLoop.main)
            .compactMap { $0 }
            .sink { [weak self] message in self?.showError(message) }
            .store(in: &cancellables)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func showError(_ message: String) {
        guard let window, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "Playback error"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.beginSheetModal(for: window)
    }

    private func videoSizeChanged(_ size: CGSize) {
        guard let window else { return }
        guard size.width > 0, size.height > 0 else {
            window.contentAspectRatio = .zero
            window.resizeIncrements = NSSize(width: 1, height: 1)
            lastVideoSize = .zero
            return
        }
        window.contentAspectRatio = size
        guard size != lastVideoSize else { return }
        lastVideoSize = size
        guard Preferences.resizeWindowToVideo, !window.styleMask.contains(.fullScreen) else { return }
        resize(toVideoScale: 1)
    }

    /// Resize the window to a multiple of the video size, fitted to the screen.
    func resize(toVideoScale scale: CGFloat) {
        guard let window, let screen = window.screen ?? NSScreen.main else { return }
        let video = Player.shared.videoSize
        guard video.width > 0, video.height > 0, !window.styleMask.contains(.fullScreen) else { return }
        // Video pixels are treated as points so 1080p isn't tiny on Retina screens.
        var target = NSSize(width: video.width * scale, height: video.height * scale)
        let visible = screen.visibleFrame
        let maxW = visible.width * 0.9, maxH = visible.height * 0.9
        let fit = min(1, maxW / target.width, maxH / target.height)
        target = NSSize(width: max(480, (target.width * fit).rounded()), height: max(270, (target.height * fit).rounded()))
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: target))
        let oldFrame = window.frame
        frame.origin = NSPoint(x: oldFrame.midX - frame.width / 2, y: oldFrame.midY - frame.height / 2)
        frame.origin.x = min(max(frame.origin.x, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.origin.y, visible.minY), visible.maxY - frame.height)
        window.setFrame(frame, display: true, animate: true)
    }

    func fitToScreen() {
        guard let window, let screen = window.screen ?? NSScreen.main, !window.styleMask.contains(.fullScreen) else { return }
        let video = Player.shared.videoSize
        let visible = screen.visibleFrame
        guard video.width > 0 else { window.setFrame(visible, display: true, animate: true); return }
        let fit = min(visible.width / video.width, visible.height / video.height)
        let size = NSSize(width: video.width * fit, height: video.height * fit)
        let frame = NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2, width: size.width, height: size.height)
        window.setFrame(frame, display: true, animate: true)
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        Player.shared.stop()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        if Preferences.pauseOnMinimize { Player.shared.pause() }
    }

    func windowDidEnterFullScreen(_ notification: Notification) { contentViewRef.showControls() }
    func windowDidExitFullScreen(_ notification: Notification) {
        if Player.shared.videoSize.width > 0 { window?.contentAspectRatio = Player.shared.videoSize }
        contentViewRef.showControls()
    }
}
