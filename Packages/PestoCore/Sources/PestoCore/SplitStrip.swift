import Foundation

/// The strip across the top of a split, as Dia 1.62 draws it (2x captures, 22 Dec 2026): on the window's own ground, over
/// the panes, a pill with the split's name and its pages' icons, and the Add button at the far right. A single page has no
/// strip; its toolbar carries Add.
public enum SplitStrip {
    /// Where the panes start, from the window's top edge.
    public static let panesTop: Double = 50
    /// The pill's and the buttons' middle, from the window's top edge: the traffic lights' row.
    public static let centre: Double = 25.75
    public static let pillHeight: Double = 29.5
    /// From the card area's left edge to the pill, and from Add to its right edge.
    public static let pillLeading: Double = 8.5
    public static let addTrailing: Double = 6
    /// Between the sidebar button and the pill while the sidebar is hidden.
    public static let toggleToPill: Double = 4.5
    public static let textLeading: Double = 11.5
    public static let textToIcon: Double = 9
    public static let iconTrailing: Double = 11
    /// The widest a pill gets; a longer name ends in an ellipsis.
    public static let maximumPillWidth: Double = 360

    /// What the strip takes from the top of the card area, which itself starts `cardInset` below the window's edge.
    public static func height(cardInset: Double) -> Double { max(0, panesTop - cardInset) }

    /// The strip shows over a split, not over a page in full screen.
    public static func shows(inSplit: Bool, pageFullscreen: Bool) -> Bool { inSplit && !pageFullscreen }

    public struct Pane: Equatable, Sendable {
        public var title: String
        public var isEmpty: Bool
        public init(title: String, isEmpty: Bool) { self.title = title; self.isEmpty = isEmpty }
    }

    /// The split's name on the pill and on its sidebar row: the one it was given, else its first page's title.
    public static func title(name: String?, panes: [Pane]) -> String {
        if let name, !name.isEmpty { return name }
        return panes.first { !$0.isEmpty && !$0.title.isEmpty }?.title ?? "New Tab"
    }

    /// The pill's width for a name `textWidth` wide beside an icon `iconWidth` wide, in `room` points.
    public static func pillWidth(textWidth: Double, iconWidth: Double, room: Double) -> Double {
        let ideal = textLeading + textWidth.rounded(.up) + textToIcon + iconWidth + iconTrailing
        return max(0, min(ideal, maximumPillWidth, room))
    }
}
