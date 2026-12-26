import AppKit
import PestoCore

/// The welcome's colours and pictures. Its stage is light on every Mac, so they are fixed.
@MainActor
enum SetupArt {
    nonisolated static let ink = NSColor(hex: "#16171A"), quiet = NSColor(hex: "#5C5F66"), glyph = NSColor(hex: "#5F6269")
    nonisolated static let yellow = NSColor(hex: "#FFC93D")
    static func shade(_ alpha: CGFloat) -> NSColor { ink.withAlphaComponent(alpha) }
    /// CSS' 640, 620, 570 and 550.
    static let heading = NSFont.Weight(0.34), strong = NSFont.Weight(0.32), name = NSFont.Weight(0.27), label = NSFont.Weight(0.265)

    // MARK: Pictures

    /// What `draw` draws, y down, as a picture.
    static func image(_ size: CGSize, scale: CGFloat = 2, _ draw: () -> Void) -> CGImage? {
        guard size.width > 0, size.height > 0,
              let to = CGContext(data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        to.translateBy(x: 0, y: CGFloat(to.height))
        to.scaleBy(x: scale, y: -scale)
        to.interpolationQuality = .high
        let was = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: to, flipped: true)
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance(draw)
        NSGraphicsContext.current = was
        return to.makeImage()
    }

    static func layer(_ frame: CGRect, scale: CGFloat = 2, _ draw: () -> Void) -> CALayer {
        let l = CALayer()
        l.frame = frame
        l.contentsScale = scale
        l.contents = image(frame.size, scale: scale, draw)
        return l
    }

    static func box(_ frame: CGRect, corner: CGFloat, _ fill: NSColor?) -> CALayer {
        let l = CALayer()
        l.frame = frame
        l.cornerRadius = corner
        l.cornerCurve = .continuous
        l.backgroundColor = fill?.cgColor
        return l
    }

