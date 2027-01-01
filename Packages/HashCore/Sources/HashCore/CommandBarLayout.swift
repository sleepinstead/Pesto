import CoreGraphics

/// The command bar's sizes (⌘T and ⌘L over a page): the home page's search box, floating. A tall field with its arrow, a
/// hairline, then roomy rows with an icon tile each. In points from the bar's top left.
public enum CommandBarLayout {
    public static let width: CGFloat = 680
    public static let field: CGFloat = 62
    public static let row: CGFloat = 44
    /// From the bar's sides to its rows, and over and under them.
    public static let inset: CGFloat = 8
    public static let corner: CGFloat = 20
    /// The picked row's highlight follows the bar's corner.
    public static let rowCorner = corner - inset
    /// The square behind a row's icon.
    public static let tile: CGFloat = 28
    public static let tileInset: CGFloat = 6
    /// The middle of the field's glyph, over the tiles, and where its text starts, over the titles.
    public static let glyphCenterX = inset + tileInset + tile / 2
    public static let textX = inset + rowTextX
    /// A row's title, from the row's own left edge.
    public static let rowTextX: CGFloat = 46
    public static let fieldText: CGFloat = 20
    public static let titleText: CGFloat = 14
    public static let detailText: CGFloat = 13

    /// The bar's height with `rows` rows in view, its field `field` tall: the field alone when there are none.
    public static func height(rows: Int, field: CGFloat = Self.field) -> CGFloat {
        rows > 0 ? field + inset + CGFloat(rows) * row + inset : field
    }

    /// A row's grey words after its title, or nil: where a page is, unless the title already says it, with "https://" or
    /// not. `address` is as the bar shows one: without that, and cut off with "…" when long.
    public static func detail(title: String, address: String?) -> String? {
        guard let address, !address.isEmpty else { return nil }
        var said = title.lowercased(), shown = address.lowercased()
        for scheme in ["https://", "http://"] where said.hasPrefix(scheme) { said.removeFirst(scheme.count) }
        if said.hasPrefix("www."), !shown.hasPrefix("www.") { said.removeFirst(4) }
        if said.hasSuffix("/") { said.removeLast() }
        if shown.hasSuffix("…") {
            shown.removeLast()
            return said.hasPrefix(shown) ? nil : address
        }
        return said == shown ? nil : address
    }

    /// Whether a command's words at the row's end are its shortcut, drawn on key caps, rather than what the row does.
    public static func isShortcut(_ s: String) -> Bool { s.contains { "⌘⌥⌃⇧".contains($0) } }
}
