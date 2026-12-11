import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Playlist

struct PlaylistView: View {
    @ObservedObject var player = Player.shared
    @State private var selection = Set<Int>()

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(player.playlist) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: entry.current ? "speaker.wave.2.fill" : "music.note")
                            .foregroundStyle(entry.current ? Color.accentColor : .secondary)
                            .frame(width: 18)
                        Text(entry.displayName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .fontWeight(entry.current ? .semibold : .regular)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { player.playIndex(entry.id) }
                    .contextMenu {
                        Button("Play") { player.playIndex(entry.id) }
                        Button("Remove") { player.removeFromPlaylist(entry.id) }
                        if !entry.filename.contains("://") {
                            Button("Show in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.filename)])
                            }
                        }
                    }
                    .tag(entry.id)
                }
                .onMove { source, destination in
                    guard let from = source.first else { return }
                    player.movePlaylistItem(from: from, to: destination)
                }
            }
            .onDeleteCommand { removeSelected() }
            .overlay {
                if player.playlist.isEmpty {
                    Text("Playlist is empty.\nDrop files on the player or click +.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()
            HStack(spacing: 12) {
                Button { AppDelegate.shared?.openFiles(append: true) } label: { Image(systemName: "plus") }
                    .help("Add files to playlist")
                Button { removeSelected() } label: { Image(systemName: "minus") }
                    .help("Remove selected")
                    .disabled(selection.isEmpty)
                Button { player.shufflePlaylist() } label: { Image(systemName: "shuffle") }
                    .help("Shuffle")
                Button { player.toggleLoopPlaylist() } label: {
                    Image(systemName: "repeat").foregroundStyle(player.loopPlaylist ? Color.accentColor : .primary)
                }
                .help("Loop playlist")
                Button { player.toggleLoopFile() } label: {
                    Image(systemName: "repeat.1").foregroundStyle(player.loopFile ? Color.accentColor : .primary)
                }
                .help("Loop current item")
                Spacer()
                Text("\(player.playlist.count) items").font(.caption).foregroundStyle(.secondary)
                Button("Clear") { player.clearPlaylist() }
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
        .frame(minWidth: 300, minHeight: 300)
    }

    private func removeSelected() {
        for index in selection.sorted(by: >) { player.removeFromPlaylist(index) }
        selection.removeAll()
    }
}

// MARK: - Effects

struct EffectsView: View {
    var body: some View {
        TabView {
            EqualizerTab().tabItem { Text("Equalizer") }
            VideoTab().tabItem { Text("Video") }
            SyncTab().tabItem { Text("Sync & Subtitles") }
        }
        .padding()
        .frame(width: 520, height: 520)
    }
}

struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var format: String = "%.0f"
    var resetValue: Double = 0

    var body: some View {
        HStack {
            Text(label).frame(width: 110, alignment: .leading)
            Slider(value: $value, in: range, step: step)
            Text(String(format: format, value))
                .monospacedDigit()
                .frame(width: 64, alignment: .trailing)
            Button {
                value = resetValue
            } label: { Image(systemName: "arrow.counterclockwise") }
                .buttonStyle(.borderless)
                .help("Reset")
        }
    }
}

struct EqualizerTab: View {
    @ObservedObject var player = Player.shared
    @State private var preset = "Flat"

    private func bandLabel(_ f: Double) -> String {
        f >= 1000 ? "\(Int(f / 1000)) kHz" : "\(Int(f.rounded())) Hz"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle("Enable equalizer", isOn: $player.eqEnabled)
                Spacer()
                Picker("Preset", selection: $preset) {
                    ForEach(Player.eqPresets.map { $0.0 }, id: \.self) { Text($0).tag($0) }
                }
                .frame(width: 200)
                .onChange(of: preset) { _, name in
                    if let values = Player.eqPresets.first(where: { $0.0 == name })?.1 {
                        player.eqGains = values
                        player.eqEnabled = true
                    }
                }
            }
            LabeledSlider(label: "Preamp", value: $player.eqPreamp, range: -20...20, step: 0.5, format: "%+.1f dB")
            Divider()
            ForEach(0..<Player.eqBands.count, id: \.self) { i in
                LabeledSlider(label: bandLabel(Player.eqBands[i]),
                              value: Binding(get: { player.eqGains[i] }, set: { player.eqGains[i] = $0 }),
                              range: -20...20, step: 0.5, format: "%+.1f dB")
            }
            .disabled(!player.eqEnabled)
            Divider()
            Toggle("Normalize volume (dynamic range compression)", isOn: $player.normalizeVolume)
        }
    }
}

