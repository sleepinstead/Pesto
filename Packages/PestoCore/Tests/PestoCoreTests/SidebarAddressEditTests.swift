import PestoCore
import Foundation
import Testing

/// The sidebar URL field edited in place (bug-344): what a click does and where Return goes.
struct SidebarAddressEditTests {
    @Test(.bug(id: "bug-900"))
    func aFilePathLoadsInTheSidebarAddressField() {
        #expect(SidebarAddressEdit.commit(typed: "/tmp/a b.html", currentURL: "https://example.com/", pinned: false, searchURL: { "https://search.test/?q=\($0)" }) == .load("file:///tmp/a%20b.html"))
    }

    let search: (String) -> String = { "https://search.test/?q=" + $0.replacingOccurrences(of: " ", with: "+") }

    /// Off is Arc's field (the command bar); on, a click edits in place. With no tab there is no
    /// address to edit, so the bar makes a new tab either way.
    @Test(.bug(id: "bug-344"))
    func clickEditsInPlaceOnlyWhenTurnedOnAndATabIsSelected() {
        #expect(SidebarAddressEdit.click(editInPlace: true, hasTab: true) == .editInPlace)
        #expect(SidebarAddressEdit.click(editInPlace: false, hasTab: true) == .commandBarEditURL)
        #expect(SidebarAddressEdit.click(editInPlace: true, hasTab: false) == .commandBarNewTab)
        #expect(SidebarAddressEdit.click(editInPlace: false, hasTab: false) == .commandBarNewTab)
    }

    /// Return loads an address, or searches for anything else, in the tab; an empty field loads nothing.
    @Test(.bug(id: "bug-344"))
    func returnLoadsAnAddressOrASearchInTheTab() {
        let page = "https://example.org/a"
        #expect(SidebarAddressEdit.commit(typed: "example.org/b", currentURL: page, pinned: false, searchURL: search) == .load("https://example.org/b"))
        #expect(SidebarAddressEdit.commit(typed: "  other.test  ", currentURL: page, pinned: false, searchURL: search) == .load("https://other.test"))
        #expect(SidebarAddressEdit.commit(typed: "pesto browser", currentURL: page, pinned: false, searchURL: search) == .load("https://search.test/?q=pesto+browser"))
        #expect(SidebarAddressEdit.commit(typed: page, currentURL: page, pinned: false, searchURL: search) == .load(page))
        #expect(SidebarAddressEdit.commit(typed: " \n", currentURL: page, pinned: false, searchURL: search) == SidebarAddressEdit.Commit.none)
    }

    /// A pinned tab keeps to its host, as with ⌘L: another host opens in a new Today tab.
    @Test(.bug(id: "bug-344"))
    func aPinnedTabSendsAnotherHostToANewTab() {
        let page = "https://example.org/a"
        #expect(SidebarAddressEdit.commit(typed: "example.org/b", currentURL: page, pinned: true, searchURL: search) == .load("https://example.org/b"))
        #expect(SidebarAddressEdit.commit(typed: "other.test", currentURL: page, pinned: true, searchURL: search) == .newTab("https://other.test"))
        #expect(SidebarAddressEdit.commit(typed: "pesto browser", currentURL: page, pinned: true, searchURL: search) == .newTab("https://search.test/?q=pesto+browser"))
    }

    /// Discord #help 25 Nov: with the toolbar on, the switch was greyed out. It now applies to the
    /// toolbar's address too. The developer bar edits in place either way, as in Arc (bug-42).
    @Test func theToolbarAddressEditsInPlaceWhenTurnedOn() {
        #expect(SidebarAddressEdit.toolbarClick(developer: false, editInPlace: true, hasTab: true) == .editInPlace)
        #expect(SidebarAddressEdit.toolbarClick(developer: false, editInPlace: false, hasTab: true) == .commandBarEditURL)
        #expect(SidebarAddressEdit.toolbarClick(developer: true, editInPlace: false, hasTab: true) == .editInPlace)
        #expect(SidebarAddressEdit.toolbarClick(developer: true, editInPlace: true, hasTab: true) == .editInPlace)
        #expect(SidebarAddressEdit.toolbarClick(developer: false, editInPlace: true, hasTab: false) == .commandBarNewTab)
    }

    /// Off in a settings.json written before bug-344, and it survives a save.
    @Test(.bug(id: "bug-344"))
    func settingDefaultsOffAndRoundTrips() throws {
        let decoder = JSONDecoder()
        let older = try decoder.decode(AppSettings.self, from: Data("{}".utf8))
        #expect(!older.editAddressInPlace)
        var on = older
        on.editAddressInPlace = true
        #expect(try decoder.decode(AppSettings.self, from: JSONEncoder().encode(on)).editAddressInPlace)
    }
}

/// A press outside the sidebar's address while it is open (bug-691, bug-692).
struct SidebarAddressOutsideClickTests {
    /// Arc 1.174.1: a click on empty space in the floating sidebar closes the address panel and
    /// leaves the sidebar out. That panel takes the keys only when a click needs them, so the bar
    /// never lost them and stayed open.
    @Test(.bug(id: "bug-691"))
    func aClickInTheFloatingSidebarClosesTheBar() {
        #expect(SidebarAddressOutsideClick.closesBar(barOpen: true, inFloatingSidebar: true))
        #expect(!SidebarAddressOutsideClick.closesBar(barOpen: true, inFloatingSidebar: false))
        #expect(!SidebarAddressOutsideClick.closesBar(barOpen: false, inFloatingSidebar: true))
    }

    /// bug-344's promise: a click elsewhere puts the address back. A click in the sidebar's own window
    /// (empty space, a row, the toolbar) never moved the keys, so the field kept them (bug-692). A click
    /// on the field itself is editing.
    @Test(.bug(id: "bug-692"))
    func aClickElsewhereInTheSidebarsWindowEndsTheEdit() {
        #expect(SidebarAddressOutsideClick.endsEdit(editing: true, inSidebarsWindow: true, onField: false))
        #expect(!SidebarAddressOutsideClick.endsEdit(editing: true, inSidebarsWindow: true, onField: true))
        // Another window (the page): its key change ends the edit already.
        #expect(!SidebarAddressOutsideClick.endsEdit(editing: true, inSidebarsWindow: false, onField: false))
        #expect(!SidebarAddressOutsideClick.endsEdit(editing: false, inSidebarsWindow: true, onField: false))
    }
}
