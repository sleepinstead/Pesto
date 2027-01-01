import Foundation
import HashCore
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
        // Downloads has its own button and ⇧⌘J.
        expected += [.separator, .link(.history), .link(.bookmarks)]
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

    /// Opening Search or the Add menu read, sorted and named every page in the history, and so did each letter typed (bug-2345).
    @Test(.bug(id: "bug-2345"))
    func historyIsReadOnlyForWords() {
        var asked = 0
        func visited() -> [L.Entry] { asked += 1; return [L.Entry(.visited("https://mail.test/"), title: "Mail", url: "https://mail.test/")] }
        let facts = AddPanelList.Facts(hasPage: true)
        #expect(!L.rows(open: tabs(2), closed: tabs(2, closed: true), visited: visited(), query: " ").isEmpty)
        #expect(!L.rows(open: tabs(2), closed: [], visited: visited(), query: "mail", only: .open).isEmpty)
        #expect(!AddPanelList.rows(query: "", facts: facts, open: tabs(2), visited: visited()).isEmpty)
        #expect(asked == 0)
        #expect(L.rows(open: tabs(2), closed: [], visited: visited(), query: "mail").count == 2)
        #expect(AddPanelList.rows(query: "mail", facts: facts, open: [], visited: visited()).count == 2)
        #expect(asked == 2)
    }

    @Test func whatIsTypedMatchesPastAsciiToo() {
        let e = L.Entry(.open(UUID()), title: "Smørrebrød – ÅRHUS 東京", url: "https://mad.test/")
        for (query, found) in [("århus", true), ("arhus", true), ("東京", true), ("smørre", true), ("京東", false), ("mad.test", true)] {
            #expect((L.rows(open: [e], closed: [], visited: [], query: query) == [.heading("Open Tabs"), .entry(e)]) == found, "\(query)")
        }
    }

    @Test func aPageWithoutATitleIsFoundByItsAddress() {
        let e = L.Entry(.open(UUID()), title: "", url: "https://mail.test/"), blank = L.Entry(.open(UUID()), title: "", url: "")
        #expect(L.rows(open: [blank, e], closed: [], visited: [], query: "mail") == [.heading("Open Tabs"), .entry(e)])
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

    /// Search at the sidebar's top opens down, Downloads at its bottom up, both over the page.
    @Test func aPanelOpensTowardsTheMiddle() {
        let window = CGRect(x: 100, y: 50, width: 1000, height: 800)
        func opens(_ x: CGFloat, _ y: CGFloat) -> (PopoverPlacement.Side, Bool) {
            let o = PopoverPlacement.opens(from: CGRect(x: x, y: y, width: 32, height: 32), in: window)
            return (o.side, o.alignedRight)
        }
        #expect(opens(330, 800) == (.below, false))
        #expect(opens(330, 60) == (.above, false))
        #expect(opens(1060, 800) == (.below, true))
        #expect(opens(1060, 60) == (.above, true))
    }

    /// With no button on screen the list comes out where it would be, and opens down over the page.
    @Test func aPanelWithNoButtonHasItsCorner() {
        let b = CGRect(x: 0, y: 0, width: 1000, height: 800)
        #expect(PopoverPlacement.corner(in: b, right: false, clear: 50, flipped: false).origin == CGPoint(x: 12, y: 750))
        #expect(PopoverPlacement.corner(in: b, right: false, clear: 50, flipped: true).origin == CGPoint(x: 12, y: 50))
        #expect(PopoverPlacement.corner(in: b, right: true, clear: 50, flipped: false).origin == CGPoint(x: 988, y: 750), "under the toolbar, whose buttons it covered")
        for right in [true, false] {
            let o = PopoverPlacement.opens(from: PopoverPlacement.corner(in: b, right: right, clear: 50, flipped: false), in: b)
            #expect(o.side == .below && o.alignedRight == right)
        }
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

    /// The icon picker under a folder low in the sidebar was cut to the room left under it.
    @Test(.bug(id: "bug-2279"))
    func aPickerTurnsToTheSideItFitsOn() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        func side(_ y: CGFloat, _ wants: PopoverPlacement.Side) -> PopoverPlacement.Side {
            PopoverPlacement.side(preferring: wants, height: 312, anchor: CGRect(x: 20, y: y, width: 20, height: 20), screen: screen)
        }
        #expect(side(700, .below) == .below && side(326, .below) == .below)
        #expect(side(325, .below) == .above && side(20, .below) == .above)
        #expect(side(20, .above) == .above && side(800, .above) == .below)
    }

    @Test func aPanelAtThePointerShowsWhole() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900), size = CGSize(width: 320, height: 487)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGRect { PopoverPlacement.atPointer(size: size, point: CGPoint(x: x, y: y), screen: screen) }
        #expect(at(500, 800) == CGRect(x: 500, y: 313, width: 320, height: 487))
        #expect(at(500, 300) == CGRect(x: 500, y: 8, width: 320, height: 487))
        #expect(at(1400, 800).maxX == 1432)
        #expect(PopoverPlacement.atPointer(size: size, point: CGPoint(x: 0, y: 0), screen: CGRect(x: 0, y: 0, width: 800, height: 300)).height == 284)
    }

    @Test(.bug(id: "bug-2301"))
    func anOpenTabKeepsItsOwnIcon() {
        // Two pages of one site with icons of their own: the list gave both the icon the site showed last.
        let own = SearchPanelList.Entry(.open(UUID()), title: "A", url: "https://example.com/app/a", iconKey: "example.com#1f")
        #expect(own.iconKey == "example.com#1f")
        #expect(SearchPanelList.Entry(.visited("https://example.com/app/a"), title: "A", url: "https://example.com/app/a").iconKey == "example.com/app")
    }
}
