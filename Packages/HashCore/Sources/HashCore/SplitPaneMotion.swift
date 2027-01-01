import CoreGraphics
import Foundation

/// How a split's panes move. Every change of their places (a pane added, closed, moved, resized, the room a dragged tab
/// opens) sends them there on one spring from where they are, so the gaps between them keep their width all the way and a
/// change on the way there turns them around without a jump. A pane dragged by its bar follows the pointer.
public struct SplitPaneMotion: Sendable {
    /// Seconds, about. A pane is at its place after one of it, passes it by a hundredth of the way, less than a gap, and settles.
    public static let response = 0.38
    static let damping = 0.82
    static let fade = 0.2, lifting = 0.24
    /// What a pane in the hand gives up of its size.
    static let liftedScale = 0.95
    /// How long a page takes to draw at a new size.
    static let late = 0.04
    /// A pane that comes or goes starts and ends this small.
    static let comingScale = 0.9
    /// A pane that makes way for the one in the hand dips under it: this small at `dipSpeed` points a second.
    static let dipScale = 0.94, dipSpeed = 1500.0
    /// A pane pulled past the split's edge follows this much less, and less the further it goes.
    static let give = 0.18
    /// A pointer that rested this long before the release throws nothing.
    static let rest = 0.08

    private struct Pane: Sendable {
        var x, y, width, height: SpringValue
        var alpha = SpringValue(1), lift = SpringValue(0)
        var isLeaving = false
        /// Grows as it comes in.
        var pops = false
        /// Makes way for the pane in the hand.
        var dips = false

        init(_ f: CGRect) { (x, y, width, height) = (.init(f.origin.x), .init(f.origin.y), .init(f.size.width), .init(f.size.height)) }
        var isMoving: Bool { [x, y, width, height, alpha, lift].contains(where: \.isMoving) }

        mutating func send(to f: CGRect, bounces: Bool = true, due: Double) {
            let r = SplitPaneMotion.response, d = bounces ? SplitPaneMotion.damping : 1
            x.go(to: f.origin.x, response: r, damping: d, due: due)
            y.go(to: f.origin.y, response: r, damping: d, due: due)
            width.go(to: f.size.width, response: r, damping: d, due: due)
            height.go(to: f.size.height, response: r, damping: d, due: due)
        }

        func at(_ f: CGRect) -> Self {
            var p = self
            (p.x, p.y, p.width, p.height) = (.init(f.minX), .init(f.minY), .init(f.width), .init(f.height))
            return p
        }
    }

    private struct Hold: Sendable {
        let id: UUID
        /// The pointer's place on the pane: a share of its width, and points below its top.
        let across: Double, below: Double
        var point: CGPoint
        var samples: [(time: Double, point: CGPoint)]
        let area: CGRect
    }

    private var panes: [UUID: Pane] = [:]
    private var hold: Hold?
    private var clock = 0.0

    public init() {}

    public var held: UUID? { hold?.id }
    /// Something is on its way or in the hand.
    public var isActive: Bool { hold != nil || panes.values.contains { $0.isMoving || $0.isLeaving } }
    public var leaving: Set<UUID> { Set(panes.filter(\.value.isLeaving).keys) }
    public var ids: Set<UUID> { Set(panes.keys) }

    public func frame(_ id: UUID) -> CGRect? {
        panes[id].map { CGRect(x: $0.x.value, y: $0.y.value, width: max(0, $0.width.value), height: max(0, $0.height.value)) }
    }
    public func alpha(_ id: UUID) -> Double { panes[id].map { min(1, max(0, $0.alpha.value)) } ?? 1 }
    /// 0 in its place, 1 in the hand.
    public func lift(_ id: UUID) -> Double { panes[id].map { min(1, max(0, $0.lift.value)) } ?? 0 }

    /// How big it is drawn, about its middle: smaller in the hand, while it makes way for the one there, and as it comes or goes.
    public func scale(_ id: UUID) -> Double {
        guard let p = panes[id] else { return 1 }
        var s = 1 - (1 - Self.liftedScale) * lift(id)
        if p.pops || p.isLeaving { s *= 1 - (1 - Self.comingScale) * (1 - alpha(id)) }
        if p.dips { s *= 1 - (1 - Self.dipScale) * min(1, hypot(p.x.velocity, p.y.velocity) / Self.dipSpeed) }
        return s
    }

