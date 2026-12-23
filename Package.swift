// swift-tools-version:5.10
import PackageDescription

// Link only against the framework produced by scripts/build-chromium.sh.
let engineFrameworks = Context.environment["PESTO_ENGINE_FRAMEWORKS"]
    ?? "\(Context.packageDirectory)/build/chromium.noindex/src/out/Pesto_arm64/Pesto.app/Contents/Frameworks"

let package = Package(
    name: "Pesto",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Pesto", targets: ["Pesto"]),
        .executable(name: "PestoPluginHost", targets: ["PestoPluginHost"]),
    ],
    targets: [
        // The desktop build names the shared model module PestoCore. The standalone
        // package retains its own module name for existing external consumers.
        .target(name: "PestoCore", path: "Packages/PestoCore/Sources/PestoCore",
                swiftSettings: [.unsafeFlags(["-file-prefix-map", "\(Context.packageDirectory)/Packages/PestoCore/Sources/PestoCore=PestoCore"])]),
        .executableTarget(name: "PestoPluginHost", path: "Sources/PestoPluginHost",
                          linkerSettings: [.linkedFramework("JavaScriptCore")]),
        // The bridge lives in Chrome's framework (engine/chromium/pesto/bridge.mm); this target is its header.
        .target(
            name: "PestoEngine",
            path: "Sources/PestoEngine",
            exclude: ["PestoContentBlocker.h"],
            sources: ["ChromiumEngine.m", "ChildWindowAttach.m", "ExceptionDiagnostics.m"],
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags(["-F", engineFrameworks, "-Xlinker", "-weak_framework", "-Xlinker", "Pesto Framework"]),
                .linkedFramework("AppKit"),
            ]
        ),
        // The browser itself: AppKit window, SwiftUI sidebar and command bar.
        .executableTarget(
            name: "Pesto",
            dependencies: ["PestoEngine", "PestoCore"],
            path: "Sources/Pesto",
            swiftSettings: [.unsafeFlags(["-file-prefix-map", "\(Context.packageDirectory)/Sources/Pesto=Pesto"]), .unsafeFlags(["-Onone"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
    ],
    swiftLanguageVersions: [.v5],
    cxxLanguageStandard: .cxx20
)
