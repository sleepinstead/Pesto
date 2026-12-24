import Foundation

/// The space's menu, the same from its header's ••• and right-click, the sidebar's empty part and its icon in the bottom bar
/// (bug-339). Only what is used often (the owner, 24 Dec 2026): a space's profile, container, search engine and
/// turning it into a folder are on Settings ▸ Spaces, and its header on Settings ▸ Sidebar.
public enum SpaceMenuLayout {
    public enum Item: Equatable, Sendable {
        case rename, changeIcon, color, searchEngine
        case newFolder
        case delete
    }

    /// Where the menu was opened.
    public enum Origin: Equatable, Sendable {
        case header, dock
    }

    /// The menu's groups, a separator between two. With the header hidden, Change Space Icon… goes from the list and the top
    /// bar (`.header`), as no icon is on screen there for its popover to point at; the dock's icon is. An incognito window's
    /// space (bug-413) can't be deleted, and isn't in Settings, so its search engine is picked here.
    public static func sections(incognito: Bool = false, headerHidden: Bool = false, from origin: Origin = .header) -> [[Item]] {
        let look: [Item] = [.rename] + (headerHidden && origin == .header ? [] : [.changeIcon]) + [.color]
        return incognito ? [look + [.searchEngine], [.newFolder]] : [look, [.newFolder], [.delete]]
    }

    /// Whether choosing `item` opens the space first, from the dock on a space that isn't open: Rename Space…, so its dialog
    /// renames the space in view, and New Folder, whose name field is in the space's list.
    public static func opensSpaceFirst(_ item: Item, from origin: Origin, spaceIsOpen: Bool) -> Bool {
        guard origin == .dock, !spaceIsOpen else { return false }
        switch item {
        case .rename, .newFolder: return true
        default: return false
        }
    }
}
