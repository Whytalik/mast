// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Mast",
    platforms: [.macOS("14.2")],
    targets: [
        .target(name: "MastCore"),
        .executableTarget(name: "MastApp", dependencies: ["MastCore"]),
        .executableTarget(name: "MastDaemon", dependencies: ["MastCore"]),
        .testTarget(name: "MastCoreTests", dependencies: ["MastCore"]),
    ]
)
