import PestoCore
import Foundation
import Testing

/// What a move, Duplicate and New Tab in Folder do to a folder or a group.
struct TabGroupEditsTests {
    let space = UUID()

    func lookup(_ all: [SidebarItem]) -> (UUID) -> SidebarItem? {
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        return { byID[$0] }
    }

    /// Arc unpacks a folder moved into Today, but not a Tidy Tabs group or a ⌘-click group. A tab is no folder, so it never
    /// unpacks. bug-1405 asked for folders in Today: Arc keeps them in Pinned.
    @Test(.bug(id: "bug-1405"))
    func aFolderMovedIntoTodayUnpacks() {
        var link = SidebarItem.folder("Group 1", parent: nil)
        link.linkGroup = true
        let folder = SidebarItem.folder("Work", parent: nil), tidy = SidebarItem.tabGroup("Reading", parent: nil)
        #expect(TabGroupEdits.unpacksIntoToday(folder))
        #expect(!TabGroupEdits.unpacksIntoToday(tidy))
        #expect(!TabGroupEdits.unpacksIntoToday(link))
        let tab = SidebarItem.tab("https://t.example", parent: nil)
        #expect(!TabGroupEdits.unpacksIntoToday(tab))
    }

    /// Duplicate on Trip: a copy of the group and of what it holds, in order. A tab's copy is a
    /// new tab on its page with its name and icon, read; a split's keeps its sizes, grid and focus on the copies; a ⌘-click
    /// group's copy is a plain group.
    @Test func duplicateCopiesTheGroupAndWhatItHolds() throws {
        var today = SidebarItem.container(.today(spaceID: space))
        var trip = SidebarItem.folder("Trip", parent: today.id)
        trip.folderSymbol = FolderSymbol.allCases.first
        trip.folderSystemSymbol = "airplane"
        trip.folderIcon = .white
        var tab = SidebarItem.tab("https://a.example/?utm_source=x", title: "A", parent: trip.id)
        tab.title = "Mine"
        tab.isUnread = true
        if var t = tab.tab {
            t.faviconKey = "a.example"
            t.customIconKey = "emoji:🍝"
            t.timeLastActiveAt = Date(timeIntervalSince1970: 1)
            tab.data = .tab(t)
        }
        var split = SidebarItem.split(parent: trip.id)
        let p0 = SidebarItem.tab("https://p0.example", parent: split.id), p1 = SidebarItem.tab("https://p1.example", parent: split.id)
        var data = SplitData()
        data.orientation = .vertical
        data.widthFactors = [p0.id: 0.3, p1.id: 0.7]
        data.focusTabID = p1.id
        data.grid = SplitGridFactors(columns: [0.4, 0.6], rows: [0.5, 0.5])
        split.data = .split(data)
        split.children = [p0.id, p1.id]
        var inner = SidebarItem.folder("Group 1", parent: trip.id)
        inner.linkGroup = true
        let i0 = SidebarItem.tab("https://i0.example", parent: inner.id)
        inner.children = [i0.id]
        trip.children = [tab.id, split.id, inner.id]
        today.children = [trip.id]
        let all = lookup([today, trip, tab, split, p0, p1, inner, i0])
        let opener = UUID(), now = Date(timeIntervalSince1970: 1_000)

        let copy = try #require(TabGroupEdits.duplicate(trip.id, item: all, opener: opener, now: now))
        let byID = Dictionary(uniqueKeysWithValues: copy.items.map { ($0.id, $0) })
        #expect(copy.items.count == 7, "the group, the tab, the split and its two panes, the group inside and its tab")
        #expect(Set(copy.items.map(\.id)).isDisjoint(with: [today.id, trip.id, tab.id, split.id, p0.id, p1.id, inner.id, i0.id]))
        #expect(copy.items.allSatisfy { $0.createdAt == now && copy.originals[$0.id] != nil })
        let group = try #require(byID[copy.group])
        #expect(group.parentID == today.id && group.title == "Trip" && group.isFolder && !group.isTabGroup && !group.isLinkGroup)
        #expect(group.folderSymbol == trip.folderSymbol && group.folderSystemSymbol == "airplane" && group.folderIcon == .white,
                "the copy has the group's icon")
        #expect(group.children.map { copy.originals[$0] } == [tab.id, split.id, inner.id], "in order")
        #expect(group.children.allSatisfy { byID[$0]?.parentID == group.id })

