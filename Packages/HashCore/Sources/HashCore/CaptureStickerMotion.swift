import Foundation

/// The act each of Capture's three stickers puts on when it is picked, on springs from where it stands on screen (`CueSprings`).
/// Its picture is 96 × 70 points.
public struct CaptureStickerMotion: Equatable, Sendable {
    public enum Part: Hashable, Sendable {
        /// The whole sticker: down, turned in degrees and pressed flat (0 to 1).
        case y, turn, squash
        /// Selected Area: how far the cross is round the picture (0 to 1), and the piece it cuts out: turned over in degrees, up,
        /// its size and turn, and its white edge.
        case round, flip, pieceY, pieceSize, pieceTurn, pieceEdge
        /// Visible Page: the lids shut (0 to 1), the flash, and the photo thrown out: how far, its turn and whether it shows.
        case lids, flash, photo, photoTurn, photoShows
        /// Full Page: how far the page is out of its slot (0 to 1), and how it sways in degrees.
        case length, sway
    }

    typealias Cue = CueSprings<Part>.Cue
    public let mode: CaptureMode
    private var springs = CueSprings<Part>()

    public init(_ mode: CaptureMode) { self.mode = mode }

    public subscript(_ part: Part) -> Double { springs[part] ?? rest(part) }
    public var isMoving: Bool { springs.isMoving }
    public func ends(after now: Double) -> Double { springs.ends(after: now) }

    func rest(_ part: Part) -> Double {
        switch part {
        case .pieceSize: return 1
        case .turn: return mode == .area ? -2 : mode == .page ? 1.5 : -1
        default: return 0
        }
    }

    // MARK: Cues

    public mutating func press(_ down: Bool, now: Double) {
        springs.send([Cue(at: 0, part: .squash, to: down ? 0.14 : 0, response: down ? 0.1 : 0.42, damping: down ? 1 : 0.32)], now: now, rest: rest)
    }

    public mutating func play(now: Double) {
        springs.drop()
        springs.send(act, now: now, rest: rest)
    }

    /// Back to rest from wherever it is.
    public mutating func leave(now: Double) {
        springs.drop()
        var out: [Cue] = []
        func go(_ part: Part, _ to: Double, _ response: Double, _ damping: Double = 1, at: Double = 0) {
            out.append(Cue(at: at, part: part, to: to, response: response, damping: damping))
        }
        go(.y, 0, 0.34); go(.turn, rest(.turn), 0.4, 0.6); go(.squash, 0, 0.3)
        switch mode {
        case .area:
            go(.round, 0, 0.3); go(.flip, self[.flip] > 180 ? 360 : 0, 0.3)
            go(.pieceY, 0, 0.32); go(.pieceSize, 1, 0.3); go(.pieceTurn, 0, 0.3); go(.pieceEdge, 0, 0.2)
        case .page:
            go(.lids, 0, 0.2); go(.flash, 0, 0.2); go(.photo, 0, 0.26); go(.photoTurn, 0, 0.26); go(.photoShows, 0, 0.1, at: 0.1)
        case .full:
            go(.length, 0, 0.3, 0.8); go(.sway, 0, 0.3)
        }
        springs.send(out, now: now, rest: rest)
    }

