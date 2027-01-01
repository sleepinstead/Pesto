// swift-tools-version:5.10
import PackageDescription

// Hash's decisions that need no window and no Chromium: models, Arc import mapping, layout
// arithmetic. A package of its own so `swift test --package-path Packages/HashCore` builds
// and runs without vendor/engine (a target in the root package would need the engine first).
let package = Package(
    name: "HashCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "HashCore", targets: ["HashCore"]),
    ],
    targets: [
        .target(name: "HashCore"),
        .testTarget(name: "HashCoreTests", dependencies: ["HashCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageVersions: [.v5]
)
