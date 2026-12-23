import AppKit

/// The toolbar's address box while it is edited: the bar draws its field in that box, in its colour, type and place, and the
/// suggestions hang under it (ToolbarAddressPanel). Points from the box's left edge.
struct CommandBarDeveloperInput {
    var boxWidth: CGFloat
    var inputHeight: CGFloat
    /// The box's left edge from the panel's: the suggestions start before a short address at the window's right.
    var boxX: CGFloat = 0
    var textX: CGFloat
    /// The developer bar's lock or "i"; the other bars have none.
    var glyphCenterX: CGFloat = 0
    var glyph: NSImage?
    var glyphTint: NSColor?
    /// The bar's address font: the developer bar's monospaced one, the toolbar's 13 pt.
    var font: NSFont
    /// The box, opaque: it covers the address it stands for.
    var fill: NSColor
    /// The bar is light, so the text is dark.
    var light: Bool
}
