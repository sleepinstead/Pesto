import Foundation

/// The engine's framework in Hash.app/Contents/Frameworks: Chrome's own with Hash's branding ("Hash Framework",
/// docs/chromium-engine.md).
enum EngineFramework {
    static let name = "Hash Framework"

    /// The framework bundle.
    static var bundleURL: URL? {
        guard let url = Bundle.main.privateFrameworksURL?.appendingPathComponent("\(name).framework"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// The framework's binary.
    static var binaryURL: URL? {
        bundleURL?.appendingPathComponent(name)
    }
}
