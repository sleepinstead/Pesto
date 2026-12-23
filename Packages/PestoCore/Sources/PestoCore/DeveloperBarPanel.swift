import CoreGraphics
import Foundation

/// Arc's ⌘L on a page that shows the developer bar (a local page, bug-42): the bar's address is edited in place and
/// the command bar's suggestions drop across the page card under it, instead of the centred bar (Arc 1.174.1, measured
/// 22 Nov 2026 on 127.0.0.1 with real ⌘L keystrokes). The panel is the card's width with its top on the bar's; its field row is the bar's 40 pt, the bar's glyph
/// and monospaced address where the bar draws them, the command bar's rows under it (CommandBarLayout). Its top corners
/// are the card's; ordinary sites keep the centred bar.
public enum DeveloperBarPanel {
    public static let inputHeight: Double = 40
    /// The panel's height with `rows` suggestions: the field row alone when there are none.
    public static func height(rows: Int) -> Double {
        Double(CommandBarLayout.height(rows: rows, field: CGFloat(inputHeight)))
    }

    /// Whether ⌘L (Open Command Bar on the open tab's address) edits the developer bar in place: the focused page shows
    /// the developer bar, on screen. Elsewhere, and for a new tab, the centred bar opens as before.
    public static func opens(editingURL: Bool, barIsDeveloper: Bool, barShown: Bool) -> Bool {
        editingURL && barIsDeveloper && barShown
    }
}
