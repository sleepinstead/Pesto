import CoreGraphics
import Testing
@testable import PestoCore

@Suite struct SettingsPlacementTests {
    @Test func inTheMiddleAtItsOwnSize() {
        let p = SettingsPlacement(window: CGSize(width: 1440, height: 900))
        #expect(p.card == CGRect(x: 280, y: 130, width: 880, height: 640))
        #expect(!p.compact && p.listWidth == 210)
    }

    @Test func smallWindowsGetIconsAndKeepTheMargin() {
        let p = SettingsPlacement(window: CGSize(width: 720, height: 560))
        #expect(p.card == CGRect(x: 24, y: 24, width: 672, height: 512))
        #expect(p.compact && p.listWidth == 54)
        // The smallest browser window there is.
        #expect(SettingsPlacement(window: CGSize(width: 640, height: 420)).card == CGRect(x: 24, y: 24, width: 592, height: 372))
        #expect(!SettingsPlacement(window: CGSize(width: 808, height: 560)).compact)
        #expect(SettingsPlacement(window: CGSize(width: 807, height: 560)).compact)
        #expect(SettingsPlacement(window: .zero).card.size == .zero)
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