    /// How much bigger its page is laid out than the pane while that grows, in whole points: a page draws its new size a moment
    /// late, and the pane would show an empty strip beside it.
    public func lead(_ id: UUID) -> CGSize {
        guard let p = panes[id], !p.isLeaving else { return .zero }
        func ahead(_ v: SpringValue) -> Double { max(0, v.velocity * Self.late).rounded(.up) }
        return CGSize(width: ahead(p.width), height: ahead(p.height))
    }

    /// Forgets everything: the panes stand where the layout has them.
    public mutating func stop() { (panes, hold) = ([:], nil) }

    /// Sends the panes from `now`, or from where they are if they move already, to `frames`. A new pane comes from its rect in
    /// `entering`, growing if it `pops`; one that is gone goes to its rect in `leaving`. `still` (Reduce Motion) moves nothing and
    /// fades those two.
    public mutating func go(from now: [UUID: CGRect], to frames: [UUID: CGRect], entering: [UUID: CGRect] = [:], leaving: [UUID: CGRect] = [:],
                            pops: Bool = true, still: Bool = false) {
        // Two panes that close the gap a third one leaves would bounce into each other.
        let bounces = leaving.isEmpty || !pops
        for (id, f) in frames {
            var pane: Pane
            if let known = panes[id] {
                pane = known
            } else if let f = now[id] {
                pane = Pane(f)
            } else {
                pane = Pane(still ? f : entering[id] ?? f)
                pane.alpha = .init(0)
                pane.pops = pops && !still
            }
            pane.isLeaving = false
            pane.dips = !still && hold != nil && hold!.id != id
            pane.alpha.go(to: 1, response: Self.fade, due: clock)
            if still { panes[id] = pane.at(f); continue }
            pane.send(to: f, bounces: bounces, due: clock)
            panes[id] = pane
        }
        for (id, f) in leaving {
            guard var pane = panes[id] ?? now[id].map(Pane.init) else { continue }
            pane.isLeaving = true
            if !still { pane.send(to: f, bounces: bounces, due: clock) }
            pane.alpha.go(to: 0, response: Self.fade, due: clock)
            pane.lift.go(to: 0, response: Self.lifting, due: clock)
            panes[id] = pane
        }
        panes = panes.filter { frames[$0.key] != nil || $0.value.isLeaving }
        if let held, frames[held] == nil { hold = nil }
        follow()
    }

    /// `dt` seconds on; the panes that are gone now. A frame that took long goes on from where it was instead of jumping.
    @discardableResult
    public mutating func step(_ dt: Double) -> Set<UUID> {
        let dt = min(max(dt, 0), 1.0 / 30)
        clock += dt
        for id in panes.keys {
            for key in [\Pane.x, \.y, \.width, \.height] { panes[id]![keyPath: key].step(dt, now: clock, fine: 0.05) }
            for key in [\Pane.alpha, \.lift] { panes[id]![keyPath: key].step(dt, now: clock) }
        }
        follow()
        let gone = Set(panes.filter { $0.value.isLeaving && $0.value.alpha.value < 0.004 }.keys)
        for id in gone { panes[id] = nil }
        return gone
    }

    // MARK: In the hand

    /// Pane `id`, at `frame`, is taken at `point`. `area` is what all the panes share.
    public mutating func take(_ id: UUID, at point: CGPoint, frame: CGRect, in area: CGRect, time: Double) {
        let f = self.frame(id) ?? frame
        guard f.width > 0, f.height > 0 else { return }
        var pane = panes[id] ?? Pane(f)
        pane.lift.go(to: 1, response: Self.lifting, due: clock)
        panes[id] = pane
        hold = Hold(id: id, across: min(1, max(0, (point.x - f.minX) / f.width)), below: f.maxY - point.y, point: point, samples: [(time, point)], area: area)
    }

    public mutating func drag(to point: CGPoint, time: Double) {
        guard hold != nil else { return }
        hold!.point = point
        hold!.samples = hold!.samples.filter { time - $0.time <= Self.rest } + [(time, point)]
        follow()
    }

