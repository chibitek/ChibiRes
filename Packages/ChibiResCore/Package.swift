// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChibiResCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ChibiResCore", targets: ["ChibiResCore"]),
        .library(name: "ChibiResXPC", targets: ["ChibiResXPC"])
    ],
    targets: [
        .target(name: "ChibiResXPC"),
        .target(name: "ChibiResCore", dependencies: ["ChibiResXPC"]),
        .testTarget(name: "ChibiResCoreTests", dependencies: ["ChibiResCore", "ChibiResXPC"])
    ],
    swiftLanguageModes: [.v6]
)