final class VideoAdjustments: ObservableObject {
    static let shared = VideoAdjustments()
    private let player = Player.shared
    @Published var brightness: Double = 0 { didSet { player.setDouble("brightness", brightness) } }
    @Published var contrast: Double = 0 { didSet { player.setDouble("contrast", contrast) } }
    @Published var saturation: Double = 0 { didSet { player.setDouble("saturation", saturation) } }
    @Published var gamma: Double = 0 { didSet { player.setDouble("gamma", gamma) } }
    @Published var hue: Double = 0 { didSet { player.setDouble("hue", hue) } }
    @Published var zoom: Double = 0 { didSet { player.setDouble("video-zoom", zoom) } }
    @Published var aspect = "no" { didSet { player.setAspect(aspect) } }
    @Published var rotation = 0 { didSet { player.setString("video-rotate", String(rotation)) } }
    @Published var deinterlace = false { didSet { player.setFlag("deinterlace", deinterlace) } }
    @Published var flipH = false { didSet { applyFlip() } }
    @Published var flipV = false { didSet { applyFlip() } }

    private func applyFlip() {
        var filters: [String] = []
        if flipH { filters.append("lavfi=[hflip]") }
        if flipV { filters.append("lavfi=[vflip]") }
        player.setString("vf", filters.joined(separator: ","))
    }

    func reset() {
        brightness = 0; contrast = 0; saturation = 0; gamma = 0; hue = 0
        zoom = 0; aspect = "no"; rotation = 0; deinterlace = false; flipH = false; flipV = false
    }
}

struct VideoTab: View {
    @ObservedObject var adj = VideoAdjustments.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledSlider(label: "Brightness", value: $adj.brightness, range: -100...100)
            LabeledSlider(label: "Contrast", value: $adj.contrast, range: -100...100)
            LabeledSlider(label: "Saturation", value: $adj.saturation, range: -100...100)
            LabeledSlider(label: "Gamma", value: $adj.gamma, range: -100...100)
            LabeledSlider(label: "Hue", value: $adj.hue, range: -100...100)
            Divider()
            LabeledSlider(label: "Zoom", value: $adj.zoom, range: -2...2, step: 0.05, format: "%+.2f")
            Picker("Aspect ratio", selection: $adj.aspect) {
                Text("Default").tag("no")
                ForEach(["16:9", "4:3", "21:9", "2.35:1", "2.39:1", "1.85:1", "16:10", "5:4", "1:1"], id: \.self) { Text($0).tag($0) }
            }
            Picker("Rotation", selection: $adj.rotation) {
                ForEach([0, 90, 180, 270], id: \.self) { Text("\($0)°").tag($0) }
            }
            .pickerStyle(.segmented)
            HStack {
                Toggle("Deinterlace", isOn: $adj.deinterlace)
                Toggle("Flip horizontally", isOn: $adj.flipH)
                Toggle("Flip vertically", isOn: $adj.flipV)
            }
            Spacer()
            HStack { Spacer(); Button("Reset All") { adj.reset() } }
        }
    }
}

