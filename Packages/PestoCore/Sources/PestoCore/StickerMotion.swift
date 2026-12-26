import Foundation

/// The little act each of the Add menu's stickers puts on when it is picked. Every part is on a spring from where it stands on
/// screen, so leaving halfway, coming back or a press turns it without a jump. An act is a list of cues: at that moment, that
/// part goes to that place.
public struct StickerMotion: Equatable, Sendable {
    public enum Part: Hashable, Sendable {
        /// The whole sticker: down, along, turned in degrees, its size and pressed flat (0 to 1).
        case y, x, turn, size, squash
        /// New Tab: turned over in degrees, the text cursor, the letter it stands before, and each letter.
        case flip, caret, caretAt, letter(Int)
        /// Split View: each side apart and turned, the right one shut over the left in degrees, and the lines of the page.
        case left, right, leftTurn, rightTurn, door, line(Int)
        /// Note: a page turning in degrees, a written line, and the ribbon's swing.
        case page(Int), writing(Int), ribbon
        /// Capture: the cross, the area it pulls out and the dashes going round it, the flash and the picture taken.
        case crossX, crossY, area, dashes, flash, photo
    }

    public static let letters = 8, lines = 5, pages = 3, writings = 14
    /// Where the area starts, and the cross stands at rest.
    public static let areaFrom = (x: 19.0, y: 13.5), areaTo = (x: 49.0, y: 32.5)

    struct Cue: Equatable, Sendable {
        let at: Double, part: Part, to: Double
        /// Without one it is there at once.
        var response: Double?, damping = 1.0
    }

    public let tile: AddPanelList.Tile
    private var values: [Part: SpringValue] = [:]
    private var cues: [Cue] = []
    private var clock = 0.0

    public init(_ tile: AddPanelList.Tile) { self.tile = tile }

    public subscript(_ part: Part) -> Double { values[part]?.value ?? rest(part) }
    public var isMoving: Bool { !cues.isEmpty || values.values.contains(where: \.isMoving) }
    /// When the last cue has come and every spring is as good as still.
    public func ends(after now: Double) -> Double { max(now, cues.last?.at ?? now) + 3 }

    func rest(_ part: Part) -> Double {
        switch part {
        case .size, .letter, .line, .writing, .area: return 1
        case .turn: return tile == .newTab ? -1.5 : 0
        case .crossX: return Self.areaTo.x
        case .crossY: return Self.areaTo.y
        default: return 0
        }
    }

    // MARK: Cues

    public mutating func press(_ down: Bool, now: Double) {
        send([Cue(at: 0, part: .squash, to: down ? 1 : 0, response: down ? 0.1 : 0.42, damping: down ? 1 : 0.32)], now: now)
    }

    public mutating func play(now: Double) {
        cues = []
        send(act, now: now)
    }

    /// Back to rest from wherever it is.
    public mutating func leave(now: Double) {
        cues = []
        var out: [Cue] = []
        func go(_ part: Part, _ to: Double, _ response: Double, _ damping: Double = 1, at: Double = 0) {
            out.append(Cue(at: at, part: part, to: to, response: response, damping: damping))
        }
        go(.y, 0, 0.34); go(.x, 0, 0.2); go(.size, 1, 0.34); go(.turn, rest(.turn), 0.4, 0.6)
        switch tile {
        case .newTab:
            for i in 0..<Self.letters { go(.letter(i), 1, 0.2, at: Double(i) * 0.012) }
            go(.caret, 0, 0.12)
            go(.flip, self[.flip] > 180 ? 360 : 0, 0.3)
        case .split:
            for part in [Part.left, .right, .leftTurn, .rightTurn, .door] { go(part, 0, 0.32) }
            for i in 0..<Self.lines { go(.line(i), 1, 0.25) }
        case .note:
            for i in 0..<Self.pages { go(.page(i), self[.page(i)] > 90 ? 180 : 0, 0.25) }
            for i in 0..<Self.writings { go(.writing(i), 1, 0.25, at: 0.08) }
            go(.ribbon, 0, 0.5, 0.3)
        case .capture:
            go(.crossX, rest(.crossX), 0.3); go(.crossY, rest(.crossY), 0.3); go(.area, 1, 0.15); go(.photo, 0, 0.26); go(.flash, 0, 0.2)
        }
        send(out, now: now)
    }