    var act: [Cue] {
        var out: [Cue] = []
        func set(_ at: Double, _ part: Part, _ to: Double) { out.append(Cue(at: at, part: part, to: to)) }
        func go(_ at: Double, _ part: Part, _ to: Double, _ response: Double, _ damping: Double = 1) {
            out.append(Cue(at: at, part: part, to: to, response: response, damping: damping))
        }
        switch mode {
        // The cross runs once around the picture; the piece is out, turns over in the air and falls back into its hole.
        case .area:
            go(0, .y, -3, 0.3, 0.6); go(0, .turn, 3, 0.3, 0.5)
            set(0, .round, 0)
            for i in 1...16 { go(Double(i) * 0.026, .round, Double(i) / 16, 0.06) }
            set(0, .flip, 0); go(0.46, .flip, 360, 0.52, 0.95)
            go(0.44, .pieceEdge, 1, 0.1); go(0.98, .pieceEdge, 0, 0.16)
            go(0.44, .pieceY, -40, 0.26, 0.7); go(0.82, .pieceY, 0, 0.24, 0.8)
            go(0.44, .pieceSize, 1.36, 0.24); go(0.82, .pieceSize, 1, 0.26, 0.7)
            go(0.44, .pieceTurn, -20, 0.24); go(0.70, .pieceTurn, 10, 0.24); go(0.86, .pieceTurn, 0, 0.3, 0.5)
            go(0.98, .squash, 0.15, 0.07); go(1.05, .squash, 0, 0.42, 0.26)
            go(0.98, .turn, -6, 0.1); go(1.08, .turn, 0, 0.5, 0.24)
            go(0.98, .y, 3, 0.08); go(1.06, .y, -2, 0.42, 0.32)
        // The window blinks twice and throws a picture out behind it.
        case .page:
            go(0, .y, -3, 0.24, 0.6)
            go(0, .lids, 1, 0.11); go(0.12, .lids, 0, 0.16); go(0.32, .lids, 1.04, 0.1); go(0.45, .lids, 0, 0.2, 0.7)
            go(0.32, .squash, 0.17, 0.1); go(0.45, .squash, -0.12, 0.1); go(0.53, .squash, 0, 0.44, 0.28)
            set(0.45, .flash, 0.95); go(0.47, .flash, 0, 0.34)
            go(0.45, .y, 5, 0.08); go(0.54, .y, -2, 0.4, 0.34)
            go(0.45, .turn, -6, 0.12); go(0.56, .turn, 0, 0.46, 0.26)
            set(0.44, .photoShows, 0); set(0.46, .photoShows, 1)
            set(0.46, .photo, 0); go(0.46, .photo, 1.24, 0.27, 0.8); go(0.72, .photo, 0.92, 0.42, 0.46)
            set(0.46, .photoTurn, -40); go(0.46, .photoTurn, 372, 0.54, 0.74)
        // It crouches, the page shoots up out of the slot, sways like a ribbon and is pulled back in.
        case .full:
            go(0, .squash, 0.2, 0.1); go(0.12, .squash, -0.16, 0.1); go(0.2, .squash, 0, 0.4, 0.3)
            go(0.12, .length, 1, 0.3, 0.52); go(1.24, .length, -0.12, 0.24); go(1.36, .length, 0, 0.4, 0.4)
            go(0.12, .sway, 17, 0.2); go(0.3, .sway, -13, 0.26, 0.5); go(0.52, .sway, 0, 0.62, 0.1)
            go(0.12, .y, -3, 0.3, 0.5); go(1.34, .y, 2, 0.08); go(1.42, .y, -1, 0.4, 0.4)
            go(1.34, .squash, 0.16, 0.07); go(1.41, .squash, 0, 0.44, 0.26)
            go(1.34, .turn, 5, 0.1); go(1.44, .turn, 0, 0.5, 0.24)
        }
        return out
    }

    // MARK: Time

    public mutating func advance(to now: Double) { springs.advance(to: now) }
    /// Everything in its place: the end, and all there is with Reduce Motion.
    public mutating func settle() { springs.settle() }

    /// Where the cross stands, `round` of the way about the frame it cuts along: from its bottom right corner, against the clock.
    public static func cross(_ round: Double) -> CGPoint {
        let u = min(max(round, 0), 1) * 168
        if u < 48 { return CGPoint(x: 72 - u, y: 53) }
        if u < 84 { return CGPoint(x: 24, y: 53 - (u - 48)) }
        if u < 132 { return CGPoint(x: 24 + u - 84, y: 17) }
        return CGPoint(x: 72, y: 17 + u - 132)
    }
}
