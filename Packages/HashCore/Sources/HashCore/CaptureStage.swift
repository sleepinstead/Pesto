import CoreGraphics
import Foundation

/// Everything Capture moves over the page: the frame on it, the grey around the frame, the picture that jumps out of its place
/// and flies on, and the surface at the bottom that turns from the stickers into the buttons. In the page's points from its top
/// left, each part on a spring from where it shows (`CueSprings`), so any step can be taken back halfway.
public struct CaptureStage: Equatable, Sendable {
    /// What the surface at the bottom holds.
    public enum Face: String, CaseIterable, Sendable { case pick, hint, working, done }

    public enum Part: Hashable, Sendable {
        /// The frame's edges, whether it shows, the grey around it, and its size beside it.
        case left, top, right, bottom, frame, veil, chip
        /// The picture taken: its middle, its size against the page's, its turn in degrees, how flat it is pressed, its white edge
        /// in points, whether it shows, and the flash on it.
        case x, y, scale, turn, squash, edge, photo, flash
        /// Full Page: the long page going by under it, how far it is down, and each screen that jumps off it.
        case plane, scroll, tileX(Int), tileY(Int), tileScale(Int), tileTurn(Int), tile(Int), tileFlash(Int)
        /// The surface: whether it shows, its measures, how far it is below its place, its size and what is in it.
        case surface, width, height, drop, grow, face(Face), item(Face, Int)

        /// All that is left with Reduce Motion.
        var fades: Bool {
            switch self {
            case .frame, .veil, .chip, .photo, .flash, .plane, .tile, .tileFlash, .surface, .face: return true
            default: return false
            }
        }
    }

    typealias Cue = CueSprings<Part>.Cue

    public let page: CGSize
    /// Reduce Motion: everything is in its place at once, and comes and goes by fading.
    public var still = false
    /// The picture's size where it was taken.
    public private(set) var picture = CGSize.zero
    /// Where it came from, for the way back, and where it hangs now.
    public private(set) var home = Spot(), spot = Spot()
    /// The heights of Full Page's pieces, one under the other in the picture.
    public private(set) var pieces: [CGFloat] = []
    /// The place the frame is on its way to.
    public private(set) var framed = CGRect.zero
    private var springs = CueSprings<Part>()

    public struct Spot: Equatable, Sendable {
        public var x = 0.0, y = 0.0, scale = 1.0, turn = 0.0
    }

    public init(page: CGSize) { self.page = page }

    public subscript(_ part: Part) -> Double { springs[part] ?? rest(part) }
    public func end(_ part: Part) -> Double { springs.end(part) ?? rest(part) }
    public var isMoving: Bool { springs.isMoving }
    public func ends(after now: Double) -> Double { springs.ends(after: now) }
    public mutating func advance(to now: Double) { springs.advance(to: now) }

    private func rest(_ part: Part) -> Double {
        switch part {
        case .scale, .grow, .item, .tileScale: return 1
        default: return 0
        }
    }

    // MARK: Cues

    private struct Score {
        var cues: [Cue] = []
        mutating func set(_ at: Double, _ part: Part, _ to: Double) { cues.append(Cue(at: at, part: part, to: to)) }
        mutating func go(_ at: Double, _ part: Part, _ to: Double, _ response: Double, _ damping: Double = 1) {
            cues.append(Cue(at: at, part: part, to: to, response: response, damping: damping))
        }

        mutating func appear(at t: Double, _ home: Spot, flash: Double) {
            set(t, .x, home.x); set(t, .y, home.y); set(t, .scale, home.scale); set(t, .turn, home.turn)
            set(t, .edge, 0); set(t, .squash, 0); set(t, .photo, 1)
            set(t, .flash, flash); go(t + 0.03, .flash, 0, 0.44)
        }

        mutating func land(at t: Double, _ spot: Spot) {
            go(t, .scale, spot.scale, 0.42, 0.7); go(t, .x, spot.x, 0.44, 0.72); go(t, .y, spot.y, 0.38, 0.62)
            go(t, .turn, spot.turn * -4, 0.2); go(t + 0.16, .turn, spot.turn, 0.5, 0.4)
            go(t, .edge, 8, 0.3, 0.6)
            go(t + 0.3, .squash, 0.045, 0.1); go(t + 0.39, .squash, 0, 0.36, 0.32)
        }
    }

