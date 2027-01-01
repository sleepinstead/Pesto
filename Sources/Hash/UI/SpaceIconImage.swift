import AppKit
import HashCore
import UniformTypeIdentifiers

/// A picture the user chose as a tab's icon (not in Arc). The file is read once, scaled down to a 96 px square, sharp on a
/// Retina screen, and kept as PNG bytes, so it never depends on the original file again.
@MainActor
enum SpaceIconImage {
    static let pixels = 96
    /// What the open panel and the drop target take: PNG and SVG first, any other picture too.
    static let contentTypes: [UTType] = [.png, .svg, .jpeg, .heic, .image]

    /// PNG bytes for the picture at `url`, fitted inside a transparent square, or nil when the file
    /// isn't a picture AppKit can read. An SVG is drawn at the target size, so it stays crisp.
    static func normalized(from url: URL) -> Data? {
        guard let source = NSImage(contentsOf: url), source.size.width > 0, source.size.height > 0 else { return nil }
        return normalized(source)
    }

    static func normalized(_ source: NSImage) -> Data? {
        let side = CGFloat(pixels)
        let scale = min(side / source.size.width, side / source.size.height)
        let w = (source.size.width * scale).rounded(), h = (source.size.height * scale).rounded()
        guard w >= 1, h >= 1,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        source.draw(in: NSRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h),
                    from: .zero, operation: .sourceOver, fraction: 1)
        return rep.representation(using: .png, properties: [:])
    }

    /// Choose Image…: a sheet-less open panel; `completion` gets the bytes, or nothing on cancel.
    static func choose(completion: @escaping (Data) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = contentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a PNG or SVG for this icon"
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let data = normalized(from: url) { completion(data) } else { NSSound.beep() }
    }
}
