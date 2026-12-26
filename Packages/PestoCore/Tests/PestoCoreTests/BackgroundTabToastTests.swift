import PestoCore
import Foundation
import Testing

/// The new tab's toast for every tab opened behind the page while the sidebar is hidden
/// (bug-543), not only ⌘Return in the command bar (bug-85).
struct BackgroundTabToastTests {
    let shown = UUID(), other = UUID()

    @Test(.bug(id: "bug-543"))
    func hiddenSidebarSaysSo() {
        #expect(BackgroundTabToast.message(sidebarVisible: false, tabSpace: shown, shownSpace: shown, tabSpaceTitle: "Work")?.spoken == "New tab")
    }

    /// In this space the page is named, in another the space.
    @Test func thePageIsNamed() {
        #expect(BackgroundTabToast.message(sidebarVisible: false, tabSpace: shown, shownSpace: shown, tabSpaceTitle: "Work", page: "Recipes")?.after == "Recipes")
        #expect(BackgroundTabToast.message(sidebarVisible: false, tabSpace: other, shownSpace: shown, tabSpaceTitle: "Home", page: "Recipes")?.after == "in Home")
    }

    @Test(.bug(id: "bug-543"))
    func sidebarOutShowsTheRowInstead() {
        // In the space the window shows, the new row in Today says it. A tab in another space has no row on screen:
        // Arc names that space even with the sidebar out (bug-1184, BackgroundTabToastRouteTests).
        #expect(BackgroundTabToast.message(sidebarVisible: true, tabSpace: shown, shownSpace: shown, tabSpaceTitle: "Work") == nil)
        #expect(BackgroundTabToast.message(sidebarVisible: true, tabSpace: nil, shownSpace: shown, tabSpaceTitle: nil) == nil)
    }

    @Test(.bug(id: "bug-543"))
    func anotherSpaceIsNamed() {
        #expect(BackgroundTabToast.message(sidebarVisible: false, tabSpace: other, shownSpace: shown, tabSpaceTitle: "Home")?.spoken == "New tab in Home")
        // No name to give, or no space known: the plain toast.
        #expect(BackgroundTabToast.message(sidebarVisible: false, tabSpace: other, shownSpace: shown, tabSpaceTitle: "")?.spoken == "New tab")
        #expect(BackgroundTabToast.message(sidebarVisible: false, tabSpace: nil, shownSpace: shown, tabSpaceTitle: nil)?.spoken == "New tab")
    }
}

/// A link Air Traffic Control sent to another space says where it went (bug-1184): Arc's
/// `backgroundTabCreatedInSpace` toast shows with the sidebar out too (the reporter's
/// Arc 1.17x recording), since the window's sidebar shows another space and no new row. Without it a ⌘-click or
/// middle click on a routed link looks like it did nothing.
struct BackgroundTabToastRouteTests {
    let shown = UUID(), other = UUID()

    @Test(.bug(id: "bug-1184"))
    func anotherSpaceIsNamedWithTheSidebarOut() {
        #expect(BackgroundTabToast.message(sidebarVisible: true, tabSpace: other, shownSpace: shown, tabSpaceTitle: "Personal")?.spoken == "New tab in Personal")
    }

    @Test(.bug(id: "bug-1184"))
    func anotherSpaceWithoutANameStillSaysSo() {
        // Nothing on screen shows the tab, so the toast says it even with no name to give.
        #expect(BackgroundTabToast.message(sidebarVisible: true, tabSpace: other, shownSpace: shown, tabSpaceTitle: "")?.spoken == "New tab")
        #expect(BackgroundTabToast.message(sidebarVisible: true, tabSpace: other, shownSpace: shown, tabSpaceTitle: nil)?.spoken == "New tab")
    }

    @Test(.bug(id: "bug-1184"))
    func theShownSpaceStaysQuietWithTheSidebarOut() {
        // A route to the space the window already shows: the row is there, no toast (as bug-543).
        #expect(BackgroundTabToast.message(sidebarVisible: true, tabSpace: shown, shownSpace: shown, tabSpaceTitle: "Personal") == nil)
    }
}

/// The new tab's toast is a button (bug-543): a click opens the tab it announced.
/// Arc's BackgroundTabNotificationContent carries the window and the tab (`windowID`, `itemID`), and
/// another background tab while the toast is up replaces it, so the click opens the newest one.
struct BackgroundTabToastClickTests {
    let first = UUID(), second = UUID()

    @Test(.bug(id: "bug-543"))
    func clickOpensTheAnnouncedTab() {
        #expect(BackgroundTabToast.clickOpens(announced: [first], isOpen: { _ in true }) == first)
    }

    @Test(.bug(id: "bug-543"))
    func clickOpensTheNewestOfSeveral() {
        #expect(BackgroundTabToast.clickOpens(announced: [first, second], isOpen: { _ in true }) == second)
    }

    @Test(.bug(id: "bug-543"))
    func aClosedTabOpensNothing() {
        // Closed (or archived) before the click: nothing opens, not the one before it.
        #expect(BackgroundTabToast.clickOpens(announced: [first, second], isOpen: { $0 == first }) == nil)
        #expect(BackgroundTabToast.clickOpens(announced: [], isOpen: { _ in true }) == nil)
    }
}
