import HashCore
import Testing

struct PageFirstClickTests {
    /// The click that brings Hash forward from behind another app only does that, as Arc's does: the page hears nothing.
    /// macOS makes Hash active before the click arrives, so it's the click made no later than that moment.
    @Test(.bug(id: "bug-947")) func theClickThatBringsHashForwardOnlyDoesThat() {
        #expect(!PageFirstClick.reachesPage(hashIsActive: true, clickedAt: 100.00, activatedAt: 100.01, chromiumAnswer: true))
        #expect(!PageFirstClick.reachesPage(hashIsActive: true, clickedAt: 100.03, activatedAt: 100.00, chromiumAnswer: true))
        #expect(!PageFirstClick.reachesPage(hashIsActive: false, clickedAt: nil, activatedAt: nil, chromiumAnswer: true))
    }

    /// Inside Hash, Chromium's own answer stands: a click on the page right after the sidebar still reaches it.
    @Test(.bug(id: "bug-947")) func insideHashChromiumDecides() {
        #expect(PageFirstClick.reachesPage(hashIsActive: true, clickedAt: 105, activatedAt: 100, chromiumAnswer: true))
        #expect(PageFirstClick.reachesPage(hashIsActive: true, clickedAt: 105, activatedAt: nil, chromiumAnswer: true))
        #expect(!PageFirstClick.reachesPage(hashIsActive: true, clickedAt: 105, activatedAt: 100, chromiumAnswer: false))
    }

    /// A sidebar tab clicked while another app is in front: Arc 1.17x (offline copy, real clicks, 30 Nov 2026, Finder in
    /// front) only came forward, 6 clicks out of 6, and switched on the next click. Hash switched on most such clicks
    /// and not on others, as macOS made Hash active before or after handing the click over (bug-1015).
    @Test(.bug(id: "bug-1015")) func aSidebarRowIgnoresTheClickThatBroughtHashForward() {
        #expect(PageFirstClick.broughtHashForward(hashIsActive: false, clickedAt: 100, activatedAt: nil), "still in the background")
        #expect(PageFirstClick.broughtHashForward(hashIsActive: true, clickedAt: 100.00, activatedAt: 100.01), "activated by it")
        #expect(PageFirstClick.broughtHashForward(hashIsActive: true, clickedAt: 100.03, activatedAt: 100.00), "within the slack")
        #expect(!PageFirstClick.broughtHashForward(hashIsActive: true, clickedAt: 105, activatedAt: 100), "the next click switches")
        #expect(!PageFirstClick.broughtHashForward(hashIsActive: true, clickedAt: 105, activatedAt: nil))
    }

    /// Settings ▸ Tabs ▸ "Switch tabs from behind other apps" (bug-1015, Hash's own, off by default): the reporter wanted the
    /// click that brings Hash forward to open the tab too, every time. On, a row takes that click whether macOS made Hash
    /// active before or after handing it over (the row takes the first mouse, so it is handed over either way); off,
    /// Arc's rule above stands.
    @Test(.bug(id: "bug-1015")) func switchingFromBehindIsASettingThatTakesEveryClick() {
        #expect(!PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: false), "off: Arc's, the click only brings Hash forward")
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: true), "on: handed over even before Hash is active")
        #expect(!PageFirstClick.sidebarRowTakesClick(broughtHashForward: true, switchFromBehind: false))
        #expect(PageFirstClick.sidebarRowTakesClick(broughtHashForward: true, switchFromBehind: true))
        #expect(PageFirstClick.sidebarRowTakesClick(broughtHashForward: false, switchFromBehind: false), "Hash in front: every click switches")
        #expect(PageFirstClick.sidebarRowTakesClick(broughtHashForward: false, switchFromBehind: true))
        #expect(!AppSettings().switchTabsFromBehind, "off by default, as Arc")
    }

    /// A click on a sidebar row or favorite while a Peek (or another of Hash's windows) has the keys: the browser window
    /// isn't key, so AppKit asks the row whether it takes that click. It's an ordinary click inside Hash and opens the row,
    /// as in Arc, where the rows stay in reach of a Peek (bug-242). Since bug-1015 the row said no and the first click only made
    /// the window key (bug-1124). The click that brings Hash forward still only does that unless the setting is on.
    @Test(.bug(id: "bug-1124")) func aClickFromAPeekOpensTheRowFirstTime() {
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: false, broughtHashForward: false), "a Peek has the keys")
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: true, broughtHashForward: false))
        #expect(!PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: false, broughtHashForward: true), "Arc's, from behind")
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: true, broughtHashForward: true))
        #expect(!PageFirstClick.broughtHashForward(hashIsActive: true, clickedAt: 105, activatedAt: 100), "Hash in front, a Peek key")
    }

    /// The floating sidebar's click while another app is in front brings Hash forward and opens the row only with the
    /// setting on, as the docked sidebar's does; with Hash in front it is an ordinary click (bug-1070).
    @Test(.bug(id: "bug-1070")) func theFloatingSidebarGoesAsTheDockedOne() {
        #expect(PageFirstClick.floatingSidebarClick(hashIsActive: false, switchFromBehind: false) == (true, false))
        #expect(PageFirstClick.floatingSidebarClick(hashIsActive: false, switchFromBehind: true) == (true, true))
        #expect(PageFirstClick.floatingSidebarClick(hashIsActive: true, switchFromBehind: false) == (false, true))
        #expect(PageFirstClick.floatingSidebarClick(hashIsActive: true, switchFromBehind: true) == (false, true))
    }
}
