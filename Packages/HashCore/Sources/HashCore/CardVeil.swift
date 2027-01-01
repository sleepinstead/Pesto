import Foundation

/// The white veil a card with no page in it lays over the space's colour.
///
/// A window with no tab shows a white card, in the same inset and with the same shadow as a
/// page's: measured on Arc screenshots in light and dark spaces (17 Nov 2026), the card is the
/// colour beside it under white at about 0.65 to 0.68 light and 0.10 dark. An empty pane (a tab
/// whose page isn't there) is fainter: the gradient plus about +9/+11/+12 per channel, a white
/// veil at about 0.2 (Arc 1.170, Work theme, 2x); on a dark space Dia's #272727 on #1C1C1C, 0.048.
public enum CardVeil {
    /// - Parameters:
    ///   - noTab: the window's card with no tab selected, rather than a pane's card.
    ///   - dark: the space's theme is on its dark half.
    public static func white(noTab: Bool, dark: Bool) -> Double {
        noTab ? (dark ? 0.10 : 0.65) : (dark ? 0.048 : 0.2)
    }

    /// The card of a window with no tab, and of a New Tab alone in its window. On a light appearance white over the theme
    /// at 0.65. On a dark one Dia's (1.62, 22 Dec 2026): a shade darker than the window round it, #171717 on #1C1C1C, a
    /// black veil. A negative veil is black at that opacity, so one number says both and a swipe runs through zero.
    /// It follows the space's Light, Dark or Auto, not how dark the theme's colours are (bug-669).
    public static func noTabCard(light: Bool) -> Double {
        light ? white(noTab: true, dark: false) : darkNoTab
    }

    public static let darkNoTab = -0.18

    /// A veil as a grey and its opacity.
    public static func ink(_ veil: Double) -> (white: Double, alpha: Double) { veil < 0 ? (0, min(1, -veil)) : (1, min(1, veil)) }

    /// The lightness of a theme's colours as drawn, the mean of their channels (0…1).
    public static func lightness(of hexes: [String]) -> Double {
        let parts = hexes.compactMap(HexColor.components)
        guard !parts.isEmpty else { return 0.5 }
        return parts.map { ($0.r + $0.g + $0.b) / 3 }.reduce(0, +) / Double(parts.count)
    }
}
