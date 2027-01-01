import Foundation

/// A cubic Bézier timing curve, as CSS and Core Animation have it. One that passes 1 on its way springs a little.
public struct MotionCurve: Equatable, Sendable {
    public let x1, y1, x2, y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { (self.x1, self.y1, self.x2, self.y2) = (x1, y1, x2, y2) }

    public static let ease = MotionCurve(0.25, 0.1, 0.25, 1)
    public static let easeIn = MotionCurve(0.42, 0, 1, 1)
    public static let easeOut = MotionCurve(0, 0, 0.58, 1)
    public static let easeInOut = MotionCurve(0.42, 0, 0.58, 1)

    /// How far along at the fraction `t` of the time: 0 before it starts and 1 once it is over.
    public func value(at t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        func bezier(_ s: Double, _ a: Double, _ b: Double) -> Double { 3 * a * s * (1 - s) * (1 - s) + 3 * b * s * s * (1 - s) + s * s * s }
        var lo = 0.0, hi = 1.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if bezier(mid, x1, x2) < t { lo = mid } else { hi = mid }
        }
        return bezier(lo, y1, y2)
    }
}

/// One move: how long it takes, when it starts and how it gets there.
public struct MotionStep: Equatable, Sendable {
    public let duration, delay: Double
    public let curve: MotionCurve

    public init(_ duration: Double, after delay: Double = 0, _ curve: MotionCurve) { (self.duration, self.delay, self.curve) = (duration, delay, curve) }

    public var end: Double { delay + duration }
    /// How far along `t` seconds after the whole began.
    public func value(at t: Double) -> Double { duration > 0 ? curve.value(at: (t - delay) / duration) : (t < delay ? 0 : 1) }
}

/// How a button answers the pointer: its colour fades, its corners go round and it gives a little under a press.
public enum ButtonMotion {
    public static let fill = MotionStep(0.12, .ease)
    public static let corner = MotionStep(0.22, MotionCurve(0.2, 0.9, 0.3, 1))
    public static let pressedScale = 0.985
    /// A toast's small button gives more.
    public static let toastPressedScale = 0.96

    public static func corner(of size: ButtonSize, hover: Double) -> Double {
        min(size.hoverCorner, max(0, size.corner + (size.hoverCorner - size.corner) * hover))
    }
}

/// How a dialog comes and goes: the card rises, its parts one after another, its picture grows and its buttons settle
/// from round to square. With Reduce motion it only fades.
public enum DialogMotion {
    public static let arrive = MotionStep(0.34, MotionCurve(0.2, 0.9, 0.3, 1))
    public static let arriveDrop = 12.0, arriveScale = 0.94
    public static let leave = MotionStep(0.17, .easeIn)
    public static let leaveDrop = 4.0, leaveScale = 0.97
    /// The window behind it darkens with it.
    public static let dimIn = 0.2
    /// The card's parts from the top: the heading, what it asks and its buttons.
    public static func part(_ index: Int) -> MotionStep {
        MotionStep(0.3, after: [0, 0.05, 0.09, 0.13][min(max(index, 0), 3)], MotionCurve(0.2, 0.9, 0.3, 1))
    }
    public static let partDrop = 7.0
    public static let picture = MotionStep(0.42, after: 0.06, MotionCurve(0.2, 0.9, 0.3, 1))
    public static let pictureScale = 0.6
    public static let settle = MotionStep(0.42, after: 0.12, MotionCurve(0.2, 0.9, 0.3, 1))
    /// The downloads' ring filling up.
    public static let ring = MotionStep(0.9, after: 0.15, MotionCurve(0.3, 0.7, 0.2, 1))
    /// A drop-down in a dialog.
    public static let menu = MotionStep(0.18, MotionCurve(0.2, 0.9, 0.3, 1))
    public static let menuScale = 0.97
    /// What takes another's place: a tick, a digit, a row of icons.
    public static let pop = MotionStep(0.22, MotionCurve(0.2, 0.9, 0.3, 1))
    /// The nth line of a list has its tick drawn.
    public static func tick(_ index: Int) -> MotionStep { MotionStep(0.3, after: 0.28 + 0.12 * Double(index), .easeOut) }
}

