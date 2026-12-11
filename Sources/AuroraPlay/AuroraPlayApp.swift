import AppKit
import CMPV

@main
@MainActor
enum AuroraPlayMain {
    static func main() {
        if CommandLine.arguments.contains("--aurora-selftest") {
            runSelfTest()
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    /// Used by the build script to check that the bundled engine loads and initializes.
    private static func runSelfTest() -> Never {
        guard let handle = mpv_create() else {
            print("selftest: mpv_create failed")
            exit(1)
        }
        mpv_set_option_string(handle, "vo", "null")
        mpv_set_option_string(handle, "ao", "null")
        guard mpv_initialize(handle) >= 0 else {
            print("selftest: mpv_initialize failed")
            exit(1)
        }
        var version = "unknown"
        if let cstr = mpv_get_property_string(handle, "mpv-version") {
            version = String(cString: cstr)
            mpv_free(cstr)
        }
        var ffmpeg = "unknown"
        if let cstr = mpv_get_property_string(handle, "ffmpeg-version") {
            ffmpeg = String(cString: cstr)
            mpv_free(cstr)
        }
        print("selftest: OK — \(version), FFmpeg \(ffmpeg)")
        mpv_terminate_destroy(handle)
        exit(0)
    }
}
