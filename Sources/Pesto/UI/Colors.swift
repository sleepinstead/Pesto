import AppKit
import SwiftUI

extension Color {
    init(hex: String) {
        let c = HexColor.components(hex) ?? (0.5, 0.5, 0.5)
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1)
    }

    init(_ c: RGB) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1) }
}

extension NSColor {
    convenience init(hex: String) {
        let c = HexColor.components(hex) ?? (0.5, 0.5, 0.5)
        self.init(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
    }

    convenience init(_ c: RGB, alpha: CGFloat = 1) {
        self.init(srgbRed: c.r, green: c.g, blue: c.b, alpha: alpha)
    }

    /// A color held as Display P3 numbers (GroupColor), drawn as Display P3, where some lie outside sRGB.
    convenience init(displayP3 c: RGB, alpha: CGFloat = 1) {
        self.init(displayP3Red: c.r, green: c.g, blue: c.b, alpha: alpha)
    }
}

extension Color {
    init(_ fill: ButtonColors.Fill) { self = Color(fill.color).opacity(fill.opacity) }
}

extension NSColor {
    convenience init(_ fill: ButtonColors.Fill) { self.init(fill.color, alpha: fill.opacity) }
}

extension DialogPalette {
    /// The colours for an appearance: the app's unless a window has its own.
    static func of(_ appearance: NSAppearance) -> DialogPalette {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua ? .light : .dark
    }
    @MainActor static var app: DialogPalette { of(NSApp.effectiveAppearance) }

    /// The ink's washes, laid over whatever is under them.
    var edge: Color { Color(ink).opacity(edgeOpacity) }
    var line: Color { Color(ink).opacity(lineOpacity) }
    var hover: Color { Color(ink).opacity(hoverOpacity) }
    var pressed: Color { Color(ink).opacity(keyOpacity) }

    /// One of the palette's colours for AppKit, following light and dark by itself.
    static func dynamic(_ color: @escaping @Sendable (DialogPalette) -> NSColor) -> NSColor {
        NSColor(name: nil) { color(of($0)) }
    }
}
