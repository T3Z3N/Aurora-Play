import Foundation

enum Preferences {
    private static let defaults = UserDefaults.standard

    enum Key {
        static let hardwareDecoding = "hardwareDecoding"
        static let resumePlayback = "resumePlayback"
        static let subtitleLanguages = "subtitleLanguages"
        static let audioLanguages = "audioLanguages"
        static let seekStep = "seekStep"
        static let screenshotFolder = "screenshotFolder"
        static let pauseOnMinimize = "pauseOnMinimize"
        static let resizeWindowToVideo = "resizeWindowToVideo"
        static let youtubeMaxHeight = "youtubeMaxHeight"
        static let youtubeCookiesBrowser = "youtubeCookiesBrowser"
    }

    static func registerDefaults() {
        defaults.register(defaults: [
            Key.hardwareDecoding: true,
            Key.resumePlayback: true,
            Key.subtitleLanguages: "eng,en",
            Key.audioLanguages: "",
            Key.seekStep: 5.0,
            Key.pauseOnMinimize: false,
            Key.resizeWindowToVideo: true,
            Key.youtubeMaxHeight: 1080,
            Key.youtubeCookiesBrowser: "",
        ])
    }

    static var hardwareDecoding: Bool { defaults.bool(forKey: Key.hardwareDecoding) }
    static var resumePlayback: Bool { defaults.bool(forKey: Key.resumePlayback) }
    static var subtitleLanguages: String { defaults.string(forKey: Key.subtitleLanguages) ?? "" }
    static var audioLanguages: String { defaults.string(forKey: Key.audioLanguages) ?? "" }
    static var seekStep: Double { max(1, defaults.double(forKey: Key.seekStep)) }
    static var pauseOnMinimize: Bool { defaults.bool(forKey: Key.pauseOnMinimize) }
    static var resizeWindowToVideo: Bool { defaults.bool(forKey: Key.resizeWindowToVideo) }
    /// Highest YouTube video height to stream: 0 = best available, -1 = audio only.
    static var youtubeMaxHeight: Int { defaults.integer(forKey: Key.youtubeMaxHeight) }
    /// Browser whose YouTube sign-in yt-dlp borrows ("" = don't sign in).
    static var youtubeCookiesBrowser: String { defaults.string(forKey: Key.youtubeCookiesBrowser) ?? "" }

    static var screenshotFolder: URL {
        if let path = defaults.string(forKey: Key.screenshotFolder), !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    static var watchLaterFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let url = base.appendingPathComponent("Aurora Play/watch_later", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
