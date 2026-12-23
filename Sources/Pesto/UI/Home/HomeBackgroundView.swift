import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Built-in backgrounds and the bundled Pesto horizon.
enum HomeBackgroundArt {
    private static let horizon: CGImage? = {
        guard let url = Bundle.main.url(forResource: "horizon", withExtension: "heic", subdirectory: "brand"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }()
    static let sandLight = NSColor(srgbRed: 0xf2 / 255, green: 0xe3 / 255, blue: 0xc4 / 255, alpha: 1)
    static let sandDeep = NSColor(srgbRed: 0xe8 / 255, green: 0xd3 / 255, blue: 0xaa / 255, alpha: 1)
    /// Dusk's sky, top to bottom.
    static let dusk: [NSColor] = [
        NSColor(srgbRed: 0x12 / 255, green: 0x15 / 255, blue: 0x2c / 255, alpha: 1),
        NSColor(srgbRed: 0x2a / 255, green: 0x22 / 255, blue: 0x4a / 255, alpha: 1),
        NSColor(srgbRed: 0x5e / 255, green: 0x36 / 255, blue: 0x5c / 255, alpha: 1),
    ]

    /// `kind` drawn into `ctx` over `size` (points, y up), with the space's colours for Space Colors.
    static func draw(_ kind: HomeBackground.Kind, palette: [NSColor], in ctx: CGContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        switch kind {
        case .sand:
            sand(ctx, size)
        case .ribbons:
            sand(ctx, size)
            gradient(ctx, size, [sandLight, .systemOrange, dusk[2], dusk[0]],
                     from: .zero, to: CGPoint(x: size.width, y: size.height))
        case .dusk:
            if let image = horizon {
                let scale = max(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
                let width = CGFloat(image.width) * scale, height = CGFloat(image.height) * scale
                ctx.draw(image, in: CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height))
            } else {
                gradient(ctx, size, dusk, from: CGPoint(x: 0, y: size.height), to: .zero)
            }
        case .spaceColors:
            let colors = spaceColors(palette)
            let ground = colors.map { mix($0, .white, 0.82) }
            gradient(ctx, size, [ground.first ?? .white, ground.last ?? .white], from: CGPoint(x: 0, y: size.height), to: CGPoint(x: size.width, y: 0))
            grain(ctx, size, alpha: 0.08, blend: .multiply)
        case .none, .wallpaper, .picture:
            break
        }
    }

    /// The space's colours as the ribbons take them: as the theme lists them, a grey stand-in for none.
    static func spaceColors(_ palette: [NSColor]) -> [NSColor] {
        let c = palette.compactMap { $0.usingColorSpace(.sRGB) }
        return c.isEmpty ? [NSColor(white: 0.5, alpha: 1)] : c
    }

    private static func sand(_ ctx: CGContext, _ size: CGSize) {
        gradient(ctx, size, [sandLight, sandDeep], from: CGPoint(x: 0, y: size.height), to: CGPoint(x: size.width, y: 0))
        grain(ctx, size, alpha: NoiseTexture.strength(.sand, isDark: false), blend: .multiply)
    }

    private static func gradient(_ ctx: CGContext, _ size: CGSize, _ colors: [NSColor], from: CGPoint, to: CGPoint) {
        let cg = colors.map { ($0.usingColorSpace(.sRGB) ?? $0).cgColor } as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cg, locations: nil) else { return }
        ctx.saveGState()
        ctx.clip(to: CGRect(origin: .zero, size: size))
        ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// The sand texture the theme's grain uses (ThemeNoise), tiled at its own size.
    private static func grain(_ ctx: CGContext, _ size: CGSize, alpha: CGFloat, blend: CGBlendMode) {
        guard let tile = NoiseTexture.image(.sand).cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        ctx.saveGState()
        ctx.clip(to: CGRect(origin: .zero, size: size))
        ctx.setAlpha(alpha)
        ctx.setBlendMode(blend)
        let side = CGFloat(NoiseTexture.points)
        ctx.draw(tile, in: CGRect(x: 0, y: 0, width: side, height: side), byTiling: true)
        ctx.restoreGState()
    }

    static func mix(_ a: NSColor, _ b: NSColor, _ t: Double) -> NSColor {
        let a = a.usingColorSpace(.sRGB) ?? a, b = b.usingColorSpace(.sRGB) ?? b
        let t = CGFloat(t)
        return NSColor(srgbRed: a.redComponent * (1 - t) + b.redComponent * t, green: a.greenComponent * (1 - t) + b.greenComponent * t,
                       blue: a.blueComponent * (1 - t) + b.blueComponent * t, alpha: 1)
    }

    /// The mean colour of what `paint` draws over a page of `size`'s shape: what PestoCore HomeBackground.look reads it by.
    static func mean(size: CGSize, _ paint: (CGContext, CGSize) -> Void) -> ColorContrast.RGB? {
        let w = 48, h = max(1, min(96, Int((48 * size.height / max(1, size.width)).rounded())))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: CGFloat(w) / max(1, size.width), y: CGFloat(h) / max(1, size.height))
        paint(ctx, size)
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var r = 0.0, g = 0.0, b = 0.0
        for i in 0..<(w * h) {
            r += Double(px[i * 4]); g += Double(px[i * 4 + 1]); b += Double(px[i * 4 + 2])
        }
        let n = Double(w * h) * 255
        return (r / n, g / n, b / n)
    }

    /// A picture as the page draws it: scaled to fill `size`, its middle kept.
    static func fill(_ image: CGImage, in ctx: CGContext, size: CGSize) {
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        guard iw > 0, ih > 0 else { return }
        let s = max(size.width / iw, size.height / ih)
        ctx.draw(image, in: CGRect(x: (size.width - iw * s) / 2, y: (size.height - ih * s) / 2, width: iw * s, height: ih * s))
    }
}

