import PestoCore
import Testing

/// The toast after Restore in Library ▸ Archived Tabs, which stays open: it names the tab's space.
struct TabRestoredToastTests {
    @Test func namesTheSpace() {
        let back = TabRestoredToast.message(spaceTitle: "Work")
        #expect(back.text == "Back" && back.after == "in Work")
        #expect(TabRestoredToast.message(spaceTitle: "").after == "in Space")
    }
}
