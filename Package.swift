// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TimeTracker",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TimeCore"),
        .executableTarget(name: "TimeTracker", dependencies: ["TimeCore"]),
        .testTarget(name: "TimeCoreTests", dependencies: ["TimeCore"]),
    ]
)