    /// `leaves`: with Reduce Motion it fades where it stands.
    private mutating func play(_ now: Double, leaves: Bool = false, _ score: (inout Score) -> Void) {
        var s = Score()
        score(&s)
        if still {
            var last: [Part: Cue] = [:]
            for cue in s.cues.sorted(by: { $0.at < $1.at }) { last[cue.part] = cue }
            s.cues = last.values.filter { $0.part.fades || !leaves }.map { Cue(at: 0, part: $0.part, to: $0.to, response: $0.part.fades ? 0.2 : nil) }
        }
        springs.send(s.cues, now: now, rest: rest)
    }

    // MARK: The frame

    /// Its corners, and the white line round what will be taken.
    public static let corner = 8.0, line = 2.5
    /// How far inside the page's edges Visible Page's frame stands.
    static let inset = 5.5

    /// Puts the frame round something else. Every edge is a spring of its own and those that run ahead are quicker, so it
    /// stretches on its way. One that wasn't there only appears.
    public mutating func aim(at rect: CGRect, now: Double, response: Double = 0.3, damping: Double = 0.66) {
        springs.advance(to: now)
        framed = rect
        let shows = self[.frame] > 0.05, was = [self[.left], self[.top], self[.right], self[.bottom]]
        play(now) { s in
            let edges: [(Part, CGFloat)] = [(.left, rect.minX), (.top, rect.minY), (.right, rect.maxX), (.bottom, rect.maxY)]
            for (i, (part, to)) in edges.enumerated() {
                guard shows else { s.set(0, part, to); continue }
                let ahead = i < 2 ? to < was[i] : to > was[i]
                s.go(0, part, to, response * (ahead ? 0.74 : 1.2), damping)
            }
            s.go(0, .frame, 1, 0.12); s.go(0, .veil, 1, 0.16)
        }
    }

    /// While an area is drawn the frame is with the pointer, and its size beside it.
    public mutating func drag(to rect: CGRect, now: Double) {
        framed = rect
        let shows = self[.frame] > 0.05
        play(now) { s in
            for (part, to) in [(Part.left, rect.minX), (.top, rect.minY), (.right, rect.maxX), (.bottom, rect.maxY)] {
                if shows { s.go(0, part, to, 0.07) } else { s.set(0, part, to) }
            }
            s.go(0, .frame, 1, 0.08); s.go(0, .veil, 1, 0.16); s.go(0, .chip, 1, 0.14)
        }
    }

    /// Nothing to take there. The page stays grey.
    public mutating func lose(now: Double) {
        play(now) { s in s.go(0, .frame, 0, 0.12); s.go(0, .chip, 0, 0.1); s.go(0, .veil, 1, 0.16) }
    }

    /// What a sticker would take, while the pointer is on it: an area pulled out of its corner, the page as it is, or the page
    /// going on under its edge.
    public mutating func preview(_ mode: CaptureMode, now: Double) {
        let w = page.width, h = page.height
        switch mode {
        case .area:
            let to = CGRect(x: w * 0.2, y: h * 0.16, width: w * 0.5, height: h * 0.4)
            aim(at: CGRect(x: to.minX, y: to.minY, width: w * 0.12, height: h * 0.1), now: now, response: 0.26, damping: 0.62)
            framed = to
            play(now) { s in s.go(0.3, .right, to.maxX, 0.42, 0.6); s.go(0.34, .bottom, to.maxY, 0.42, 0.6) }
        case .page:
            aim(at: CGRect(origin: .zero, size: page).insetBy(dx: Self.inset, dy: Self.inset), now: now, damping: 0.56)
        case .full:
            aim(at: CGRect(x: Self.inset, y: Self.inset, width: w - 2 * Self.inset, height: h + 50), now: now, response: 0.32, damping: 0.6)
        }
    }

