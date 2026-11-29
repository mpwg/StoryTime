// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "StoryTime",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [.library(name: "StoryTimeCore", targets: ["StoryTimeCore"])],
    targets: [
        .target(name: "StoryTimeCore", path: "Native/Core"),
        .testTarget(name: "StoryTimeCoreTests", dependencies: ["StoryTimeCore"], path: "Native/Tests")
    ]
)
