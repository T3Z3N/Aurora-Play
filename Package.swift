// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AuroraPlay",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(
            name: "CMPV",
            path: "Sources/CMPV",
            pkgConfig: "mpv",
            providers: [.brew(["mpv"])]
        ),
        .executableTarget(
            name: "AuroraPlay",
            dependencies: ["CMPV"],
            path: "Sources/AuroraPlay",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("OpenGL"),
                .linkedFramework("QuartzCore"),
            ]
        ),
    ]
)
