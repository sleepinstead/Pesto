import Testing
@testable import PestoCore

/// The tab's menu in Dia's order, and what ⌘N opens.
struct TabMenuTests {
    @Test func aPlainTabsMenuIsShort() {
        let rows = TabMenu.sections(.init())
        #expect(rows == [
            [.rename, .changeIcon],
            [.pin, .favorite, .duplicate, .mute],
            [.split, .moveToFolder, .moveToSpace],
            [.copyLink, .share, .more([.container, .searchEngine, .cast, .unload])],
            [.close, .closeOthers, .closeBelow],
        ])
    }

    @Test func aPinnedTabKeepsItsAddressRowsAndNoCloseOthers() {
        var t = TabMenu.Tab()
        t.pinned = true
        t.named = true
        t.ownIcon = true
        let rows = TabMenu.sections(t)
        #expect(rows[0] == [.rename, .pageTitle, .changeIcon, .siteIcon])
        #expect(rows[3].contains(.editPinnedURL))
        #expect(rows.last == [.close])
        t.isLive = true
        #expect(!TabMenu.sections(t)[3].contains(.editPinnedURL), "a live folder's tab has no address of its own to edit")
    }

    @Test func groupsReplaceFoldersOnCards() {
        var t = TabMenu.Tab()
        t.cards = true
        t.splits = false
        #expect(TabMenu.sections(t)[2] == [.newGroup, .moveToGroup, .moveToSpace])
    }

    @Test func aNoteHasNothingOfTheWebs() {
        var t = TabMenu.Tab()
        t.isWeb = false
        t.isNote = true
        #expect(TabMenu.sections(t)[3] == [.copyLink, .deleteNote, .more([.container, .unload])])
    }

    @Test func aWindowOfItsOwnPinsNothing() {
        var t = TabMenu.Tab()
        t.ownWindow = true
        let rows = TabMenu.sections(t)
        #expect(rows[1] == [.duplicate, .mute])
        #expect(rows[2] == [.split, .moveToSpace])
    }

    @Test func commandNOpensAWindowWithItsOwnTabs() {
        #expect(NewWindow.kind(incognito: false, spacesShown: true, forSpace: false) == .ownTabs)
        #expect(NewWindow.kind(incognito: false, spacesShown: false, forSpace: false) == .spaces, "the spaces stay reachable")
        #expect(NewWindow.kind(incognito: false, spacesShown: true, forSpace: true) == .spaces)
        #expect(NewWindow.kind(incognito: true, spacesShown: true, forSpace: false) == .incognito)
    }
}
