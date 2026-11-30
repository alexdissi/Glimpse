// swift-tools-version: 6.2
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Glimpse",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Glimpse", targets: ["Glimpse"]),
    ],
    targets: [
        .target(
            name: "GlimpseCore",
            swiftSettings: swift5,
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(name: "Glimpse", dependencies: ["GlimpseCore"], swiftSettings: swift5),
        .testTarget(name: "GlimpseCoreTests", dependencies: ["GlimpseCore"], swiftSettings: swift5),
    ]
)
