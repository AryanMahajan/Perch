// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS("27.0")],
    targets: [
        .executableTarget(
            name: "Perch",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        )
    ]
)
