import CoreGraphics
import PestoCore
import Testing

struct FindBarLayoutTests {
    /// A dialog's corners, and the ✕'s square as far from the top and bottom as from the edge.
    @Test(.bug(id: "bug-1812"))
    func theBarHasEvenPadding() {
        #expect(FindBarLayout.size == CGSize(width: 340, height: 44) && FindBarLayout.corner == 14)
        let close = FindBarLayout.buttonFrames(in: FindBarLayout.size, arrows: false).close
        #expect(close == CGRect(x: 304, y: 8, width: 28, height: 28))
        #expect(close.minY == FindBarLayout.size.height - close.maxY)
        #expect(FindBarLayout.size.width - close.maxX == close.minY)
        #expect(FindBarLayout.placeholder == "Find in page...")
    }

    /// Arc shows the arrows only once its words are found, "Not found" in their place when they aren't, nothing for
    /// an empty field. Pesto showed ▲ ▼ chevrons whatever was typed.
    @Test(.bug(id: "bug-1812"))
    func theArrowsShowOnlyWithMatches() {
        #expect(FindBarLayout.trailing(query: "", matches: nil, active: 0) == .nothing)
        #expect(FindBarLayout.trailing(query: "", matches: 3, active: 1) == .nothing)
        #expect(FindBarLayout.trailing(query: "pesto", matches: nil, active: 0) == .nothing)
        #expect(FindBarLayout.trailing(query: "pesx", matches: 0, active: 0) == .notFound)
        #expect(FindBarLayout.trailing(query: "pesto", matches: 27, active: 1) == .matches("1 of 27"))
        #expect(FindBarLayout.trailing(query: "pesto", matches: 27, active: 0) == .matches("1 of 27"))
        #expect(!FindBarLayout.Trailing.notFound.showsArrows && !FindBarLayout.Trailing.nothing.showsArrows)
        #expect(FindBarLayout.Trailing.matches("1 of 2").showsArrows)
        #expect(FindBarLayout.notFound == "Not found")
    }

    /// Arc's ↑ ↓ keys step through the matches as its arrows do; the caret stays put. Pesto's moved the caret.
    @Test(.bug(id: "bug-1812"))
    func upAndDownKeysStepThroughTheMatches() {
        #expect(FindBarLayout.step(for: .up) == false)
        #expect(FindBarLayout.step(for: .down) == true)
        #expect(FindBarLayout.step(for: .other) == nil)
    }

    /// The buttons keep their distance, so no click meant for one lands on another, and the text ends before them.
    @Test(.bug(id: "bug-1812"))
    func theButtonsStandApart() {
        let f = FindBarLayout.buttonFrames(in: FindBarLayout.size, arrows: true)
        #expect(f.down.map { f.close.minX - $0.maxX } == 6)
        #expect(f.up.flatMap { up in f.down.map { $0.minX - up.maxX } } == 6)
        #expect([f.close, f.down!, f.up!].allSatisfy { $0.midY == 22 && $0.width == 28 })
        #expect(FindBarLayout.textTrailingEdge(in: FindBarLayout.size, arrows: true) == f.up!.minX - 10)
        #expect(FindBarLayout.textTrailingEdge(in: FindBarLayout.size, arrows: false) == f.close.minX - 10)
    }
}
