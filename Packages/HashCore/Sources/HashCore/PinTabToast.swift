import Foundation

/// What the toast says after Pin/Unpin Tab (⌘D) moves the tab (bug-1503), and after the command bar puts it in a folder.
public enum PinTabToast {
    /// `profile` is the one it is in, empty when there is only one.
    public static func message(pinned: Bool, profile: String) -> ToastMessage {
        pinned ? ToastMessage("Pinned", .glyph(.pin), after: profile.isEmpty ? "" : "to \(profile)") : ToastMessage("Unpinned", .glyph(.unpin))
    }

    /// A folder with no name is "Folder".
    public static func message(folderTitle: String) -> ToastMessage {
        ToastMessage("Pinned", .glyph(.pin), after: "to \(folderTitle.isEmpty ? "Folder" : folderTitle)")
    }
}