    public static func size(_ size: CGSize) -> String { "\(Int(size.width.rounded())) × \(Int(size.height.rounded()))" }

    // MARK: The picture

    /// Where it hangs over a bar `bar` high: in the middle of what is free, never bigger than the page, one that fills the page
    /// smaller, a small one as it is.
    public static func spot(for picture: CGSize, whole: Bool, bar: CGFloat, in page: CGSize) -> Spot {
        let free = max(80, page.height - CaptureBar.bottom - bar - 60)
        let width = max(page.width * 0.59, min(560, page.width - 60)), height = free * (whole ? 0.868 : 0.73)
        guard picture.width > 0, picture.height > 0 else { return Spot(x: page.width / 2, y: free / 2) }
        let most = whole || max(picture.width, picture.height) < 240 ? 1 : 0.74
        return Spot(x: page.width / 2, y: free / 2 + (whole ? 4 : 0), scale: min(most, width / picture.width, height / picture.height), turn: whole ? 2.2 : -3)
    }

    /// The picture starts exactly where it was on the page, flashes, and is thrown to its place: sideways and up have springs of
    /// their own, so it flies in a curve, tips over and comes down flat.
    public mutating func take(_ rect: CGRect, bar: CGFloat, now: Double) {
        picture = rect.size
        pieces = []
        home = Spot(x: rect.midX, y: rect.midY)
        spot = Self.spot(for: rect.size, whole: false, bar: bar, in: page)
        let whole = rect.size == page
        // Visible Page: the frame opens to the page's edges first.
        if whole { aim(at: rect, now: now, response: 0.22, damping: 0.8) }
        let home = home, spot = spot
        play(now) { s in
            let t = whole ? 0.2 : 0
            s.appear(at: t, home, flash: 0.95)
            s.land(at: t + 0.12, spot)
            s.go(0, .veil, 1, 0.14); s.go(0, .chip, 0, 0.1); s.go(t + 0.1, .frame, 0, 0.08)
        }
    }

    // MARK: Full Page

    /// The parts of a long page its picture is put together from on screen, in the page's own points: all of it cut in screens,
    /// or its beginning, middle and end where the whole would be a thread. What is copied and saved is always all of it.
    public static func pieces(of document: CGSize, screen: CGSize) -> [CGRect] {
        guard document.width > 0, document.height > 0, screen.width > 0 else { return [] }
        let unit = document.width / screen.width, screens = document.height / (screen.height * unit)
        let most = max(3.2 * document.width, 2 * screen.height * unit)
        if document.height <= most {
            let count = min(3, max(1, Int((screens - 0.15).rounded(.up)))), height = document.height / CGFloat(count)
            return (0..<count).map { CGRect(x: 0, y: CGFloat($0) * height, width: document.width, height: height) }
        }
        let height = most / 3
        return [0, (document.height - height) / 2, document.height - height].map { CGRect(x: 0, y: $0, width: document.width, height: height) }
    }

