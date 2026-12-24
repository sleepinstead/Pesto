import PestoCore
import Testing

/// What a folder's row shows at its end under the pointer.
struct FolderRowAccessoryTests {
    /// A ⌘-click group (Settings ▸ Links ▸ "Group links you ⌘-click") offers Tidy's ✕, as Dia's group header does, in the
    /// place of a closed folder's tab count or −.
    @Test(.bug(id: "bug-1104"), arguments: [true, false])
    func aCommandClickGroupOffersTheCloseButton(expanded: Bool) {
        for inSight in [true, false] {
            #expect(FolderRowAccessory.of(linkGroup: true, expanded: expanded, tabsInSight: inSight) == .close)
        }
    }

    /// Arc's − (Arc 1.177.0, measured 10 Dec 2026, bug-1337): only on a closed folder that keeps tabs in sight.
    @Test(.bug(id: "bug-1493"))
    func aClosedFolderWithTabsInSightOffersArcsMinus() {
        #expect(FolderRowAccessory.of(linkGroup: false, expanded: false, tabsInSight: true) == .closeTabsInSight)
        #expect(FolderRowAccessory.of(linkGroup: false, expanded: false, tabsInSight: false) == .count)
        #expect(FolderRowAccessory.of(linkGroup: false, expanded: true, tabsInSight: true) == nil)
        #expect(FolderRowAccessory.of(linkGroup: false, expanded: true, tabsInSight: false) == nil)
    }
}
