import Testing
import PestoCore

/// The menus on favorites, folders and splits follow the tab menu's order (Dia's).
struct SidebarItemMenusTests {
    @Test func aFavoritesMenuFollowsATabs() {
        #expect(FavoriteMenu.sections(.init()) == [
            [.rename, .changeIcon, .tileColor], [.unfavorite, .duplicate, .mute], [.split],
            [.copyLink, .share, .editPinnedURL, .more([.unload])], [.remove],
        ])
        var t = FavoriteMenu.Tile()
        t.loaded = true
        t.ownIcon = true
        t.badge = true
        t.splits = false
        let rows = FavoriteMenu.sections(t)
        #expect(rows.last == [.close, .remove], "a loaded page can close and keep its tile")
        #expect(rows[0] == [.rename, .changeIcon, .siteIcon, .tileColor])
        #expect(rows.count == 4 && rows[2].last == .more([.badge, .unload]), "no empty section where the split was")
    }

    @Test func aProfilesFavoriteMovesBetweenProfilesAndHasNoPinnedToGoTo() {
        var t = FavoriteMenu.Tile()
        t.shared = true
        #expect(FavoriteMenu.sections(t)[1] == [.duplicate, .mute])
        #expect(FavoriteMenu.sections(t)[2] == [.split, .moveToProfile])
    }

    @Test func aFolderTakesNewTabsAndALiveOneDoesNot() {
        #expect(FolderMenu.sections(live: false)[1] == [.newTab, .newFolder, .duplicate])
        #expect(!FolderMenu.sections(live: true).joined().contains(.newTab))
        for live in [true, false] { #expect(FolderMenu.sections(live: live).last == [.delete]) }
    }

    @Test func aSplitsMenu() {
        #expect(SplitMenu.sections(renamed: false, onTile: false, pinned: false, open: true) == [
            [.rename, .changeIcon], [.addTab, .orientation, .separate], [.panes], [.duplicate, .moveToSpace, .share],
            [.remove, .closeOthers, .closeBelow],
        ])
        #expect(SplitMenu.sections(renamed: true, onTile: true, pinned: true, open: true).first == [.rename, .resetName])
        #expect(SplitMenu.sections(renamed: false, onTile: false, pinned: true, open: true).last == [.close, .remove])
        #expect(SplitMenu.sections(renamed: false, onTile: false, pinned: true, open: false).last == [.remove])
        #expect(SplitMenu.orientationTitle(.vertical) == "Arrange Side by Side")
        #expect(SplitMenu.orientationTitle(.horizontal) == "Arrange Top to Bottom")
    }
}
