import AppKit

// What the Picture in Picture files call elsewhere in the app, for Tests/harnesses/test-pip-overlay.sh.

enum PestoLog {
    static func note(_ message: String) {}
}

/// The test's data folder (PESTO_DATA_DIR, set by the script), where the overlay keeps the frame
/// it leaves the window at (`PictureInPictureChrome.remember`).
enum AppPaths {
    static func file(_ name: String) -> URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["PESTO_DATA_DIR"] ?? NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(name)
    }
}

final class ArcTooltipAnchorView: NSView {
    var text = ""
    var allowsPresentation: () -> Bool = { true }
    private(set) var withdrawals = 0
    func withdrawTip() { withdrawals += 1 }
    static func attach(to control: NSView, help: String) -> ArcTooltipAnchorView {
        let anchor = ArcTooltipAnchorView()
        anchor.text = help
        control.addSubview(anchor)
        return anchor
    }
}

/// A test copy that stays behind the user's apps (PESTO_TEST_BACKGROUND): this harness's windows don't.
enum HitchMonitor {
    static let background = false
}
