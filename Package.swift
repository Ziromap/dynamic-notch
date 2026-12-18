// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Isla",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Isla", dependencies: ["IslaCore"]),
        .target(name: "IslaCore"),
        .testTarget(name: "IslaCoreTests", dependencies: ["IslaCore"]),
    ]
)
