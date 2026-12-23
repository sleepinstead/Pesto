import Foundation

/// How the sidebar hides and comes back on ⌘S, as Dia 1.62.2 does it (recorded at 60 fps, 23 Dec 2026, three runs).
///
/// The page's card follows a critically damped spring of 0.2 s, within half a point of Dia's in every frame. The sidebar
/// goes with the card's edge, everything on it too (the owner's choice: in Dia it stays and fades, bug-2283). The traffic
/// lights and the sidebar button stand still where a bar has them once the sidebar is away.
public enum SidebarMotion {
    public static let response: TimeInterval = 0.2
    /// The spring has less than a thousandth of its way left here, under half a point of any sidebar's width.
    public static let duration: TimeInterval = 0.3
    /// The window's lights fade over this where they don't stay or ride.
    public static let fade: TimeInterval = 0.1

    private static let omega = 2 * Double.pi / response

    /// The share of the travel done `t` seconds in. `velocity` is the speed it set off with, in travels per second:
    /// negative for a slide turned around before it ended.
    public static func progress(at t: TimeInterval, velocity: Double = 0) -> Double {
        guard t > 0 else { return 0 }
        guard t < duration else { return 1 }
        return 1 - (1 + (omega - velocity) * t) * exp(-omega * t)
    }

    /// How fast it goes `t` seconds in, in travels per second.
    public static func speed(at t: TimeInterval, velocity: Double = 0) -> Double {
        guard t > 0 else { return velocity }
        guard t < duration else { return 0 }
        return (velocity + omega * (omega - velocity) * t) * exp(-omega * t)
    }

    /// The sidebar's left edge while the card's edge beside it is at `edge`: as far from its docked place as the card's
    /// edge is from its own, on either side.
    public static func sidebarX(docked: Double, edge: Double, dockedEdge: Double) -> Double { docked + edge - dockedEdge }

    /// How much a header button shows while it goes with the sidebar towards what stands still, the lights and the sidebar
    /// button, which end at `still`: gone as it reaches them, whole from 40 pt away. One that rests closer (← on a Developer
    /// Mode site) is whole at rest and goes over its first 40 pt.
    /// - Parameters:
    ///   - rest: its left edge with the sidebar docked.
    ///   - moved: how far the sidebar is from its docked place, negative on its way out.
    public static func headerButtonOpacity(rest: Double, moved: Double, still: Double) -> Double {
        let gap = max(40, rest - still)
        return min(1, max(0, (gap + moved) / 40))
    }

    /// One ⌘S slide's frame-by-frame progress, timed from its first drawn frame (`SettleClock`, bug-1957): a delay before the
    /// display link's first tick would otherwise skip the start of the slide.
    public struct Slide: Sendable, Equatable {
        public private(set) var clock: SettleClock
        public let duration: TimeInterval
        public let velocity: Double
        /// How long it has run at the last frame asked for.
        public private(set) var elapsed: TimeInterval = 0

        public init(started: TimeInterval, duration: TimeInterval = SidebarMotion.duration, velocity: Double = 0) {
            self.clock = SettleClock(started: started)
            self.duration = duration
            self.velocity = velocity
        }

        /// Progress for a display-link frame at `frame` (`targetTimestamp`) with refresh `interval`, or `nil` once the slide
        /// has reached its end.
        public mutating func progress(atFrame frame: TimeInterval, interval: TimeInterval) -> Double? {
            guard duration > 0 else { return nil }
            elapsed = clock.elapsed(atFrame: frame, interval: interval)
            guard elapsed < duration else { return nil }
            return SidebarMotion.progress(at: elapsed, velocity: velocity)
        }

        /// Its speed at the last frame asked for, in its own travels per second.
        public var speed: Double { SidebarMotion.speed(at: elapsed, velocity: velocity) }
    }

    /// Where a page bar's buttons start while the card slides: from beside the sidebar button, with the sidebar hidden, to
    /// the bar's own edge. `shown` is how much of the sidebar shows.
    public static func lead(hidden: Double, docked: Double, shown: Double) -> Double {
        hidden + (docked - hidden) * min(1, max(0, shown))
    }

    /// Where the address may start while the card slides: `gap` after the bar's buttons, which move by `lead`. A bar without
    /// buttons of its own (`buttonsEnd` nil) has nothing at its edge once the sidebar is out: the address goes from its place
    /// `beside` the sidebar button to that edge by itself.
    public static func addressLead(buttonsEnd: Double?, beside: Double, gap: Double, shown: Double) -> Double {
        buttonsEnd.map { $0 + gap } ?? lead(hidden: beside + gap, docked: 0, shown: shown)
    }
}