    /// Each screen jumps off the page as it goes by, and they snap into one long picture, which is thrown like any other.
    /// `heights` are the pieces' on this page.
    public mutating func takeFull(_ heights: [CGFloat], bar: CGFloat, now: Double) {
        let all = heights.reduce(0, +)
        picture = CGSize(width: page.width, height: all)
        pieces = heights
        spot = Self.spot(for: picture, whole: true, bar: bar, in: page)
        home = Spot(x: spot.x, y: spot.y - 12, scale: spot.scale)
        let small = spot.scale, first = home.y - all * small / 2, mid = page.height / 2
        let whole = still ? 0 : Self.fullTime(heights.count)
        aim(at: CGRect(origin: .zero, size: page), now: now, response: 0.2, damping: 0.9)
        let home = home, spot = spot, page = page
        play(now) { s in
            s.go(0, .veil, 1, 0.12); s.go(0, .chip, 0, 0.1); s.go(0.2, .frame, 0, 0.1)
            s.set(0, .scroll, 0); s.go(0, .plane, 1, 0.12)
            var above: CGFloat = 0
            for (i, height) in heights.enumerated() {
                let t = 0.24 + Double(i) * 0.46, y = first + (above + height / 2) * small
                if i > 0 { s.go(t - 0.18, .scroll, above + height / 2 - mid, 0.24) }
                s.set(t, .tileX(i), spot.x); s.set(t, .tileY(i), mid); s.set(t, .tileScale(i), 1); s.set(t, .tileTurn(i), 0)
                s.set(t, .tile(i), 1); s.set(t, .tileFlash(i), 0.9); s.go(t + 0.02, .tileFlash(i), 0, 0.36)
                let out = page.width * [0.2, -0.22, 0.18][i % 3]
                s.go(t + 0.05, .tileScale(i), small * 1.25, 0.3); s.go(t + 0.05, .tileX(i), spot.x + out, 0.3)
                s.go(t + 0.05, .tileY(i), y - 40, 0.34); s.go(t + 0.05, .tileTurn(i), [-13, 11, -9][i % 3], 0.24)
                s.go(t + 0.3, .tileX(i), spot.x, 0.3, 0.56); s.go(t + 0.3, .tileY(i), y, 0.28, 0.56)
                s.go(t + 0.3, .tileScale(i), small, 0.28, 0.6); s.go(t + 0.3, .tileTurn(i), 0, 0.3, 0.5)
                s.set(whole + 0.03, .tile(i), 0)
                above += height
            }
            s.go(whole, .plane, 0, 0.3)
            s.appear(at: whole, home, flash: 0.5)
            s.land(at: whole + 0.12, spot)
        }
    }

    /// When so many screens have come together.
    public static func fullTime(_ count: Int) -> Double { count == 0 ? 0 : 0.24 + Double(count - 1) * 0.46 + 0.79 }

    // MARK: On its way

    /// How long until the picture is where it goes: then the toast comes, or the downloads button takes it.
    public static func arrival(_ action: CaptureBar.Action) -> Double { action == .save ? 0.5 : 0.34 }

    /// The picture leaves with what was chosen, to `target`, and the page has its colours back.
    public mutating func send(_ action: CaptureBar.Action, to target: CGPoint, now: Double) {
        springs.advance(to: now)
        let at = Spot(x: self[.x], y: self[.y], scale: self[.scale], turn: self[.turn])
        clear(now)
        play(now, leaves: true) { s in
            switch action {
            case .copy:
                s.go(0, .scale, at.scale * 1.08, 0.1); s.go(0, .turn, -7, 0.12)
                s.go(0.12, .x, target.x, 0.34); s.go(0.12, .y, target.y, 0.3); s.go(0.12, .scale, at.scale * 0.1, 0.3); s.go(0.12, .turn, 16, 0.28)
                s.go(0.36, .photo, 0, 0.06)
            case .save:
                s.go(0, .y, at.y - 70, 0.2); s.go(0.17, .y, target.y, 0.26); s.go(0, .x, at.x - 60, 0.3); s.go(0.17, .x, target.x, 0.3)
                s.go(0.1, .scale, at.scale * 0.07, 0.34); s.go(0, .turn, 40, 0.3); s.go(0.17, .turn, -170, 0.34)
                s.go(0.48, .photo, 0, 0.05)
            case .message:
                s.go(0, .x, at.x - 54, 0.2); s.go(0, .turn, -13, 0.2); s.go(0, .scale, at.scale * 0.9, 0.2)
                s.go(0.2, .x, target.x, 0.42); s.go(0.2, .y, target.y, 0.46); s.go(0.2, .turn, 38, 0.4); s.go(0.2, .scale, at.scale * 0.5, 0.4)
                s.go(0.62, .photo, 0, 0.05)
            case .edit, .retake: break
            }
        }
    }

    /// Everything goes where it stands, the picture with it unless it is sent on.
    public mutating func close(now: Double) {
        clear(now)
        play(now, leaves: true) { $0.go(0, .photo, 0, 0.12) }
    }

