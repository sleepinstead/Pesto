import AppKit

/// Favicons measured once (PestoCore FaviconInk) and their template copies, kept as long as the image is.
@MainActor
enum FaviconMarks {
    private static let marks = NSMapTable<NSImage, NSNumber>.weakToStrongObjects()
    private static let templates = NSMapTable<NSImage, NSImage>.weakToStrongObjects()

    static func isLightMark(_ image: NSImage) -> Bool {
        if let known = marks.object(forKey: image) { return known.boolValue }
        let answer = measure(image)?.isLightMark ?? false
        marks.setObject(NSNumber(value: answer), forKey: image)
        return answer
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

    /// `image` in `view`, or by its shape in the text's colour where it would vanish: a light, colourless mark on Light (bug-755).
    static func show(_ image: NSImage?, in view: NSImageView, dark: Bool) {
        let mark = !dark && image.map(isLightMark) == true
        view.imageScaling = .scaleProportionallyUpOrDown
        view.image = mark ? image.map(template) : image
        view.contentTintColor = mark ? .labelColor : nil
    }
}
