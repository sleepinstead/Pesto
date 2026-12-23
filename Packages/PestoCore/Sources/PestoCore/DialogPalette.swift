import Foundation

/// The colours of Pesto's dialogs, buttons, toasts and Settings, dark and light: one graphite card (#1F2022, white in
/// Light), flat buttons and four strong hues. Lines and washes are the `ink` at an opacity, so they read on the card, on
/// a field and on a button alike.
public struct DialogPalette: Equatable, Sendable {
    public var isDark: Bool
    public var card: RGB
    public var title: RGB
    public var body: RGB
    /// Help under a row, a toast's chevron, a chosen category.
    public var faint: RGB
    /// A text field and a box of rows: fill, a field's edge, its placeholder.
    public var fieldFill: RGB
    public var fieldEdge: RGB
    public var placeholder: RGB
    /// A link, a tick and the ring round a focused button.
    public var link: RGB
    /// The ring in a focused field, and in one whose text can't be used.
    public var focusRing = RGB(hex: 0x4B86FF)
    public var errorRing = RGB(hex: 0xF0526A)
    /// Words that say what is wrong, and the title of a button that deletes without being the main one.
    public var error: RGB
    /// What can't be pressed now.
    public var offFill: RGB
    public var offLabel: RGB
    /// A switch that is off.
    public var switchOff: RGB
    /// The letters in a key on a grey button, and in a key among words.
    public var keyLabel: RGB
    /// The list of pages at Settings' left.
    public var settingsList: RGB

    /// White on dark, black on light, laid over what is under it at the opacities below.
    public var ink: RGB
    /// The 1 pt line round a card.
    public var edgeOpacity: Double
    /// Hairlines between rows, and the line round a box.
    public var lineOpacity: Double
    /// A hovered row or button without a fill.
    public var hoverOpacity: Double
    /// A key's cap on a grey button, and a pressed button without a fill.
    public var keyOpacity: Double
    /// How dark the browser window goes under Settings.
    public var dimOpacity: Double

    public static let dark = DialogPalette(dark: true)
    public static let light = DialogPalette(dark: false)

    public init(dark: Bool) {
        isDark = dark
        card = RGB(hex: dark ? 0x1F2022 : 0xFFFFFF)
        title = RGB(hex: dark ? 0xF5F6F7 : 0x1A1B1E)
        body = RGB(hex: dark ? 0xB6B8BD : 0x5D6067)
        faint = RGB(hex: dark ? 0x92959B : 0x6B6E75)
        fieldFill = RGB(hex: dark ? 0x2A2B2E : 0xF1F2F4)
        fieldEdge = RGB(hex: dark ? 0x3E4045 : 0xDADCE0)
        placeholder = RGB(hex: dark ? 0x7D8087 : 0x84878E)
        link = RGB(hex: dark ? 0x82AAFF : 0x1650E0)
        error = RGB(hex: dark ? 0xFF8A98 : 0xBE1230)
        offFill = RGB(hex: dark ? 0x2A2B2E : 0xEEEFF2)
        offLabel = RGB(hex: dark ? 0x7D8087 : 0x84878E)
        switchOff = RGB(hex: dark ? 0x4A4C52 : 0xC3C6CC)
        keyLabel = RGB(hex: dark ? 0xD5D7DB : 0x4A4D53)
        settingsList = RGB(hex: dark ? 0x18191B : 0xF3F4F6)
        ink = dark ? .white : .black
        edgeOpacity = dark ? 0.165 : 0.10
        lineOpacity = dark ? 0.09 : 0.08
        hoverOpacity = dark ? 0.07 : 0.045
        keyOpacity = dark ? 0.10 : 0.07
        dimOpacity = dark ? 0.46 : 0.28
    }

