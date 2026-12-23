import PestoCore
import Testing

/// The Little Window's "Open in" menu (bug-331).
struct LittleMoveMenuTests {
    /// The space "Open in" names leads the list, the rest keep the sidebar's order.
    @Test(.bug(id: "bug-331"))
    func theTargetSpaceComesFirst() {
        #expect(LittleMoveMenu.order(["Home", "Work", "Alpha", "Bravo"], target: "Work") == ["Work", "Home", "Alpha", "Bravo"])
        #expect(LittleMoveMenu.order(["Home", "Work"], target: "Home") == ["Home", "Work"])
        #expect(LittleMoveMenu.order(["Home", "Work"], target: "Gone") == ["Home", "Work"])
    }

    /// With one space the menu has nowhere to send the page, so there's no ⌄.
    @Test(.bug(id: "bug-331"))
    func oneSpaceHasNoChevron() {
        #expect(!LittleMoveMenu.showsChevron(spaces: 1))
        #expect(LittleMoveMenu.showsChevron(spaces: 2))
    }
}
