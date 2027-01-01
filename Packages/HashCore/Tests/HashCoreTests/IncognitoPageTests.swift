import CoreGraphics
import HashCore
import Testing

/// An incognito window's empty card: one line, and the search box only for those who search from the page.
struct IncognitoPageTests {
    typealias P = IncognitoPage

    @Test func onlyAnIncognitoWindowWithNothingToShowHasIt() {
        #expect(P.shows(incognito: true, panes: 0, noTab: true, emptyTab: false, inSplit: false))
        #expect(P.shows(incognito: true, panes: 1, noTab: false, emptyTab: true, inSplit: false))
        #expect(!P.shows(incognito: false, panes: 0, noTab: true, emptyTab: false, inSplit: false))
        #expect(!P.shows(incognito: true, panes: 1, noTab: false, emptyTab: false, inSplit: false), "a page is there")
        #expect(!P.shows(incognito: true, panes: 2, noTab: false, emptyTab: true, inSplit: true))
    }

    /// The command bar is the search of whoever chose it: no second one on the page.
    @Test func theSearchBoxIsOnlyForTheHomePage() {
        #expect(P.showsSearch(opens: .homePage))
        #expect(!P.showsSearch(opens: .commandBar))
        #expect(!P.showsSearch(opens: .webPage))
    }

    @Test func aNewWindowWithoutTheBoxOpensOnTheLine() {
        #expect(!P.newWindowSearches(incognito: true, opens: .commandBar))
        #expect(!P.newWindowSearches(incognito: true, opens: .webPage))
        #expect(P.newWindowSearches(incognito: true, opens: .homePage))
        #expect(P.newWindowSearches(incognito: false, opens: .commandBar))
    }

    /// Over the box, clear of it, or alone near the middle, in every window size.
    @Test func theLineFitsEveryCard() {
        for h in stride(from: 380.0, through: 1500, by: 40) {
            let alone = P.lineFrame(cardWidth: 800, cardHeight: h, search: false)
            #expect(alone.minY >= 0 && alone.maxY <= h && alone.midY <= h / 2)
            let over = P.lineFrame(cardWidth: 800, cardHeight: h, search: true)
            #expect(over.minY >= 0 && RiseLayout.barFrame(cardWidth: 800, cardHeight: h).minY - over.maxY == 28)
        }
    }
}
