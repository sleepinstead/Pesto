import CoreGraphics
import Foundation

/// The pictures on dialogs, buttons and toasts: lines on a 24 pt square (y down), drawn at any size.
public struct LineGlyph: Equatable, Sendable {
    public struct Piece: Equatable, Sendable {
        /// An SVG path.
        public let path: String
        /// Its line's width, nil for the glyph's.
        public let width: Double?
        /// Less than 1 for what is missing.
        public let alpha: Double
        /// Turned about its middle, clockwise.
        public let degrees: Double
        init(_ path: String, width: Double? = nil, alpha: Double = 1, degrees: Double = 0) {
            (self.path, self.width, self.alpha, self.degrees) = (path, width, alpha, degrees)
        }
        public var outline: CGPath {
            let path = SVGPath.path(path), box = path.boundingBoxOfPath
            guard degrees != 0 else { return path }
            var turn = CGAffineTransform(translationX: box.midX, y: box.midY).rotated(by: degrees * .pi / 180).translatedBy(x: -box.midX, y: -box.midY)
            return path.copy(using: &turn) ?? path
        }
    }

    public static let side = 24.0
    public let pieces: [Piece]
    /// Struck through: it didn't work, or can't be done here.
    public let isCrossed: Bool

    init(_ pieces: Piece..., crossed: Bool = false) { (self.pieces, isCrossed) = (pieces, crossed) }
    private init(pieces: [Piece], crossed: Bool) { (self.pieces, isCrossed) = (pieces, crossed) }

    /// The stroke through a crossed glyph, and how wide a gap it cuts in the lines under it.
    public static let cross = Piece("M4.5 4.5 19.5 19.5")
    public static let crossGap = 5.5

    /// The same picture, struck through.
    public var crossed: LineGlyph { LineGlyph(pieces: pieces, crossed: true) }
}

