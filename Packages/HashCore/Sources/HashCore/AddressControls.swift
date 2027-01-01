import Foundation

/// The page toolbar's address field under the pointer: a rounded box behind the address with these buttons at its end,
/// as in Dia. Without the pointer it is the address alone.
public enum AddressControls {
    public enum Item: String, CaseIterable, Sendable, Identifiable {
        case copyLink, pin, siteSettings
        public var id: String { rawValue }
    }

    /// From one button's middle to the next one's, and from the last one's box to the field's end (Dia: 26 and 2 pt).
    public static let pitch: Double = 26
    public static let trailing: Double = 2
    /// Before the address, and after it with no buttons in the way.
    public static let textInset: Double = 10
    /// The address keeps this much before a button shows.
    public static let minimumText: Double = 90

    /// Every button there is for a tab, in order. `canPin`: a Blank Window's tabs can't be pinned.
    public static func all(canPin: Bool) -> [Item] { Item.allCases.filter { $0 != .pin || canPin } }

    /// The ones in a field `width` wide. A narrow one keeps the last ones: Copy Link and Pin have shortcuts.
    public static func shown(width: Double, canPin: Bool) -> [Item] {
        fitting(all(canPin: canPin), width: width)
    }

    /// The one in the developer bar's field, which has a glyph for the site at its other end.
    public static func developer(width: Double) -> [Item] { fitting([.copyLink], width: width) }

    private static func fitting(_ items: [Item], width: Double) -> [Item] {
        let fit = Int(((width - textInset - minimumText - trailing) / pitch).rounded(.down))
        return Array(items.suffix(max(0, fit)))
    }

    /// The room `count` buttons take at the field's end.
    public static func room(count: Int) -> Double { count > 0 ? Double(count) * pitch + trailing : 0 }

    /// The field's height in a bar `bar` tall: Dia's 30 pt in its 42 pt bar.
    public static func fieldHeight(bar: Double) -> Double { max(28, bar - 12) }
}
