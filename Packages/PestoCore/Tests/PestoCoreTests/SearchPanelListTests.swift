import Foundation
import PestoCore
import Testing

/// Dia's search panel: open tabs, tabs closed lately, history and the links under them.
struct SearchPanelListTests {
    typealias L = SearchPanelList
    private func tabs(_ n: Int, closed: Bool = false) -> [L.Entry] {
        (0..<n).map { i in
            let id = UUID()
            return L.Entry(closed ? .closed(id) : .open(id), title: "\(closed ? "Old" : "Tab") \(i)", url: "https://\(closed ? "old" : "tab")\(i).test/")
        }
    }

    @Test func untypedItListsFiveOfEachAndTheLinks() {
        let open = tabs(7), closed = tabs(3, closed: true)
        let visited = [L.Entry(.visited("https://x.test/"), title: "X", url: "https://x.test/")]
        let rows = L.rows(open: open, closed: closed, visited: visited, query: "  ")
        var expected: [L.Row] = [.heading("Open Tabs")]
        expected += open.prefix(5).map(L.Row.entry)
        expected += [.more(.open), .heading("Recently Closed")]
        expected += closed.map(L.Row.entry)
        expected += [.separator, .link(.downloads), .link(.history), .link(.bookmarks)]
        #expect(rows == expected)
    }

    @Test func anEmptyWindowHasOnlyTheLinks() {
        #expect(L.rows(open: [], closed: [], visited: [], query: "") == L.Link.allCases.map(L.Row.link))
    }

    @Test func typedItFindsTitlesFirstAndThenAddressesWithoutTheLinks() {
        let a = L.Entry(.open(UUID()), title: "Weekly mail digest", url: "https://a.test/")
        let b = L.Entry(.open(UUID()), title: "Mail", url: "https://b.test/")
        let c = L.Entry(.open(UUID()), title: "Inbox", url: "https://mail.test/")
        let d = L.Entry(.open(UUID()), title: "News", url: "https://d.test/")
        #expect(L.rows(open: [c, a, d, b], closed: [], visited: [], query: "MAIL") == [.heading("Open Tabs"), .entry(b), .entry(a), .entry(c)])
        #expect(L.rows(open: [d], closed: [], visited: [], query: "zzz") == [.none("No Results")])
        // Every word counts, in the title or the address, and accents don't.
        let cafe = L.Entry(.open(UUID()), title: "Café menu", url: "https://food.test/")
        #expect(L.rows(open: [cafe, d], closed: [], visited: [], query: "food cafe") == [.heading("Open Tabs"), .entry(cafe)])
    }

    @Test func historyComesOnlyWithWordsAndLeavesOutPagesListedAbove() {
        let open = L.Entry(.open(UUID()), title: "Swift", url: "https://swift.test/")
        let same = L.Entry(.visited("https://swift.test/"), title: "Swift", url: "https://swift.test/")
        let other = L.Entry(.visited("https://swift.test/docs"), title: "Swift docs", url: "https://swift.test/docs")
        #expect(L.rows(open: [open], closed: [], visited: [same, other], query: "swift")
            == [.heading("Open Tabs"), .entry(open), .heading("History"), .entry(other)])
    }

    @Test func showAllListsOneSectionWithTheWayBack() {
        let open = tabs(9)
        #expect(L.rows(open: open, closed: tabs(2, closed: true), visited: [], query: "", only: .open) == [.back(.open)] + open.map(L.Row.entry))
        #expect(L.rows(open: tabs(300), closed: [], visited: [], query: "", only: .open).count == L.long + 1)
        #expect(L.rows(open: open, closed: [], visited: [], query: "", only: .closed) == [.back(.closed), .none("No Results")])
    }

    @Test func arrowsSkipHeadingsAndGoRound() {
        let ok = [false, true, true, false, true]
        func move(_ from: Int?, _ step: Int) -> Int? { ListSelection.moved(from: from, by: step, count: ok.count) { ok[$0] } }
        #expect(move(nil, 1) == 1)
        #expect(move(2, 1) == 4)
        #expect(move(4, 1) == 1)
        #expect(move(1, -1) == 4)
        #expect(move(nil, -1) == 4)
        #expect(ListSelection.moved(from: nil, by: 1, count: 2) { _ in false } == nil)
        #expect(ListSelection.moved(from: nil, by: 1, count: 0) { _ in true } == nil)
    }

    @Test func thePanelStandsByItsButtonAndInsideTheScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: 333, height: 400)
        let above = PopoverPlacement.frame(size: size, anchor: CGRect(x: 200, y: 10, width: 32, height: 32), side: .above, alignedRight: false, screen: screen)
        #expect(above == CGRect(x: 200, y: 48, width: 333, height: 400))
        let below = PopoverPlacement.frame(size: size, anchor: CGRect(x: 900, y: 760, width: 30, height: 30), side: .below, alignedRight: true, screen: screen)
        #expect(below == CGRect(x: 597, y: 354, width: 333, height: 400))
        // Too near the right edge it moves in, and too tall for the room it is cut to it.
        #expect(PopoverPlacement.frame(size: size, anchor: CGRect(x: 960, y: 10, width: 32, height: 32), side: .above, alignedRight: false, screen: screen).maxX == 992)
        #expect(PopoverPlacement.frame(size: CGSize(width: 333, height: 2000), anchor: CGRect(x: 200, y: 700, width: 30, height: 30), side: .below,
                                       alignedRight: false, screen: screen) == CGRect(x: 200, y: 8, width: 333, height: 686))
    }
}
