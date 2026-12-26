import Foundation

// How the welcome moves. Everything on it is an actor with a pose: SetupStage says which pose each has, SetupMotion takes them
// there, and the app (UI/Onboarding) draws them where they are.

/// Something that moves on the welcome's stage.
public enum SetupActor: Hashable, Sendable {
    /// One of the eight sites.
    case tile(Int)
    /// A browser's logo, in the order they are offered.
    case browser(Int)
    case logo
    /// Pesto's window, small.
    case window
    /// The buttons at the bottom.
    case main, second
    /// The page's colour, the glow of the last one, the line of the import and the dots at the top.
    case ground, glow(Int), rail, dots
    /// How far the pointer is from the middle, -1 to 1.
    case pointer
    /// A page's words and controls, from the top.
    case part(page: String, Int)
    /// The import's window: its page, a tab of the old browser, the + after the last one, a space's name and its place in the
    /// bottom bar, and the old browser's logo under it.
    case sheet, tab(Int), plus, heading(Int), mark(Int), badge
}

/// What of an actor moves.
public enum SetupValue: Hashable, Sendable {
    case x, y, width, height, scale, radius
    case red, green, blue
    /// How big it stands as it comes and goes, and how much of it is there.
    case grown, alpha
    /// A tile: its picture's size, 0 to 1 for its name beside it, and how far the pointer takes it.
    case picture, label, depth
    /// Pesto's window: 0 to 1 for its sidebar folded, 0 to 1 for the address in the sidebar, and where the sidebar's rows are.
    case folded, side, favorites, tabs
    /// The import's window: 0 to 1 for what only the old browser has and for Pesto's sidebar. A tab: its grey and its white.
    case old, sidebar, pill, paper

    /// A distance settles within a thirtieth of a point, the rest finer.
    var fine: Double {
        switch self {
        case .x, .y, .width, .height, .radius, .red, .green, .blue, .favorites, .tabs, .depth: return 0.03
        default: return 0.0006
        }
    }
}

/// Where an actor is to be, how it comes and how it goes.
public struct SetupPose: Equatable, Sendable {
    public var isOn = true
    public var values: [SetupValue: Double] = [:]
    /// Where it comes from when it isn't there yet, and where to it leaves.
    public var from: [SetupValue: Double] = [:]
    public var to: [SetupValue: Double] = [:]
    /// Seconds until it starts: on screen already, or coming in.
    public var wait = 0.0, first = 0.0
    public var response = 0.5, fade = 0.26
    /// Where one of them takes another time than the rest.
    public var responses: [SetupValue: Double] = [:]

    public init(_ values: [SetupValue: Double] = [:]) { self.values = values }

    static func off(to: [SetupValue: Double] = [.grown: 0.96], response: Double = 0.5, fade: Double = 0.17) -> SetupPose {
        var p = SetupPose()
        (p.isOn, p.to, p.response, p.fade) = (false, to, response, fade)
        return p
    }
}

/// Every actor on its springs. What is out of sight is put where it comes from, and never seen on its way there.
public struct SetupMotion: Sendable {
    private struct Actor: Sendable {
        var isOn = false
        var values: [SetupValue: SpringValue] = [:]
    }
    private var actors: [SetupActor: Actor] = [:]
    private var clock = 0.0

    public init() {}

    public func value(_ actor: SetupActor, _ key: SetupValue) -> Double {
        actors[actor]?.values[key]?.value ?? (key == .grown || key == .scale ? 1 : 0)
    }
    public func alpha(_ actor: SetupActor) -> Double { min(1, max(0, value(actor, .alpha))) }
    public func isSeen(_ actor: SetupActor) -> Bool { alpha(actor) >= 0.004 }
    /// Gone, and not about to come.
    public func isGone(_ actor: SetupActor) -> Bool { actors[actor].map { !$0.isOn && $0.values[.alpha]?.isMoving != true && !isSeen(actor) } ?? true }
    public mutating func forget(_ actor: SetupActor) { actors[actor] = nil }

    /// New poses for the actors named. `snap` puts them there at once.
    public mutating func put(_ poses: [SetupActor: SetupPose], snap: Bool = false) {
        for (id, pose) in poses { put(id, pose, snap) }
    }

    private mutating func put(_ id: SetupActor, _ pose: SetupPose, _ snap: Bool) {
        var actor = actors[id] ?? Actor()
        func send(_ key: SetupValue, _ to: Double, after wait: Double, _ response: Double) {
            guard actor.values[key] != nil else { return actor.values[key] = SpringValue(to) }
            actor.values[key]!.go(to: to, response: response, due: clock + wait)
        }
        if pose.isOn {
            let wait = actor.isOn ? pose.wait : pose.first
            var values = pose.values
            values[.grown] = values[.grown] ?? 1
            if snap || (!actor.isOn && (actor.values[.alpha]?.value ?? 0) < 0.02) {
                for (key, value) in values { actor.values[key] = SpringValue(snap ? value : pose.from[key] ?? value) }
                actor.values[.alpha] = SpringValue(snap ? 1 : 0)
            }
            for (key, value) in values { send(key, value, after: wait, pose.responses[key] ?? pose.response) }
            send(.alpha, 1, after: wait, pose.fade)
        } else if snap || actor.values[.alpha] == nil {
            actor.values[.alpha] = SpringValue(0)
        } else if actor.isOn {
            for (key, value) in pose.to { send(key, value, after: 0, pose.responses[key] ?? pose.response) }
            send(.alpha, 0, after: 0, pose.fade)
        }
        actor.isOn = pose.isOn
        actors[id] = actor
    }

    /// `dt` seconds on; false once nothing moves. `still` (Reduce motion) moves nothing and fades everything.
    @discardableResult
    public mutating func step(_ dt: Double, still: Bool = false) -> Bool {
        clock += dt
        var moving = false
        for id in actors.keys {
            for key in actors[id]!.values.keys where actors[id]!.values[key]!.isMoving {
                actors[id]!.values[key]!.step(dt, now: clock, still: still && key != .alpha, fine: key.fine)
                if actors[id]!.values[key]!.isMoving { moving = true }
            }
        }
        return moving
    }
}

// MARK: - A page's words and controls

extension SetupMotion {
    /// They come `first` seconds from now and the part's own delay on top of it, from `from` points below their place.
    public mutating func show(_ page: String, parts: [(index: Int, delay: Double)], from: Double, first: Double) {
        var poses: [SetupActor: SetupPose] = [:]
        for part in parts {
            var p = SetupPose([.y: 0])
            p.from = [.y: from]
            p.first = first + part.delay
            (p.response, p.fade) = (0.344, 0.344)
            poses[.part(page: page, part.index)] = p
        }
        put(poses)
    }
    public mutating func hide(_ page: String, parts: Int, to: Double) {
        var poses: [SetupActor: SetupPose] = [:]
        for i in 0..<parts { poses[.part(page: page, i)] = .off(to: [.y: to], response: 0.2, fade: 0.14) }
        put(poses)
    }
    public func isGone(_ page: String, parts: Int) -> Bool { (0..<parts).allSatisfy { isGone(.part(page: page, $0)) } }
    public mutating func forget(_ page: String, parts: Int) { for i in 0..<parts { forget(.part(page: page, i)) } }
}
