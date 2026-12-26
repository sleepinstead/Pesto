import CoreGraphics

// How other apps read Pesto's windows: what screenshot pickers and Mission Control do, so the tests can check the windows
// Pesto lays out against them.

/// The window a screenshot app takes when it captures "the window under the pointer" (bug-346).
///
/// Apps like iShot list the screen's windows front to back (`CGWindowListCopyWindowInfo`), take
/// the first ordinary one under the pointer, and capture that window on its own. Over a Pesto page
/// the first one used to be a clear window, the status bubble's page-sized panel or the empty
/// Chromium window whose page moved into the card, so the shot came out blank white. Pages
/// draw in the main window's card, and that is the window a pick over a page has to find.
enum ScreenshotPick {
    struct Window: Equatable, Sendable {
        var number: Int
        /// Screen frame, from the top left (CGWindowList's bounds).
        var frame: CGRect
        /// Window level; 0 is the level of ordinary windows (and of their child windows).
        var layer: Int
        var alpha: Double
        /// False for `NSWindow.sharingType == .none`: screen capture leaves the window out, and the
        /// window list says so (kCGWindowSharingState 0), which is how pickers skip it.
        var shared: Bool

        init(number: Int, frame: CGRect, layer: Int = 0, alpha: Double = 1, shared: Bool = true) {
            self.number = number
            self.frame = frame
            self.layer = layer
            self.alpha = alpha
            self.shared = shared
        }
    }

    /// The first window, front to back, that a picker takes at `point`: an ordinary window
    /// that shows, can be captured and contains the point.
    static func window(at point: CGPoint, in frontToBack: [Window]) -> Window? {
        window(at: point, in: frontToBack, readsSharing: true)
    }

    /// The same for a picker that does or doesn't read sharing state and alpha. One that lists
    /// windows through ScreenCaptureKit (`SCShareableContent`, iShot on macOS 27) gets neither:
    /// an `SCWindow` has no sharing state and no alpha, so a window left out of capture or fully
    /// transparent is an ordinary window there, and capturing it on its own gives a blank image.
    /// On the engine that was the window holding a profile's pages, over the whole Pesto window
    /// (bug-346 again, 0.1.48), so Pesto's own windows have to be first wherever they show.
    static func window(at point: CGPoint, in frontToBack: [Window], readsSharing: Bool) -> Window? {
        frontToBack.first {
            $0.layer == 0 && $0.frame.contains(point) && (!readsSharing || ($0.alpha > 0 && $0.shared))
        }
    }
}

/// How far the blue outline Mission Control draws round a window reaches past it (bug-1693). Mission Control takes a window
/// and the windows attached to it as one, so an attached window that reaches past its parent grows the outline by as
/// much, whatever its collectionBehavior (measured on macOS 27.2.1, 15 Dec 2026). The drawn shadow's window does: 56 pt
/// left and right, 38 pt above and 74 pt below the key window (DrawnShadowLook). The system's shadow doesn't count.
struct WindowOutline: Equatable, Sendable {
    var left: Double
    var right: Double
    var top: Double
    var bottom: Double

    /// Frames in AppKit's screen coordinates (y up); `attached` are the windows on screen attached to `window`.
    init(window: CGRect, attached: [CGRect]) {
        let all = attached.filter { !$0.isEmpty }.reduce(window) { $0.union($1) }
        left = window.minX - all.minX
        right = all.maxX - window.maxX
        top = all.maxY - window.maxY
        bottom = window.minY - all.minY
    }

    /// The outline is the window's own edge, as round other apps' windows.
    var hugs: Bool { max(left, right, top, bottom) <= 0 }
}
