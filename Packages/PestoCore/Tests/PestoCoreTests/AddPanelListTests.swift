import Foundation
import Testing
@testable import PestoCore

/// Dia's Add pop-up: tiles until something is typed, then what Return opens beside the page.
struct AddPanelListTests {
    typealias A = AddPanelList
    private func entry(_ title: String, _ url: String) -> SearchPanelList.Entry { .init(.visited(url), title: title, url: url) }

    @Test func tilesUntilSomethingIsTyped() {
        let tiles = A.tiles(hasPage: true, incognito: false)
        #expect(tiles == [.webpage, .note, .capture])
        #expect(tiles.map(\.title) == ["Webpage", "Note", "Capture"])
        #expect(A.rows(query: "  ", tiles: tiles, open: [entry("Dia", "https://dia.com")], visited: []) == [.tiles(tiles)])
        #expect(A.tiles(hasPage: false, incognito: true) == [.webpage])
    }

    @Test func typedTextComesFirstThenTabsThenPages() {
        let open = [entry("Swift docs", "https://swift.org"), entry("Mail", "https://mail.com")]
        let visited = [entry("Swift docs", "https://swift.org"), entry("Swift forums", "https://forums.swift.org")]
        #expect(A.rows(query: " swift ", tiles: [], open: open, visited: visited)
            == [.go("swift", isAddress: false), .entry(open[0]), .entry(visited[1])])
        #expect(A.rows(query: "swift.org", tiles: [], open: [], visited: []) == [.go("swift.org", isAddress: true)])
    }

    @Test func theListStaysShort() {
        let many = (0..<20).map { entry("Page \($0)", "https://a.com/\($0)") }
        let pages = (0..<20).map { entry("Page \($0)", "https://b.com/\($0)") }
        #expect(A.rows(query: "page", tiles: [], open: many, visited: pages).count == 1 + A.openTabs + A.visitedPages)
    }

    @Test func arrowsGoAlongTheTiles() {
        #expect(A.moved(from: nil, .down, count: 3) == 0)
        #expect(A.moved(from: 0, .right, count: 3) == 1)
        #expect(A.moved(from: 2, .right, count: 3) == 2)
        #expect(A.moved(from: 0, .left, count: 3) == 0)
        #expect(A.moved(from: nil, .left, count: 3) == nil, "the arrows move the text cursor while the field has them")
        #expect(A.moved(from: 1, .up, count: 3) == nil)
        #expect(A.moved(from: nil, .next, count: 3) == 0)
        #expect(A.moved(from: 2, .next, count: 3) == nil)
        #expect(A.moved(from: nil, .previous, count: 3) == 2)
        #expect(A.moved(from: 0, .previous, count: 3) == nil)
        #expect(A.moved(from: nil, .down, count: 0) == nil)
    }
}
