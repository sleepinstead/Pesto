import Foundation

/// What a folder or a group in the sidebar can hold.
public enum GroupNesting {
    /// Whether `item` can go into `group`. Arc's tab group holds tabs and splits only and sits at the top of Today, in no
    /// group. Every other group holds a folder too.
    public static func holds(_ item: SidebarItem, in group: SidebarItem) -> Bool {
        if item.isTabGroup { return false }
        return !group.isTabGroup || item.isTab || item.isSplit
    }
}
