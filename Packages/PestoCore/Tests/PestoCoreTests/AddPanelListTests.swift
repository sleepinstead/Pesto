import Foundation
import Testing
@testable import PestoCore

/// The Add menu: stickers, tabs, commands and places until something is typed, then what Return opens beside the page.
struct AddPanelListTests {
    typealias A = AddPanelList
    private func entry(_ title: String, _ url: String) -> SearchPanelList.Entry { .init(.visited(url), title: title, url: url) }
    private func commands(_ facts: A.Facts) -> [String] {
        A.rows(query: "", facts: facts, open: [], visited: []).compactMap { if case .command(let c) = $0 { c.title } else { nil } }
    }

    @Test func aPageHasEverything() {
        let open = (0..<5).map { entry("Page \($0)", "https://a.com/\($0)") }
        let rows = A.rows(query: "  ", facts: .init(hasPage: true), open: open, visited: [])
        #expect(Array(rows.prefix(6)) == [.tiles(on: [.newTab, .split, .note, .capture]), .heading("Open beside this page"),
                                          .beside(open[0]), .beside(open[1]), .beside(open[2]), .separator])
        #expect(Array(rows.suffix(2)) == [.separator, .places])
        #expect(rows.filter { $0 == .separator }.count == 3)
        #expect(commands(.init(hasPage: true)) == ["Pin Tab", "Add to Favorites", "New Folder", "New Space…", "New Little Window",
                                                   "New Incognito Window", "Reopen Closed Tab"])
        #expect(A.Tile.allCases.map(\.title) == ["New Tab", "Split View", "Note", "Capture"])
        #expect(A.Place.allCases.map(\.title) == ["History", "Downloads", "Import", "Settings"])
    }

    @Test func whatCannotRunIsGreyOrGone() {
        let empty = A.rows(query: "", facts: .init(hasPage: false), open: [entry("Dia", "https://dia.com")], visited: [])
        #expect(empty.first == .tiles(on: [.newTab, .note]))
        #expect(!empty.contains(.heading("Open beside this page")), "there is no page to put a tab beside")
        #expect(commands(.init(hasPage: false)).first == "New Folder")
        #expect(!A.Tile.note.isOn(.init(hasPage: true, incognito: true)))
        #expect(commands(.init(hasPage: true, blankWindow: true)).first == "New Space…", "a Blank Window has no pins, favorites or folders")
    }

    @Test func thePageRowsSayWhatTheyWouldDo() {
        #expect(commands(.init(hasPage: true, pinned: true)).prefix(2) == ["Unpin Tab", "Add to Favorites"])
        #expect(commands(.init(hasPage: true, favorite: true)).prefix(2) == ["Remove from Favorites", "New Folder"])
    }

    @Test func typedTextComesFirstThenTabsThenPages() {
        let open = [entry("Swift docs", "https://swift.org"), entry("Mail", "https://mail.com")]
        let visited = [entry("Swift docs", "https://swift.org"), entry("Swift forums", "https://forums.swift.org")]
        #expect(A.rows(query: " swift ", facts: .init(hasPage: true), open: open, visited: visited)
            == [.go("swift", isAddress: false), .entry(open[0]), .entry(visited[1])])
        #expect(A.rows(query: "swift.org", facts: .init(hasPage: false), open: [], visited: []) == [.go("swift.org", isAddress: true)])
    }

    @Test func theListStaysShort() {
        let many = (0..<20).map { entry("Page \($0)", "https://a.com/\($0)") }
        let pages = (0..<20).map { entry("Page \($0)", "https://b.com/\($0)") }
        #expect(A.rows(query: "page", facts: .init(hasPage: true), open: many, visited: pages).count == 1 + A.openTabs + A.visitedPages)
    }

    /// Stickers, a heading, a tab, a line, a row, the foot.
    private let lines = [[true, false, true, true], [], [true], [], [true], [true, true, true, true]]
    private func moved(_ from: A.Spot?, _ steps: A.Step...) -> A.Spot? { steps.reduce(from) { A.moved(from: $0, $1, lines: lines) } }

    @Test func leftAndRightStayOnTheirLine() {
        #expect(moved(nil, .down) == .init(line: 0))
        #expect(moved(nil, .down, .right) == .init(line: 0, cell: 2), "over a greyed sticker")
        #expect(moved(.init(line: 0, cell: 3), .right) == .init(line: 0, cell: 3))
        #expect(moved(.init(line: 2), .right) == .init(line: 2))
        #expect(moved(.init(line: 0), .left) == .init(line: 0))
        #expect(moved(nil, .left) == nil, "the arrows move the text cursor while the field has them")
    }

    @Test func upAndDownKeepTheirColumn() {
        let note = moved(nil, .down, .right)
        #expect(moved(note, .down).map { [$0.line, $0.cell] } == [2, 0])
        #expect(moved(note, .down, .down, .down).map { [$0.line, $0.cell] } == [5, 2])
        #expect(moved(note, .down, .down, .up, .up) == note)
        #expect(moved(.init(line: 5, cell: 1), .down) == .init(line: 5, cell: 1))
        #expect(moved(note, .up) == nil, "back to the field")
        #expect(moved(.init(line: 5, cell: 1), .up, .up, .up).map { [$0.line, $0.cell] } == [0, 0], "the nearest one that isn't greyed")
    }

    @Test func tabGoesThroughEverything() {
        #expect(moved(nil, .next) == .init(line: 0))
        #expect(moved(.init(line: 0, cell: 3), .next) == .init(line: 2))
        #expect(moved(.init(line: 5, cell: 3), .next) == nil)
        #expect(moved(nil, .previous) == .init(line: 5, cell: 3))
        #expect(moved(.init(line: 0), .previous) == nil)
        #expect(A.moved(from: nil, .down, lines: []) == nil)
        #expect(moved(.init(line: 9), .down) == .init(line: 0), "a line that is gone")
    }

    // MARK: Sizes and motion

    @Test func theMenusHeight() {
        #expect(ListPanelLayout.Add.height(beside: 3, commands: 7, separators: 3) == 573)
        #expect(ListPanelLayout.Add.height(beside: 0, commands: 5, separators: 2) == 374)
        #expect(ListPanelLayout.Add.height(beside: 0, commands: 7, separators: 3) < 573)
    }

    @Test func thePlusTurns() {
        #expect(AddButtonMotion.turn(hovered: false, open: false) == 0)
        #expect(AddButtonMotion.turn(hovered: true, open: false) == 90)
        #expect(AddButtonMotion.turn(hovered: false, open: true) == 135 && AddButtonMotion.turn(hovered: true, open: true) == 135, "a × while the menu is open")
    }
}
