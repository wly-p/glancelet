// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Glancelet",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GlanceletCore"),
        .executableTarget(name: "Glancelet", dependencies: ["GlanceletCore"]),
        .executableTarget(name: "glancelet-tool", dependencies: ["GlanceletCore"]),
        .testTarget(name: "GlanceletCoreTests", dependencies: ["GlanceletCore"]),
    ],
    swiftLanguageModes: [.v5]
)
