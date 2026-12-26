import Foundation
@testable import PestoCore

/// Arc's preset swatches (Arc 1.171's named colours, as it writes them to StorableSidebar.json): real colours for the theme
/// tests, alone and in the sets of three its second page gives.
enum ThemeSwatches {
    static let brand = ["#F2EAE4", "#F29BBB", "#A6729D", "#F25E6B", "#FF8558", "#F8D558", "#34E895", "#6CBAD9", "#666789"]
    static let drab = ["#4E3A5A", "#693558", "#8F4042", "#B16D40", "#D7B35D", "#CDCCA4", "#7AA982", "#226149", "#26456B"]
    static let pastel = ["#FEFBFA", "#FFE9F3", "#F1D1EC", "#FFCBD1", "#FFE0D3", "#FFF9E5", "#DEFDEB", "#DCF3FC", "#C5C6E5"]
    static let greyscale = ["#FFFFFF", "#E6E6E6", "#CCCCCC", "#B2B2B2", "#808080", "#666666", "#333333", "#1A1A1A", "#000000"]
    private static let brandPairs = ["#EFF1E3", "#EFB19B", "#A6727F", "#EAAF5A", "#F0E941", "#A4F454", "#38E5E7", "#7F7EDC", "#7F6589"]
    private static let brandThirds = ["#F3E4E7", "#EE9BEA", "#8A73A1", "#F25EC3", "#FF5597", "#FF7567", "#7BE762", "#5CD8B8", "#607D88"]

    static let sets = brand.indices.map { [brand[$0], brandPairs[$0], brandThirds[$0]] }
    static let all = brand.map { [$0] } + sets + (pastel + drab + greyscale).map { [$0] }

    /// `hex` turned `degrees` round the wheel.
    static func turned(_ hex: String, by degrees: Double) -> String {
        let c = hsb(hex)
        return Self.hex(hue: c.hue + degrees, saturation: c.saturation, brightness: c.brightness)
    }

    /// A colour's sRGB HSB (hue in degrees).
    private static func hsb(_ hex: String) -> (hue: Double, saturation: Double, brightness: Double) {
        let c = HexColor.components(hex) ?? (0.5, 0.5, 0.5)
        return hsb(r: c.r, g: c.g, b: c.b)
    }

    private static func hsb(r: Double, g: Double, b: Double) -> (hue: Double, saturation: Double, brightness: Double) {
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h = (h * 60 + 360).truncatingRemainder(dividingBy: 360)
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }

    /// `hue` in degrees (any value, wrapped), saturation and brightness 0...1, in sRGB.
    private static func hex(hue: Double, saturation: Double, brightness: Double) -> String {
        let c = rgb(hue: hue, saturation: saturation, brightness: brightness)
        return hex(r: c.r, g: c.g, b: c.b)
    }

    private static func rgb(hue: Double, saturation: Double, brightness: Double) -> (r: Double, g: Double, b: Double) {
        let h = ((hue.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) / 60
        let s = max(0, min(1, saturation)), v = max(0, min(1, brightness))
        let c = v * s, x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)), m = v - c
        switch Int(h) % 6 {
        case 0: return (c + m, x + m, m)
        case 1: return (x + m, c + m, m)
        case 2: return (m, c + m, x + m)
        case 3: return (m, x + m, c + m)
        case 4: return (x + m, m, c + m)
        default: return (c + m, m, x + m)
        }
    }

    private static func hex(r: Double, g: Double, b: Double) -> String {
        func byte(_ v: Double) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}
