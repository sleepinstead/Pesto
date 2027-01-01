// swift-tools-version:5.10
import PackageDescription

// Link only against the framework produced by scripts/build-chromium.sh.
let engineFrameworks = Context.environment["HASH_ENGINE_FRAMEWORKS"]
    ?? "\(Context.packageDirectory)/build/chromium.noindex/src/out/Hash_arm64/Hash.app/Contents/Frameworks"

let package = Package(
    name: "Hash",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Hash", targets: ["Hash"]),
    ],
    targets: [
        // The desktop build names the shared model module HashCore. The standalone
        // package retains its own module name for existing external consumers.
        .target(name: "HashCore", path: "Packages/HashCore/Sources/HashCore",
                swiftSettings: [.unsafeFlags(["-file-prefix-map", "\(Context.packageDirectory)/Packages/HashCore/Sources/HashCore=HashCore"])]),
        // The bridge lives in Chrome's framework (engine/chromium/hash/bridge.mm); this target is its header.
        .target(
            name: "HashEngine",
            path: "Sources/HashEngine",
            exclude: ["HashContentBlocker.h"],
            sources: ["ChromiumEngine.m", "ChildWindowAttach.m", "ExceptionDiagnostics.m"],
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags(["-F", engineFrameworks, "-Xlinker", "-weak_framework", "-Xlinker", "Hash Framework"]),
                .linkedFramework("AppKit"),
            ]
        ),
        // The browser itself: AppKit window, SwiftUI sidebar and command bar.
        .executableTarget(
            name: "Hash",
            dependencies: ["HashEngine", "HashCore"],
            path: "Sources/Hash",
            swiftSettings: [.unsafeFlags(["-file-prefix-map", "\(Context.packageDirectory)/Sources/Hash=Hash"]), .unsafeFlags(["-Onone"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
    ],
    swiftLanguageVersions: [.v5],
    cxxLanguageStandard: .cxx20
)
