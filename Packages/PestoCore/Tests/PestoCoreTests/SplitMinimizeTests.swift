import CoreGraphics
import PestoCore
import Foundation
import Testing

/// Minimizing a split's panes into corner thumbnails (Dia 1.62).
struct SplitMinimizeTests {
    typealias M = SplitMinimize
    let a = UUID(), b = UUID(), c = UUID()

    @Test func aMinimizedPaneLeavesTheRow() {
        #expect(M.shown([a, b, c], minimized: [b], selected: a) == [a, c])
        #expect(M.thumbnails([a, b, c], minimized: [b], selected: a) == [b])
        #expect(M.shown([a, b, c], minimized: [], selected: a) == [a, b, c])
    }

    /// Choosing a minimized pane shows it, and a split always shows something.
    @Test func theChosenPaneShows() {
        #expect(M.shown([a, b, c], minimized: [a, b], selected: b) == [b, c])
        #expect(M.thumbnails([a, b, c], minimized: [a, b], selected: b) == [a])
        #expect(M.shown([a, b], minimized: [a, b], selected: nil) == [a, b])
    }

    /// The focus goes to the next pane of the row, else the one before; another pane's focus stays.
    @Test func theNeighbourTakesTheFocus() {
        #expect(M.minimizing(a, children: [a, b, c], minimized: [], selected: a)! == ([a], b))
        #expect(M.minimizing(c, children: [a, b, c], minimized: [], selected: c)! == ([c], b))
        #expect(M.minimizing(a, children: [a, b, c], minimized: [b], selected: a)! == ([a, b], c))
        #expect(M.minimizing(b, children: [a, b, c], minimized: [], selected: c)! == ([b], c))
    }

    @Test func theLastPaneStays() {
        #expect(M.minimizing(a, children: [a, b], minimized: [b], selected: a) == nil)
        #expect(M.minimizing(b, children: [a, b], minimized: [b], selected: a) == nil, "it is minimized already")
        #expect(M.minimizing(c, children: [a, b], minimized: [], selected: a) == nil)
    }

    /// A drop beside the panes on screen lands beside them among all of them.
    @Test func dropsCountTheMinimizedPanes() {
        #expect(M.childIndex(0, shown: [b, c], children: [a, b, c]) == 1)
        #expect(M.childIndex(1, shown: [b, c], children: [a, b, c]) == 2)
        #expect(M.childIndex(2, shown: [b, c], children: [a, b, c]) == 3)
        #expect(M.childIndex(1, shown: [a, b, c], children: [a, b, c]) == 1)
    }

    /// Only panes the split has are saved, and an ordinary split's file has no key for it.
    @Test func whatIsSaved() throws {
        #expect(M.pruned([c, a, a], children: [a, b]) == [a])
        #expect(M.pruned([c], children: [a, b]) == nil)
        var split = SplitData()
        #expect(!String(decoding: try JSONEncoder().encode(split), as: UTF8.self).contains("minimized"))
        split.minimized = [a]
        #expect(try JSONDecoder().decode(SplitData.self, from: JSONEncoder().encode(split)).minimized == [a])
        #expect(try JSONDecoder().decode(SplitData.self, from: Data(#"{"minimized": "x"}"#.utf8)).minimized == nil, "a garbled list opens every pane")
    }

    /// The thumbnails sit in the bottom right corner, in pane order, in rows that fit.
    @Test func theThumbnailsFrames() {
        let area = CGRect(x: 10, y: 20, width: 800, height: 600)
        let two = M.frames(count: 2, in: area)
        #expect(two[1].maxX == area.maxX - 12 && two[1].minY == 32)
        #expect(two[0].maxX == two[1].minX - 8 && two[0].minY == two[1].minY)
        let narrow = M.frames(count: 2, in: CGRect(x: 0, y: 0, width: 200, height: 600))
        #expect(narrow[0].minX == narrow[1].minX && narrow[0].minY == narrow[1].maxY + 8)
        #expect(M.frames(count: 0, in: area).isEmpty)
    }
}
