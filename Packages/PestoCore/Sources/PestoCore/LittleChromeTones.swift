import Foundation

/// The Little Window's strip and its controls, in the graphite (white in Light) of the dialogs, menus and Settings
/// (`DialogPalette`). It takes the appearance the window opened in, never the page's colour: a white page under Dark
/// gave it a light strip (bug-1178).
public struct LittleChromeTones: Equatable, Sendable {
    public typealias Fill = ButtonColors.Fill

    /// Dark ink on a light strip.
    public let light: Bool
    public let strip: RGB
    /// The rule between the strip and the page.
    public let line: Fill
    /// The address has no field until the pointer is on it, as in the toolbar.
    public let addressHover: Fill
    public let text: RGB
    public let icon: RGB
    public let iconHover: Fill
    public let chip: Fill
    public let chipHover: Fill
    /// "Open in <Space>": the grey button.
    public let button: Fill
    public let buttonHover: Fill
    public let buttonText: RGB
    /// Between the button and its ⌄.
    public let buttonLine: Fill
    public let key: Fill
    public let keyText: RGB
    /// The open padlock of a page that isn't served over https (bug-330).
    public let padlock = RGB(hex: 0xE93700)

    public init(dark: Bool) {
        let palette = DialogPalette(dark: dark), grey = palette.button(.grey), quiet = palette.button(.quiet)
        light = !dark
        strip = palette.card
        line = .init(palette.ink, palette.lineOpacity)
        addressHover = quiet.hover
        text = palette.title
        icon = palette.body
        iconHover = quiet.press
        chip = grey.rest
        chipHover = grey.hover
        button = grey.rest
        buttonHover = grey.hover
        buttonText = grey.label
        buttonLine = .init(palette.ink, palette.lineOpacity)
        key = grey.keyCap
        keyText = grey.keyLabel
    }
}
