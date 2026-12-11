import AppKit
import Foundation
import SwiftUI

// MARK: - yt-dlp integration

/// Finds and manages the yt-dlp helper that mpv's ytdl hook uses to play YouTube and other web video pages.
///
/// Release builds bundle `yt-dlp` and the `deno` JavaScript runtime (which yt-dlp needs for YouTube)
/// in `Contents/Helpers`. At launch the bundled yt-dlp is copied to Application Support so that
/// "Update YouTube Support" can update it in place without touching the signed app bundle.
enum WebVideo {
    static let helpersFolder = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers", isDirectory: true)
    static var bundledYtDlp: URL { helpersFolder.appendingPathComponent("yt-dlp") }
    static var bundledVersion: String? { Bundle.main.object(forInfoDictionaryKey: "AuroraYtDlpVersion") as? String }

    static var supportFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Aurora Play/bin", isDirectory: true)
    }
    static var localYtDlp: URL { supportFolder.appendingPathComponent("yt-dlp") }

    private static let localVersionKey = "ytDlpLocalVersion"
    static var localVersion: String? { UserDefaults.standard.string(forKey: localVersionKey) }

    private static let homebrewCandidates = ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"]

    /// The yt-dlp executable to use, or nil when none is available.
    private(set) static var ytDlpPath: String?

    static var isAvailable: Bool { ytDlpPath != nil }

    /// Must run before the playback engine starts.
    static func prepare() {
        // Let yt-dlp find the bundled deno (and Homebrew tools) even when launched from Finder.
        var path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        for dir in ["/usr/local/bin", "/opt/homebrew/bin", helpersFolder.path] where !path.split(separator: ":").contains(Substring(dir)) {
            path = dir + ":" + path
        }
        setenv("PATH", path, 1)

        let fm = FileManager.default
        if fm.isExecutableFile(atPath: bundledYtDlp.path) {
            installLocalCopyIfNeeded()
            ytDlpPath = fm.isExecutableFile(atPath: localYtDlp.path) ? localYtDlp.path : bundledYtDlp.path
        } else {
            ytDlpPath = homebrewCandidates.first { fm.isExecutableFile(atPath: $0) }
        }
    }

    /// Copies the bundled yt-dlp to Application Support when there is no copy yet,
    /// or when the app ships a newer one than the copy (yt-dlp versions are dates like 2026.12.06).
    private static func installLocalCopyIfNeeded() {
        let fm = FileManager.default
        let haveLocal = fm.isExecutableFile(atPath: localYtDlp.path)
        if haveLocal, let local = localVersion, let bundled = bundledVersion, local.compare(bundled, options: .numeric) != .orderedAscending {
            return
        }
        do {
            try fm.createDirectory(at: supportFolder, withIntermediateDirectories: true)
            let temp = supportFolder.appendingPathComponent("yt-dlp.new")
            try? fm.removeItem(at: temp)
            try fm.copyItem(at: bundledYtDlp, to: temp)
            if haveLocal { _ = try fm.replaceItemAt(localYtDlp, withItemAt: temp) } else { try fm.moveItem(at: temp, to: localYtDlp) }
            UserDefaults.standard.set(bundledVersion, forKey: localVersionKey)
        } catch {
            NSLog("Aurora Play: could not copy yt-dlp to Application Support: \(error)")
        }
    }

    /// Format selection passed to yt-dlp for the chosen quality.
    static func formatString(maxHeight: Int) -> String {
        switch maxHeight {
        case ..<0: return "bestaudio/best"
        case 0: return "bestvideo+bestaudio/best"
        default: return "bestvideo[height<=?\(maxHeight)]+bestaudio/best[height<=?\(maxHeight)]/best"
        }
    }

    /// Runs yt-dlp with the given arguments off the main thread.
    static func run(_ arguments: [String], timeout: TimeInterval = 60) async -> (status: Int32, output: Data, error: String) {
        guard let path = ytDlpPath else { return (-1, Data(), "yt-dlp is not installed.") }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                let out = Pipe(), err = Pipe()
                process.standardOutput = out
                process.standardError = err
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch {
                    continuation.resume(returning: (-1, Data(), error.localizedDescription))
                    return
                }
                let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
                // Read both pipes concurrently so a full stderr pipe can't block the process.
                let errBox = DataBox()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async { errBox.data = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }
                let outData = out.fileHandleForReading.readDataToEndOfFile()
                group.wait()
                process.waitUntilExit()
                timer.cancel()
                continuation.resume(returning: (process.terminationStatus, outData, String(decoding: errBox.data, as: UTF8.self)))
            }
        }
    }

    /// Updates the Application Support copy of yt-dlp to the latest stable release.
    static func update() async -> String {
        guard let path = ytDlpPath else {
            return "YouTube support isn't available in this build. Install yt-dlp with Homebrew: brew install yt-dlp"
        }
        guard path == localYtDlp.path else {
            return "This copy of yt-dlp is managed by Homebrew. Update it with: brew upgrade yt-dlp"
        }
        let result = await run(["--update-to", "stable"], timeout: 180)
        let version = await run(["--version"], timeout: 30)
        let versionString = String(decoding: version.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if version.status == 0, !versionString.isEmpty {
            UserDefaults.standard.set(versionString, forKey: localVersionKey)
        }
        if result.status != 0 {
            let detail = result.error.split(separator: "\n").last.map(String.init) ?? "unknown error"
            return "Update failed: \(detail)"
        }
        return "YouTube support is up to date (yt-dlp \(versionString))."
    }
}

