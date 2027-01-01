import CoreGraphics
import Foundation

/// How Page.captureScreenshot is asked for all of a page: in the page's points, whatever its zoom, and in parts one under the
/// other where it is longer than Chromium can draw at once. Past its biggest texture, 16,384 pixels, it never answers. Always at
/// full size and in whole points: a picture Chromium makes smaller, or half a point too long, comes without its colour profile,
/// so its colours would be the wrong ones.
public struct WholePageShots: Equatable, Sendable {
    /// How much smaller the parts are joined: under 1 where the whole page at the screen's own sharpness would fill the memory.
    public let scale: CGFloat
    public let clips: [CGRect]

    static let longest: CGFloat = 16_384
    /// 200 MB while the parts are joined.
    static let mostPixels: CGFloat = 50_000_000
    /// Pixels a point: with fewer nobody could read it, so a page that long is cut at its end.
    static let leastDensity: CGFloat = 0.5
    /// Parts begin on multiples of this, and the scale is one that puts those between two pixels.
    private static let unit: CGFloat = 64

    /// The page as Chromium gave it: an answer for each part, and `scale`.
    public struct Taken: Sendable {
        public let answers: [String], scale: CGFloat
        public init(answers: [String], scale: CGFloat = 1) { (self.answers, self.scale) = (answers, scale) }
    }

    private static func whole(_ points: CGFloat) -> CGFloat { (points + 0.01).rounded(.down) }

    /// From Page.getLayoutMetrics' answer. Its CSS size leaves out the page's zoom, the other one is in the screen's pixels.
    public init?(metrics: [String: Any]) {
        func number(_ part: String, _ key: String) -> CGFloat? { ((metrics[part] as? [String: Any])?[key] as? NSNumber).map { CGFloat($0.doubleValue) } }
        let zoom = number("cssVisualViewport", "zoom") ?? 1
        var density: CGFloat = 1
        if let css = number("cssVisualViewport", "clientWidth"), let pixels = number("visualViewport", "clientWidth"), css > 0, pixels > 0, zoom > 0 {
            density = (pixels / (css * zoom) * 100).rounded() / 100
        }
        func side(_ key: String) -> CGFloat? {
            if density != 1 || zoom != 1, let pixels = number("contentSize", key) { return pixels / density }
            return (number("cssContentSize", key) ?? number("contentSize", key)).map { $0 * zoom }
        }
        guard let width = side("width").map(Self.whole), let height = side("height").map(Self.whole), width > 0, height > 0 else { return nil }

        let fits = min(Self.longest / width, (Self.mostPixels / (width * height)).squareRoot())
        // Pixels a point, in steps of 1/64, so that 64 points are always whole pixels.
        let pixels = density <= fits ? density : max(Self.leastDensity, (fits * Self.unit).rounded(.down) / Self.unit)
        scale = pixels / density
        let part = (Self.longest / density / Self.unit).rounded(.down) * Self.unit
        let end = pixels > Self.leastDensity ? height : min(height, (Self.mostPixels / (width * pixels * pixels)).rounded(.down))
        clips = stride(from: 0, to: end, by: part).map { CGRect(x: 0, y: $0, width: width, height: min(part, end - $0)) }
    }

    public var params: [String] {
        clips.map {
            #"{"format":"png","captureBeyondViewport":true,"clip":{"x":0,"y":\#(Int($0.minY)),"width":\#(Double($0.width)),"height":\#(Double($0.height)),"scale":1}}"#
        }
    }

    /// A picture goes on the clipboard as TIFF too, for apps that take nothing else. That one isn't packed: up to 64 MB.
    public static func copiesTIFF(width: Int, height: Int) -> Bool { width * height <= 16_000_000 }
}