    static func put(_ image: NSImage?, in rect: NSRect) {
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let k = min(rect.width / image.size.width, rect.height / image.size.height), size = NSSize(width: image.size.width * k, height: image.size.height * k)
        image.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height), from: .zero, operation: .sourceOver,
                   fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }

    /// A site's own icon; a white mark, which would vanish here, by its shape in ink.
    static func putSite(_ icon: NSImage?, in rect: NSRect) {
        guard let icon, FaviconMarks.vanishes(icon, dark: false), let shape = image(rect.size, scale: 3, { put(icon, in: NSRect(origin: .zero, size: rect.size)) }) else { return put(icon, in: rect) }
        let inked = NSImage(size: rect.size, flipped: false) { all in
            NSImage(cgImage: shape, size: all.size).draw(in: all)
            ink.set()
            all.fill(using: .sourceIn)
            return true
        }
        put(inked, in: rect)
    }

    /// Black and white, for what is switched off.
    static func grey(_ image: CGImage?) -> CGImage? {
        guard let image, let to = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        to.draw(image, in: all)
        to.setBlendMode(.saturation)
        to.setFillColor(gray: 0.5, alpha: 1)
        to.clip(to: all, mask: image)
        to.fill(all)
        return to.makeImage()
    }

    // MARK: Lines

    /// An SVG path on a square `side` wide, over `rect`.
    static func stroke(_ path: String, _ width: CGFloat, _ color: NSColor, in rect: NSRect, side: CGFloat = 24) { trace(path, color, in: rect, side: side, width: width) }
    static func fill(_ path: String, _ color: NSColor, in rect: NSRect, side: CGFloat = 24) { trace(path, color, in: rect, side: side, width: nil) }

    private static func trace(_ path: String, _ color: NSColor, in rect: NSRect, side: CGFloat, width: CGFloat?) {
        guard let to = NSGraphicsContext.current?.cgContext else { return }
        to.saveGState()
        to.translateBy(x: rect.minX, y: rect.minY)
        to.scaleBy(x: rect.width / side, y: rect.height / side)
        to.addPath(SVGPath.path(path))
        if let width {
            to.setLineCap(.round)
            to.setLineJoin(.round)
            to.setLineWidth(width)
            to.setStrokeColor(color.cgColor)
            to.strokePath()
        } else {
            to.setFillColor(color.cgColor)
            to.fillPath()
        }
        to.restoreGState()
    }

    static let check = "m6 12.500 4 4 8-9"
    static let back = "M14.500 6l-6 6 6 6"
    static let plus = "M12 6v12M6 12h12"

    // MARK: Logos

    /// The sites of the pictures, in the order they stand in.
    static let sites = ["gmail", "calendar", "youtube", "github", "notion", "spotify", "figma", "slack"]
    static let siteNames = ["Gmail", "Calendar", "YouTube", "GitHub", "Notion", "Spotify", "Figma", "Slack"]
    private static var siteLogos: [String: NSImage] = [:]
    static func site(_ name: String) -> NSImage? {
        if let known = siteLogos[name] { return known }
        let logo = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "sites").flatMap(NSImage.init(contentsOf:))
        siteLogos[name] = logo
        return logo
    }

    /// A browser's logo without a tile round it; one that has none is its app's icon.
    static func logo(_ source: ImportSource) -> NSImage {
        Bundle.main.url(forResource: source.id, withExtension: "png", subdirectory: "browsers/bare").flatMap(NSImage.init(contentsOf:)) ?? source.icon
    }
    /// A file of bookmarks, 104 pt.
    static func bookmarks(in rect: NSRect) {
        fill("M27 6h50a9 9 0 0 1 9 9v78.500a4.500 4.500 0 0 1-7.200 3.600L52 77 25.200 97.100A4.500 4.500 0 0 1 18 93.500V15a9 9 0 0 1 9-9z", NSColor(hex: "#2F7DE1"), in: rect, side: 104)
        fill("M52 22.500l5.200 10.600 11.700 1.700-8.500 8.200 2 11.600L52 49.100l-10.400 5.500 2-11.600-8.500-8.200 11.700-1.700z", .white, in: rect, side: 104)
    }

    // MARK: What comes over

    static func spaces(in rect: NSRect) {
        for (x, y, degrees, color) in [(2.0, 5.0, -9.0, "#5AA5F5"), (50, 5, 9, "#F0B429"), (26, 1, 0, "#F2745C")] {
            guard let to = NSGraphicsContext.current?.cgContext else { return }
            to.saveGState()
            to.translateBy(x: rect.minX + x + 17, y: rect.minY + y + 24)
            to.rotate(by: degrees * .pi / 180)
            to.translateBy(x: -17, y: -24)
            Draw.box(NSRect(x: -1.25, y: -1.25, width: 36.5, height: 50.5), corner: 9.25, .white)
            Draw.box(NSRect(x: 0, y: 0, width: 34, height: 48), corner: 8, NSColor(hex: color))
            Draw.box(NSRect(x: 6.5, y: 7.5, width: 7, height: 7), corner: 3.5, .white)
            stroke("M7 22h20M7 29h16M7 36h18", 3, .white, in: NSRect(x: 0, y: 0, width: 24, height: 24))
            to.restoreGState()
        }
    }

    static func passwords(in rect: NSRect) {
        let field = NSRect(x: rect.minX, y: rect.minY + 11, width: 96, height: 36)
        Draw.box(field, corner: 12, NSColor(hex: "#C9CCD3"))
        Draw.box(field.insetBy(dx: 2, dy: 2), corner: 10, .white)
        for i in 0..<4 { Draw.box(NSRect(x: rect.minX + 12.5 + CGFloat(i) * 12, y: rect.minY + 25.5, width: 7, height: 7), corner: 3.5, ink) }
        let gold = NSColor(hex: "#E0A100"), key = NSRect(x: rect.minX + 62, y: rect.minY + 14, width: 24, height: 24)
        Draw.edge(NSRect(x: key.minX + 6, y: key.minY - 1, width: 20, height: 20), corner: 10, gold, width: 5)
        stroke("M16 17v21M16 27h7M16 35h7", 5, gold, in: key)
    }

    static func extensions(in rect: NSRect) {
        fill("M8 17h12.500c-2-2.200-3-4.200-3-6.500a8 8 0 0 1 16 0c0 2.300-1 4.300-3 6.500H43a4 4 0 0 1 4 4v9.500c2.200-2 4.200-3 6.500-3a8 8 0 0 1 0 16c-2.300 0-4.300-1-6.500-3V51a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4V21a4 4 0 0 1 4-4z",
             NSColor(hex: "#8B74F0"), in: NSRect(x: rect.minX, y: rect.minY - 1, width: 24, height: 24))
    }
}
