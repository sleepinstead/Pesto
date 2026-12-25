import AppKit

/// Favicons measured once (PestoCore FaviconInk) and their template copies, kept as long as the image is.
@MainActor
enum FaviconMarks {
    private static let inks = NSMapTable<NSImage, NSNumber>.weakToStrongObjects()
    private static let templates = NSMapTable<NSImage, NSImage>.weakToStrongObjects()

    /// FaviconInk.vanishes, measured once for each image: bit 0 for a light ground, bit 1 for a dark one.
    static func vanishes(_ image: NSImage, dark: Bool) -> Bool {
        let bit = dark ? 2 : 1
        if let known = inks.object(forKey: image) { return known.intValue & bit != 0 }
        let ink = measure(image)
        let bits = (ink?.vanishes(onDark: false) == true ? 1 : 0) | (ink?.vanishes(onDark: true) == true ? 2 : 0)
        inks.setObject(NSNumber(value: bits), forKey: image)
        return bits & bit != 0
    }

    /// The image drawn by its shape only, in the view's tint.
    static func template(of image: NSImage) -> NSImage {
        if let t = templates.object(forKey: image) { return t }
        let t = (image.copy() as? NSImage) ?? image
        t.isTemplate = true
        templates.setObject(t, forKey: image)
        return t
    }

    private static func measure(_ image: NSImage) -> FaviconInk? {
        let side = 24
        var rect = NSRect(x: 0, y: 0, width: side, height: side)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? FaviconInk(rgbaPremultiplied: pixels) : nil
    }

    /// `image` in `view`, or by its shape in the text's colour where it would vanish: a light, colourless mark on Light
    /// (bug-755), a dark one on Dark (bug-2299).
    static func show(_ image: NSImage?, in view: NSImageView, dark: Bool) {
        let mark = image.map { vanishes($0, dark: dark) } == true
        view.imageScaling = .scaleProportionallyUpOrDown
        view.image = mark ? image.map(template) : image
        view.contentTintColor = mark ? .labelColor : nil
    }
}
