import AppKit

/// Words, symbols and buttons drawn by an AppKit view: DialogButton's twin, from the same PestoCore colours and measures.
@MainActor
enum Draw {
    static func text(_ string: String, _ font: NSFont, _ color: NSColor, in rect: NSRect, alignment: NSTextAlignment = .left) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byTruncatingTail
        let line = font.ascender - font.descender
        let box = NSRect(x: rect.minX, y: rect.midY - line / 2, width: rect.width, height: line)
        (string as NSString).draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                  attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    static func width(_ string: String, _ font: NSFont) -> CGFloat {
        string.isEmpty ? 0 : ceil((string as NSString).size(withAttributes: [.font: font]).width)
    }

    /// An SF Symbol in the middle of `rect`.
    static func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight = .medium, _ color: NSColor, in rect: NSRect) {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(.init(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return }
        let s = image.size
        image.draw(in: NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height), from: .zero,
                   operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    static func box(_ rect: NSRect, corner: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner).fill()
    }

    /// A line `width` wide just inside `rect`.
    static func edge(_ rect: NSRect, corner: CGFloat, _ color: NSColor, width: CGFloat = 1) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: width / 2, dy: width / 2), xRadius: corner - width / 2, yRadius: corner - width / 2)
        path.lineWidth = width
        color.setStroke()
        path.stroke()
    }

    /// A 28 pt (or smaller) tile with a symbol on it.
    static func tile(_ symbol: String, _ fill: NSColor, _ ink: NSColor, in rect: NSRect) {
        box(rect, corner: rect.width * 0.285, fill)
        self.symbol(symbol, rect.width * 0.46, .medium, ink, in: rect)
    }

    /// Pesto's icon with its art filling `rect` (macOS's grid keeps the art in the middle 824 of its 1024 px).
    static func appIcon(in rect: NSRect) {
        let grow = rect.width * (1024.0 / 824 - 1) / 2
        NSApp.applicationIconImage?.draw(in: rect.insetBy(dx: -grow, dy: -grow), from: .zero, operation: .sourceOver, fraction: 1,
                                         respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
}

/// One button: a title with its key or a symbol beside it, or a symbol alone in a square.
@MainActor
struct ButtonFace {
    var title = ""
    /// Return as its arrow, any other key as its letters.
    var key = ""
    var symbol: String?
    var kind = ButtonKind.grey
    var size = ButtonSize.medium

    private static let keyFont = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
    private var font: NSFont { .systemFont(ofSize: size.font, weight: .semibold) }
    private var symbolWidth: CGFloat { symbol == nil ? 0 : size.icon + size.gap }
    private var capWidth: CGFloat { max(size.cap, key == "↩" ? 0 : Draw.width(key, Self.keyFont) + 8) }
    private var keyWidth: CGFloat { key.isEmpty ? 0 : size.gap + capWidth }

    var width: CGFloat { title.isEmpty ? size.height : Draw.width(title, font) + symbolWidth + keyWidth + 2 * size.padding }

    func draw(in rect: NSRect, palette: DialogPalette, hovered: Bool = false, pressed: Bool = false, enabled: Bool = true) {
        let colors = enabled ? palette.button(kind) : palette.offButton
        Draw.box(rect, corner: size.corner, NSColor(colors.fill(hovered: hovered, pressed: pressed)))
        let ink = NSColor(colors.label)
        guard !title.isEmpty else {
            if let symbol { Draw.symbol(symbol, size.icon - 1, .semibold, ink, in: rect) }
            return
        }
        // Wider than it needs, its title stays in the middle; narrower, the title is cut.
        let spare = max(0, rect.width - width) / 2
        var words = rect.insetBy(dx: size.padding + spare, dy: 0)
        if let symbol {
            Draw.symbol(symbol, size.icon - 2, .semibold, ink, in: NSRect(x: words.minX, y: rect.minY, width: size.icon, height: rect.height))
            words.origin.x += symbolWidth
            words.size.width -= symbolWidth
        }
        if !key.isEmpty {
            let cap = NSRect(x: words.maxX - capWidth, y: rect.midY - size.cap / 2, width: capWidth, height: size.cap)
            Draw.box(cap, corner: 5, NSColor(colors.keyCap))
            if key == "↩" { Draw.symbol("return", 9, .bold, NSColor(colors.keyLabel), in: cap) }
            else { Draw.text(key, Self.keyFont, NSColor(colors.keyLabel), in: cap, alignment: .center) }
            words.size.width -= keyWidth
        }
        Draw.text(title, font, ink, in: words.insetBy(dx: -1, dy: 0), alignment: symbol == nil && key.isEmpty ? .center : .left)
    }
}
