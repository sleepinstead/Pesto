import AppKit
import PestoCore

/// A split's icon, as Dia draws it on the strip's pill and on the split's sidebar row: its pages' site icons on small cards,
/// the first in front, the others fanned out behind it.
enum SplitStackIcon {
    struct Page: Equatable {
        var icon: NSImage?
        /// A one-colour icon that would vanish on the card: drawn in the card's ink.
        var flip = false
    }

    static let size = NSSize(width: 23, height: 20)
    private static let card: CGFloat = 15.5
    private static let glyph: CGFloat = 11

    /// `onRow`: the sidebar row's darker cards, which stand out from the selected row's fill.
    static func image(_ pages: [Page], dark: Bool, onRow: Bool) -> NSImage {
        let shown = pages.isEmpty ? [Page()] : Array(pages.prefix(3))
        let fill = NSColor(white: dark ? (onRow ? 0.11 : 0.305) : (onRow ? 1 : 0.86), alpha: 1)
        let edge = dark ? NSColor(white: 1, alpha: 0.10) : NSColor(white: 0, alpha: 0.14)
        let ink: NSColor = dark ? .white : .black
        // Front to back: each card's centre and turn, in points from the icon's top left, clockwise degrees.
        let places: [(CGPoint, CGFloat)] = shown.count == 3 ? [(CGPoint(x: 8.5, y: 9.4), -4), (CGPoint(x: 11.8, y: 9.9), 5), (CGPoint(x: 14.4, y: 10.4), 12)]
            : shown.count == 2 ? [(CGPoint(x: 8.5, y: 9.4), -4), (CGPoint(x: 14, y: 10.3), 11)] : [(CGPoint(x: size.width / 2, y: size.height / 2), 0)]
        return NSImage(size: size, flipped: true) { _ in
            for (page, place) in zip(shown, places).reversed() {
                NSGraphicsContext.saveGraphicsState()
                let turn = NSAffineTransform()
                turn.translateX(by: place.0.x, yBy: place.0.y)
                turn.rotate(byDegrees: place.1)
                turn.concat()
                let r = NSRect(x: -card / 2, y: -card / 2, width: card, height: card)
                let path = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
                shadow.shadowBlurRadius = 1.5
                shadow.set()
                fill.setFill()
                path.fill()
                NSGraphicsContext.restoreGraphicsState()
                edge.setStroke()
                let line = NSBezierPath(roundedRect: r.insetBy(dx: 0.25, dy: 0.25), xRadius: 3.75, yRadius: 3.75)
                line.lineWidth = 0.5
                line.stroke()
                draw(page, in: NSRect(x: -glyph / 2, y: -glyph / 2, width: glyph, height: glyph), ink: ink)
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
    }

    private static func draw(_ page: Page, in rect: NSRect, ink: NSColor) {
        guard let icon = page.icon else {
            ink.withAlphaComponent(0.22).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), xRadius: 2, yRadius: 2).fill()
            return
        }
        guard page.flip || icon.isTemplate, let mask = icon.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = NSGraphicsContext.current?.cgContext else {
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
            return
        }
        context.saveGState()
        context.translateBy(x: 0, y: rect.minY + rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.clip(to: rect, mask: mask)
        ink.withAlphaComponent(0.85).setFill()
        rect.fill()
        context.restoreGState()
    }
}
