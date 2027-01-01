import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public enum PageSearch {
    public enum FindPurpose: Equatable, Sendable { case ordinary, quote }

    /// One exact query session. Native identifiers are evidence, not caller-supplied IDs.
    public struct FindRequest: Equatable, Sendable {
        public let id: UUID
        public let query: String
        public let matchCase: Bool
        public let purpose: FindPurpose
    }

    public struct FindState: Equatable, Sendable {
        public private(set) var request: FindRequest?
        public private(set) var count: Int?
        public private(set) var activeMatch = 0
        public private(set) var identifier: Int?
        public private(set) var finalUpdate = false

        public init() {}

        /// Repeated next/previous searches remain in the same native query session.
        @discardableResult
        public mutating func begin(_ query: String, matchCase: Bool = false, purpose: FindPurpose = .ordinary) -> FindRequest {
            if let request, request.query == query, request.matchCase == matchCase, request.purpose == purpose { return request }
            clear()
            let next = FindRequest(id: UUID(), query: query, matchCase: matchCase, purpose: purpose)
            request = next
            return next
        }

        public mutating func clear() { self = Self() }

        @discardableResult
        public mutating func accept(_ generation: UUID, quote: Bool, identifier: Int, count: Int, activeMatch: Int, finalUpdate: Bool) -> Bool {
            guard let request, request.id == generation, (request.purpose == .quote) == quote else { return false }
            self.identifier = identifier
            self.finalUpdate = finalUpdate
            if count >= 0 { self.count = count }
            if activeMatch >= 0 { self.activeMatch = activeMatch }
            return true
        }

    }
}

public enum ColorContrast {
    public typealias RGB = (r: Double, g: Double, b: Double)

    public static let minimumContrast = 4.5
    static func lifted(_ c: RGB, toLuminance floor: Double) -> RGB {
        var (h, s, l) = hsl(c)
        while luminance(at(h, s, l)) < floor, l < 1 { l = min(1, l + 0.005) }
        return at(h, s, l)
    }

    static func hsl(_ c: RGB) -> (h: Double, s: Double, l: Double) {
        let mx = max(c.r, c.g, c.b), mn = min(c.r, c.g, c.b), d = mx - mn, l = (mx + mn) / 2
        return (hsb(c.r, c.g, c.b).0, d < 0.00001 ? 0 : (l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)), l)
    }

    static func at(_ h: Double, _ s: Double, _ l: Double) -> RGB {
        let chroma = (1 - abs(2 * l - 1)) * s, m = l - chroma / 2, o = rgb(h: h, s: 1, v: 1)
        return (m + o.r * chroma, m + o.g * chroma, m + o.b * chroma)
    }

    /// `c` with its HSL lightness stepped until it reads on bg, hue and saturation kept: lighter toward
    /// white, darker toward black (both ends read on the card's greys). A colour that reads is kept.
    static func readable(_ c: RGB, on bg: RGB, lighter: Bool) -> RGB {
        var (h, s, l) = hsl(c)
        if s == 0 { h = 0 }
        while contrast(at(h, s, l), bg) < minimumContrast {
            if lighter { guard l < 1 else { break }; l = min(1, l + 0.005) } else { guard l > 0 else { break }; l = max(0, l - 0.005) }
        }
        return at(h, s, l)
    }

    /// WCAG 2 contrast ratio of two sRGB colours (1 to 21).
    public static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    static func luminance(_ c: RGB) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    /// The hue at s, v, stepped until it reads on bg: lighter raises v, then lowers s (toward
    /// white); darker lowers v (toward black). Both ends always read on the card's greys.
    static func readable(h: Double, s: Double, v: Double, on bg: RGB, lighter: Bool) -> RGB {
        var s = s, v = v
        while true {
            let c = rgb(h: h, s: s, v: v)
            if contrast(c, bg) >= minimumContrast { return c }
            if lighter {
                if v < 1 { v = min(1, v + 0.01) } else if s > 0 { s = max(0, s - 0.01) } else { return c }
            } else {
                if v > 0 { v = max(0, v - 0.01) } else { return c }
            }
        }
    }

    static func hsb(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }

    static func rgb(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
        let i = Int(h * 6) % 6, f = h * 6 - Double(Int(h * 6))
        let p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s)
        switch i {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }
}
