import Foundation

/// Off, it is Arc's: a name over tabs that sit level with it, always open.
public enum TabGroupCards {
    /// header's depth; on cards they sit one level in, so the group's card holds them (SidebarFolderCards).
    public static func childDepth(tabGroup: Bool, depth: Int, cards: Bool) -> Int {
        tabGroup && !cards ? depth : depth + 1
    }
}