extension LineGlyph {
    // Copying and saving.
    public static let link = LineGlyph(Piece("M10 14a4 4 0 0 0 6 0l2.5-2.5a4 4 0 0 0-5.7-5.7L12 6.5"), Piece("M14 10a4 4 0 0 0-6 0l-2.5 2.5a4 4 0 0 0 5.7 5.7l.8-.7"))
    public static let markdown = LineGlyph(Piece("M4 16V8l4 4.5L12 8v8"), Piece("M17.5 8v8M15 13.5l2.5 2.5 2.5-2.5"))
    public static let quote = LineGlyph(Piece("M10 12.5H5.5V8H10v4.5c0 2-1.2 3.2-3 3.5"), Piece("M18.5 12.5H14V8h4.5v4.5c0 2-1.2 3.2-3 3.5"))
    public static let links = LineGlyph(Piece("M5 7h.01M9 7h10"), Piece("M5 12h.01M9 12h10"), Piece("M5 17h.01M9 17h7"))
    public static let folder = LineGlyph(Piece("M4 7a2 2 0 0 1 2-2h3.5l2 2.5H18a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"))
    public static let splitView = LineGlyph(Piece("M11 6H5v12h6z"), Piece("M13 6h6v12h-6z"))
    public static let copied = LineGlyph(Piece("M9 9h10v10H9z"), Piece("M15 5H5v10"))
    public static let capture = LineGlyph(Piece("M4.5 8V6.5a2 2 0 0 1 2-2H8M16 4.5h1.5a2 2 0 0 1 2 2V8M19.5 16v1.5a2 2 0 0 1-2 2H16M8 19.5H6.5a2 2 0 0 1-2-2V16"),
                                          Piece("M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z"))
    public static let message = LineGlyph(Piece("M12 5c4.4 0 8 2.7 8 6.2s-3.6 6.2-8 6.2c-.8 0-1.5-.1-2.2-.2L6 19.5l.6-3.4C5 15 4 13.2 4 11.2 4 7.7 7.6 5 12 5z"))
    public static let page = LineGlyph(Piece("M7 4h7l4 4v12H7z"))
    public static let pageSaved = LineGlyph(Piece("M7 4h7l4 4v12H7z"), Piece("m9.5 14 2 2 3.5-4"))
    // Sound and pages.
    public static let pause = LineGlyph(Piece("M9 7v10", width: 3.2), Piece("M15 7v10", width: 3.2))
    public static let playing = LineGlyph(Piece("M7 8v8", width: 2.4), Piece("M12 6v12", width: 2.4), Piece("M17 9v6", width: 2.4))
    public static let silent = LineGlyph(Piece("M5 10v4h3l4 3.5v-11L8 10z"), Piece("M15.5 9.5a4 4 0 0 1 0 5M18 7.5a7 7 0 0 1 0 9", alpha: 0.32))
    public static let cast = LineGlyph(Piece("M8 16H6a1.5 1.5 0 0 1-1.5-1.5v-8A1.5 1.5 0 0 1 6 5h12a1.5 1.5 0 0 1 1.5 1.5v8A1.5 1.5 0 0 1 18 16h-2"), Piece("M12 14l4.5 5.5h-9z"))
    public static let globe = LineGlyph(Piece("M12 4.5a7.5 7.5 0 1 0 0 15 7.5 7.5 0 0 0 0-15zM4.5 12h15"), Piece("M12 4.5c4.5 4.5 4.5 10.5 0 15-4.5-4.5-4.5-10.5 0-15z"))
    public static let noArticle = LineGlyph(Piece("M7 4h7l4 4v12H7z"), Piece("M10 12h5M10 15.5h5", alpha: 0.32))
    public static let textCursor = LineGlyph(Piece("M9 4.5c1.5 0 3 .8 3 2.5 0-1.7 1.5-2.5 3-2.5M12 7v10M9 19.5c1.5 0 3-.8 3-2.5 0 1.7 1.5 2.5 3 2.5"))
    // Tabs.
    public static let newTab = LineGlyph(Piece("M7.5 4.5h9a3 3 0 0 1 3 3v9a3 3 0 0 1-3 3h-9a3 3 0 0 1-3-3v-9a3 3 0 0 1 3-3z"), Piece("M12 8.5v7M8.5 12h7"))
    public static let pin = LineGlyph(Piece("M9 4h6l-1 6 3 3H7l3-3zM12 13v7", degrees: 18))
    public static let unpin = LineGlyph(Piece("M9 4h6l-1 6 3 3H7l3-3zM12 13v7", degrees: 52))
    public static let back = LineGlyph(Piece("M8.5 19H14a5 5 0 0 0 0-10H5M9 5 5 9l4 4"))
    public static let archive = LineGlyph(Piece("M6 10v8.5h12V10M10 13.5h4"), Piece("M4.5 6h15v4h-15z"))
    public static let split = LineGlyph(Piece("M5 6h14v12H5zM12 6v12"))
    public static let lastPage = LineGlyph(Piece("M5 6h14v12H5z"), Piece("M12 6v12", alpha: 0.32))
    // Keys.
    public static let leaveFullScreen = LineGlyph(Piece("M19 10h-5V5M14 10l5.5-5.5"), Piece("M5 14h5v5M10 14l-5.5 5.5"))
    public static let pointer = LineGlyph(Piece("M7 4.5 17.5 12l-5 1-2.5 4.8z", alpha: 0.32))
    public static let sidebar = LineGlyph(Piece("M5 6h14v12H5z"), Piece("M10 6v12"))
    public static let zoom = LineGlyph(Piece("M11 17a6 6 0 1 0 0-12 6 6 0 0 0 0 12zM15.5 15.5 20 20"), Piece("M11 8.8v4.4M8.8 11h4.4"))
    /// Any other shortcut's.
    public static let command = LineGlyph(Piece("M16.5 5a2.5 2.5 0 0 0-2.5 2.5v9a2.5 2.5 0 1 0 2.5-2.5h-9A2.5 2.5 0 1 0 10 16.5v-9A2.5 2.5 0 1 0 7.5 10h9a2.5 2.5 0 0 0 0-5z"))
    // Apps.
    public static let install = LineGlyph(Piece("M8 20H7a3 3 0 0 1-3-3V7a3 3 0 0 1 3-3h10a3 3 0 0 1 3 3v10a3 3 0 0 1-3 3h-1"), Piece("M12 10v10M8.5 16.5 12 20l3.5-3.5"))
    public static let key = LineGlyph(Piece("M14.5 14a4.5 4.5 0 1 0-4.2-2.9L5 16.5V19h3v-2h2v-2h1.5l.6-.6"))
    // Dialogs.
    public static let network = LineGlyph(Piece("M12 20a8 8 0 1 0 0-16 8 8 0 0 0 0 16zM4 12h16M12 4c-4.5 4.5-4.5 11.5 0 16M12 4c4.5 4.5 4.5 11.5 0 16"))
    public static let laptop = LineGlyph(Piece("M6 5.5h12a1 1 0 0 1 1 1V15H5V6.5a1 1 0 0 1 1-1zM3 18.5h18M9.5 5.5V15"))
    public static let note = LineGlyph(Piece("M6 4.5h12a1.5 1.5 0 0 1 1.5 1.5v8.5l-5 5H6A1.5 1.5 0 0 1 4.5 18V6A1.5 1.5 0 0 1 6 4.5zM14.5 19.5v-5h5M8 9h8M8 12.5h4"))
    public static let app = LineGlyph(Piece("M6 5.5h12A1.5 1.5 0 0 1 19.5 7v11a1.5 1.5 0 0 1-1.5 1.5H6A1.5 1.5 0 0 1 4.5 18V7A1.5 1.5 0 0 1 6 5.5zM4.5 10h15M8.5 3.5v3.5M15.5 3.5v3.5"))
    public static let problem = LineGlyph(Piece("M7 3.5h7l4.5 4.5v11a1.5 1.5 0 0 1-1.5 1.5H7A1.5 1.5 0 0 1 5.5 19V5A1.5 1.5 0 0 1 7 3.5zM14 3.5V8h4.5M10 12l4 4M14 12l-4 4"))
    public static let camera = LineGlyph(Piece("M4 9a2 2 0 0 1 2-2h7a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2zM15 11l5-2.5v7L15 13"))
    // Parts of buttons and rows.
    public static let pencil = LineGlyph(Piece("M5 19l1-4L16 5l3 3L9 18z"))
    public static let tick = LineGlyph(Piece("m6 12.5 4 4 8-9"))
    public static let returnKey = LineGlyph(Piece("M19 6.5v4a3.5 3.5 0 0 1-3.5 3.5H5.5M9.5 10l-4 4 4 4"))
    public static let chevronDown = LineGlyph(Piece("m7 10 5 5 5-5"))
    public static let close = LineGlyph(Piece("m8 8 8 8M16 8l-8 8"))
}

