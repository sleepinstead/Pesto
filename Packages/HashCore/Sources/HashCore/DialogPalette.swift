import Foundation

/// The colours of Hash's dialogs, buttons, toasts and Settings, dark and light: one graphite card (#1F2022, white in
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
    /// A text field's edge and its placeholder, in Settings and the icon picker.
    public var fieldEdge: ButtonColors.Fill
    public var placeholder: RGB
    /// A dialog's text field and the row with a choice in it, let into the card, and the field's placeholder.
    public var well: ButtonColors.Fill
    public var wellPlaceholder: RGB
    /// Ink: the button that goes ahead, a switch that is on, what is chosen, a link and the ring round what has the keys.
    public var main: RGB
    /// What stands on `main`.
    public var mainInk: RGB
    /// The ring in a field whose text can't be used.
    public var errorRing = RGB(hex: 0xF0526A)
    /// Words that say what is wrong.
    public var error: RGB
    /// What can't be pressed now, and the same on a dialog's button.
    public var offLabel: RGB
    public var dialogOffLabel: RGB
    /// A switch that is off.
    public var switchOff: ButtonColors.Fill
    /// The letters in a key among words.
    public var keyLabel: RGB
    /// The ground of Settings' window, Dia's grey.
    public var settingsWindow: RGB

    /// White on dark, black on light, laid over what is under it at the opacities below.
    public var ink: RGB
    /// The 1 pt line round a card.
    public var edgeOpacity: Double
    /// Hairlines between rows, and the line round a box.
    public var lineOpacity: Double
    /// A hovered row or button without a fill.
    public var hoverOpacity: Double
    /// A key's cap among words, and a pressed row.
    public var keyOpacity: Double

    /// The menus' tint, thinner than `glass`, which looked solid on them.
    public var menuGlass: ButtonColors.Fill { .init(glass.color, isDark ? 0.50 : 0.60) }
    /// The command bar's words that come second, as `ink` at this opacity: readable on a white page and a black one.
    public var barQuietOpacity: Double { isDark ? 0.60 : 0.56 }

    public static let dark = DialogPalette(dark: true)
    public static let light = DialogPalette(dark: false)

    public init(dark: Bool) {
        isDark = dark
        ink = dark ? .white : .black
        card = RGB(hex: dark ? 0x1F2022 : 0xFFFFFF)
        glass = dark ? .init(RGB(hex: 0x1C1D1F), 0.86) : .init(.white, 0.92)
        title = RGB(hex: dark ? 0xF5F6F7 : 0x1A1B1E)
        body = RGB(hex: dark ? 0xC6C8CD : 0x4C4F56)
        faint = RGB(hex: dark ? 0xA7AAB0 : 0x5F6269)
        fieldEdge = .init(ink, 0.14)
        placeholder = RGB(hex: dark ? 0x7D8087 : 0x84878E)
        well = dark ? .init(.black, 0.26) : .init(.black, 0.05)
        wellPlaceholder = RGB(hex: dark ? 0xD9DBDF : 0x43464D)
        main = title
        mainInk = RGB(hex: dark ? 0x17181A : 0xFFFFFF)
        error = RGB(hex: dark ? 0xFF8A98 : 0xBE1230)
        offLabel = RGB(hex: dark ? 0x8B8E95 : 0x696C73)
        dialogOffLabel = RGB(hex: dark ? 0xC6C8CD : 0x5F6269)
        switchOff = .init(ink, dark ? 0.20 : 0.23)
        keyLabel = RGB(hex: dark ? 0xD5D7DB : 0x4A4D53)
        settingsWindow = RGB(hex: dark ? 0x282828 : 0xFFFFFF)
        edgeOpacity = dark ? 0.165 : 0.10
        lineOpacity = dark ? 0.09 : 0.08
        hoverOpacity = dark ? 0.07 : 0.045
        keyOpacity = dark ? 0.10 : 0.07
    }

    /// A button of `kind`: at rest, under the pointer and pressed.
    public func button(_ kind: ButtonKind) -> ButtonColors {
        func wash(_ dark: Double, _ light: Double) -> ButtonColors.Fill { .init(ink, isDark ? dark : light) }
        func solid(_ dark: UInt32, _ light: UInt32) -> ButtonColors.Fill { .init(RGB(hex: isDark ? dark : light)) }
        let quietKey = RGB(hex: isDark ? 0xC6C8CD : 0x4C4F56)
        switch kind {
        case .main:
            return ButtonColors(rest: .init(main), hover: solid(0xFFFFFF, 0x34363B), press: solid(0xD9DADD, 0x000000), label: mainInk,
                                keyLabel: RGB(hex: isDark ? 0x5A5D64 : 0xB9BBC0))
        case .red:
            return ButtonColors(rest: solid(0xD4382E, 0xCF352B), hover: solid(0xC22F26, 0xBD2E25), press: solid(0xA8281F, 0xA2251C), label: .white,
                                keyLabel: RGB(hex: 0xFFE1DE))
        case .grey:
            return ButtonColors(rest: wash(0.11, 0.085), hover: wash(0.18, 0.14), press: wash(0.07, 0.19), label: title, keyLabel: quietKey)
        case .quiet:
            return ButtonColors(rest: wash(0, 0), hover: wash(0.11, 0.085), press: wash(0.07, 0.19), label: title, keyLabel: quietKey)
        }
    }

    /// The square a dialog says what it is about on, and its glyph: the grey button's colours, so a card stays grey, black
    /// and white.
    public var tile: (fill: ButtonColors.Fill, glyph: RGB) { (button(.grey).rest, title) }

    /// A box of rows, laid over the card.
    public var box: ButtonColors.Fill { .init(ink, isDark ? 0.05 : 0.055) }

    /// Any button that can't be pressed.
    public func offButton(_ size: ButtonSize) -> ButtonColors {
        let off = ButtonColors.Fill(ink, isDark ? 0.05 : 0.045), words = size == .dialog ? dialogOffLabel : offLabel
        return ButtonColors(rest: off, hover: off, press: off, label: words, keyLabel: words)
    }
}

