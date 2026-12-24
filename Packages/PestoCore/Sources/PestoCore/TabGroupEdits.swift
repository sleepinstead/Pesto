import Foundation

/// What a move, Duplicate and New Tab in Folder do to a folder or a group.
public enum TabGroupEdits {
    /// Whether `folder` unpacks when it moves into Today (Arc): its tabs go there loose. Not Arc's tab group and a ⌘-click
    /// group, which live in Today.
    public static func unpacksIntoToday(_ folder: SidebarItem) -> Bool {
        folder.isFolder && !folder.isTabGroup && !folder.isLinkGroup
    }

    /// What Duplicate in a group's menu puts right below it.
    public struct Duplicate {
        /// The group's copy.
        public var group: UUID
        /// Every copy, the group's among them with the group's parent, each holding its own copies as children.
        public var items: [SidebarItem]
        /// Each copy's original, by the copy's id.
        public var originals: [UUID: UUID]
    }

    /// Duplicate on `group`: a copy of the group and of everything in it, in order, each made at `now`. A tab's copy is a
    /// new tab on the same page, with the tab's name and site icon, read and never visited, as Duplicate leaves a tab's
    /// copy, and back to `opener` when it closes; a split's copy holds a copy of each pane, in the split's orientation and
    /// sizes; a group's copy has the group's name and icon, and is one a person made, so it stays. Nil for anything but a
    /// group. The copy stops 64 levels down, as each walk of the sidebar does.
    public static func duplicate(_ group: UUID, item: (UUID) -> SidebarItem?, opener: UUID?, now: Date) -> Duplicate? {
        guard let root = item(group), root.isFolder else { return nil }
        var items: [SidebarItem] = [], originals: [UUID: UUID] = [:]
        func copy(_ original: SidebarItem, parent: UUID?, depth: Int) -> UUID? {
            guard depth < 64 else { return nil }
            var c: SidebarItem
            switch original.data {
            case .tab(let t):
                c = .tab(t.url, title: t.savedTitle, parent: parent)
                var data = TabData(url: t.url, title: t.savedTitle)
                data.faviconKey = t.faviconKey
                data.activeTabBeforeCreationID = opener
                c.data = .tab(data)
            case .split:
                c = .split(parent: parent)
            case .folder:
                c = .folder("", parent: parent)
                c.folderIcon = original.folderIcon
                c.folderSymbol = original.folderSymbol
                c.folderSystemSymbol = original.folderSystemSymbol
            case .container:
                return nil
            }
            c.title = original.title
            c.createdAt = now
            var copies: [UUID: UUID] = [:]
            for child in original.children {
                guard let o = item(child), let id = copy(o, parent: c.id, depth: depth + 1) else { continue }
                copies[child] = id
                c.children.append(id)
            }
            if let s = original.split {
                guard !c.children.isEmpty else { return nil }
                var d = SplitData()
                d.orientation = s.orientation
                d.emoji = s.emoji
                d.symbol = s.symbol
                d.grid = s.grid
                d.widthFactors = Dictionary(uniqueKeysWithValues: s.widthFactors.compactMap { k, v in copies[k].map { ($0, v) } })
                d.focusTabID = s.focusTabID.flatMap { copies[$0] } ?? c.children.first
                c.data = .split(d)
            }
            items.append(c)
            originals[c.id] = original.id
            return c.id
        }
        guard let copied = copy(root, parent: root.parentID, depth: 0) else { return nil }
        return Duplicate(group: copied, items: items, originals: originals)
    }

    /// The group New Tab in Group (⌥⌘T) opens its tab at the end of, for the open `tab`: the group around it, a split's
    /// group for a pane. None for a loose tab or a favorite.
    public static func group(of tab: UUID, item: (UUID) -> SidebarItem?) -> UUID? {
        guard let t = item(tab), t.isTab, var around = t.parentID.flatMap(item) else { return nil }
        if around.isSplit {
            guard let outer = around.parentID.flatMap(item) else { return nil }
            around = outer
        }
        return around.isFolder ? around.id : nil
    }
}
