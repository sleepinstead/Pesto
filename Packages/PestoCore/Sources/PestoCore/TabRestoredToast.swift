import Foundation

/// What the toast says after Restore in Library ▸ Archived Tabs. The Library stays up; a click on the toast shows the tab in
/// the space it names.
public enum TabRestoredToast {
    /// A space with no name is "Space", as Pesto calls it elsewhere (FolderMoveTarget).
    public static func message(spaceTitle: String) -> ToastMessage {
        ToastMessage("Back", .glyph(.back), after: "in \(spaceTitle.isEmpty ? "Space" : spaceTitle)")
    }
}
