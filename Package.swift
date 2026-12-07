// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CleanerSnap",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "SnapCore"),
        .executableTarget(
            name: "CleanerSnap",
            dependencies: ["SnapCore", .product(name: "Sparkle", package: "Sparkle")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // A window for the benchmarks to move. Not part of the app bundle.
        .executableTarget(name: "SnapFixture", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "SnapCoreTests", dependencies: ["SnapCore"]),
        .testTarget(name: "CleanerSnapTests", dependencies: ["CleanerSnap"]),
    ]
)