private final class DataBox: @unchecked Sendable {
    var data = Data()
}

// MARK: - Search

struct YouTubeResult: Identifiable, Hashable {
    let id: String
    let title: String
    let channel: String?
    let duration: Double?
    let views: Int?
    let isLive: Bool

    var watchURL: URL { URL(string: "https://www.youtube.com/watch?v=\(id)")! }
    var thumbnailURL: URL? { URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") }

    var subtitle: String {
        var parts: [String] = []
        if let channel, !channel.isEmpty { parts.append(channel) }
        if isLive { parts.append("LIVE") } else if let duration, duration > 0 { parts.append(formatTime(duration)) }
        if let views { parts.append(YouTubeResult.viewFormatter.string(from: NSNumber(value: views)).map { "\($0) views" } ?? "") }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static let viewFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        return f
    }()
}

final class YouTubeSearchModel: ObservableObject {
    static let shared = YouTubeSearchModel()

    @Published var query = ""
    @Published var results: [YouTubeResult] = []
    @Published var searching = false
    @Published var message: String?

    private var currentSearch: Task<Void, Never>?

    /// Searches YouTube, or plays the text directly when it is a link.
    @MainActor
    func submit() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let url = YouTubeSearchModel.linkURL(from: text) {
            play(url: url, append: false)
            return
        }
        search(text)
    }

    static func linkURL(from text: String) -> URL? {
        guard !text.contains(" ") else { return nil }
        if text.contains("://") { return URL(string: text) }
        let lower = text.lowercased()
        if lower.hasPrefix("youtube.com/") || lower.hasPrefix("www.youtube.com/") || lower.hasPrefix("m.youtube.com/")
            || lower.hasPrefix("youtu.be/") || lower.hasPrefix("music.youtube.com/") {
            return URL(string: "https://" + text)
        }
        return nil
    }

    @MainActor
    func search(_ text: String) {
        guard WebVideo.isAvailable else {
            message = "YouTube support needs yt-dlp. Install it with: brew install yt-dlp"
            return
        }
        currentSearch?.cancel()
        searching = true
        message = nil
        currentSearch = Task { @MainActor in
            let args = ["--flat-playlist", "--dump-single-json", "--no-warnings", "--ignore-config", "ytsearch30:\(text)"]
            let result = await WebVideo.run(args)
            guard !Task.isCancelled else { return }
            self.searching = false
            guard result.status == 0 else {
                let detail = result.error.split(separator: "\n").last(where: { $0.contains("ERROR") }).map(String.init)
                self.message = "Search failed. \(detail ?? "Check your internet connection or update YouTube support.")"
                return
            }
            self.results = YouTubeSearchModel.parse(result.output)
            if self.results.isEmpty { self.message = "No results for “\(text)”." }
        }
    }