/// The person's pictures in the data folder (PestoCore HomeBackground.folder): copied in by Choose a Picture…, deleted once no
/// space keeps them.
enum HomeBackgroundFiles {
    static var folder: URL { AppPaths.supportDir.appendingPathComponent(HomeBackground.folder, isDirectory: true) }

    /// A stored picture's file; nil for a name Pesto didn't make.
    static func url(_ name: String?) -> URL? {
        guard let name, HomeBackground.isStoredName(name) else { return nil }
        return folder.appendingPathComponent(name)
    }

    /// `source` copied in as a JPEG at most HomeBackground.longestSide on its longest side, turned upright: its name, or nil
    /// for a file that isn't a picture.
    static func copy(_ source: URL) -> String? {
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(src) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Double, let h = props[kCGImagePropertyPixelHeight] as? Double else { return nil }
        let stored = HomeBackground.storedSize(width: w, height: h)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(stored.width, stored.height),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = HomeBackground.newFileName()
        let url = folder.appendingPathComponent(name)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { try? FileManager.default.removeItem(at: url); return nil }
        return name
    }

    /// The folder's pictures no space keeps, deleted (PestoCore HomeBackground.unusedFiles): after Choose a Picture… and at launch.
    static func removeUnused(spaces: [Space]) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in HomeBackground.unusedFiles(names, spaces: spaces) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// The desktop picture's image file. macOS's own wallpapers are `.madesktop` descriptions, not images: the picture
    /// macOS downloaded for one, else the thumbnail it ships.
    @MainActor static func wallpaperImage(_ url: URL?) -> URL? {
        guard let url else { return nil }
        guard url.pathExtension == "madesktop" else { return url }
        if let known = resolved[url] { return known }
        let image = madesktopImage(url)
        resolved[url] = image
        return image
    }

    /// The page asks on every refresh; a description is read once.
    @MainActor private static var resolved: [URL: URL?] = [:]

    private static func madesktopImage(_ url: URL) -> URL? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        if let id = plist["mobileAssetID"] as? String {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            for ext in ["heic", "jpg", "png"] {
                let asset = support.appendingPathComponent("com.apple.mobileAssetDesktop/\(id).\(ext)")
                if FileManager.default.fileExists(atPath: asset.path) { return asset }
            }
        }
        return (plist["thumbnailPath"] as? String).map { URL(fileURLWithPath: $0) }
    }

    /// A picture read for the page: at most `maxPixels` on its longest side, upright.
    static func load(_ url: URL, maxPixels: Int = 6016) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(src) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    }
}

/// What's behind the home page when its space has a background (bug-1684): Pesto's drawn picture, the desktop wallpaper or the
/// person's own, filling the page, and over it the veil PestoCore HomeBackground.look asks for so the page's text reads.
final class HomeBackgroundView: NSView {
    /// What it draws: the kind, the stored file or the wallpaper's, and the space's colours (Space Colors).
    struct Source: Equatable {
        var kind: HomeBackground.Kind
        var file: URL?
        var palette: [NSColor]
    }

    private(set) var source: Source?
    /// How the page reads on what's drawn; nil while nothing is (none, or a picture still loading or unreadable).
    private(set) var look: HomeBackground.Look?
    /// The picture loaded for Wallpaper or Your Picture.
    private(set) var image: CGImage?
    /// Told when `look` changes, so the page draws light or dark on it.
    var onLook: (() -> Void)?
    private let veil = CALayer()
    private var generation = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        veil.actions = ["backgroundColor": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(veil)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        veil.frame = bounds
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed, source.map({ $0.kind.isDrawn }) == true { needsDisplay = true }
    }

    /// Show `source` (nil: nothing, the page as before).
    func show(_ source: Source?) {
        guard source != self.source else { return }
        self.source = source
        generation &+= 1
        image = nil
        guard let source else { set(look: nil); isHidden = true; return }
        isHidden = false
        if source.kind.isDrawn {
            let size = bounds.size.width > 0 ? bounds.size : CGSize(width: 1200, height: 800)
            set(look: HomeBackgroundArt.mean(size: size) { ctx, s in HomeBackgroundArt.draw(source.kind, palette: source.palette, in: ctx, size: s) }
                .map(HomeBackground.look(mean:)))
            needsDisplay = true
            return
        }
        set(look: nil)
        needsDisplay = true
        guard let url = source.file else { return }
        let gen = generation
        DispatchQueue.global(qos: .userInitiated).async {
            let image = HomeBackgroundFiles.load(url, maxPixels: source.kind == .wallpaper ? 3840 : 6016)
            let mean = image.flatMap { img in
                HomeBackgroundArt.mean(size: CGSize(width: img.width, height: img.height)) { ctx, s in HomeBackgroundArt.fill(img, in: ctx, size: s) }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == gen else { return }
                self.image = image
                self.set(look: mean.map(HomeBackground.look(mean:)))
                self.needsDisplay = true
            }
        }
    }

    private func set(look: HomeBackground.Look?) {
        self.look = look
        if let look {
            veil.backgroundColor = NSColor(white: look.veilWhite ? 1 : 0, alpha: CGFloat(look.veilAlpha)).cgColor
        } else {
            veil.backgroundColor = nil
        }
        onLook?()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let source, let ctx = NSGraphicsContext.current?.cgContext else { return }
        if source.kind.isDrawn {
            HomeBackgroundArt.draw(source.kind, palette: source.palette, in: ctx, size: bounds.size)
        } else if let image {
            ctx.interpolationQuality = .high
            HomeBackgroundArt.fill(image, in: ctx, size: bounds.size)
        }
    }

}
