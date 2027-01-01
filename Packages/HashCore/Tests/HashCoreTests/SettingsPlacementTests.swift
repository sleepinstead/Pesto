import CoreGraphics
import Testing
@testable import HashCore

@Suite struct SettingsPlacementTests {
    private let screen = CGRect(x: 0, y: 70, width: 1440, height: 800)

    @Test func comesUpOverTheMiddleOfTheBrowserWindow() {
        #expect(SettingsPlacement.size == CGSize(width: 780, height: 600))
        #expect(SettingsPlacement.origin(left: nil, browser: CGRect(x: 100, y: 100, width: 1200, height: 760), screen: screen) == CGPoint(x: 310, y: 180))
        // Every browser window is closed.
        #expect(SettingsPlacement.origin(left: nil, browser: nil, screen: screen) == CGPoint(x: 330, y: 170))
    }

    @Test func comesBackWhereItWasLeft() {
        let left = CGRect(origin: CGPoint(x: 20, y: 90), size: SettingsPlacement.size), browser = CGRect(x: 100, y: 100, width: 1200, height: 760)
        #expect(SettingsPlacement.origin(left: left, browser: browser, screen: screen) == left.origin)
        // The browser window is on another screen now, or part of it would be cut off.
        #expect(SettingsPlacement.origin(left: left.offsetBy(dx: 1440, dy: 0), browser: browser, screen: screen) == CGPoint(x: 310, y: 180))
        #expect(SettingsPlacement.origin(left: left.offsetBy(dx: 0, dy: -40), browser: browser, screen: screen) == CGPoint(x: 310, y: 180))
    }

    @Test func staysOnTheScreen() {
        #expect(SettingsPlacement.origin(left: nil, browser: CGRect(x: -300, y: 0, width: 640, height: 420), screen: screen) == CGPoint(x: 0, y: 70))
        #expect(SettingsPlacement.origin(left: nil, browser: CGRect(x: 1200, y: 700, width: 640, height: 420), screen: screen) == CGPoint(x: 660, y: 270))
        // Lower than Settings: its title bar shows, its foot doesn't.
        #expect(SettingsPlacement.origin(left: nil, browser: nil, screen: CGRect(x: 0, y: 50, width: 1024, height: 560)).y == 10)
    }

    @Test func everyPageFitsInTheList() {
        let count = SettingsPage.sections.count, list = SettingsList(count: count, groups: SettingsPage.groups)
        #expect(list.y(0) == 92 && list.y(1) == 122)
        // General and Appearance, then a space before Sidebar.
        #expect(SettingsPage.groups == [2, 6, 9] && list.y(2) - list.y(1) == 44)
        #expect(list.last - list.y(count - 1) == 44)
        #expect(list.last + SettingsList.rowHeight + 10 <= SettingsPlacement.size.height, "Chromium Settings is in the window")
    }

    @Test func escapeUndoesTheLastThingOpened() {
        #expect(SettingsCommands.escape(typing: true, searching: true) == .endEditing)
        #expect(SettingsCommands.escape(typing: false, searching: true) == .clearSearch)
        #expect(SettingsCommands.escape(typing: false, searching: false) == .close)
    }

    @Test func commandsOnThePageBringTheBrowserWindow() {
        for id in ["newTab", "editURL", "findNext", "nextTab", "openPasswords", "newProfile", "importData", "profile3", "a command yet to come"] {
            #expect(SettingsCommands.actsOnBrowser(id), "\(id)")
        }
        for id in ["settings", "manageProfiles", "quickActions", "toggleSidebar", "appearanceDark", "closeTab"] { #expect(!SettingsCommands.actsOnBrowser(id), "\(id)") }
    }

    /// Edit ▸ Find…, and the keys given to it, search Settings while it is in front; Go Back and Go Forward turn its pages.
    @Test func findBackAndForwardAreItsOwn() {
        #expect(SettingsCommands.own("find") == .find)
        #expect(SettingsCommands.own("goBack") == .back)
        #expect(SettingsCommands.own("goForward") == .forward)
        for id in ["find", "goBack", "goForward"] { #expect(!SettingsCommands.actsOnBrowser(id), "\(id)") }
        for id in ["findNext", "newTab", "settings"] { #expect(SettingsCommands.own(id) == nil, "\(id)") }
    }
}
