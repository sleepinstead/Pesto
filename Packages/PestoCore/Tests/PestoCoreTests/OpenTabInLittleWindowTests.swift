import Testing
@testable import PestoCore

struct OpenTabInLittleWindowTests {
    /// The open tab's page opens in a Little Window from a shortcut people set themselves (bug-2161).
    @Test(.bug(id: "bug-2161"))
    func opensTheOpenTabsPage() {
        #expect(OpenTabInLittleWindow.opens(tabHasPage: true, littleWindowInFront: false))
        #expect(!OpenTabInLittleWindow.opens(tabHasPage: false, littleWindowInFront: false), "nothing to open")
        #expect(!OpenTabInLittleWindow.opens(tabHasPage: true, littleWindowInFront: true), "a Little Window is one already")
    }

    @Test func nameAndAction() {
        #expect(OpenTabInLittleWindow.action == "openTabInLittleWindow")
        #expect(OpenTabInLittleWindow.name == "Open Tab in Little Window")
    }
}
