import Foundation

/// The colours a space can have: Dia's eight, as its Create Profile dialog shows them (2x screenshot, 22 Dec 2026),
/// but for a lighter graphite that shows on Pesto's dialog.
/// Each is one flat colour over the whole window frame: graphite is Dia's own near-black or near-white, the others
/// tint it. A theme from before (a gradient, an Arc import) stays as it is until a colour is picked.
public enum SpaceColor: String, CaseIterable, Codable, Sendable {
    case graphite, green, blue, purple, amber, pink, red, orange

    public var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// The swatch's fill.
    public var hex: String {
        switch self {
        case .graphite: return "#5F636A"
        case .green: return "#008E59"
        case .blue: return "#0081C3"
        case .purple: return "#635DAA"
        case .amber: return "#D78101"
        case .pink: return "#CB4E6B"
        case .red: return "#DD3C50"
        case .orange: return "#D94608"
        }
    }

    static let darkGround = "#1C1C1C"
    static let lightGround = "#F4F4F4"
    /// How much of the colour the frame takes on Dark and on Light.
    static let darkTint = 0.17
    static let lightTint = 0.15

    /// The window frame's colour on Dark or Light.
    public func ground(dark: Bool) -> String {
        let base = dark ? Self.darkGround : Self.lightGround
        guard self != .graphite, let a = HexColor.components(base), let b = HexColor.components(hex) else { return base }
        let t = dark ? Self.darkTint : Self.lightTint
        func part(_ x: Double, _ y: Double) -> Int { Int(((x + (y - x) * t) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", part(a.r, b.r), part(a.g, b.g), part(a.b, b.b))
    }

    /// The colour as a space's theme, following macOS' Light and Dark.
    public var theme: SpaceTheme {
        func half(dark: Bool) -> SpaceTheme {
            let ground = ground(dark: dark)
            return SpaceTheme(colors: [ground, ground], intensity: 1, noise: 0, appearance: dark ? "dark" : "light",
                              accent: self == .graphite ? ground : hex, solid: true)
        }
        return SpaceTheme(light: half(dark: false), dark: half(dark: true))
    }

    /// The colour `theme` was made from; nil for any other theme.
    public init?(theme: SpaceTheme) {
        guard let match = Self.allCases.first(where: { $0.theme == theme }) else { return nil }
        self = match
    }

    /// The colour a new space starts on: the first one no space has yet, else graphite.
    public static func forNewSpace(among themes: [SpaceTheme]) -> SpaceColor {
        let used = Set(themes.compactMap(SpaceColor.init(theme:)))
        return allCases.first { !used.contains($0) } ?? .graphite
    }
}

/// What the Create Space dialog asks for.
public struct SpaceDraft: Equatable, Sendable {
    public var name = ""
    public var color: SpaceColor
    public var icon = SpaceIcon.symbol(SpaceDraft.symbols[0])
    /// Its logins and history, nil for the default profile's.
    public var profileID: UUID?

    /// The icons the dialog offers; the picker has the rest.
    public static let symbols = ["leaf", "book", "house", "bag", "heart", "music.note", "star"]

    public init(color: SpaceColor, profileID: UUID? = nil) {
        self.color = color
        self.profileID = profileID
    }

    public var title: String { Space.limitedTitle(name.trimmingCharacters(in: .whitespacesAndNewlines)) }
    public var canCreate: Bool { !title.isEmpty }
}
