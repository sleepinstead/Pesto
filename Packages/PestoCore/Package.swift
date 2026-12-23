// swift-tools-version:5.10
import PackageDescription

// Pesto's decisions that need no window and no Chromium: models, Arc import mapping, layout
// arithmetic. A package of its own so `swift test --package-path Packages/PestoCore` builds
// and runs without vendor/engine (a target in the root package would need the engine first).
let package = Package(
    name: "PestoCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PestoCore", targets: ["PestoCore"]),
    ],
    targets: [
        .target(name: "PestoCore"),
        .testTarget(name: "PestoCoreTests", dependencies: ["PestoCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageVersions: [.v5]
)
