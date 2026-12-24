import Testing
@testable import PestoCore

/// The tab's menu, and what ⌘N opens.
struct TabMenuTests {
    /// What the owner kept (24 Dec 2026); the rest is under More.
    @Test func aPlainTabsMenuIsShort() {
        #expect(TabMenu.sections(.init()) == [
            [.rename, .pin, .favorite, .duplicate],
            [.split, .moveTo([.moveToFolder, .moveToSpace])],
            [.copyLink, .more([[.changeIcon], [.mute, .share], [.container, .cast, .unload], [.closeOthers, .closeBelow]])],
            [.close],
        ])
    }

    private func more(_ t: TabMenu.Tab) -> [[TabMenu.Row]] {
        TabMenu.sections(t).joined().compactMap { if case .more(let rows) = $0 { return rows } else { return nil } }.first ?? []
    }

    @Test func aPinnedTabKeepsItsAddressRowsAndNoCloseOthers() {
        var t = TabMenu.Tab()
        t.pinned = true
        t.named = true
        t.ownIcon = true
        #expect(more(t) == [[.pageTitle, .changeIcon, .siteIcon], [.mute, .share, .editPinnedURL], [.container, .cast, .unload]])
        #expect(TabMenu.sections(t).last == [.close])
    }

    @Test func aNoteHasNothingOfTheWebs() {
        var t = TabMenu.Tab()
        t.isWeb = false
        t.isNote = true
        #expect(more(t) == [[.changeIcon], [.mute, .deleteNote], [.container, .unload], [.closeOthers, .closeBelow]])
    }

    @Test func aWindowOfItsOwnPinsNothing() {
        var t = TabMenu.Tab()
        t.ownWindow = true
        let rows = TabMenu.sections(t)
        #expect(rows[0] == [.rename, .duplicate])
        #expect(rows[1] == [.split, .moveToSpace])
    }

    @Test func commandNOpensAWindowWithItsOwnTabs() {
        #expect(NewWindow.kind(incognito: false, spacesShown: true, forSpace: false) == .ownTabs)
        #expect(NewWindow.kind(incognito: false, spacesShown: false, forSpace: false) == .spaces, "the spaces stay reachable")
        #expect(NewWindow.kind(incognito: false, spacesShown: true, forSpace: true) == .spaces)
        #expect(NewWindow.kind(incognito: true, spacesShown: true, forSpace: false) == .incognito)
    }
}
