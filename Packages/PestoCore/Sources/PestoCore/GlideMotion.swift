import CoreGraphics

/// How something in the browser slides to a new place: on a spring, from where it shows and at the speed it has, so a change
/// on the way there turns it around without a jump. It passes its place only when a hand threw it there.
public struct GlideMotion: Equatable, Sendable {
    /// Seconds, about.
    public let response: Double
    public let bounce: Double

    public init(_ response: Double, bounce: Double = 0) { (self.response, self.bounce) = (response, bounce) }

    /// The sidebar's rows, tiles and icons, as quick as its spaces settle.
    public static let row = GlideMotion(SidebarSpring.response)
    /// Bigger things that make room: a site on the home page, a row in Settings.
    public static let card = GlideMotion(0.3)
    /// The command bar's highlight, under a key held down.
    public static let highlight = GlideMotion(0.16)
    /// A bar that comes out over a page, or goes.
    public static func bar(out: Bool, atOnce: Bool = false) -> GlideMotion {
        GlideMotion(out ? ToolbarAutoHide.revealDuration(atOnce: atOnce) : ToolbarAutoHide.hideDuration(atOnce: atOnce))
    }
    /// Let go of by the pointer at `speed`: it swings a little if it was thrown.
    public static func drop(speed: CGVector) -> GlideMotion { GlideMotion(0.3, bounce: hypot(speed.dx, speed.dy) > thrown ? 0.2 : 0) }
    static let thrown = 250.0

    /// A speed in points a second as a spring takes it: ways a second, towards its place `way` points off. Held to what a
    /// spring this short can use, so a wild throw over a point or two doesn't fly off.
    public static func push(_ speed: Double, way: Double) -> Double {
        abs(way) < 1 ? 0 : min(max(speed / way, -30), 30)
    }

    /// How far something follows a pointer that pulls it `x` points along where only `range` is free: less and less past it.
    public static func held(_ x: Double, in range: ClosedRange<Double>, length: Double) -> Double {
        SplitPaneMotion.held(x, in: range, length: length)
    }
}

/// How fast the pointer goes. One that rested before it let go throws nothing.
public struct PointerSpeed: Sendable {
    private var samples: [(time: Double, point: CGPoint)] = []
    static let rest = 0.08

    public init() {}

    public mutating func add(_ point: CGPoint, at time: Double) {
        samples = samples.filter { time - $0.time <= Self.rest } + [(time, point)]
    }

    /// Points a second as of `time`.
    public func speed(at time: Double) -> CGVector {
        let recent = samples.filter { time - $0.time <= Self.rest }
        guard let first = recent.first, let last = recent.last, last.time - first.time > 0.004 else { return .zero }
        let dt = last.time - first.time
        return CGVector(dx: (last.point.x - first.point.x) / dt, dy: (last.point.y - first.point.y) / dt)
    }
}
