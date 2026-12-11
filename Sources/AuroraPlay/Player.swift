import AppKit
import CMPV
import Combine
import Foundation

struct MediaTrack: Identifiable, Hashable {
    let id: Int
    let type: String          // "video", "audio", "sub"
    let title: String?
    let lang: String?
    let codec: String?
    let selected: Bool
    let external: Bool

    var displayName: String {
        var parts: [String] = []
        if let t = title, !t.isEmpty { parts.append(t) }
        if let l = lang, !l.isEmpty { parts.append("[\(l)]") }
        if let c = codec, !c.isEmpty { parts.append("(\(c))") }
        if external { parts.append("external") }
        if parts.isEmpty { parts.append("Track \(id)") }
        return "\(id). " + parts.joined(separator: " ")
    }
}

struct PlaylistEntry: Identifiable, Hashable {
    let id: Int               // index in playlist
    let filename: String
    let title: String?
    let current: Bool

    var displayName: String {
        if let t = title, !t.isEmpty { return t }
        if filename.contains("://") { return filename }
        return (filename as NSString).lastPathComponent
    }
}

struct AudioDevice: Hashable {
    let name: String
    let description: String
}

/// Wraps a single libmpv instance and publishes its state for the UI.
final class Player: ObservableObject {
    static let shared = Player()

    // MARK: Published state
    @Published var paused = true
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var volume: Double = 100
    @Published var muted = false
    @Published var speed: Double = 1
    @Published var title = ""
    @Published var idle = true
    @Published var tracks: [MediaTrack] = []
    @Published var playlist: [PlaylistEntry] = []
    @Published var playlistPos = -1
    @Published var loopFile = false
    @Published var loopPlaylist = false
    @Published var abLoopA: Double?
    @Published var abLoopB: Double?
    @Published var subDelay: Double = 0
    @Published var audioDelay: Double = 0
    @Published var videoSize: CGSize = .zero
    @Published var lastError: String?

