import Foundation

/// How a split's panes and the space between them look, measured on Dia 1.62 (2x window captures, 22 Dec 2026).
public enum SplitPaneLook {
    /// The divider's pill in the middle of the gap, 2 × 24 pt. Dia's gap is bare, so it shows only while the pointer is on
    /// the gap or drags it, to say that the gap can be dragged.
    public static let pillThickness: Double = 2
    public static let pillLength: Double = 24

    public static func pillWhite(darkSpace: Bool, hovered: Bool) -> Double {
        hovered ? (darkSpace ? 0.53 : 0.40) : 0
    }

    /// The hairline round each pane's card (Dia 1.62): white over a dark space, black over a light one.
    public static func border(darkSpace: Bool) -> (white: Double, alpha: Double) { darkSpace ? (1, 0.18) : (0, 0.12) }
    public static let borderWidth: Double = 0.5
}