        let tabCopy = try #require(byID[group.children[0]])
        let t = try #require(tabCopy.tab)
        #expect(tabCopy.title == "Mine" && t.url == "https://a.example/?utm_source=x" && t.savedURL == t.url && t.savedTitle == "A")
        #expect(t.faviconKey == "a.example" && t.activeTabBeforeCreationID == opener)
        #expect(t.customIconKey == nil, "Duplicate does not copy a custom icon")
        #expect(!tabCopy.isUnread && t.timeLastActiveAt == nil, "read and never visited, as Duplicate leaves a tab")

        let splitCopy = try #require(byID[group.children[1]]), s = try #require(splitCopy.split)
        let panes = splitCopy.children
        #expect(panes.map { copy.originals[$0] } == [p0.id, p1.id] && panes.allSatisfy { byID[$0]?.parentID == splitCopy.id })
        #expect(s.orientation == .vertical && s.focusTabID == panes[1] && s.widthFactors == [panes[0]: 0.3, panes[1]: 0.7])
        #expect(s.grid == SplitGridFactors(columns: [0.4, 0.6], rows: [0.5, 0.5]), "a grid split's copy keeps its sizes")

        let innerCopy = try #require(byID[group.children[2]])
        #expect(innerCopy.title == "Group 1" && !innerCopy.isLinkGroup && innerCopy.children.map { copy.originals[$0] } == [i0.id],
                "a ⌘-click group's copy is a plain group, so it stays with one tab")
    }

    /// Arc's folder menu has Duplicate (Arc 1.174, read over AX), and so does a plain folder's in Pesto (bug-2081): a folder
    /// that is no group, with a folder in it, copies whole, names kept, nothing in it shared with the original.
    @Test(.bug(id: "bug-2081"))
    func aPlainFolderDuplicatesWithItsSubfolders() throws {
        var pinned = SidebarItem.container(.pinned(spaceID: space))
        var projects = SidebarItem.folder("Projects", parent: pinned.id)
        projects.folderSystemSymbol = "folder"
        var template = SidebarItem.folder("Template", parent: projects.id)
        let a = SidebarItem.tab("https://a.example", parent: projects.id)
        let b = SidebarItem.tab("https://b.example", parent: template.id)
        template.children = [b.id]
        projects.children = [a.id, template.id]
        pinned.children = [projects.id]
        let copy = try #require(TabGroupEdits.duplicate(projects.id, item: lookup([pinned, projects, template, a, b]), opener: nil,
                                                        now: Date(timeIntervalSince1970: 1)))
        let byID = Dictionary(uniqueKeysWithValues: copy.items.map { ($0.id, $0) })
        let folder = try #require(byID[copy.group])
        #expect(folder.title == "Projects" && !folder.isTabGroup && folder.folderSystemSymbol == "folder")
        #expect(folder.children.map { copy.originals[$0] } == [a.id, template.id])
        let inner = try #require(byID[folder.children[1]])
        #expect(inner.title == "Template" && inner.isFolder && inner.children.map { copy.originals[$0] } == [b.id])
        #expect(byID[inner.children[0]]?.tab?.url == "https://b.example")
    }

    /// A grid split's column and row sizes (`SplitData.grid`) go with its copy, as its orientation and widths do, so the
    /// copy's grid is drawn at the same sizes, as Duplicate on the split itself leaves it (SidebarStore.duplicateSplit).
    @Test func duplicateKeepsAGridSplitsSizes() throws {
        var today = SidebarItem.container(.today(spaceID: space))
        var trip = SidebarItem.folder("Trip", parent: today.id)
        var split = SidebarItem.split(parent: trip.id)
        let panes = (0..<4).map { SidebarItem.tab("https://p\($0).example", parent: split.id) }
        var data = SplitData()
        data.grid = SplitGridFactors(columns: [0.3, 0.7], rows: [0.6, 0.4])
        split.data = .split(data)
        split.children = panes.map(\.id)
        trip.children = [split.id]
        today.children = [trip.id]
        let copy = try #require(TabGroupEdits.duplicate(trip.id, item: lookup([today, trip, split] + panes), opener: nil,
                                                        now: Date(timeIntervalSince1970: 0)))
        let group = try #require(copy.items.first { $0.id == copy.group })
        let splitCopy = try #require(copy.items.first { $0.id == group.children.first })
        #expect(splitCopy.split?.grid == SplitGridFactors(columns: [0.3, 0.7], rows: [0.6, 0.4]))
    }

    /// A Tidy Tabs group's copy is a plain group of its name; a tab and an unknown id give none.
    @Test func duplicateMakesAPlainGroupOfATidyTabsGroup() throws {
        var today = SidebarItem.container(.today(spaceID: space))
        var tidy = SidebarItem.tabGroup("Reading", parent: today.id)
        let read = SidebarItem.tab("https://read.example", parent: tidy.id)
        tidy.children = [read.id]
        today.children = [tidy.id]
        let all = lookup([today, tidy, read])
        let copy = try #require(TabGroupEdits.duplicate(tidy.id, item: all, opener: nil, now: Date(timeIntervalSince1970: 0)))
        let group = try #require(copy.items.first { $0.id == copy.group })
        #expect(group.title == "Reading" && group.isFolder && !group.isTabGroup && group.children.count == 1)
        for id in [read.id, today.id, UUID()] {
            #expect(TabGroupEdits.duplicate(id, item: all, opener: nil, now: Date(timeIntervalSince1970: 0)) == nil)
        }
    }

    /// ⌥⌘T's group: the folder or group around the open tab, a pane's split's group, a Tidy Tabs or ⌘-click group, a
    /// group inside a group; none for a loose tab, a loose split's pane, or a favorite.
    @Test func newTabInGroupGoesToTheOpenTabsGroup() {
        var favorites = SidebarItem.container(.favorites(spaceID: space)), pinned = SidebarItem.container(.pinned(spaceID: space))
        var today = SidebarItem.container(.today(spaceID: space))
        var work = SidebarItem.folder("Work", parent: pinned.id)
        var inner = SidebarItem.folder("Group 1", parent: work.id)
        var split = SidebarItem.split(parent: work.id), looseSplit = SidebarItem.split(parent: today.id)
        var tidy = SidebarItem.tabGroup("Reading", parent: today.id)
        let w = SidebarItem.tab("https://w.example", parent: work.id), i = SidebarItem.tab("https://i.example", parent: inner.id)
        let pane = SidebarItem.tab("https://pane.example", parent: split.id), loosePane = SidebarItem.tab("https://lp.example", parent: looseSplit.id)
        let read = SidebarItem.tab("https://read.example", parent: tidy.id)
        let loose = SidebarItem.tab("https://loose.example", parent: today.id), favorite = SidebarItem.tab("https://f.example", parent: favorites.id)
        inner.children = [i.id]
        split.children = [pane.id]
        looseSplit.children = [loosePane.id]
        work.children = [w.id, inner.id, split.id]
        tidy.children = [read.id]
        favorites.children = [favorite.id]
        pinned.children = [work.id]
        today.children = [tidy.id, looseSplit.id, loose.id]
        let all = lookup([favorites, pinned, today, work, inner, split, looseSplit, tidy, w, i, pane, loosePane, read, loose, favorite])
        #expect(TabGroupEdits.group(of: w.id, item: all) == work.id)
        #expect(TabGroupEdits.group(of: i.id, item: all) == inner.id)
        #expect(TabGroupEdits.group(of: pane.id, item: all) == work.id)
        #expect(TabGroupEdits.group(of: read.id, item: all) == tidy.id)
        for id in [loose.id, loosePane.id, favorite.id, work.id, UUID()] {
            #expect(TabGroupEdits.group(of: id, item: all) == nil)
        }
    }
}
