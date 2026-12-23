import PestoCore
import Testing

/// The strip over a split's panes and the split's name, as Dia 1.62 draws them.
struct SplitStripTests {
    typealias S = SplitStrip

    /// The panes start 50 pt under the window's top edge, whatever the page margin.
    @Test(arguments: [0.0, 5, 10])
    func thePanesStartAtFifty(inset: Double) {
        #expect(S.height(cardInset: inset) + inset == 50)
        #expect(S.centre + S.pillHeight / 2 < S.panesTop)
    }

    @Test func onlyASplitHasTheStrip() {
        #expect(S.shows(inSplit: true, pageFullscreen: false))
        #expect(!S.shows(inSplit: false, pageFullscreen: false))
        #expect(!S.shows(inSplit: true, pageFullscreen: true), "a video in full screen has the window")
    }

    /// A given name wins, else the first page's title; an empty pane has none.
    @Test func theName() {
        let empty = S.Pane(title: "New Tab", isEmpty: true), mail = S.Pane(title: "Mail", isEmpty: false), news = S.Pane(title: "News", isEmpty: false)
        #expect(S.title(name: nil, panes: [mail, news]) == "Mail")
        #expect(S.title(name: nil, panes: [empty, news]) == "News")
        #expect(S.title(name: "Morning", panes: [mail, news]) == "Morning")
        #expect(S.title(name: "", panes: [.init(title: "", isEmpty: false), news]) == "News")
        #expect(S.title(name: nil, panes: [empty, empty]) == "New Tab")
    }

    /// The pill hugs its name up to a widest, and never leaves its room.
    @Test func thePillsWidth() {
        #expect(S.pillWidth(textWidth: 99.2, iconWidth: 23, room: 1000) == 11.5 + 100 + 9 + 23 + 11)
        #expect(S.pillWidth(textWidth: 900, iconWidth: 23, room: 1000) == S.maximumPillWidth)
        #expect(S.pillWidth(textWidth: 900, iconWidth: 23, room: 120) == 120)
        #expect(S.pillWidth(textWidth: 900, iconWidth: 23, room: -4) == 0)
    }
}
