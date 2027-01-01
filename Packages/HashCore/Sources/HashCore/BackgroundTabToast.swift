import Foundation

/// What the toast says when a tab opens behind the page (bug-543): a ⌘-click, a middle click, Open Link in New Tab, ⌘Return
/// in the command bar. With the sidebar out, the new row says it instead, but only in the space the window shows: a tab a link
/// rule sent to another space is said with the sidebar out too (bug-1184).
public enum BackgroundTabToast {
    /// The toast, or nil when the sidebar shows the new row.
    /// - Parameters:
    ///   - sidebarVisible: the window's sidebar is out (docked).
    ///   - tabSpace: the space the new tab went to.
    ///   - shownSpace: the space the window shows.
    ///   - tabSpaceTitle: `tabSpace`'s name, for a tab in another space.
    ///   - page: what the new tab is called, for a tab in this space.
    public static func message(sidebarVisible: Bool, tabSpace: UUID?, shownSpace: UUID, tabSpaceTitle: String?, page: String? = nil) -> ToastMessage? {
        let elsewhere = tabSpace.map { $0 != shownSpace } ?? false
        guard !sidebarVisible || elsewhere else { return nil }
        let space = elsewhere ? tabSpaceTitle.flatMap { $0.isEmpty ? nil : "in \($0)" } : nil
        return ToastMessage("New tab", .glyph(.newTab), after: space ?? (elsewhere ? nil : page) ?? "")
    }

    /// What a click on the toast opens (bug-543): the toast is a button in Arc, its
    /// BackgroundTabNotificationContent carrying the window and the tab (`windowID`, `itemID`). Another
    /// background tab while it is up replaces what it holds, so the click opens the newest one, and
    /// only while that tab is still open (closed or archived meanwhile, the click opens nothing).
    /// - Parameters:
    ///   - announced: the tabs this toast announced while it stayed up, oldest first.
    ///   - isOpen: whether a tab is still open.
    public static func clickOpens(announced: [UUID], isOpen: (UUID) -> Bool) -> UUID? {
        guard let newest = announced.last, isOpen(newest) else { return nil }
        return newest
    }
}
