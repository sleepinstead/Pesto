import Foundation

/// The critically damped spring the sidebar, the space pager and the window's tint settle on.
public enum SidebarSpring {
    /// Dia 1.62.2's page settle, within 0.3 px of its frames over three swipes (60 fps recording, 23 Dec 2026).
    public static let response: TimeInterval = 0.25
}

/// When a settle's time starts: at the first frame it draws, as if it had begun one frame before (bug-613). A release
/// switches the space, which can keep the main thread from drawing for a frame or two; a spring timed from the
/// release had run that long when it first drew, so the strip stood still for a frame and then jumped (25 to 46
/// points in one frame on the reporter's recording), where Arc's picks up speed from where the fingers left it.
public struct SettleClock: Sendable, Equatable {
    /// When the settle was asked for, and when its time counts from once it has drawn.
    public let started: TimeInterval
    public private(set) var origin: TimeInterval?

    public init(started: TimeInterval) { self.started = started }

    /// The settle's time for the frame shown at `frame` (a display link's target timestamp), `interval` apart.
    public mutating func elapsed(atFrame frame: TimeInterval, interval: TimeInterval) -> TimeInterval {
        if origin == nil { origin = frame - max(0, min(interval, frame - started)) }
        return max(0, frame - origin!)
    }

    /// The settle's time now, outside a frame (turning it around): none before it has drawn.
    public func elapsed(now: TimeInterval) -> TimeInterval {
        origin.map { max(0, now - $0) } ?? 0
    }
}
