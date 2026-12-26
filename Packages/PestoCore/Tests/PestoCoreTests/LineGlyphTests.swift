import CoreGraphics
import Testing
@testable import PestoCore

struct LineGlyphTests {
    static let all: [(String, LineGlyph)] = [
        ("link", .link), ("markdown", .markdown), ("quote", .quote), ("links", .links), ("folder", .folder), ("splitView", .splitView), ("copied", .copied),
        ("capture", .capture), ("message", .message), ("page", .page), ("pageSaved", .pageSaved), ("pause", .pause), ("playing", .playing), ("silent", .silent),
        ("cast", .cast), ("globe", .globe), ("noArticle", .noArticle), ("textCursor", .textCursor), ("newTab", .newTab), ("pin", .pin), ("unpin", .unpin),
        ("back", .back), ("archive", .archive), ("split", .split), ("lastPage", .lastPage), ("leaveFullScreen", .leaveFullScreen), ("pointer", .pointer),
        ("sidebar", .sidebar), ("zoom", .zoom), ("command", .command), ("install", .install), ("key", .key), ("network", .network), ("laptop", .laptop),
        ("note", .note), ("app", .app), ("problem", .problem), ("camera", .camera), ("pencil", .pencil), ("tick", .tick), ("returnKey", .returnKey),
        ("chevronDown", .chevronDown), ("close", .close)]

    /// A slip in a path sends a line off the square or into nothing.
    @Test func everyGlyphStaysInItsSquare() {
        for (name, glyph) in Self.all {
            for piece in glyph.pieces {
                let box = piece.outline.boundingBoxOfPath
                #expect(!box.isNull && CGRect(x: 1, y: 1, width: 22, height: 22).contains(box), "\(name): \(box)")
            }
        }
    }

    /// Every way of writing a path the glyphs use, against what it draws.
    @Test func pathsAreRead() {
        func ends(_ path: String) -> CGPoint { SVGPath.path(path).currentPoint }
        #expect(ends("M4 5h6v2H3V9") == CGPoint(x: 3, y: 9))
        #expect(ends("m1 2 3 4-1-1") == CGPoint(x: 3, y: 5))
        #expect(ends("M10 10l.8-.7") == CGPoint(x: 10.8, y: 9.3))
        #expect(ends("M4 4h4v4z") == CGPoint(x: 4, y: 4))
        #expect(ends("M0 0c1 1 2 2 3 3s2 2 4 1") == CGPoint(x: 7, y: 4))
        // Half a circle about (12, 12), the way the sweep says.
        let over = SVGPath.path("M8 12a4 4 0 0 1 8 0").boundingBoxOfPath, under = SVGPath.path("M8 12a4 4 0 0 0 8 0").boundingBoxOfPath
        #expect(abs(over.minY - 8) < 0.01 && abs(over.maxY - 12) < 0.01 && abs(under.minY - 12) < 0.01 && abs(under.maxY - 16) < 0.01)
    }

    /// What fades says it is missing, and a pin leans.
    @Test func whatIsMissingIsFaintAndPinsLean() {
        #expect(LineGlyph.lastPage.pieces.map(\.alpha) == [1, 0.32] && LineGlyph.silent.pieces.map(\.alpha) == [1, 0.32])
        let upright = LineGlyph.Piece(LineGlyph.pin.pieces[0].path).outline.boundingBoxOfPath, pin = LineGlyph.pin.pieces[0].outline.boundingBoxOfPath
        #expect(pin.width > upright.width && abs(pin.midX - upright.midX) < 1 && LineGlyph.unpin.pieces[0].degrees > LineGlyph.pin.pieces[0].degrees)
    }

    @Test func aCrossedGlyphKeepsItsPieces() {
        #expect(LineGlyph.capture.crossed.isCrossed && LineGlyph.capture.crossed.pieces == LineGlyph.capture.pieces)
    }
}
