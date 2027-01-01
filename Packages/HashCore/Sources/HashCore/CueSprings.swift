import Foundation

/// The parts of something that moves, each on a spring of its own from where it stands on screen, and the cues still to come:
/// at that moment, that part goes to that place. Nothing jumps when it is sent elsewhere halfway.
public struct CueSprings<Part: Hashable & Sendable>: Equatable, Sendable {
    public struct Cue: Equatable, Sendable {
        /// Seconds from when it is sent.
        public let at: Double, part: Part, to: Double
        /// Without one it is there at once.
        public var response: Double?, damping = 1.0

        public init(at: Double, part: Part, to: Double, response: Double? = nil, damping: Double = 1) {
            (self.at, self.part, self.to, self.response, self.damping) = (at, part, to, response, damping)
        }
    }

    private var values: [Part: SpringValue] = [:]
    private var cues: [Cue] = []
    private var clock = 0.0

    public init() {}

    /// Nil until it was first sent somewhere.
    public subscript(_ part: Part) -> Double? { values[part]?.value }
    /// Where it stands in the end.
    public func end(_ part: Part) -> Double? { cues.last { $0.part == part }?.to ?? values[part]?.goal }
    public var isMoving: Bool { !cues.isEmpty || values.values.contains(where: \.isMoving) }
    /// When the last cue has come and every spring is as good as still.
    public func ends(after now: Double) -> Double { max(now, cues.last?.at ?? now) + 3 }

    public mutating func drop() { cues = [] }

    /// What a part still had to do gives way to its new cues. `rest` is where one starts that never moved.
    public mutating func send(_ new: [Cue], now: Double, rest: (Part) -> Double) {
        let parts = Set(new.map(\.part))
        for part in parts where values[part] == nil { values[part] = SpringValue(rest(part)) }
        advance(to: now)
        // One after another in time, and as written where they come together.
        cues = (cues.filter { !parts.contains($0.part) } + new.map { Cue(at: now + $0.at, part: $0.part, to: $0.to, response: $0.response, damping: $0.damping) })
            .enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
        advance(to: now)
    }

    /// Everything as it is at `now`, each cue in its own moment however long the last frame took.
    public mutating func advance(to now: Double) {
        while let cue = cues.first, cue.at <= now {
            cues.removeFirst()
            step(to: cue.at)
            if let response = cue.response {
                values[cue.part]?.go(to: cue.to, response: response, damping: cue.damping, due: cue.at)
            } else {
                values[cue.part] = SpringValue(cue.to)
            }
        }
        step(to: now)
    }

    private mutating func step(to now: Double) {
        let dt = now - clock
        guard dt > 0 else { return }
        clock = now
        for part in values.keys { values[part]?.step(dt, now: now) }
    }

    /// Everything in its place: the end, and all there is with Reduce Motion.
    public mutating func settle() {
        for cue in cues { values[cue.part] = SpringValue(cue.to) }
        cues = []
        for part in values.keys { values[part].map { values[part] = SpringValue($0.goal) } }
    }
}
