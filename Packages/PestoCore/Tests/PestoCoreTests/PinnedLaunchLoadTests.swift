import Foundation
import Testing
@testable import PestoCore

/// Settings ▸ General ▸ "Load pinned tabs when Pesto opens" (Pesto's own, not in Arc: asked by the reporter, a Zen user,
/// bug-1283).
struct PinnedLaunchLoadTests {
    private func tab(_ url: String, parent: UUID) -> SidebarItem { .tab(url, parent: parent) }

    /// Each space's Favorites, then its pinned tabs top to bottom, into folders and splits, in the order of the spaces.
    /// Today's tabs aren't loaded.
    @Test(.bug(id: "bug-1283"))
    func favoritesThenPinnedTabsInSidebarOrder() {
        let first = UUID(), second = UUID()
        var favorites = SidebarItem.container(.favorites(spaceID: first))
        var pinned = SidebarItem.container(.pinned(spaceID: first))
        var today = SidebarItem.container(.today(spaceID: first))
        var otherPinned = SidebarItem.container(.pinned(spaceID: second))
        let otherFavorites = SidebarItem.container(.favorites(spaceID: second))
        let fav = tab("https://cal.example/", parent: favorites.id)
        let mail = tab("https://mail.example/", parent: pinned.id)
        var folder = SidebarItem.folder("Work", parent: pinned.id)
        let docs = tab("https://docs.example/", parent: folder.id)
        let loose = tab("https://shop.example/", parent: today.id)
        let other = tab("https://other.example/", parent: otherPinned.id)
        favorites.children = [fav.id]
        folder.children = [docs.id]
        pinned.children = [mail.id, folder.id]
        today.children = [loose.id]
        otherPinned.children = [other.id]
        let items = [favorites, pinned, today, otherPinned, otherFavorites, fav, mail, folder, docs, loose, other]
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

        let containers = [favorites.id, pinned.id, otherFavorites.id, otherPinned.id]
        #expect(PinnedLaunchLoad.tabs(in: containers) { byID[$0] } == [fav.id, mail.id, docs.id, other.id])
        #expect(PinnedLaunchLoad.tabs(in: []) { byID[$0] }.isEmpty)
    }
}
