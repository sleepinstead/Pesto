import AppKit

/// Pesto's ravioli without the app icon's tile. The icon itself is NSApp.applicationIconImage.
enum BrandMark {
    static let ravioli: NSImage? = Bundle.main.url(forResource: "ravioli", withExtension: "png", subdirectory: "brand").flatMap(NSImage.init(contentsOf:))

    /// The ravioli as wide as `rect` lets it be, in its middle.
    static func draw(in rect: CGRect, fraction: CGFloat = 1) {
        guard let ravioli, ravioli.size.width > 0, ravioli.size.height > 0 else { return }
        let scale = min(rect.width / ravioli.size.width, rect.height / ravioli.size.height)
        let size = CGSize(width: ravioli.size.width * scale, height: ravioli.size.height * scale)
        ravioli.draw(in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height),
                     from: .zero, operation: .sourceOver, fraction: fraction, respectFlipped: true,
                     hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }

    /// A square icon of it.
    static func icon(side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            draw(in: rect)
            return true
        }
    }
}
