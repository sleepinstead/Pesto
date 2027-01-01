import CoreGraphics
import Foundation
import HashCore
import Testing

/// The site's panel is one of Hash's pop-up lists. It was Arc's: a grey system pop-up with an arrow and raised buttons.
struct SitePanelTests {
    @Test(.bug(id: "bug-2291"))
    func aPageGetsOnlyTheSwitchesThatDoSomething() {
        #expect(SitePanel.switches(hasSite: true, isWebPage: true, canDarken: true) == [.adBlocking, .developerMode, .pictureInPicture, .darkWebsite])
        #expect(SitePanel.switches(hasSite: true, isWebPage: true, canDarken: false) == [.adBlocking, .developerMode, .pictureInPicture])
        #expect(SitePanel.switches(hasSite: true, isWebPage: false, canDarken: true) == [.developerMode, .pictureInPicture])
        #expect(SitePanel.switches(hasSite: false, isWebPage: false, canDarken: true).isEmpty)
        #expect(SitePanel.Switch.adBlocking.note(on: false) == "Reload to apply" && SitePanel.Switch.adBlocking.note(on: true).isEmpty)
        #expect(SitePanel.Switch.developerMode.note(on: false).isEmpty)
    }

    @Test(.bug(id: "bug-2326"))
    func developerModesSwitchGoesWithItsSetting() {
        #expect(SitePanel.switches(hasSite: true, isWebPage: true, canDarken: true, developerMode: false) == [.adBlocking, .pictureInPicture, .darkWebsite])
    }

    @Test(.bug(id: "bug-2291"))
    func itsTilesFillTheRowFourAcross() {
        typealias G = SitePanel.Grid
        let first = G.frame(0), last = G.frame(G.across - 1)
        #expect(first.width == first.height, "wide boxes until the owner asked for rounded squares, 24 Dec 2026")
        #expect(G.across == 4 && SitePanel.width <= 260, "the page's four buttons fill the row")
        #expect(first.minX == G.inset)
        #expect(abs(last.maxX - (G.rowWidth - G.inset)) < 4, "as far from the right as from the left")
        #expect(G.frame(G.across) == first.offsetBy(dx: 0, dy: G.side + G.gap))
        #expect(G.height(count: G.across) == G.top + G.side + G.bottom)
        #expect(G.height(count: G.across + 1) == G.height(count: G.across) + G.side + G.gap)
        #expect(G.height(count: 0) == 0)
    }

    /// ⌃Tab, or a link that loads another site, left it open with the first site's switches.
    @Test(.bug(id: "bug-2292"))
    func itGoesWithItsPage() {
        let a = UUID(), b = UUID()
        #expect(SitePanel.stays(openedOn: (a, "https://a.example/1"), now: (a, "https://www.a.example/2#x")))
        #expect(!SitePanel.stays(openedOn: (a, "https://a.example/"), now: (b, "https://a.example/")), "another tab")
        #expect(!SitePanel.stays(openedOn: (a, "https://a.example/"), now: (a, "https://b.example/")), "another site")
        #expect(!SitePanel.stays(openedOn: (a, "https://a.example/"), now: (nil, "")), "the tab closed")
    }

    @Test(.bug(id: "bug-2291"))
    func itStaysInsideTheWindow() {
        #expect(SitePanel.alignsRight(buttonMaxX: 1100, windowMinX: 0), "from the end of the toolbar's address")
        #expect(!SitePanel.alignsRight(buttonMaxX: 250, windowMinX: 0), "from a sidebar on the left it opens over the page")
        #expect(SitePanel.alignsRight(buttonMaxX: 1390, windowMinX: 0), "from a sidebar on the right")
    }
}