struct SyncTab: View {
    @ObservedObject var player = Player.shared
    @State private var subScale: Double = 1
    @State private var subPos: Double = 100
    @State private var secondarySub: Int = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Synchronization").font(.headline)
            LabeledSlider(label: "Audio delay",
                          value: Binding(get: { player.audioDelay }, set: { player.setDouble("audio-delay", $0) }),
                          range: -5...5, step: 0.05, format: "%+.2f s")
            LabeledSlider(label: "Subtitle delay",
                          value: Binding(get: { player.subDelay }, set: { player.setDouble("sub-delay", $0) }),
                          range: -10...10, step: 0.05, format: "%+.2f s")
            Divider()
            Text("Subtitles").font(.headline)
            LabeledSlider(label: "Text size", value: $subScale, range: 0.3...3, step: 0.05, format: "%.2fx", resetValue: 1)
                .onChange(of: subScale) { _, v in player.setDouble("sub-scale", v) }
            LabeledSlider(label: "Position", value: $subPos, range: 0...150, step: 1, format: "%.0f", resetValue: 100)
                .onChange(of: subPos) { _, v in player.setDouble("sub-pos", v) }
            Picker("Secondary subtitle", selection: $secondarySub) {
                Text("Off").tag(-1)
                ForEach(player.tracks(of: "sub")) { Text($0.displayName).tag($0.id) }
            }
            .onChange(of: secondarySub) { _, id in player.selectSecondarySubtitle(id: id < 0 ? nil : id) }
            HStack {
                Button("Add Subtitle File…") { AppDelegate.shared?.addSubtitleFile(nil) }
                Button("Add Audio Track File…") { AppDelegate.shared?.addAudioFile(nil) }
            }
            Spacer()
        }
    }
}

// MARK: - Media information

