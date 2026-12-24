import CoreGraphics
import Testing
@testable import PestoCore

@Suite struct SettingsPlacementTests {
    @Test func inTheMiddleAtItsOwnSize() {
        let p = SettingsPlacement(window: CGSize(width: 1440, height: 900))
        #expect(p.card == CGRect(x: 330, y: 150, width: 780, height: 600))
        #expect(!p.compact && p.listWidth == 196)
    }

    @Test func smallWindowsGetIconsAndKeepTheMargin() {
        let p = SettingsPlacement(window: CGSize(width: 720, height: 560))
        #expect(p.card == CGRect(x: 24, y: 24, width: 672, height: 512))
        #expect(p.compact && p.listWidth == 54)
        // The smallest browser window there is.
        #expect(SettingsPlacement(window: CGSize(width: 640, height: 420)).card == CGRect(x: 24, y: 24, width: 592, height: 372))
        #expect(!SettingsPlacement(window: CGSize(width: 748, height: 560)).compact)
        #expect(SettingsPlacement(window: CGSize(width: 747, height: 560)).compact)
        #expect(SettingsPlacement(window: .zero).card.size == .zero)
    }

    /// With eleven pages, Advanced and Chromium Settings fell off the end of the list in a small window: its rows stand closer there.
    @Test func everyPageFitsInTheList() {
        let count = SettingsPage.sections.count
        for size in [CGSize(width: 640, height: 420), CGSize(width: 900, height: 420), CGSize(width: 1000, height: 560), CGSize(width: 1440, height: 900)] {
            let p = SettingsPlacement(window: size), list = SettingsList(height: p.card.height, compact: p.compact, count: count, groups: SettingsPage.groups)
            let rows = (0..<count).map(list.row)
            #expect(rows[0].y == (p.compact ? 12 : 96))
            #expect(zip(rows, rows.dropFirst()).allSatisfy { $0.y + $0.height <= $1.y }, "\(size): none over another")
            #expect(rows.allSatisfy { $0.height >= 16 }, "\(size): room for a name")
            #expect(rows[count - 1].y + rows[count - 1].height < list.line && list.line < list.foot, "\(size)")
            #expect(list.foot + SettingsList.rowHeight <= p.card.height, "\(size): Chromium Settings is on the card")
        }
        let roomy = SettingsList(height: 600, compact: false, count: count, groups: SettingsPage.groups)
        #expect(roomy.row(1).y - roomy.row(0).y == 30 && roomy.row(0).height == 28 && roomy.foot == 560 && roomy.line == 550)
        // General and Appearance, then a space before Sidebar.
        #expect(SettingsPage.groups == [2, 6, 10] && roomy.row(2).y - roomy.row(1).y == 40)
    }

    @Test func escapeUndoesTheLastThingOpened() {
        #expect(SettingsOverlay.escape(typing: true, searching: true) == .endEditing)
        #expect(SettingsOverlay.escape(typing: false, searching: true) == .clearSearch)
        #expect(SettingsOverlay.escape(typing: false, searching: false) == .close)
    }

    @Test func commandsOnThePageCloseIt() {
        for id in ["newTab", "editURL", "findNext", "nextTab", "openPasswords", "newSpace", "importData", "space3", "a command yet to come"] {
            #expect(SettingsOverlay.closes(for: id), "\(id)")
        }
        for id in ["settings", "quickActions", "toggleSidebar", "appearanceDark", "closeTab"] { #expect(!SettingsOverlay.closes(for: id), "\(id)") }
    }

    /// Edit ▸ Find…, and the keys given to it, search Settings while it is up; Go Back and Go Forward turn its pages.
    @Test func findBackAndForwardAreItsOwn() {
        #expect(SettingsOverlay.command(for: "find") == .find)
        #expect(SettingsOverlay.command(for: "goBack") == .back)
        #expect(SettingsOverlay.command(for: "goForward") == .forward)
        for id in ["find", "goBack", "goForward"] { #expect(!SettingsOverlay.closes(for: id), "\(id)") }
        for id in ["findNext", "newTab", "settings"] { #expect(SettingsOverlay.command(for: id) == nil, "\(id)") }
    }
}
