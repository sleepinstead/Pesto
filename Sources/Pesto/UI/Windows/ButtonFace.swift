import AppKit
import SwiftUI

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

    /// A small tile with a symbol on it.
    static func tile(_ symbol: String, _ fill: NSColor, _ ink: NSColor, in rect: NSRect) {
        box(rect, corner: rect.width * 0.285, fill)
        self.symbol(symbol, rect.width * 0.46, .medium, ink, in: rect)
    }

    /// A line glyph filling `rect`, `line` wide at that size.
    static func glyph(_ glyph: LineGlyph, _ ink: NSColor, in rect: NSRect, line: CGFloat) {
        guard let context = NSGraphicsContext.current else { return }
        let to = context.cgContext, unit = rect.width / LineGlyph.side
        to.saveGState()
        defer { to.restoreGState() }
        to.translateBy(x: rect.minX, y: context.isFlipped ? rect.minY : rect.maxY)
        to.scaleBy(x: unit, y: context.isFlipped ? unit : -unit)
        to.setLineCap(.round)
        to.setLineJoin(.round)
        to.setStrokeColor(ink.cgColor)
        if glyph.isCrossed { to.beginTransparencyLayer(auxiliaryInfo: nil) }
        for piece in glyph.pieces {
            to.saveGState()
            to.setAlpha(piece.alpha)
            to.setLineWidth(piece.width ?? line)
            to.addPath(piece.outline)
            to.strokePath()
            to.restoreGState()
        }
        guard glyph.isCrossed else { return }
        let cross = LineGlyph.cross.outline
        to.setBlendMode(.clear)
        to.setLineWidth(LineGlyph.crossGap)
        to.addPath(cross)
        to.strokePath()
        to.setBlendMode(.normal)
        to.setLineWidth(line)
        to.addPath(cross)
        to.strokePath()
        to.endTransparencyLayer()
    }
}

/// One button: a title in its middle, or at its left with the key at its right, or a symbol beside it or alone in a square.
@MainActor
struct ButtonFace {
    var title = ""
    /// Return as its arrow, any other key as its letters.
    var key = ""
    var symbol: String?
    var glyph: LineGlyph?
    var kind = ButtonKind.grey
    var size = ButtonSize.medium
    /// Its title at the left without a key too, as the buttons of a card stand.
    var leads = false

    private static let keyFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    private static let arrow: CGFloat = 15
    private var font: NSFont { .systemFont(ofSize: size.font, weight: .semibold) }
    private var symbolWidth: CGFloat { symbol == nil ? 0 : size.icon + size.gap }
    private var keyWidth: CGFloat { key.isEmpty ? 0 : key == "↩" ? Self.arrow : Draw.width(key, Self.keyFont) }

    var width: CGFloat {
        title.isEmpty ? size.height : Draw.width(title, font) + symbolWidth + (key.isEmpty ? 0 : size.gap + keyWidth) + 2 * size.padding
    }

    /// As it stands at `now` on its way (`answer`) between rest, under the pointer and pressed.
    func draw(in rect: NSRect, palette: DialogPalette, answer: ButtonAnswer = ButtonAnswer(), at now: Double = 0, enabled: Bool = true,
              pressedScale: Double = ButtonMotion.pressedScale) {
        guard let to = NSGraphicsContext.current?.cgContext else { return }
        let colors = enabled ? palette.button(kind) : palette.offButton(size), scale = answer.scale(pressedScale, at: now)
        to.saveGState()
        defer { to.restoreGState() }
        to.translateBy(x: rect.midX, y: rect.midY)
        to.scaleBy(x: scale, y: scale)
        to.translateBy(x: -rect.midX, y: -rect.midY)
        Draw.box(rect, corner: ButtonMotion.corner(of: size, hover: answer.roundness(at: now)), NSColor(answer.fill(colors, at: now)))
        let ink = NSColor(colors.label)
        guard !title.isEmpty else {
            if let glyph { Draw.glyph(glyph, ink, in: rect.middle(size.icon), line: 2.2) }
            else if let symbol { Draw.symbol(symbol, size.icon - 1, .semibold, ink, in: rect) }
            return
        }
        // Wider than it needs, its title stays in the middle; narrower, the title is cut.
        let spare = key.isEmpty && !leads ? max(0, rect.width - width) / 2 : 0
        var words = rect.insetBy(dx: size.padding + spare, dy: 0)
        if let symbol {
            Draw.symbol(symbol, size.icon - 2, .semibold, ink, in: NSRect(x: words.minX, y: rect.minY, width: size.icon, height: rect.height))
            words.origin.x += symbolWidth
            words.size.width -= symbolWidth
        }
        if !key.isEmpty {
            let at = NSRect(x: words.maxX - keyWidth, y: rect.minY, width: keyWidth, height: rect.height), quiet = NSColor(colors.keyLabel)
            if key == "↩" { Draw.glyph(.returnKey, quiet, in: at.middle(Self.arrow), line: 2) }
            // Its letters have no capitals: half a point up, they stand in the middle.
            else { Draw.text(key, Self.keyFont, quiet, in: NSRect(x: at.minX - 1, y: at.minY - (key == "esc" ? 0.5 : 0), width: at.width + 2, height: at.height), alignment: .center) }
            words.size.width -= keyWidth + size.gap
        }
        Draw.text(title, font, ink, in: words.insetBy(dx: -1, dy: 0), alignment: symbol == nil && key.isEmpty && !leads ? .center : .left)
    }
}

extension NSRect {
    /// A square `side` wide in its middle.
    func middle(_ side: CGFloat) -> NSRect { NSRect(x: midX - side / 2, y: midY - side / 2, width: side, height: side) }
}
