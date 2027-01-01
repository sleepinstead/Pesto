import Foundation

/// A number on its way to another. Critically damped, it slows into place and never passes it; with less damping it passes it a
/// little and comes back. It can be sent elsewhere at any moment, and goes on from where it is with the speed it has.
public struct SpringValue: Equatable, Sendable {
    public private(set) var value: Double
    public private(set) var velocity = 0.0
    public private(set) var target: Double
    /// Where it goes next, once `due` has come.
    private var next: (target: Double, response: Double, damping: Double, due: Double)?
    /// About how long it takes, in seconds. The way is over after about 1.5 of it.
    private var response = 0.5
    private var damping = 1.0

    /// At rest, or let go with a speed, in its unit a second.
    public init(_ value: Double, velocity: Double = 0) { (self.value, self.velocity, target) = (value, velocity, value) }

    /// Where it ends up.
    public var goal: Double { next?.target ?? target }
    public var isMoving: Bool { next != nil || value != target || velocity != 0 }

    /// Sends it to `to` at `due` on the clock. Going there already, it stays on its way.
    public mutating func go(to: Double, response: Double, damping: Double = 1, due: Double) {
        guard goal != to else { return }
        next = (to, response, damping, due)
    }

    /// `dt` seconds on, to `now` on the clock. Exact for a frame of any length. `still` is there at once.
    public mutating func step(_ dt: Double, now: Double, still: Bool = false, fine: Double = 0.0006) {
        if let next, now >= next.due { (target, response, damping, self.next) = (next.target, next.response, next.damping, nil) }
        guard value != target || velocity != 0 else { return }
        if still { return (value, velocity) = (target, 0) }
        let w = 2 * Double.pi / response, d = value - target
        if damping < 1 {
            let slowing = damping * w, swing = w * (1 - damping * damping).squareRoot(), e = exp(-slowing * dt)
            let c = cos(swing * dt), s = sin(swing * dt), b = (velocity + slowing * d) / swing
            value = target + (d * c + b * s) * e
            velocity = (velocity * c - (slowing * b + swing * d) * s) * e
        } else {
            let a = velocity + w * d, e = exp(-w * dt)
            value = target + (d + a * dt) * e
            velocity = (velocity - w * a * dt) * e
        }
        if abs(value - target) < fine, abs(velocity) < fine * 12 { (value, velocity) = (target, 0) }
    }

    public static func == (a: SpringValue, b: SpringValue) -> Bool {
        a.value == b.value && a.velocity == b.velocity && a.target == b.target && a.goal == b.goal
    }
}
