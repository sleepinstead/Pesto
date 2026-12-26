import Foundation

/// What the toast says after Pin/Unpin Tab (⌘D) moves the tab (bug-1503), and after the command bar puts it in a folder.
public enum PinTabToast {
    /// A space with no name is "Space", as Pesto calls it elsewhere (TabRestoredToast).
    public static func message(pinned: Bool, spaceTitle: String) -> ToastMessage {
        pinned ? ToastMessage("Pinned", .glyph(.pin), after: "to \(spaceTitle.isEmpty ? "Space" : spaceTitle)") : ToastMessage("Unpinned", .glyph(.unpin))
    }

    /// A folder with no name is "Folder".
    public static func message(folderTitle: String) -> ToastMessage {
        ToastMessage("Pinned", .glyph(.pin), after: "to \(folderTitle.isEmpty ? "Folder" : folderTitle)")
    }
}
