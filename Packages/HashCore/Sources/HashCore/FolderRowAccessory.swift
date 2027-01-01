/// What a folder's row shows at its end under the pointer.
public enum FolderRowAccessory: Equatable, Sendable {
    /// A ⌘-click group's ✕, Tidy's, which closes its tabs, open or closed (bug-1104).
    case close
    /// Arc's −, "Close This Folder", on a closed folder that keeps tabs in sight under it (bug-1493).
    case closeTabsInSight
    /// Any other closed folder's tab count.
    case count

    /// nil for an open folder, which shows its tabs.
    public static func of(linkGroup: Bool, expanded: Bool, tabsInSight: Bool) -> FolderRowAccessory? {
        if linkGroup { return .close }
        if expanded { return nil }
        return tabsInSight ? .closeTabsInSight : .count
    }
}