struct MediaInfoView: View {
    @ObservedObject var player = Player.shared
    @State private var rows: [(String, String)] = []
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            if rows.isEmpty {
                Text("Nothing is playing.").foregroundStyle(.secondary).padding()
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        Text(row.0).foregroundStyle(.secondary)
                        Text(row.1).textSelection(.enabled)
                    }
                }
            }
            .padding()
        }
        .frame(minWidth: 460, minHeight: 360)
        .onAppear { rows = player.mediaInfo() }
        .onReceive(timer) { _ in rows = player.mediaInfo() }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @AppStorage(Preferences.Key.hardwareDecoding) private var hwdec = true
    @AppStorage(Preferences.Key.resumePlayback) private var resume = true
    @AppStorage(Preferences.Key.subtitleLanguages) private var slang = "eng,en"
    @AppStorage(Preferences.Key.audioLanguages) private var alang = ""
    @AppStorage(Preferences.Key.seekStep) private var seekStep = 5.0
    @AppStorage(Preferences.Key.pauseOnMinimize) private var pauseOnMinimize = false
    @AppStorage(Preferences.Key.resizeWindowToVideo) private var resizeWindow = true
    @AppStorage(Preferences.Key.screenshotFolder) private var screenshotFolder = ""
    @AppStorage(Preferences.Key.youtubeMaxHeight) private var youtubeMaxHeight = 1080
    @AppStorage(Preferences.Key.youtubeCookiesBrowser) private var youtubeBrowser = ""
    @State private var updatingYouTube = false
    @State private var youtubeStatus: String?

    var body: some View {
        Form {
            Section("Playback") {
                Toggle("Use hardware decoding (VideoToolbox)", isOn: $hwdec)
                    .onChange(of: hwdec) { _, v in Player.shared.setHardwareDecoding(v) }
                Toggle("Resume where I left off", isOn: $resume)
                    .onChange(of: resume) { _, v in Player.shared.setString("resume-playback", v ? "yes" : "no") }
                Stepper("Arrow key seek: \(Int(seekStep)) s", value: $seekStep, in: 1...60, step: 1)
                Toggle("Pause when minimized", isOn: $pauseOnMinimize)
                Toggle("Resize window to fit video", isOn: $resizeWindow)
            }
            Section("Languages") {
                TextField("Preferred subtitle languages", text: $slang, prompt: Text("e.g. eng,en,spa"))
                    .onSubmit { Player.shared.setString("slang", slang) }
                TextField("Preferred audio languages", text: $alang, prompt: Text("e.g. jpn,eng"))
                    .onSubmit { Player.shared.setString("alang", alang) }
                Text("Comma separated language codes, in order of preference.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("YouTube & Web Video") {
                Picker("Maximum quality", selection: $youtubeMaxHeight) {
                    Text("Best available").tag(0)
                    Text("2160p (4K)").tag(2160)
                    Text("1440p").tag(1440)
                    Text("1080p").tag(1080)
                    Text("720p").tag(720)
                    Text("480p").tag(480)
                    Text("Audio only").tag(-1)
                }
                .onChange(of: youtubeMaxHeight) { _, v in Player.shared.setYouTubeQuality(maxHeight: v) }
                Picker("Sign in with browser", selection: $youtubeBrowser) {
                    Text("Don't sign in").tag("")
                    Text("Safari").tag("safari")
                    Text("Chrome").tag("chrome")
                    Text("Brave").tag("brave")
                    Text("Firefox").tag("firefox")
                    Text("Edge").tag("edge")
                    Text("Arc").tag("arc")
                }
                .onChange(of: youtubeBrowser) { _, v in Player.shared.setYouTubeSignIn(browser: v) }
                Text("Uses your existing YouTube login from that browser for age-restricted, members-only and private videos. "
                     + "Your password is never seen. macOS may ask for permission (Safari needs Full Disk Access). "
                     + "YouTube can flag accounts used this way, so leave it off unless you need it.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(WebVideo.isAvailable ? "yt-dlp \(WebVideo.localVersion ?? WebVideo.bundledVersion ?? "installed")" : "yt-dlp not found")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if updatingYouTube { ProgressView().controlSize(.small) }
                    Button("Update YouTube Support") {
                        updatingYouTube = true
                        Task {
                            youtubeStatus = await WebVideo.update()
                            updatingYouTube = false
                        }
                    }
                    .disabled(updatingYouTube)
                }
                if let youtubeStatus {
                    Text(youtubeStatus).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Screenshots") {
                HStack {
                    Text(Preferences.screenshotFolder.path).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Choose…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK, let url = panel.url {
                            screenshotFolder = url.path
                            Player.shared.setString("screenshot-directory", url.path)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 640)
    }
}

// MARK: - Keyboard shortcuts help

struct ShortcutsView: View {
    var body: some View {
        ScrollView {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                ForEach(Array(KeyboardShortcuts.reference.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        Text(row.0).font(.system(.body, design: .monospaced)).fontWeight(.semibold)
                        Text(row.1)
                    }
                }
            }
            .padding()
        }
        .frame(width: 480, height: 520)
    }
}

// MARK: - Panel helper

final class PanelController: NSWindowController {
    convenience init<V: View>(title: String, rootView: V, autosave: String, utility: Bool = true, resizable: Bool = false) {
        var style: NSWindow.StyleMask = utility
            ? [.titled, .closable, .resizable, .utilityWindow]
            : [.titled, .closable]
        if resizable { style.insert(.resizable); style.insert(.miniaturizable) }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
                            styleMask: style, backing: .buffered, defer: true)
        panel.title = title
        panel.contentViewController = NSHostingController(rootView: rootView)
        panel.isFloatingPanel = utility
        panel.hidesOnDeactivate = utility
        panel.isReleasedWhenClosed = false
        panel.setFrameAutosaveName(autosave)
        if !panel.setFrameUsingName(autosave) { panel.center() }
        self.init(window: panel)
    }

    func toggle() {
        guard let window else { return }
        if window.isVisible { window.orderOut(nil) } else { showWindow(nil); window.makeKeyAndOrderFront(nil) }
    }
}
