import AppKit
import HashCore

/// What the Add menu's and Capture's stickers are drawn with, in the current, flipped context.
@MainActor
protocol StickerArt {}

@MainActor
extension StickerArt {
    static var rad: CGFloat { .pi / 180 }

    static func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        let c = min(radius, r.width / 2, r.height / 2)
        return CGPath(roundedRect: r, cornerWidth: c, cornerHeight: c, transform: nil)
    }

    /// Half of a card: its outer corners rounder than those at the split.
    static func side(_ r: CGRect, left: CGFloat, right: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: right)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: right)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: left)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: left)
        p.closeSubpath()
        return p
    }

    static func fill(_ path: CGPath, _ color: NSColor) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.setFillColor(color.cgColor)
        c.addPath(path)
        c.fillPath()
    }

    /// A sticker's white edge; on a light menu a hairline keeps it off the white behind it.
    static func card(_ path: CGPath, _ dark: Bool) {
        if !dark, let c = NSGraphicsContext.current?.cgContext {
            c.setStrokeColor(NSColor(srgbRed: 0.086, green: 0.09, blue: 0.102, alpha: 0.16).cgColor)
            c.setLineWidth(1.2)
            c.addPath(path)
            c.strokePath()
        }
        fill(path, .white)
    }

    static func skew(_ degrees: CGFloat) -> CGAffineTransform { CGAffineTransform(a: 1, b: tan(degrees * rad), c: 0, d: 1, tx: 0, ty: 0) }

    static func group(about x: CGFloat, _ y: CGFloat, _ t: CGAffineTransform, alpha: CGFloat = 1, _ body: () -> Void) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.concatenate(t)
        c.translateBy(x: -x, y: -y)
        if alpha < 1 {
            c.setAlpha(max(0, alpha))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            body()
            c.endTransparencyLayer()
        } else {
            body()
        }
        c.restoreGState()
    }

    static func color(_ hex: UInt32) -> NSColor { NSColor(RGB(hex: hex)) }
    static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil) }

    static func clipped(_ path: CGPath, _ body: () -> Void) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.addPath(path)
        c.clip()
        body()
        c.restoreGState()
    }
}