    /// A button of `kind`: at rest, under the pointer and pressed.
    public func button(_ kind: ButtonKind) -> ButtonColors {
        let clear = ButtonColors.Fill(ink, 0)
        switch kind {
        case .hue(let hue):
            return ButtonColors(rest: .init(hue.rest), hover: .init(hue.hover), press: .init(hue.press), label: .white, keyLabel: .white, keyCap: .init(.black, 0.20))
        case .grey, .greyRed:
            return ButtonColors(rest: .init(RGB(hex: isDark ? 0x36383D : 0xE8EAED)), hover: .init(RGB(hex: isDark ? 0x43464C : 0xDCDFE4)),
                                press: .init(RGB(hex: isDark ? 0x2C2E32 : 0xCED2D8)), label: kind == .grey ? title : RGB(hex: isDark ? 0xFF98A4 : 0xB10F2B), keyLabel: keyLabel,
                                keyCap: .init(ink, keyOpacity))
        case .quiet:
            return ButtonColors(rest: clear, hover: .init(ink, hoverOpacity), press: .init(ink, keyOpacity), label: title, keyLabel: keyLabel, keyCap: .init(ink, keyOpacity))
        }
    }

    /// Any button that can't be pressed.
    public var offButton: ButtonColors {
        let off = ButtonColors.Fill(offFill)
        return ButtonColors(rest: off, hover: off, press: off, label: offLabel, keyLabel: offLabel, keyCap: .init(ink, hoverOpacity))
    }
}

/// The four hues of a button that does something and of a tile, with white on them.
public enum PestoHue: String, CaseIterable, Sendable {
    /// Goes ahead, saves, creates.
    case blue
    /// Deletes, or loses something.
    case red
    /// Adds or updates.
    case green
    /// Colour alone, never a button's meaning.
    case purple

    public var rest: RGB { RGB(hex: ramp.rest) }
    public var hover: RGB { RGB(hex: ramp.hover) }
    public var press: RGB { RGB(hex: ramp.press) }

    private var ramp: (rest: UInt32, hover: UInt32, press: UInt32) {
        switch self {
        case .blue: return (0x2466FF, 0x1B57E3, 0x1548C2)
        case .red: return (0xDE1F3D, 0xC41832, 0xA31229)
        case .green: return (0x07824A, 0x066E3E, 0x055932)
        case .purple: return (0x7A4FE8, 0x6A40D3, 0x5833B5)
        }
    }
}

public enum ButtonKind: Equatable, Sendable {
    /// The one that does what the dialog is about.
    case hue(PestoHue)
    case grey
    /// Beside the main button, it deletes (Force Quit).
    case greyRed
    /// No fill until the pointer is on it.
    case quiet
}

public struct ButtonColors: Equatable, Sendable {
    public struct Fill: Equatable, Sendable {
        public let color: RGB
        public let opacity: Double
        public init(_ color: RGB, _ opacity: Double = 1) {
            self.color = color
            self.opacity = opacity
        }
    }
    public let rest, hover, press: Fill
    public let label: RGB
    public let keyLabel: RGB
    public let keyCap: Fill

    public func fill(hovered: Bool, pressed: Bool) -> Fill { pressed ? press : hovered ? hover : rest }
}

/// The measures of a button: a dialog's, a bar's or toast's, and a Settings row's.
public struct ButtonSize: Equatable, Sendable {
    public let height, padding, font, icon, gap, corner: Double
    /// How tall a key's cap stands, and how wide it is at least.
    public let cap: Double

    public static let large = ButtonSize(height: 36, padding: 14, font: 13, icon: 16, gap: 7, corner: 8, cap: 18)
    public static let medium = ButtonSize(height: 28, padding: 10, font: 12.5, icon: 14, gap: 6, corner: 7, cap: 16)
    public static let small = ButtonSize(height: 24, padding: 9, font: 12, icon: 13, gap: 5, corner: 6, cap: 16)
}

extension RGB {
    init(hex: UInt32) { self.init(Double(hex >> 16 & 0xFF) / 255, Double(hex >> 8 & 0xFF) / 255, Double(hex & 0xFF) / 255) }
}
