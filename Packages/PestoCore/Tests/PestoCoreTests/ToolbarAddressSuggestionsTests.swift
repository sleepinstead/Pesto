import Foundation
import Testing
@testable import PestoCore

/// Settings ▸ General ▸ Address bar ▸ "Show suggestions under the toolbar’s address" (Pesto's own, not in Arc: Zen's and
/// Chrome's address bar, asked for by the reporter, 5 Dec 2026).
struct ToolbarAddressSuggestionsTests {
    /// On, ⌘L and a click on the toolbar's address edit it where it is, with the suggestions dropping under it, on every
    /// bar. Off, only the developer bar's ⌘L does, as in Arc, and ordinary sites keep the centred bar. A new tab, or a
    /// window whose toolbar isn't on screen, opens the centred bar either way.
    @Test func theToolbarsAddressDropsItsSuggestionsWhenTurnedOn() {
        #expect(ToolbarAddressPanel.opens(editingURL: true, barShown: true, developer: false, enabled: true))
        #expect(!ToolbarAddressPanel.opens(editingURL: true, barShown: true, developer: false, enabled: false), "off: Arc's centred bar")
        #expect(ToolbarAddressPanel.opens(editingURL: true, barShown: true, developer: true, enabled: false),
                "the developer bar's ⌘L, as in Arc (DeveloperBarPanel)")
        #expect(!ToolbarAddressPanel.opens(editingURL: false, barShown: true, developer: false, enabled: true), "⌘T: a new tab")
        #expect(!ToolbarAddressPanel.opens(editingURL: true, barShown: false, developer: false, enabled: true), "no toolbar on screen")
    }

    /// The address is edited in its own box, and the suggestions hang under it: as wide as the box, a gap below it. They were
    /// one panel across the whole page, over the toolbar.
    @Test(.bug(id: "bug-2290")) func theSuggestionsHangUnderTheAddressBox() {
        #expect(ToolbarAddressPanel.height(rows: 0, boxHeight: 30) == 30)
        #expect(ToolbarAddressPanel.height(rows: 1, boxHeight: 30) == 30 + 6 + 8 + 44 + 8)
        #expect(ToolbarAddressPanel.span(boxX: 200, boxWidth: 700, windowMinX: 0, windowMaxX: 1400) == (200, 700))
        // A split pane's short address: wide enough to read, inside the window.
        #expect(ToolbarAddressPanel.span(boxX: 200, boxWidth: 120, windowMinX: 0, windowMaxX: 1400) == (200, 320))
        #expect(ToolbarAddressPanel.span(boxX: 1200, boxWidth: 120, windowMinX: 0, windowMaxX: 1400) == (1400 - 8 - 320, 320))
        #expect(ToolbarAddressPanel.span(boxX: 100, boxWidth: 120, windowMinX: 0, windowMaxX: 300) == (8, 284))
    }

    /// On, a click on the toolbar's address goes to the panel, also where "Edit the address in place" is on (the panel edits
    /// in place too, and lists suggestions) and on the developer bar. Off, nothing changes.
    @Test func aClickOnTheToolbarAddressOpensThePanel() {
        for developer in [false, true] {
            for editInPlace in [false, true] {
                #expect(SidebarAddressEdit.toolbarClick(developer: developer, editInPlace: editInPlace, suggestionsUnder: true,
                                                        hasTab: true) == .commandBarEditURL)
                #expect(SidebarAddressEdit.toolbarClick(developer: developer, editInPlace: editInPlace, suggestionsUnder: false, hasTab: true)
                        == SidebarAddressEdit.toolbarClick(developer: developer, editInPlace: editInPlace, hasTab: true))
            }
        }
        #expect(SidebarAddressEdit.toolbarClick(developer: false, editInPlace: false, suggestionsUnder: true, hasTab: false) == .commandBarNewTab)
    }

    /// On by default, as in Dia; saved, reported, and found by Settings search.
    @Test func suggestionsUnderToolbarAddressIsOnByDefaultAndSaved() throws {
        let older = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(older.suggestionsUnderToolbarAddress)
        #expect(AppSettings().suggestionsUnderToolbarAddress)
        var off = AppSettings()
        off.suggestionsUnderToolbarAddress = false
        #expect(try !JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(off)).suggestionsUnderToolbarAddress)
        #expect(SettingsCatalog.row("Suggestions under the address", on: .toolbar) != nil)
    }
}