    /// Lets go: the pane goes on at the pointer's speed and settles in `frame`, its place now.
    public mutating func release(to frame: CGRect, time: Double, still: Bool = false) {
        guard let hold, var pane = panes[hold.id] else { return self.hold = nil }
        self.hold = nil
        pane.lift.go(to: 0, response: Self.lifting, due: clock)
        if still { panes[hold.id] = pane.at(frame); return }
        let recent = hold.samples.filter { time - $0.time <= Self.rest }
        if let first = recent.first, let last = recent.last, last.time > first.time {
            let dt = last.time - first.time
            // Past the edge the pane went slower than the pointer.
            let at = Self.origin(of: hold, width: pane.width.value, height: pane.height.value)
            var before = hold
            before.point = first.point
            let from = Self.origin(of: before, width: pane.width.value, height: pane.height.value)
            pane.x = .init(pane.x.value, velocity: (at.x - from.x) / dt)
            pane.y = .init(pane.y.value, velocity: (at.y - from.y) / dt)
        }
        pane.send(to: frame, due: clock)
        panes[hold.id] = pane
    }

    private mutating func follow() {
        guard let hold, var pane = panes[hold.id] else { return }
        let at = Self.origin(of: hold, width: pane.width.value, height: pane.height.value)
        (pane.x, pane.y) = (.init(at.x), .init(at.y))
        panes[hold.id] = pane
    }

    private static func origin(of hold: Hold, width: Double, height: Double) -> CGPoint {
        let area = hold.area
        return CGPoint(x: held(hold.point.x - hold.across * width, in: area.minX...max(area.minX, area.maxX - width), length: area.width),
                       y: held(hold.point.y + hold.below - height, in: area.minY...max(area.minY, area.maxY - height), length: area.height))
    }

    /// `x` inside `range`, and past it only a little way.
    static func held(_ x: Double, in range: ClosedRange<Double>, length: Double) -> Double {
        let inside = min(max(x, range.lowerBound), range.upperBound), over = x - inside
        guard over != 0, length > 0 else { return x }
        return inside + over * length * give / (length + give * abs(over))
    }

    // MARK: Coming and going

    /// Where a pane comes from or goes to: the line between its neighbours in the layout without it, so it opens and shuts
    /// between them with the gaps as wide as ever. `with` is the layout that has the pane, `without` the other.
    public static func seam(of id: UUID, with: [UUID: CGRect], without: [UUID: CGRect], gap: Double) -> CGRect? {
        guard let f = with[id] else { return nil }
        func edge(_ own: Double, _ touches: (CGRect) -> Bool, _ facing: (CGRect) -> Double) -> Double {
            let there = with.filter { $0.key != id && touches($0.value) }.compactMap { without[$0.key].map(facing) }
            return there.isEmpty ? own : there.reduce(0, +) / Double(there.count)
        }
        let near = gap + 1.5
        func beside(_ r: CGRect) -> Bool { r.minY < f.maxY - 1 && r.maxY > f.minY + 1 }
        func over(_ r: CGRect) -> Bool { r.minX < f.maxX - 1 && r.maxX > f.minX + 1 }
        let left = edge(f.minX, { beside($0) && abs(f.minX - $0.maxX) <= near }, { $0.maxX + gap })
        let right = edge(f.maxX, { beside($0) && abs($0.minX - f.maxX) <= near }, { $0.minX - gap })
        let bottom = edge(f.minY, { over($0) && abs(f.minY - $0.maxY) <= near }, { $0.maxY + gap })
        let top = edge(f.maxY, { over($0) && abs($0.minY - f.maxY) <= near }, { $0.minY - gap })
        // Its size may be less than nothing here, by a gap: CGRect would turn that round.
        return CGRect(origin: CGPoint(x: left, y: bottom), size: CGSize(width: right - left, height: top - bottom))
    }

    /// `f` as it is drawn: its edges are rounded, so two panes that share a gap round it the same way. Across to pixels, up and
    /// down to whole points, as SplitPaneLayout does: a page given half a point of height drew a point higher each time (bug-1668).
    public static func drawn(_ f: CGRect, scale: Double) -> CGRect {
        func across(_ v: Double) -> Double { (v * scale).rounded() / scale }
        let x = across(f.minX), y = f.minY.rounded()
        return CGRect(x: x, y: y, width: across(f.maxX) - x, height: f.maxY.rounded() - y)
    }

    /// The panes move only while the split stays the same one: another tab, or another space, shows at once.
    public static func animates(from old: [UUID], to new: [UUID]) -> Bool { !Set(old).isDisjoint(with: new) }
}
