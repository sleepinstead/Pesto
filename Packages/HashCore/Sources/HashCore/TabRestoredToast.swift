import Foundation

/// What the toast says after Restore in Library ▸ Archived Tabs. The Library stays up; a click on the toast shows the tab in
/// the profile it names.
public enum TabRestoredToast {
    /// `profile` is empty when there is only one.
    public static func message(profile: String) -> ToastMessage {
        ToastMessage("Back", .glyph(.back), after: profile.isEmpty ? "in the sidebar" : "in \(profile)")
    }
}