    private mutating func clear(_ now: Double) {
        let tiles = pieces.indices
        play(now, leaves: true) { s in
            s.go(0.1, .veil, 0, 0.22); s.go(0, .frame, 0, 0.1); s.go(0, .chip, 0, 0.1); s.go(0, .plane, 0, 0.2)
            for i in tiles { s.go(0, .tile(i), 0, 0.12) }
        }
        show(nil, now: now)
    }

    /// Retake: the picture goes back into the page.
    public mutating func putBack(now: Double) {
        let home = home, tiles = pieces.indices
        play(now, leaves: true) { s in
            s.go(0, .x, home.x, 0.34, 0.84); s.go(0, .y, home.y, 0.34, 0.84); s.go(0, .scale, home.scale, 0.34, 0.9)
            s.go(0, .turn, 0, 0.26); s.go(0, .edge, 0, 0.2); s.go(0, .squash, 0, 0.2); s.go(0.3, .photo, 0, 0.12); s.go(0, .flash, 0, 0.1)
            s.go(0, .plane, 0, 0.2); s.go(0, .frame, 0, 0.1); s.go(0.24, .veil, 0, 0.3)
            for i in tiles { s.go(0, .tile(i), 0, 0.12) }
        }
    }

    /// A new area is drawn over it.
    public mutating func dropPicture(now: Double) {
        let tiles = pieces.indices
        play(now, leaves: true) { s in
            s.go(0, .photo, 0, 0.12); s.go(0, .plane, 0, 0.12)
            for i in tiles { s.go(0, .tile(i), 0, 0.12) }
        }
    }

    /// Where the picture hangs now, for a press on it.
    public var hanging: CGRect {
        let w = picture.width * self[.scale], h = picture.height * self[.scale]
        return CGRect(x: self[.x] - w / 2, y: self[.y] - h / 2, width: w, height: h).insetBy(dx: -self[.edge], dy: -self[.edge])
    }

    /// Whether the picture is there to be sent on: Full Page's comes together first.
    public var isWhole: Bool { self[.photo] > 0.5 }
    /// Chosen before the screens came together: the picture is there at once.
    public mutating func makeWhole(now: Double) {
        guard !isWhole else { return }
        let spot = spot, tiles = pieces.indices
        play(now) { s in
            s.set(0, .x, spot.x); s.set(0, .y, spot.y); s.set(0, .scale, spot.scale); s.set(0, .turn, spot.turn); s.set(0, .edge, 8)
            s.set(0, .squash, 0); s.set(0, .flash, 0); s.set(0, .photo, 1)
            for i in tiles { s.set(0, .tile(i), 0) }
        }
    }

    // MARK: The surface

    /// One surface that changes its size: its old words leave before the new ones come, one after another.
    public mutating func show(_ face: Face?, size: CGSize = .zero, items: Int = 0, at t: Double = 0, now: Double) {
        springs.advance(to: now)
        let hidden = end(.surface) < 0.5
        play(now, leaves: face == nil) { s in
            for other in Face.allCases where other != face { s.go(t, .face(other), 0, 0.12) }
            guard let face else {
                s.go(0, .surface, 0, 0.14); s.go(0, .grow, 0.9, 0.2)
                return
            }
            if hidden {
                s.set(t, .width, size.width * 0.8); s.set(t, .height, size.height * 0.8); s.set(t, .grow, 0.96); s.set(t, .drop, 30)
            }
            s.go(t, .drop, 0, 0.42, 0.66); s.go(t, .surface, 1, 0.14); s.go(t, .grow, 1, 0.28)
            s.go(t, .width, size.width, 0.38, 0.74); s.go(t + 0.02, .height, size.height, 0.42, 0.7); s.go(t + 0.07, .face(face), 1, 0.16)
            for i in 0..<items { s.set(t, .item(face, i), 0); s.go(t + 0.07 + Double(i) * 0.04, .item(face, i), 1, 0.38, 0.56) }
        }
    }

    public var surface: CGRect {
        let w = max(1, self[.width]), h = max(1, self[.height])
        return CGRect(x: (page.width - w) / 2, y: page.height - CaptureBar.bottom - h + self[.drop], width: w, height: h)
    }
}
