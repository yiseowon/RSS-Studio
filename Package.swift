// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RSSStudio",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "RSSCore", targets: ["RSSCore"]),
        .executable(name: "RSSStudio", targets: ["RSSStudio"])
    ],
    targets: [
        .target(name: "RSSCore"),
        .executableTarget(name: "RSSStudio", dependencies: ["RSSCore"]),
        .testTarget(name: "RSSCoreTests", dependencies: ["RSSCore"])
    ]
)