    // Audio effects
    static let eqBands: [Double] = [31.25, 62.5, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    @Published var eqEnabled = false { didSet { applyAudioFilters() } }
    @Published var eqGains: [Double] = Array(repeating: 0, count: 10) { didSet { applyAudioFilters() } }
    @Published var eqPreamp: Double = 0 { didSet { applyAudioFilters() } }
    @Published var normalizeVolume = false { didSet { applyAudioFilters() } }

    private(set) var mpv: OpaquePointer?
    let eventQueue = DispatchQueue(label: "aurora.mpv.events")

    var hasMedia: Bool { !idle }

    // MARK: Lifecycle

    private init() {
        // Player.shared can be created before the app delegate registers defaults.
        Preferences.registerDefaults()
        guard let handle = mpv_create() else {
            fatalError("Failed to create the playback engine")
        }
        mpv = handle

        setOption("vo", "libmpv")
        setOption("terminal", "no")
        setOption("msg-level", "all=warn")
        setOption("idle", "yes")
        setOption("keep-open", "yes")
        setOption("input-default-bindings", "no")
        setOption("input-vo-keyboard", "no")
        setOption("osc", "no")
        setOption("osd-level", "1")
        setOption("osd-font-size", "40")
        setOption("hwdec", Preferences.hardwareDecoding ? "auto-safe" : "no")
        setOption("volume-max", "200")
        setOption("audio-client-name", "Aurora Play")
        setOption("sub-auto", "fuzzy")
        setOption("audio-file-auto", "no")
        setOption("cache", "auto")
        setOption("demuxer-max-bytes", "150MiB")
        setOption("screenshot-format", "png")
        setOption("screenshot-directory", Preferences.screenshotFolder.path)
        setOption("screenshot-template", "Aurora-%F-%P")
        setOption("resume-playback", Preferences.resumePlayback ? "yes" : "no")
        setOption("watch-later-directory", Preferences.watchLaterFolder.path)
        if !Preferences.subtitleLanguages.isEmpty { setOption("slang", Preferences.subtitleLanguages) }
        if !Preferences.audioLanguages.isEmpty { setOption("alang", Preferences.audioLanguages) }

        // YouTube and other web video pages play through mpv's ytdl hook and yt-dlp
        // (bundled in release builds, otherwise Homebrew's).
        WebVideo.prepare()
        if let ytdl = WebVideo.ytDlpPath {
            setOption("script-opts", "ytdl_hook-ytdl_path=\(ytdl)")
        }
        setOption("ytdl-format", WebVideo.formatString(maxHeight: Preferences.youtubeMaxHeight))
        setOption("ytdl-raw-options", Player.ytdlRawOptions(browser: Preferences.youtubeCookiesBrowser))

        mpv_initialize(handle)

        observe("pause", MPV_FORMAT_FLAG)
        observe("time-pos", MPV_FORMAT_DOUBLE)
        observe("duration", MPV_FORMAT_DOUBLE)
        observe("volume", MPV_FORMAT_DOUBLE)
        observe("mute", MPV_FORMAT_FLAG)
        observe("speed", MPV_FORMAT_DOUBLE)
        observe("media-title", MPV_FORMAT_STRING)
        observe("idle-active", MPV_FORMAT_FLAG)
        observe("track-list", MPV_FORMAT_NONE)
        observe("playlist", MPV_FORMAT_NONE)
        observe("playlist-pos", MPV_FORMAT_INT64)
        observe("loop-file", MPV_FORMAT_STRING)
        observe("loop-playlist", MPV_FORMAT_STRING)
        observe("ab-loop-a", MPV_FORMAT_STRING)
        observe("ab-loop-b", MPV_FORMAT_STRING)
        observe("sub-delay", MPV_FORMAT_DOUBLE)
        observe("audio-delay", MPV_FORMAT_DOUBLE)
        observe("dwidth", MPV_FORMAT_INT64)
        observe("dheight", MPV_FORMAT_INT64)

        mpv_set_wakeup_callback(handle, { ctx in
            guard let ctx else { return }
            let player = Unmanaged<Player>.fromOpaque(ctx).takeUnretainedValue()
            player.eventQueue.async { player.drainEvents() }
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    func shutdown() {
        guard let handle = mpv else { return }
        if hasMedia && Preferences.resumePlayback {
            command(["write-watch-later-config"])
        }
        mpv = nil
        mpv_set_wakeup_callback(handle, nil, nil)
        mpv_terminate_destroy(handle)
    }

    // MARK: Low level helpers

    private func setOption(_ name: String, _ value: String) {
        guard let mpv else { return }
        mpv_set_option_string(mpv, name, value)
    }

    private func observe(_ name: String, _ format: mpv_format) {
        guard let mpv else { return }
        mpv_observe_property(mpv, 0, name, format)
    }

    @discardableResult
    func command(_ args: [String]) -> Int32 {
        guard let mpv else { return -1 }
        var cargs: [UnsafePointer<CChar>?] = args.map { UnsafePointer(strdup($0)) }
        cargs.append(nil)
        defer {
            for ptr in cargs where ptr != nil {
                free(UnsafeMutablePointer(mutating: ptr))
            }
        }
        return mpv_command(mpv, &cargs)
    }

    func setString(_ name: String, _ value: String) {
        guard let mpv else { return }
        mpv_set_property_string(mpv, name, value)
    }

    func setDouble(_ name: String, _ value: Double) {
        guard let mpv else { return }
        var v = value
        mpv_set_property(mpv, name, MPV_FORMAT_DOUBLE, &v)
    }

    func setFlag(_ name: String, _ value: Bool) {
        guard let mpv else { return }
        var v: Int32 = value ? 1 : 0
        mpv_set_property(mpv, name, MPV_FORMAT_FLAG, &v)
    }

    func getString(_ name: String) -> String? {
        guard let mpv, let cstr = mpv_get_property_string(mpv, name) else { return nil }
        defer { mpv_free(cstr) }
        return String(cString: cstr)
    }

    func getInt(_ name: String) -> Int? {
        guard let mpv else { return nil }
        var v: Int64 = 0
        return mpv_get_property(mpv, name, MPV_FORMAT_INT64, &v) >= 0 ? Int(v) : nil
    }

    func getDouble(_ name: String) -> Double? {
        guard let mpv else { return nil }
        var v: Double = 0
        return mpv_get_property(mpv, name, MPV_FORMAT_DOUBLE, &v) >= 0 ? v : nil
    }

    func getFlag(_ name: String) -> Bool? {
        guard let mpv else { return nil }
        var v: Int32 = 0
        return mpv_get_property(mpv, name, MPV_FORMAT_FLAG, &v) >= 0 ? v != 0 : nil
    }

    // MARK: Events

    private func drainEvents() {
        while let handle = mpv {
            guard let evPtr = mpv_wait_event(handle, 0) else { break }
            let ev = evPtr.pointee
            if ev.event_id == MPV_EVENT_NONE { break }

            switch ev.event_id {
            case MPV_EVENT_PROPERTY_CHANGE:
                guard let data = ev.data else { break }
                handleProperty(data.load(as: mpv_event_property.self))
            case MPV_EVENT_FILE_LOADED:
                DispatchQueue.main.async { self.lastError = nil; self.refreshTracks() }
            case MPV_EVENT_END_FILE:
                guard let data = ev.data else { break }
                let end = data.load(as: mpv_event_end_file.self)
                if end.reason == MPV_END_FILE_REASON_ERROR {
                    let message = String(cString: mpv_error_string(end.error))
                    DispatchQueue.main.async { self.lastError = "Could not play this media: \(message)" }
                }
            case MPV_EVENT_SHUTDOWN:
                return
            default:
                break
            }
        }
    }

    private func handleProperty(_ prop: mpv_event_property) {
        let name = String(cString: prop.name)
        var doubleValue: Double?
        var flagValue: Bool?
        var intValue: Int?
        var stringValue: String?

        if let data = prop.data {
            switch prop.format {
            case MPV_FORMAT_DOUBLE: doubleValue = data.load(as: Double.self)
            case MPV_FORMAT_FLAG: flagValue = data.load(as: Int32.self) != 0
            case MPV_FORMAT_INT64: intValue = Int(data.load(as: Int64.self))
            case MPV_FORMAT_STRING:
                if let cstr = data.load(as: UnsafePointer<CChar>?.self) {
                    stringValue = String(cString: cstr)
                }
            default: break
            }
        }

        DispatchQueue.main.async {
            switch name {
            case "pause": self.paused = flagValue ?? true
            case "time-pos": self.position = doubleValue ?? 0
            case "duration": self.duration = doubleValue ?? 0
            case "volume": self.volume = doubleValue ?? 100
            case "mute": self.muted = flagValue ?? false
            case "speed": self.speed = doubleValue ?? 1
            case "media-title": self.title = stringValue ?? ""
            case "idle-active":
                self.idle = flagValue ?? true
                if self.idle { self.videoSize = .zero; self.position = 0; self.duration = 0 }
            case "track-list": self.refreshTracks()
            case "playlist": self.refreshPlaylist()
            case "playlist-pos":
                self.playlistPos = intValue ?? -1
                self.refreshPlaylist()
            case "loop-file": self.loopFile = (stringValue ?? "no") != "no"
            case "loop-playlist": self.loopPlaylist = (stringValue ?? "no") != "no"
            case "ab-loop-a": self.abLoopA = Double(stringValue ?? "no")
            case "ab-loop-b": self.abLoopB = Double(stringValue ?? "no")
            case "sub-delay": self.subDelay = doubleValue ?? 0
            case "audio-delay": self.audioDelay = doubleValue ?? 0
            case "dwidth", "dheight":
                let w = self.getInt("dwidth") ?? 0
                let h = self.getInt("dheight") ?? 0
                let size = CGSize(width: w, height: h)
                if size != self.videoSize { self.videoSize = size }
            default: break
            }
        }
    }

    func refreshTracks() {
        let count = getInt("track-list/count") ?? 0
        var list: [MediaTrack] = []
        for i in 0..<count {
            let p = "track-list/\(i)/"
            guard let id = getInt(p + "id"), let type = getString(p + "type") else { continue }
            list.append(MediaTrack(
                id: id, type: type,
                title: getString(p + "title"),
                lang: getString(p + "lang"),
                codec: getString(p + "codec"),
                selected: getFlag(p + "selected") ?? false,
                external: getFlag(p + "external") ?? false))
        }
        tracks = list
    }

    func refreshPlaylist() {
        let count = getInt("playlist/count") ?? 0
        let current = getInt("playlist-pos") ?? -1
        var list: [PlaylistEntry] = []
        for i in 0..<count {
            let p = "playlist/\(i)/"
            list.append(PlaylistEntry(
                id: i,
                filename: getString(p + "filename") ?? "",
                title: getString(p + "title"),
                current: i == current))
        }
        playlist = list
    }

    func tracks(of type: String) -> [MediaTrack] { tracks.filter { $0.type == type } }

    // MARK: Opening media

    static let subtitleExtensions: Set<String> = ["srt", "ass", "ssa", "vtt", "sub", "idx", "sup", "smi", "sami", "lrc", "ttml", "dfxp"]

    func open(_ urls: [URL], append: Bool = false) {
        let (subs, media) = urls.reduce(into: ([URL](), [URL]())) { acc, url in
            if Player.subtitleExtensions.contains(url.pathExtension.lowercased()) { acc.0.append(url) } else { acc.1.append(url) }
        }
        if !media.isEmpty {
            if !append && hasMedia && Preferences.resumePlayback {
                command(["write-watch-later-config"])
            }
            for (i, url) in media.enumerated() {
                let target = url.isFileURL ? url.path : url.absoluteString
                command(["loadfile", target, (i == 0 && !append) ? "replace" : "append-play"])
                if url.isFileURL {
                    MainActor.assumeIsolated { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
                }
            }
            if !append { setFlag("pause", false) }
        }
        for sub in subs { addSubtitle(sub) }
    }

    func addSubtitle(_ url: URL) {
        command(["sub-add", url.isFileURL ? url.path : url.absoluteString, "select"])
        showText("Subtitle added: \(url.lastPathComponent)")
    }

    func addAudioTrack(_ url: URL) {
        command(["audio-add", url.isFileURL ? url.path : url.absoluteString, "select"])
    }

    // MARK: Transport

    func togglePause() {
        if idle {
            if !playlist.isEmpty { command(["playlist-play-index", "0"]) }
            return
        }
        command(["cycle", "pause"])
    }

    func play() { setFlag("pause", false) }
    func pause() { setFlag("pause", true) }
    func stop() { command(["stop"]) }
    func next() { command(["playlist-next"]) }
    func previous() { command(["playlist-prev"]) }

    func seek(to seconds: Double, exact: Bool = true) {
        guard hasMedia else { return }
        command(["seek", String(seconds), exact ? "absolute+exact" : "absolute+keyframes"])
    }

    func seek(by seconds: Double) {
        guard hasMedia else { return }
        command(["seek", String(seconds), "relative"])
    }

    func frameStep(forward: Bool) {
        command([forward ? "frame-step" : "frame-back-step"])
    }

    func setVolume(_ value: Double) { setDouble("volume", max(0, min(200, value))) }
    func changeVolume(by delta: Double) {
        setVolume(volume + delta)
        showText("Volume: \(Int(max(0, min(200, volume + delta))))%")
    }
    func toggleMute() { command(["cycle", "mute"]) }

    func setSpeed(_ value: Double) {
        setDouble("speed", max(0.01, min(100, value)))
        showText(String(format: "Speed: %.2fx", value))
    }

    static let speedSteps: [Double] = [0.25, 0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 4.0]

    func faster() { setSpeed(Player.speedSteps.first { $0 > speed + 0.001 } ?? speed) }
    func slower() { setSpeed(Player.speedSteps.last { $0 < speed - 0.001 } ?? speed) }

    func toggleLoopFile() { setString("loop-file", loopFile ? "no" : "inf") }
    func toggleLoopPlaylist() { setString("loop-playlist", loopPlaylist ? "no" : "inf") }
    func abLoop() {
        command(["ab-loop"])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            if self.abLoopA != nil && self.abLoopB != nil { self.showText("A-B loop on") }
            else if self.abLoopA != nil { self.showText("Loop point A set") }
            else { self.showText("A-B loop off") }
        }
    }

    // MARK: Playlist

    func playIndex(_ index: Int) { command(["playlist-play-index", String(index)]) }
    func removeFromPlaylist(_ index: Int) { command(["playlist-remove", String(index)]) }
    func movePlaylistItem(from: Int, to: Int) { command(["playlist-move", String(from), String(to)]) }
    func clearPlaylist() { command(["stop"]) }
    func shufflePlaylist() { command(["playlist-shuffle"]); showText("Playlist shuffled") }

    // MARK: Tracks

    func selectTrack(type: String, id: Int?) {
        let prop: String
        switch type {
        case "video": prop = "vid"
        case "audio": prop = "aid"
        default: prop = "sid"
        }
        setString(prop, id.map(String.init) ?? "no")
    }

    func selectSecondarySubtitle(id: Int?) {
        setString("secondary-sid", id.map(String.init) ?? "no")
    }

    func cycleSubtitles() { command(["cycle", "sub"]) ; showTrackOSD("sub") }
    func cycleAudio() { command(["cycle", "audio"]) ; showTrackOSD("audio") }

    private func showTrackOSD(_ type: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            self.refreshTracks()
            let label = type == "sub" ? "Subtitles" : "Audio"
            let selected = self.tracks(of: type).first { $0.selected }
            self.showText("\(label): \(selected?.displayName ?? "Off")")
        }
    }

    func adjustSubDelay(_ delta: Double) {
        command(["add", "sub-delay", String(delta)])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.showText(String(format: "Subtitle delay: %.0f ms", (self.getDouble("sub-delay") ?? 0) * 1000))
        }
    }

    func adjustAudioDelay(_ delta: Double) {
        command(["add", "audio-delay", String(delta)])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.showText(String(format: "Audio delay: %.0f ms", (self.getDouble("audio-delay") ?? 0) * 1000))
        }
    }

    func adjustSubScale(_ delta: Double) { command(["add", "sub-scale", String(delta)]) }

    // MARK: Video

    func screenshot(includeSubtitles: Bool = true) {
        guard hasMedia else { return }
        command(["screenshot", includeSubtitles ? "subtitles" : "video"])
        showText("Screenshot saved to \(Preferences.screenshotFolder.lastPathComponent)")
    }

    func setAspect(_ value: String) { setString("video-aspect-override", value) }
    func rotate() { command(["cycle-values", "video-rotate", "90", "180", "270", "0"]) }
    func zoom(by delta: Double) { command(["add", "video-zoom", String(delta)]) }
    func resetZoom() { setDouble("video-zoom", 0); setDouble("video-pan-x", 0); setDouble("video-pan-y", 0) }
    func toggleDeinterlace() { command(["cycle", "deinterlace"]) }

    func setHardwareDecoding(_ enabled: Bool) { setString("hwdec", enabled ? "auto-safe" : "no") }

    // MARK: Web video

    static func ytdlRawOptions(browser: String) -> String {
        browser.isEmpty ? "" : "cookies-from-browser=\(browser)"
    }

    /// Applies to the next video that is opened.
    func setYouTubeQuality(maxHeight: Int) { setString("ytdl-format", WebVideo.formatString(maxHeight: maxHeight)) }
    func setYouTubeSignIn(browser: String) { setString("ytdl-raw-options", Player.ytdlRawOptions(browser: browser)) }

    // MARK: Audio filters

    static let eqPresets: [(String, [Double])] = [
        ("Flat", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("Rock", [5, 4, 3, 1, -1, -1, 1, 3, 4, 5]),
        ("Pop", [-1, 1, 3, 4, 4, 2, 0, -1, -1, -1]),
        ("Jazz", [4, 3, 1, 2, -2, -2, 0, 1, 3, 4]),
        ("Classical", [5, 4, 3, 2, -1, -1, 0, 2, 3, 4]),
        ("Dance", [6, 5, 2, 0, 0, -2, -3, -3, 0, 0]),
        ("Electronic", [5, 4, 1, 0, -2, 2, 1, 1, 4, 5]),
        ("Bass Boost", [7, 6, 5, 3, 1, 0, 0, 0, 0, 0]),
        ("Treble Boost", [0, 0, 0, 0, 0, 1, 3, 5, 6, 7]),
        ("Vocal", [-2, -3, -3, 1, 4, 4, 3, 1, 0, -2]),
        ("Headphones", [3, 6, 3, -2, -1, 1, 3, 6, 8, 9]),
        ("Large Hall", [7, 7, 4, 4, 0, -3, -3, -3, 0, 0]),
        ("Live", [-3, 0, 2, 3, 3, 3, 2, 1, 1, 1]),
        ("Soft", [3, 1, 0, -1, 0, 2, 5, 6, 7, 8]),
    ]

    private func applyAudioFilters() {
        var filters: [String] = []
        if eqEnabled {
            var parts: [String] = []
            if eqPreamp != 0 { parts.append(String(format: "volume=%.1fdB", eqPreamp)) }
            for (freq, gain) in zip(Player.eqBands, eqGains) where gain != 0 {
                parts.append(String(format: "equalizer=f=%.2f:t=o:w=1:g=%.1f", freq, gain))
            }
            if !parts.isEmpty { filters.append("lavfi=[\(parts.joined(separator: ","))]") }
        }
        if normalizeVolume { filters.append("lavfi=[dynaudnorm=f=250:g=15]") }
        setString("af", filters.joined(separator: ","))
    }

    func audioDevices() -> [AudioDevice] {
        let count = getInt("audio-device-list/count") ?? 0
        return (0..<count).compactMap { i in
            guard let name = getString("audio-device-list/\(i)/name") else { return nil }
            return AudioDevice(name: name, description: getString("audio-device-list/\(i)/description") ?? name)
        }
    }

    // MARK: OSD

    func showText(_ text: String, duration ms: Int = 1500) {
        command(["show-text", text, String(ms)])
    }

    func showProgress() { command(["show-progress"]) }

    func mediaInfo() -> [(String, String)] {
        var rows: [(String, String)] = []
        func add(_ label: String, _ prop: String, transform: ((String) -> String)? = nil) {
            if let v = getString(prop), !v.isEmpty { rows.append((label, transform?(v) ?? v)) }
        }
        add("Title", "media-title")
        add("File", "path")
        add("Format", "file-format")
        add("Size", "file-size") { v in
            ByteCountFormatter.string(fromByteCount: Int64(v) ?? 0, countStyle: .file)
        }
        add("Duration", "duration") { v in formatTime(Double(v) ?? 0) }
        add("Video codec", "video-codec")
        if let w = getInt("width"), let h = getInt("height") { rows.append(("Resolution", "\(w) × \(h)")) }
        add("Frame rate", "container-fps") { v in String(format: "%.3f fps", Double(v) ?? 0) }
        add("Pixel format", "video-params/pixelformat")
        add("Color space", "video-params/colormatrix")
        add("HDR / transfer", "video-params/gamma")
        add("Hardware decoding", "hwdec-current")
        add("Video bitrate", "video-bitrate") { v in "\((Int(Double(v) ?? 0)) / 1000) kbps" }
        add("Audio codec", "audio-codec")
        add("Sample rate", "audio-params/samplerate") { v in "\(v) Hz" }
        add("Channels", "audio-params/channel-count")
        add("Audio bitrate", "audio-bitrate") { v in "\((Int(Double(v) ?? 0)) / 1000) kbps" }
        add("Artist", "metadata/by-key/artist")
        add("Album", "metadata/by-key/album")
        add("Date", "metadata/by-key/date")
        return rows
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "--:--" }
    let s = Int(seconds)
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
}
