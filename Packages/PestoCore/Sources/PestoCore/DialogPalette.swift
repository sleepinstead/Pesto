import Foundation

/// The colours of Pesto's dialogs, Dia's: a flat near-black card in Dark mode and a white one in Light, grey secondary
/// buttons, and a default button in the opposite tone. Dark is measured from Dia's Create Profile dialog (2x screenshot,
/// 22 Dec 2026: card #1C1C1C edged #464646, field and rows #333333, Cancel #2F2F2F, the default button #DDDDDD while it
/// waits for a name). Light, not captured, mirrors it.
public struct DialogPalette: Equatable, Sendable {
    public var card: RGB
    /// The 1 pt line round the card.
    public var cardEdge: RGB
    public var title: RGB
    public var body: RGB
    /// Secondary button titles (Cancel), enabled and disabled.
    public var label: RGB
    public var labelDisabled: RGB
    public var secondaryFill: RGB
    public var secondaryHover: RGB
    /// The line round a button's key (ESC) and its letters.
    public var keyEdge: RGB
    public var keyLabel: RGB
    /// The default button: its fill, hovered, disabled, its title and its title while disabled.
    public var accentFill: RGB
    public var accentHover: RGB
    public var accentDisabled: RGB
    public var accentLabel: RGB
    public var accentLabelDisabled: RGB
    public var destructiveFill: RGB
    public var destructiveHover: RGB
    /// A text field, and a row with a switch in it: fill, edge, the ring round a focused field, text, placeholder.
    public var fieldFill: RGB
    public var fieldEdge: RGB
    public var focusRing: RGB
    public var fieldText: RGB
    public var placeholder: RGB
    /// The arrow from the extension to the app on the install sheet (bug-998).
    public var arrow: RGB
    /// The fill of the "It can:" box on the install sheet (bug-998).
    public var listFill: RGB
    public var isDark: Bool

    public static let dark = DialogPalette(dark: true)
    public static let light = DialogPalette(dark: false)

    public init(dark: Bool) {
        func hex(_ value: UInt32) -> RGB {
            RGB(Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
        }
        isDark = dark
        card = hex(dark ? 0x1C1C1C : 0xFFFFFF)
        cardEdge = hex(dark ? 0x464646 : 0xD9D9D9)
        title = hex(dark ? 0xFFFFFF : 0x1A1A1A)
        body = hex(dark ? 0xCFCFCF : 0x5C5C5C)
        label = hex(dark ? 0xF6F6F6 : 0x1A1A1A)
        labelDisabled = hex(dark ? 0x7A7A7A : 0xA6A6A6)
        secondaryFill = hex(dark ? 0x2F2F2F : 0xEFEFEF)
        secondaryHover = hex(dark ? 0x3A3A3A : 0xE4E4E4)
        keyEdge = hex(dark ? 0x4A4A4A : 0xD0D0D0)
        keyLabel = hex(dark ? 0x9A9A9A : 0x7A7A7A)
        accentFill = hex(dark ? 0xF2F2F2 : 0x1F1F1F)
        accentHover = hex(dark ? 0xFFFFFF : 0x343434)
        accentDisabled = hex(dark ? 0xE2E2E2 : 0xC9C9C9)
        accentLabel = hex(dark ? 0x1A1A1A : 0xFFFFFF)
        accentLabelDisabled = hex(dark ? 0x6A6A6A : 0xF7F7F7)
        destructiveFill = hex(0xDD3C50)
        destructiveHover = hex(0xE8536A)
        fieldFill = hex(dark ? 0x333333 : 0xF4F4F4)
        fieldEdge = hex(dark ? 0x3E3E3E : 0xE0E0E0)
        focusRing = hex(dark ? 0x3F7DA5 : 0x5BA3D0)
        fieldText = hex(dark ? 0xFFFFFF : 0x1A1A1A)
        placeholder = hex(dark ? 0x6C6C6C : 0x9C9C9C)
        arrow = card.mixed(with: title, 0.28)
        listFill = card.mixed(with: title, 0.05)
    }
}
