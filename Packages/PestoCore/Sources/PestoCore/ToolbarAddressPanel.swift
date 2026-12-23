import Foundation

/// Settings ▸ General ▸ Address bar ▸ "Show suggestions under the toolbar’s address" (Pesto's own, not in Arc: Zen's and
/// Chrome's address bar, asked for by the reporter, 5 Dec 2026). Off, Arc opens the centred command
/// bar from the toolbar's address on an ordinary site, and drops the suggestions under the bar only on the developer bar
/// (DeveloperBarPanel). On, ⌘L and a click on the toolbar's address do that on every bar: the address is edited where it
/// is drawn, in the address field's own box, and the suggestions hang under that box in a panel of their own. The rest of
/// the toolbar stays as it is.
public enum ToolbarAddressPanel {
    /// Whether the command bar editing the open tab's address (`editingURL`: ⌘L, a click on the address) opens over the
    /// focused card's toolbar, on screen (`barShown`), instead of centred.
    public static func opens(editingURL: Bool, barShown: Bool, developer: Bool, enabled: Bool) -> Bool {
        DeveloperBarPanel.opens(editingURL: editingURL, barIsDeveloper: developer || enabled, barShown: barShown)
    }

    /// Between the address's box and the suggestions: they start at the page's top edge.
    public static let gap: Double = 6
    /// The suggestions' corners, the menus' own, and the picked row's.
    public static let corner = Double(ListPanelLayout.corner), rowCorner: Double = 8
    /// The suggestions are never narrower, under a split pane's short address.
    public static let minimumWidth: Double = 320

    /// Room at the sides and under the suggestions for the shadow, drawn under them alone: the window's own would lift the
    /// address's box off the toolbar.
    public static let shadowRoom: Double = 28

    /// The height of the box and what hangs under it with `rows` suggestions: the box alone when there are none.
    public static func height(rows: Int, boxHeight: Double) -> Double {
        rows > 0 ? boxHeight + gap + Double(CommandBarLayout.height(rows: rows, field: 0)) : boxHeight
    }

    /// Where the suggestions go: as wide as the address's box and under it; wider than a short one, inside the window
    /// (`windowMinX`...`windowMaxX`, less `margin`).
    public static func span(boxX: Double, boxWidth: Double, windowMinX: Double, windowMaxX: Double, margin: Double = 8) -> (x: Double, width: Double) {
        guard boxWidth < minimumWidth else { return (boxX, boxWidth) }
        let width = max(boxWidth, min(minimumWidth, windowMaxX - windowMinX - 2 * margin))
        return (min(boxX, max(windowMinX + margin, windowMaxX - margin - width)), width)
    }
}
