import SwiftUI

struct IconButton: View {
    let systemName: String
    var size: CGFloat = 15
    var active = false
    var help: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .frame(width: size + 14, height: size + 12)
                .foregroundStyle(active ? Color.accentColor : Color.white)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct ControlBarView: View {
    @ObservedObject var player = Player.shared
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var showRemaining = false

    private var timeBinding: Binding<Double> {
        Binding(
            get: { scrubbing ? scrubValue : min(player.position, max(player.duration, 0.01)) },
            set: { value in
                scrubValue = value
                player.seek(to: value, exact: false)
            })
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text(formatTime(scrubbing ? scrubValue : player.position))
                    .monospacedDigit()
                    .frame(minWidth: 52, alignment: .trailing)
                Slider(value: timeBinding, in: 0...max(player.duration, 0.01)) { editing in
                    if editing {
                        scrubValue = player.position
                        scrubbing = true
                    } else {
                        player.seek(to: scrubValue)
                        scrubbing = false
                    }
                }
                .controlSize(.small)
                .disabled(!player.hasMedia || player.duration <= 0)
                Button {
                    showRemaining.toggle()
                } label: {
                    Text(showRemaining ? "-" + formatTime(max(0, player.duration - player.position)) : formatTime(player.duration))
                        .monospacedDigit()
                        .frame(minWidth: 58, alignment: .leading)
                }
                .buttonStyle(.plain)
                .help("Toggle remaining time")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.9))

            HStack(spacing: 4) {
                IconButton(systemName: "backward.end.fill", help: "Previous") { player.previous() }
                IconButton(systemName: "gobackward.10", help: "Back 10 seconds") { player.seek(by: -10) }
                IconButton(systemName: player.paused || player.idle ? "play.fill" : "pause.fill", size: 22, help: "Play / Pause (Space)") {
                    if player.idle && player.playlist.isEmpty {
                        AppDelegate.shared?.openFile(nil)
                    } else {
                        player.togglePause()
                    }
                }
                IconButton(systemName: "goforward.10", help: "Forward 10 seconds") { player.seek(by: 10) }
                IconButton(systemName: "forward.end.fill", help: "Next") { player.next() }
                IconButton(systemName: "stop.fill", help: "Stop") { player.stop() }

                Spacer(minLength: 8)

                speedMenu
                trackMenu(type: "audio", icon: "waveform", help: "Audio track")
                trackMenu(type: "sub", icon: "captions.bubble", help: "Subtitles")
                IconButton(systemName: "repeat", active: player.loopFile || player.loopPlaylist,
                           help: "Loop (click: playlist, Option-click: current file)") {
                    if NSEvent.modifierFlags.contains(.option) { player.toggleLoopFile() } else { player.toggleLoopPlaylist() }
                }
                IconButton(systemName: "arrow.left.and.right.circle", active: player.abLoopA != nil,
                           help: "A-B loop (L)") { player.abLoop() }
                IconButton(systemName: "list.bullet", help: "Playlist (⌘L)") { AppDelegate.shared?.togglePlaylist(nil) }
                IconButton(systemName: "slider.horizontal.3", help: "Effects and equalizer (⌘E)") { AppDelegate.shared?.showEffects(nil) }
                IconButton(systemName: "camera", help: "Screenshot (S)") { player.screenshot() }
                IconButton(systemName: "arrow.up.left.and.arrow.down.right", help: "Fullscreen (F)") { AppDelegate.shared?.toggleFullscreen(nil) }

                Spacer(minLength: 8)

                IconButton(systemName: volumeIcon, help: "Mute (M)") { player.toggleMute() }
                Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...200)
                    .controlSize(.small)
                    .frame(width: 100)
                    .help("Volume (up to 200%)")
                Text("\(Int(player.volume))%")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 38, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }

    private var volumeIcon: String {
        if player.muted || player.volume == 0 { return "speaker.slash.fill" }
        if player.volume < 34 { return "speaker.wave.1.fill" }
        if player.volume < 67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private var speedMenu: some View {
        Menu {
            ForEach(Player.speedSteps, id: \.self) { s in
                Button {
                    player.setSpeed(s)
                } label: {
                    if abs(player.speed - s) < 0.001 { Label(String(format: "%gx", s), systemImage: "checkmark") }
                    else { Text(String(format: "%gx", s)) }
                }
            }
        } label: {
            Text(String(format: "%gx", (player.speed * 100).rounded() / 100))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Playback speed")
        .padding(.horizontal, 4)
    }

    private func trackMenu(type: String, icon: String, help: String) -> some View {
        Menu {
            if type == "sub" {
                Button("Add Subtitle File…") { AppDelegate.shared?.addSubtitleFile(nil) }
                Divider()
            }
            Button {
                player.selectTrack(type: type, id: nil)
            } label: {
                let noneSelected = !player.tracks(of: type).contains { $0.selected }
                if noneSelected { Label("Off", systemImage: "checkmark") } else { Text("Off") }
            }
            ForEach(player.tracks(of: type)) { track in
                Button {
                    player.selectTrack(type: type, id: track.id)
                } label: {
                    if track.selected { Label(track.displayName, systemImage: "checkmark") } else { Text(track.displayName) }
                }
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(help)
        .padding(.horizontal, 5)
    }
}

/// Shown in the middle of the window when nothing is playing.
struct IdleView: View {
    @ObservedObject var player = Player.shared

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "play.circle")
                .font(.system(size: 64, weight: .thin))
                .foregroundStyle(
                    LinearGradient(colors: [Color(red: 0.36, green: 0.9, blue: 0.75), Color(red: 0.55, green: 0.4, blue: 1.0)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("Drop a video, audio file or folder here")
                .font(.title3.weight(.medium))
            Text("or press ⌘O to open a file, ⌘U to open a stream, ⌘Y to search YouTube")
                .font(.callout)
                .foregroundStyle(.secondary)
            if let error = player.lastError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.top, 6)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .opacity(player.idle ? 1 : 0)
    }
}