/// How a toast comes and goes, as Dia's does: the whole of it slides down from the window's top edge, and back up. One that
/// is up when the next comes becomes it (`ToastMorph`). With Reduce motion it only fades.
public struct ToastPose: Equatable, Sendable {
    /// How far above its place it is, 1 for the whole way.
    public var above = 0.0
    public var alpha = 1.0

    public static let rest = ToastPose()

    public static let arrives = 0.35, leaves = 0.2, fades = 0.17

    /// Where one starts that wasn't there.
    public static func away(still: Bool) -> ToastPose { still ? ToastPose(alpha: 0) : ToastPose(above: 1) }

    /// On its way from `start`: past the window's edge, or wherever the last one was as it left.
    public static func arriving(from start: ToastPose, at t: Double, still: Bool) -> ToastPose {
        let way = still ? min(1, max(0, t / fades)) : MotionCurve(0.22, 0.8, 0.3, 1).value(at: t / arrives)
        return ToastPose(above: still ? 0 : start.above * (1 - way), alpha: start.alpha + (1 - start.alpha) * way)
    }

    public static func leaving(at t: Double, still: Bool) -> ToastPose {
        if still { return ToastPose(alpha: 1 - min(1, max(0, t / fades))) }
        return ToastPose(above: MotionCurve.easeIn.value(at: t / leaves))
    }
}

/// How a toast becomes the next one: its card glides to the new width and what is on both glides along with it, while what
/// goes fades out and what comes fades in. With Reduce motion the card changes at once.
public enum ToastMorph {
    public static let card = MotionStep(0.45, MotionCurve(0.35, 0.15, 0.1, 1))
    private static let out = MotionStep(0.18, .easeInOut), into = MotionStep(0.22, after: 0.06, .easeInOut)

    /// How far the card is on its way.
    public static func moved(at t: Double, still: Bool) -> Double { still ? 1 : card.value(at: t) }
    /// How much there is of a part that goes, and of one that comes or stays, each from how much there was of it.
    public static func going(from alpha: Double, at t: Double) -> Double { alpha * (1 - out.value(at: t)) }
    public static func coming(from alpha: Double = 0, at t: Double) -> Double { alpha + (1 - alpha) * into.value(at: t) }
}

/// A drawn button's way between rest, under the pointer and pressed.
public struct ButtonAnswer: Equatable, Sendable {
    private struct Part: Equatable, Sendable {
        var from = 0.0, to = 0.0, began = 0.0
        var step: MotionStep
        func value(at now: Double) -> Double { from + (to - from) * step.value(at: now - began) }
        mutating func go(to new: Double, at now: Double, still: Bool) {
            guard new != to else { return }
            from = still ? new : value(at: now)
            to = new
            began = now
        }
    }
    private var round = Part(step: ButtonMotion.corner)
    private var lit = Part(step: ButtonMotion.fill)
    private var down = Part(step: ButtonMotion.fill)

    public init() {}

    /// The pointer came, left, pressed or let go. With Reduce motion the colour still fades.
    public mutating func set(hovered: Bool, pressed: Bool, at now: Double, still: Bool) {
        round.go(to: hovered ? 1 : 0, at: now, still: still)
        lit.go(to: hovered ? 1 : 0, at: now, still: false)
        down.go(to: pressed ? 1 : 0, at: now, still: false)
    }

    /// How round its corners are: 0 at rest and 1 under the pointer.
    public func roundness(at now: Double) -> Double { round.value(at: now) }
    public func fill(_ colors: ButtonColors, at now: Double) -> ButtonColors.Fill {
        colors.rest.mixed(with: colors.hover, lit.value(at: now)).mixed(with: colors.press, down.value(at: now))
    }
    /// How far its colour is on its way to the one under the pointer.
    public func lit(at now: Double) -> Double { lit.value(at: now) }
    public func scale(_ pressed: Double, at now: Double) -> Double { 1 - (1 - pressed) * down.value(at: now) }
    public func isMoving(at now: Double) -> Bool { [round, lit, down].contains { $0.from != $0.to && now - $0.began < $0.step.end } }
}
