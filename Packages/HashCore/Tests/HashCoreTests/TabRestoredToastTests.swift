import HashCore
import Testing

/// The toast after Restore in Library ▸ Archived Tabs, which stays open: it names the tab's space.
struct TabRestoredToastTests {
    @Test func namesTheProfile() {
        let back = TabRestoredToast.message(profile: "Work")
        #expect(back.text == "Back" && back.after == "in Work")
        #expect(TabRestoredToast.message(profile: "").after == "in the sidebar")
    }
}
