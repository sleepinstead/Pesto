import Testing
import PestoCore

/// The menus on favorites, folders and splits follow the tab menu's order: the essentials, the rest under More.
struct SidebarItemMenusTests {
    @Test func aFavoritesMenuFollowsATabs() {
        #expect(FavoriteMenu.sections(.init()) == [
            [.rename, .unfavorite, .duplicate], [.split],
            [.copyLink, .more([[.changeIcon, .tileColor], [.mute, .share, .editPinnedURL], [.unload]])], [.remove],
        ])
        var t = FavoriteMenu.Tile()
        t.loaded = true
        t.ownIcon = true
        t.badge = true
        t.calendar = true
        t.splits = false
        #expect(FavoriteMenu.sections(t) == [
            [.rename, .unfavorite, .duplicate],
            [.copyLink, .more([[.changeIcon, .siteIcon, .tileColor], [.calendar, .badge], [.mute, .share, .editPinnedURL], [.unload]])],
            [.close, .remove],
        ], "a loaded page can close and keep its tile, and no empty section where the split was")
    }

    @Test func aProfilesFavoriteMovesBetweenProfilesAndHasNoPinnedToGoTo() {
        var t = FavoriteMenu.Tile()
        t.shared = true
        #expect(FavoriteMenu.sections(t)[0] == [.rename, .duplicate])
        #expect(FavoriteMenu.sections(t)[1] == [.split, .moveToProfile])
    }

    @Test func aFoldersMenu() {
        #expect(FolderMenu.sections == [
            [.rename, .changeIcon],
            [.newTab, .moveToSpace, .more([[.iconColor], [.newFolder, .duplicate], [.copyLinks, .share]])],
            [.delete],
        ])
    }

    @Test func aSplitsMenu() {
        #expect(SplitMenu.sections(renamed: false, onTile: false, pinned: false, open: true) == [
            [.rename, .changeIcon], [.addTab, .orientation, .separate], [.panes],
            [.moveToSpace, .more([[.duplicate, .share], [.closeBelow]])], [.remove, .closeOthers],
        ])
        #expect(SplitMenu.sections(renamed: true, onTile: true, pinned: true, open: true).first == [.rename])
        #expect(SplitMenu.sections(renamed: true, onTile: true, pinned: true, open: true)[3] == [.moveToSpace, .more([[.resetName], [.duplicate, .share]])])
        #expect(SplitMenu.sections(renamed: false, onTile: false, pinned: true, open: true).last == [.close, .remove])
        #expect(SplitMenu.sections(renamed: false, onTile: false, pinned: true, open: false).last == [.remove])
        #expect(SplitMenu.orientationTitle(.vertical) == "Arrange Side by Side")
        #expect(SplitMenu.orientationTitle(.horizontal) == "Arrange Top to Bottom")
    }

    /// A split pane's own menu: Flip is only there while the layouts, which do the same, aren't.
    @Test func aPanesMenu() {
        #expect(PaneMenu.sections(layouts: true) == [[.layouts], [.swap, .separate], [.minimize, .close]])
        #expect(PaneMenu.sections(layouts: false) == [[.flip, .swap, .separate], [.minimize, .close]])
    }
}
