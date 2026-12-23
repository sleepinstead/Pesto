import PestoCore
import Testing

/// bug-663 follow-up (22 Nov 2026): Arc 1.174.1's ⌘L on a local page edits the developer bar in place, its
/// suggestions dropping across the page card; an ordinary site keeps the centred bar.
struct DeveloperBarPanelTests {
    @Test(.bug(id: "bug-663"))
    func onlyTheDeveloperBarEditsInPlace() {
        #expect(DeveloperBarPanel.opens(editingURL: true, barIsDeveloper: true, barShown: true))
        #expect(!DeveloperBarPanel.opens(editingURL: true, barIsDeveloper: false, barShown: true), "an ordinary site: the centred bar")
        #expect(!DeveloperBarPanel.opens(editingURL: true, barIsDeveloper: true, barShown: false), "the toolbar hidden")
        #expect(!DeveloperBarPanel.opens(editingURL: false, barIsDeveloper: true, barShown: true), "⌘T: a new tab's bar")
    }

    /// The field row is the bar's 40, the command bar's rows under it.
    @Test(.bug(id: "bug-663"))
    func heightHoldsTheRows() {
        #expect(DeveloperBarPanel.height(rows: 5) == 276)
        #expect(DeveloperBarPanel.height(rows: 0) == 40)
        #expect(DeveloperBarPanel.height(rows: 1) == 40 + 8 + 44 + 8)
    }
}
