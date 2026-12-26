import PestoCore
import Testing

/// The File menu has Arc's sections and rows: Share… at the head of the last one, New Profile
/// with New Easel, Close Tab only while a tab is selected (bug-279, Arc 1.172.1).
struct FileMenuTests {
    @Test(.bug(id: "bug-279"), arguments: [true, false])
    func arcSections(tabSelected: Bool) {
        #expect(FileMenu.shown(tabSelected: tabSelected) == [
            ["newTab", "newWindow", "newBlankWindow", "newIncognitoWindow", "newLittleWindow", "reopenClosedTab"],
            ["editURL"],
            ["newProfile", "newNote"],
            tabSelected ? ["closeWindow", "closeTab"] : ["closeWindow"],
            ["share", "capturePage", "captureFullPage", "capturePortrait", "savePageAs", "installApp", "print"],
        ])
    }

    /// ⌘W (Close Tab) closes what is in front. With a tab, the command bar first (bug-497), then the tab.
    /// A window with no tab, the bar over it or not, closes as a whole, as a new incognito window does
    /// in Arc at once (bug-644): Close Tab is hidden there, so ⌘W is the window's.
    @Test(.bug(id: "bug-644"))
    func closeTabClosesWhatIsInFront() {
        #expect(FileMenu.closeTab(commandBarOpen: true, tabSelected: true) == .commandBar)
        #expect(FileMenu.closeTab(commandBarOpen: false, tabSelected: true) == .tab)
        #expect(FileMenu.closeTab(commandBarOpen: true, tabSelected: false) == .window)
        #expect(FileMenu.closeTab(commandBarOpen: false, tabSelected: false) == .window)
    }

    /// With the last window closed, each ⌘W went on archiving a tab nobody could see.
    @Test(.bug(id: "bug-2323")) func closeTabWithNoWindowOnScreenClosesNothing() {
        #expect(FileMenu.closeTab(commandBarOpen: false, tabSelected: true, windowShown: false) == .nothing)
        #expect(FileMenu.closeTab(commandBarOpen: false, tabSelected: false, windowShown: false) == .nothing)
    }

    /// 5 Dec 2026: on a new tab's home page ⌘W took two presses, the first closing only the page's search. The
    /// bar there is the page's own search field, not a bar over the tab, so ⌘W closes the tab at once.
    @Test func closeTabOnTheHomePagesSearchClosesTheTabAtOnce() {
        #expect(FileMenu.closeTab(commandBarOpen: true, tabSelected: true, barInPage: true) == .tab)
        #expect(FileMenu.closeTab(commandBarOpen: true, tabSelected: true, barInPage: false) == .commandBar)
        #expect(FileMenu.closeTab(commandBarOpen: true, tabSelected: false, barInPage: true) == .window)
    }

    @Test func spaceAndFolderLiveElsewhere() {
        // Arc: Spaces ▸ New Space…, Tabs ▸ New Folder….
        #expect(!FileMenu.sections.joined().contains("newSpace"))
        #expect(!FileMenu.sections.joined().contains("newFolder"))
    }
}
