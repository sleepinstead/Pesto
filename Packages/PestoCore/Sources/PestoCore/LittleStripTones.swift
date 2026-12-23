import Foundation

/// A space's colour lightened for a glyph or a name on a dark ground: its accent, else its first colour, 72 % of the way to
/// white (Arc's `semanticColorPalette.dark.foregroundPrimary`).
public struct LittleStripTones: Equatable, Sendable {
    public let spaceName: RGB

    public init(target theme: SpaceTheme, systemDark: Bool) {
        let shown = theme.resolved(systemDark: systemDark)
        let c = HexColor.components(shown.accent ?? shown.colors.first ?? "#FFFFFF") ?? (0.5, 0.5, 0.5)
        spaceName = RGB(c.r, c.g, c.b).mixed(with: .white, 0.72)
    }
}