    static func parse(_ data: Data) -> [YouTubeResult] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["entries"] as? [[String: Any]] else { return [] }
        return entries.compactMap { e in
            guard let id = e["id"] as? String, !id.isEmpty else { return nil }
            // Skip channels and playlists that can appear in search results.
            if let url = e["url"] as? String, !url.contains("watch?v=") && !url.contains("/shorts/") { return nil }
            let live = (e["live_status"] as? String) == "is_live" || (e["is_live"] as? Bool) == true
            return YouTubeResult(
                id: id,
                title: e["title"] as? String ?? id,
                channel: (e["channel"] as? String) ?? (e["uploader"] as? String),
                duration: (e["duration"] as? NSNumber)?.doubleValue,
                views: (e["view_count"] as? NSNumber)?.intValue,
                isLive: live)
        }
    }

    @MainActor
    func play(_ result: YouTubeResult, append: Bool) { play(url: result.watchURL, append: append) }

    @MainActor
    func play(url: URL, append: Bool) {
        guard WebVideo.isAvailable else {
            message = "YouTube support needs yt-dlp. Install it with: brew install yt-dlp"
            return
        }
        if !append { AppDelegate.shared?.showPlayerWindow(nil) }
        Player.shared.open([url], append: append)
        if append { Player.shared.showText("Added to playlist") }
    }
}

struct YouTubeView: View {
    @ObservedObject var model = YouTubeSearchModel.shared
    @State private var selection: YouTubeResult.ID?

    private var selected: YouTubeResult? { model.results.first { $0.id == selection } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search YouTube or paste a link", text: $model.query)
                    .textFieldStyle(.plain)
                    .onSubmit { model.submit() }
                if model.searching { ProgressView().controlSize(.small) }
                Button("Search") { model.submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.query.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(10)

            Divider()

            List(model.results, selection: $selection) { result in
                YouTubeRow(result: result)
                    .tag(result.id)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.play(result, append: false) }
                    .onTapGesture { selection = result.id }
                    .contextMenu {
                        Button("Play") { model.play(result, append: false) }
                        Button("Add to Playlist") { model.play(result, append: true) }
                        Divider()
                        Button("Copy Link") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(result.watchURL.absoluteString, forType: .string)
                        }
                        Button("Open in Browser") { NSWorkspace.shared.open(result.watchURL) }
                    }
            }
            .overlay {
                if model.results.isEmpty && !model.searching {
                    VStack(spacing: 8) {
                        Image(systemName: "play.rectangle").font(.system(size: 34)).foregroundStyle(.secondary)
                        Text(model.message ?? "Search for a video, or paste a YouTube link and press Return.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                }
            }

            Divider()
            HStack(spacing: 12) {
                Button("Play") { if let s = selected { model.play(s, append: false) } }
                    .disabled(selected == nil)
                Button("Add to Playlist") { if let s = selected { model.play(s, append: true) } }
                    .disabled(selected == nil)
                Spacer()
                if let message = model.message, !model.results.isEmpty {
                    Text(message).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text("\(model.results.count) results").font(.caption).foregroundStyle(.secondary)
            }
            .padding(8)
        }
        .frame(minWidth: 480, minHeight: 420)
    }
}

private struct YouTubeRow: View {
    let result: YouTubeResult

    var body: some View {
        HStack(spacing: 10) {
            AsyncImage(url: result.thumbnailURL) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle().fill(Color.secondary.opacity(0.15))
            }
            .frame(width: 112, height: 63)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 4) {
                Text(result.title).lineLimit(2).fontWeight(.medium)
                Text(result.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }
}
