import Foundation

/// The colours of Pesto's dialogs, buttons, toasts and Settings, dark and light: one graphite card (#1F2022, white in
/// Light), a little see-through, flat buttons in ink (white in the dark, black in the light) and one red. Lines, boxes and grey buttons are the `ink` at an
/// opacity, so they read on the card whatever shows through it.
public struct DialogPalette: Equatable, Sendable {
    public var isDark: Bool
    public var card: RGB
    /// Laid over the blur of what is behind a card; `card` alone with Reduce transparency.
    public var glass: ButtonColors.Fill
    public var title: RGB
    public var body: RGB
    /// Help under a row, a toast's chevron, a chosen category.
    public var faint: RGB
    /// A text field's edge and its placeholder.
    public var fieldEdge: ButtonColors.Fill
    public var placeholder: RGB
    /// Ink: the button that goes ahead, a switch that is on, what is chosen, a link and the ring round what has the keys.
    public var main: RGB
    /// What stands on `main`.
    public var mainInk: RGB
    /// The ring in a field whose text can't be used.
    public var errorRing = RGB(hex: 0xF0526A)
    /// Words that say what is wrong, and the title of a button that deletes without being the main one.
    public var error: RGB
    /// What can't be pressed now.
    public var offLabel: RGB
    /// A switch that is off.
    public var switchOff: ButtonColors.Fill
    /// The letters in a key on a grey button, and in a key among words.
    public var keyLabel: RGB
    /// The list of pages at Settings' left, laid over the card.
    public var settingsList: ButtonColors.Fill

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

    /// The command bar's tint and the menus', thinner than `glass`: over the page, the dialogs' looked solid on them.
    public var barGlass: ButtonColors.Fill { .init(glass.color, isDark ? 0.50 : 0.60) }
    /// The command bar's words that come second, as `ink` at this opacity: readable on a white page and a black one.
    public var barQuietOpacity: Double { isDark ? 0.60 : 0.56 }

    public static let dark = DialogPalette(dark: true)
    public static let light = DialogPalette(dark: false)

    public init(dark: Bool) {
        isDark = dark
        ink = dark ? .white : .black
        card = RGB(hex: dark ? 0x1F2022 : 0xFFFFFF)
        glass = dark ? .init(RGB(hex: 0x1C1D1F), 0.72) : .init(.white, 0.80)
        title = RGB(hex: dark ? 0xF5F6F7 : 0x1A1B1E)
        body = RGB(hex: dark ? 0xB6B8BD : 0x5D6067)
        faint = RGB(hex: dark ? 0xA7AAB0 : 0x5F6269)
        fieldEdge = .init(ink, 0.14)
        placeholder = RGB(hex: dark ? 0x7D8087 : 0x84878E)
        main = title
        mainInk = RGB(hex: dark ? 0x17181A : 0xFFFFFF)
        error = RGB(hex: dark ? 0xFF8A98 : 0xBE1230)
        offLabel = RGB(hex: dark ? 0x7D8087 : 0x84878E)
        switchOff = .init(ink, dark ? 0.20 : 0.23)
        keyLabel = RGB(hex: dark ? 0xD5D7DB : 0x4A4D53)
        settingsList = .init(.black, dark ? 0.22 : 0.045)
        edgeOpacity = dark ? 0.165 : 0.10
        lineOpacity = dark ? 0.09 : 0.08
        hoverOpacity = dark ? 0.07 : 0.045
        keyOpacity = dark ? 0.10 : 0.07
        dimOpacity = dark ? 0.46 : 0.28
    }

