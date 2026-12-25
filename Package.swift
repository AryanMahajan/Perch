// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "Perch", targets: ["Perch"]),
        .library(name: "PerchNowPlaying", type: .dynamic, targets: ["PerchNowPlaying"]),
    ],
    targets: [
        .executableTarget(
            name: "Perch",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // Not linked into the app: it's loaded by a separate process. See NowPlayingHelper.swift.
        .target(name: "PerchNowPlaying", linkerSettings: [.linkedFramework("Foundation"), .linkedFramework("ImageIO")]),
    ]
)
