import PestoCore
import Testing

/// bug-139: Arc 1.171's close buttons, as recorded in an offline Arc.
struct SidebarCloseTests {
    @Test(.bug(id: "bug-139"))
    func tabRows() {
        let open = SidebarClose.tab(pinned: true, current: true, navigatedAway: false, peeked: false)
        #expect(open.minus && open.help == "Close and Keep Pinned (⌘W)")
        let away = SidebarClose.tab(pinned: true, current: false, navigatedAway: true, peeked: false)
        #expect(away.minus && away.help == "Close and Keep Pinned", "away from its page, in the background")
        let peeked = SidebarClose.tab(pinned: true, current: false, navigatedAway: false, peeked: true)
        #expect(peeked.minus, "shown under a closed folder")
        let resting = SidebarClose.tab(pinned: true, current: false, navigatedAway: false, peeked: false)
        #expect(!resting.minus && resting.help == "Archive this tab", "loaded or not, on its own page")
        #expect(SidebarClose.tab(pinned: false, current: true, navigatedAway: false, peeked: false).help == "Archive this tab (⌘W)")
        #expect(SidebarClose.tab(pinned: false, current: false, navigatedAway: true, peeked: true).help == "Archive this tab")
    }

    /// bug-1445 asked for a minus on a pinned tab that is loaded but not the open one. Arc 1.171 draws an ✕ there, which
    /// archives it, and Pesto keeps Arc's (9 Dec 2026): only the open tab, one away from its pinned page or one
    /// under a closed folder gets the minus.
    @Test(.bug(id: "bug-1445"))
    func loadedBackgroundPinnedTabArchives() {
        let loaded = SidebarClose.tab(pinned: true, current: false, navigatedAway: false, peeked: false)
        #expect(loaded == .init(action: .archive, help: "Archive this tab"))
        #expect(!loaded.minus)
        #expect(SidebarClose.tab(pinned: true, current: true, navigatedAway: false, peeked: false).minus, "the open one")
        #expect(SidebarClose.tab(pinned: true, current: false, navigatedAway: true, peeked: false).minus, "away from its page")
    }

    /// A split's one row has one button for all of it: only an open pinned split keeps its place.
    @Test(.bug(id: "bug-139"))
    func splitRows() {
        #expect(SidebarClose.split(pinned: true, current: true) == .init(action: .keep, help: "Close this item (⌘W)"))
        #expect(SidebarClose.split(pinned: true, current: false) == .init(action: .archive, help: "Archive this item"))
        #expect(SidebarClose.split(pinned: false, current: false) == .init(action: .archive, help: "Archive this item"))
        #expect(SidebarClose.split(pinned: false, current: true) == .init(action: .archive, help: "Archive this item (⌘W)"))
    }

    @Test(.bug(id: "bug-139"))
    func commandW() {
        #expect(SidebarClose.commandW(anyToday: true) == .archive)
        #expect(SidebarClose.commandW(anyToday: false) == .keep)
    }
}