    var act: [Cue] {
        var out: [Cue] = []
        func set(_ at: Double, _ part: Part, _ to: Double) { out.append(Cue(at: at, part: part, to: to)) }
        func go(_ at: Double, _ part: Part, _ to: Double, _ response: Double, _ damping: Double = 1) {
            out.append(Cue(at: at, part: part, to: to, response: response, damping: damping))
        }
        switch tile {
        // The strip leaps, turns over once like a board and lands empty; the address types itself and each letter kicks it.
        case .newTab:
            go(0, .y, -7, 0.24, 0.7); go(0, .size, 1.1, 0.24)
            set(0, .flip, 0); go(0, .flip, 360, 0.56, 0.85)
            set(0.14, .caretAt, 0); set(0.2, .caret, 1); go(0.3, .y, -2.5, 0.34, 0.42)
            for i in 0..<Self.letters {
                let t = 0.42 + Double(i) * 0.062, odd = i % 2 == 1
                set(0.14, .letter(i), 0); go(t, .letter(i), 1, 0.24, 0.42); go(t, .caretAt, Double(i + 1), 0.09)
                go(t, .turn, odd ? -4.6 : 1.4, 0.13, 0.5); go(t, .x, odd ? 1 : -1, 0.12, 0.5)
            }
            go(0.95, .turn, -4, 0.42, 0.3); go(0.95, .x, 0, 0.3, 0.5); go(0.93, .size, 1.17, 0.1); go(1.02, .size, 1.08, 0.4, 0.32)
            go(1.25, .caret, 0, 0.08); go(1.45, .caret, 1, 0.08); go(1.65, .caret, 0, 0.12)
        // The right side swings shut over the page and is flung open; both sides fly apart and are pulled back.
        case .split:
            go(0, .y, -3, 0.3, 0.6); go(0, .size, 1.06, 0.3); go(0, .door, 176, 0.26); go(0.1, .turn, -5, 0.2, 0.6)
            go(0.25, .door, 0, 0.3, 0.8); go(0.28, .size, 1.12, 0.14); go(0.34, .turn, 0, 0.4, 0.4)
            go(0.36, .left, -5.5, 0.2, 0.6); go(0.36, .right, 5.5, 0.2, 0.6); go(0.36, .leftTurn, -11, 0.22, 0.6); go(0.36, .rightTurn, 11, 0.22, 0.6)
            go(0.56, .size, 1.06, 0.36, 0.4); go(0.56, .left, -1.6, 0.4, 0.32); go(0.56, .right, 1.6, 0.4, 0.32)
            go(0.56, .leftTurn, 0, 0.42, 0.34); go(0.56, .rightTurn, 0, 0.42, 0.34)
            for i in 0..<Self.lines { set(0.24, .line(i), 0); go(0.5 + Double(i) * 0.07, .line(i), 1, 0.32, 0.6) }
        // Three pages turn, one after another; the ribbon swings and both pages fill with writing.
        case .note:
            go(0, .y, -5.5, 0.26, 0.55); go(0, .size, 1.1, 0.3); go(0, .turn, -7, 0.24, 0.6); go(0, .ribbon, 26, 0.16)
            go(0.2, .ribbon, 0, 0.5, 0.16); go(0.3, .turn, 4, 0.3, 0.6); go(0.62, .y, -2.5, 0.4, 0.4); go(0.62, .turn, -3, 0.5, 0.32)
            for i in 0..<Self.pages { set(Double(i) * 0.13, .page(i), 0); go(0.01 + Double(i) * 0.13, .page(i), 180, 0.5, 0.95) }
            for i in 0..<Self.writings { set(i < Self.writings / 2 ? 0.3 : 0.06, .writing(i), 0); go(0.56 + Double(i) * 0.045, .writing(i), 1, 0.26, 0.7) }
        // The cross runs back to the corner and pulls a new area out; a flash, and the picture jumps out of the frame.
        case .capture:
            go(0, .y, -2.5, 0.3, 0.6); go(0, .size, 1.06, 0.3); go(0, .area, 0, 0.1)
            go(0, .crossX, Self.areaFrom.x, 0.24); go(0, .crossY, Self.areaFrom.y, 0.2)
            set(0.27, .area, 1); go(0.27, .crossX, Self.areaTo.x, 0.42, 0.6); go(0.32, .crossY, Self.areaTo.y, 0.42, 0.6)
            set(0.27, .dashes, 0); go(0.27, .dashes, 56, 1.5)
            set(0.7, .flash, 0.85); go(0.72, .flash, 0, 0.42); go(0.68, .size, 0.93, 0.1); go(0.78, .size, 1.08, 0.4, 0.34)
            go(0.74, .photo, 1, 0.5, 0.42); go(0.74, .turn, -3, 0.5, 0.4)
        }
        return out
    }

    // MARK: Time

    private mutating func send(_ new: [Cue], now: Double) {
        advance(to: now)
        // One after another in time, and as written where they come together.
        cues = (cues + new.map { Cue(at: now + $0.at, part: $0.part, to: $0.to, response: $0.response, damping: $0.damping) })
            .enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
        advance(to: now)
    }

    /// Everything as it is at `now`, each cue in its own moment however long the last frame took.
    public mutating func advance(to now: Double) {
        while let cue = cues.first, cue.at <= now {
            cues.removeFirst()
            step(to: cue.at)
            if let response = cue.response {
                var value = values[cue.part] ?? SpringValue(rest(cue.part))
                value.go(to: cue.to, response: response, damping: cue.damping, due: cue.at)
                values[cue.part] = value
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
