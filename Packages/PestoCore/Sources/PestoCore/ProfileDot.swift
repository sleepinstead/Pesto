import Foundation

/// The dot before a profile's name in a list of them: grey for the default one, then the space colours in turn.
public enum ProfileDot {
    public static func color(_ id: UUID?, among profiles: [UUID]) -> RGB {
        guard let id, let place = profiles.firstIndex(of: id) else { return RGB(hex: 0x8A8C90) }
        let colors = SpaceColor.allCases.filter { $0 != .graphite }
        let c = HexColor.components(colors[place % colors.count].hex) ?? (0.5, 0.5, 0.5)
        return RGB(c.r, c.g, c.b)
    }
}
