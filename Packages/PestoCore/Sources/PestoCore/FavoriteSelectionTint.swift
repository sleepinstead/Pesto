import Foundation

/// The icon's main colour, for the open favorite's rim and fill.
/// Foundation only, so harnesses that build FaviconCache from source need just this file.
public enum FavoriteSelectionTint {
    /// The icon's main colour, as Arc's FaviconDominantColorFetcher gives the open favorite's rim
    /// (bug-1048): the coloured pixels of the most common hue (twelve 30° slices), averaged; nil
    /// when colour covers under a tenth of the icon (a black glyph, a white one, a small badge dot).
    public static func mainColor(rgba: [UInt8], width: Int, height: Int) -> String? {
        guard width > 0, height > 0, rgba.count == width * height * 4 else { return nil }
        var opaque = 0
        var slices = [(weight: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let a = Double(rgba[i + 3])
            guard a >= 128 else { continue }
            opaque += 1
            let r = min(1, Double(rgba[i]) / a), g = min(1, Double(rgba[i + 1]) / a), b = min(1, Double(rgba[i + 2]) / a)
            let hi = max(r, g, b), lo = min(r, g, b)
            guard hi > 0.15, (hi - lo) / hi > 0.25 else { continue }
            var hue: Double
            switch hi {
            case r: hue = (g - b) / (hi - lo)
            case g: hue = 2 + (b - r) / (hi - lo)
            default: hue = 4 + (r - g) / (hi - lo)
            }
            hue = (hue * 60 + 360).truncatingRemainder(dividingBy: 360)
            let w = a / 255
            let k = min(11, Int(hue / 30))
            slices[k].weight += w; slices[k].r += r * w; slices[k].g += g * w; slices[k].b += b * w
        }
        guard opaque > 0, let top = slices.max(by: { $0.weight < $1.weight }),
              top.weight >= Double(opaque) * 0.1 else { return nil }
        func byte(_ v: Double) -> Int { Int((v / top.weight * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(top.r), byte(top.g), byte(top.b))
    }
}