/// The strong colours, with white on them, for the tiles before Settings' rows.
public enum HashHue: Sendable {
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

public enum ButtonKind: Equatable, Sendable {
    /// The one that does what the dialog is about.
    case main
    /// The same, when that deletes or loses something.
    case red
    case grey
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
        /// On the way to `other`, `t` from 0 to 1. A clear fill takes the other's colour, so it doesn't come in through its own.
        public func mixed(with other: Fill, _ t: Double) -> Fill {
            guard t > 0, self != other else { return self }
            guard t < 1 else { return other }
            return Fill(opacity == 0 ? other.color : color.mixed(with: other.color, t), opacity + (other.opacity - opacity) * t)
        }
        /// What it comes to on a solid `ground`.
        public func over(_ ground: RGB) -> RGB {
            func mix(_ a: Double, _ b: Double) -> Double { a * opacity + b * (1 - opacity) }
            return RGB(mix(color.r, ground.r), mix(color.g, ground.g), mix(color.b, ground.b))
        }
    }
    public let rest, hover, press: Fill
    public let label: RGB
    /// The key's letters after the title, which stand on the button itself.
    public let keyLabel: RGB

    public func fill(hovered: Bool, pressed: Bool) -> Fill { pressed ? press : hovered ? hover : rest }
}

/// The measures of a button: a dialog's, a page's, a bar's, a Settings row's and a toast's.
public struct ButtonSize: Equatable, Sendable {
    public let height, padding, font, icon, gap, corner: Double
    /// Its corners under the pointer: they spring to fully round, and back.
    public var hoverCorner: Double { height / 2 }

    public init(height: Double, padding: Double, font: Double, icon: Double, gap: Double, corner: Double) {
        (self.height, self.padding, self.font, self.icon, self.gap, self.corner) = (height, padding, font, icon, gap, corner)
    }

    public static let dialog = ButtonSize(height: 44, padding: 14, font: 13.5, icon: 17, gap: 10, corner: 10)
    public static let large = ButtonSize(height: 40, padding: 16, font: 13.5, icon: 17, gap: 10, corner: 10)
    public static let medium = ButtonSize(height: 32, padding: 12, font: 13, icon: 15, gap: 8, corner: 9)
    public static let small = ButtonSize(height: 26, padding: 10, font: 12.5, icon: 14, gap: 6, corner: 7)
    /// The Developer button; its icon is the chevron at its end.
    public static let toolbar = ButtonSize(height: 28, padding: 11, font: 12.5, icon: 9, gap: 5, corner: 8)
    public static let toast = ButtonSize(height: 26, padding: 10, font: 12.5, icon: 14, gap: 6, corner: 8)

    /// The corners of a glyph this tall in the toolbar, the sidebar and the lists, whose box stays a rounded square.
    public static func corner(height: Double) -> Double {
        if height >= 32 { return 10 }
        if height >= 26 { return 9 }
        return min(8, (height / 3).rounded())
    }

    /// The box behind a glyph under the pointer: a square in the button's middle, however wide the room it takes.
    public static func hoverBox(in size: CGSize) -> CGRect {
        let side = min(size.width, size.height)
        return CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
    }
}

extension RGB {
    public init(hex: UInt32) { self.init(Double(hex >> 16 & 0xFF) / 255, Double(hex >> 8 & 0xFF) / 255, Double(hex & 0xFF) / 255) }
}