/// The part of SVG's path language the glyphs are written in: moves, lines, curves and arcs, absolute and relative.
public enum SVGPath {
    public static func path(_ text: String) -> CGPath {
        let path = CGMutablePath()
        var scan = Scan(text), at = CGPoint.zero, start = CGPoint.zero, control: CGPoint?
        while let command = scan.command() {
            let relative = command.isLowercase, kind = Character(command.uppercased())
            var kindNow = kind
            func point(_ p: CGPoint) -> CGPoint { relative ? CGPoint(x: at.x + p.x, y: at.y + p.y) : p }
            if kind == "Z" {
                path.closeSubpath()
                at = start
                control = nil
                continue
            }
            repeat {
                switch kindNow {
                case "M":
                    at = point(scan.point())
                    start = at
                    path.move(to: at)
                    // More points after the first are lines.
                    kindNow = "L"
                    control = nil
                case "H", "V":
                    let n = scan.number()
                    at = kindNow == "H" ? CGPoint(x: relative ? at.x + n : n, y: at.y) : CGPoint(x: at.x, y: relative ? at.y + n : n)
                    path.addLine(to: at)
                    control = nil
                case "C", "S":
                    let first = kindNow == "C" ? point(scan.point()) : control.map { CGPoint(x: 2 * at.x - $0.x, y: 2 * at.y - $0.y) } ?? at
                    let second = point(scan.point()), end = point(scan.point())
                    path.addCurve(to: end, control1: first, control2: second)
                    control = second
                    at = end
                case "A":
                    let radius = scan.number()
                    _ = scan.number()
                    _ = scan.number()
                    let large = scan.number() != 0, sweep = scan.number() != 0, end = point(scan.point())
                    arc(path, from: at, to: end, radius: radius, large: large, sweep: sweep)
                    at = end
                    control = nil
                default:
                    at = point(scan.point())
                    path.addLine(to: at)
                    control = nil
                }
            } while scan.hasNumber
        }
        return path
    }

    /// A round arc between two points, the way SVG picks one of the four.
    private static func arc(_ path: CGMutablePath, from a: CGPoint, to b: CGPoint, radius: Double, large: Bool, sweep: Bool) {
        let dx = b.x - a.x, dy = b.y - a.y, far = hypot(dx, dy)
        guard far > 0, radius > 0 else { return path.addLine(to: b) }
        let r = max(radius, far / 2), off = sqrt(max(0, r * r - far * far / 4)) * (large == sweep ? -1 : 1)
        let center = CGPoint(x: (a.x + b.x) / 2 - dy / far * off, y: (a.y + b.y) / 2 + dx / far * off)
        path.addArc(center: center, radius: r, startAngle: atan2(a.y - center.y, a.x - center.x), endAngle: atan2(b.y - center.y, b.x - center.x), clockwise: !sweep)
    }

    private struct Scan {
        private let text: [Character]
        private var i = 0
        init(_ text: String) { self.text = Array(text) }

        private mutating func skip() { while i < text.count, text[i] == " " || text[i] == "," { i += 1 } }
        mutating func command() -> Character? {
            skip()
            guard i < text.count, text[i].isLetter else { return nil }
            defer { i += 1 }
            return text[i]
        }
        var hasNumber: Bool { mutating get { skip(); return i < text.count && !text[i].isLetter } }
        mutating func number() -> Double {
            skip()
            let from = i
            var dot = false
            while i < text.count {
                let c = text[i]
                if c == "-", i > from { break }
                if c == "." {
                    if dot { break }
                    dot = true
                } else if c != "-", !c.isNumber { break }
                i += 1
            }
            return Double(String(text[from..<i])) ?? 0
        }
        mutating func point() -> CGPoint {
            let x = number()
            return CGPoint(x: x, y: number())
        }
    }
}