    /// A button of `kind`: at rest, under the pointer and pressed.
    public func button(_ kind: ButtonKind) -> ButtonColors {
        let clear = ButtonColors.Fill(ink, 0)
        func wash(_ dark: Double, _ light: Double) -> ButtonColors.Fill { .init(ink, isDark ? dark : light) }
        switch kind {
        case .main:
            return ButtonColors(rest: .init(main), hover: .init(RGB(hex: isDark ? 0xFFFFFF : 0x34363B)), press: .init(RGB(hex: isDark ? 0xD9DADD : 0x000000)), label: mainInk, keyLabel: mainInk,
                                keyCap: isDark ? .init(.black, 0.10) : .init(.white, 0.16))
        case .red:
            return ButtonColors(rest: .init(PestoHue.red.rest), hover: .init(RGB(hex: 0xF95D53)), press: .init(RGB(hex: 0xD63A31)), label: .white, keyLabel: .white, keyCap: .init(.black, 0.14))
        case .grey, .greyRed:
            return ButtonColors(rest: wash(0.12, 0.085), hover: wash(0.18, 0.12), press: wash(0.08, 0.16), label: kind == .grey ? title : RGB(hex: isDark ? 0xFFC2CA : 0x9E0C26), keyLabel: keyLabel,
                                keyCap: .init(ink, keyOpacity))
        case .quiet:
            return ButtonColors(rest: clear, hover: .init(ink, hoverOpacity), press: .init(ink, keyOpacity), label: title, keyLabel: keyLabel, keyCap: .init(ink, keyOpacity))
        }
    }

    /// The square a dialog or a toast says what it is about on, and its glyph: the main button's colours, or the red one's.
    public func tile(_ kind: TileKind) -> (fill: ButtonColors.Fill, glyph: RGB) {
        switch kind {
        case .main: return (.init(main), mainInk)
        case .red: return (.init(PestoHue.red.rest), .white)
        case .purple: return (.init(PestoHue.purple.rest), .white)
        case .grey: return (button(.grey).rest, title)
        }
    }

    /// A text field and a box of rows, laid over the card.
    public var box: ButtonColors.Fill { .init(ink, isDark ? 0.05 : 0.055) }

    /// Any button that can't be pressed.
    public var offButton: ButtonColors {
        let off = box
        return ButtonColors(rest: off, hover: off, press: off, label: offLabel, keyLabel: offLabel, keyCap: .init(ink, hoverOpacity))
    }
}

/// The strong colours, with white on them: red for what deletes, the rest for the tiles before Settings' rows.
public enum PestoHue: Sendable {
    case blue, red, green, purple

    public var rest: RGB {
        switch self {
        case .blue: return RGB(hex: 0x0A74FF)
        case .red: return RGB(hex: 0xF0483E)
        case .green: return RGB(hex: 0x00A854)
        case .purple: return RGB(hex: 0x8A4DFF)
        }
    }
}

public enum TileKind: CaseIterable, Sendable {
    case main
    /// Deletes, or didn't work.
    case red
    /// An extension's, while it has no icon of its own.
    case purple
    /// Says something and changes nothing.
    case grey
}

public enum ButtonKind: Equatable, Sendable {
    /// The one that does what the dialog is about.
    case main
    /// The same, when that deletes or loses something.
    case red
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
        /// What it comes to on a solid `ground`.
        public func over(_ ground: RGB) -> RGB {
            func mix(_ a: Double, _ b: Double) -> Double { a * opacity + b * (1 - opacity) }
            return RGB(mix(color.r, ground.r), mix(color.g, ground.g), mix(color.b, ground.b))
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

    public static let large = ButtonSize(height: 36, padding: 14, font: 13, icon: 16, gap: 7, corner: 10, cap: 18)
    public static let medium = ButtonSize(height: 28, padding: 10, font: 12.5, icon: 14, gap: 6, corner: 9, cap: 16)
    public static let small = ButtonSize(height: 24, padding: 9, font: 12, icon: 13, gap: 5, corner: 8, cap: 16)

    /// The corners of a button this tall that isn't one of the three: the small glyphs of the toolbar, the sidebar and the lists.
    public static func corner(height: Double) -> Double {
        if height >= 32 { return large.corner }
        if height >= 26 { return medium.corner }
        return min(small.corner, (height / 3).rounded())
    }

    /// The box behind a glyph under the pointer: a square in the button's middle, however wide the room it takes.
    public static func hoverBox(in size: CGSize) -> CGRect {
        let side = min(size.width, size.height)
        return CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
    }
}

extension RGB {
    init(hex: UInt32) { self.init(Double(hex >> 16 & 0xFF) / 255, Double(hex >> 8 & 0xFF) / 255, Double(hex & 0xFF) / 255) }
}
