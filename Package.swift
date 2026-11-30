// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AltTabGesture",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "AltTabGestureCore"),
        .executableTarget(name: "AltTabGesture", dependencies: ["AltTabGestureCore"]),
        .testTarget(name: "AltTabGestureCoreTests", dependencies: ["AltTabGestureCore"]),
    ],
    swiftLanguageModes: [.v6]
)
