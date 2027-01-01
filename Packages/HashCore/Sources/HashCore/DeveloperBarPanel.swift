import CoreGraphics
import Foundation

/// Arc's ⌘L on a page that shows the developer bar (a local page, bug-42): the bar's address is edited in place and
/// the command bar's suggestions drop across the page card under it, instead of the centred bar (Arc 1.174.1, measured
/// 22 Nov 2026 on 127.0.0.1 with real ⌘L keystrokes). Where they go and how tall they are: ToolbarAddressPanel.
public enum DeveloperBarPanel {
    /// Whether ⌘L (Open Command Bar on the open tab's address) edits the developer bar in place: the focused page shows
    /// the developer bar, on screen. Elsewhere, and for a new tab, the centred bar opens as before.
    public static func opens(editingURL: Bool, barIsDeveloper: Bool, barShown: Bool) -> Bool {
        editingURL && barIsDeveloper && barShown
    }
}
