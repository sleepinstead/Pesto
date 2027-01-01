import CoreGraphics
import Foundation
import Testing
@testable import HashCore

/// How all of a page is asked for: in the page's points, in parts Chromium can draw, never bigger than the memory takes.
struct WholePageShotsTests {
    /// Page.getLayoutMetrics' answer for a page of `width` × `height` CSS pixels.
    private func metrics(_ width: Double, _ height: Double, zoom: Double = 1, density: Double = 2) -> [String: Any] {
        ["cssContentSize": ["width": width, "height": height], "contentSize": ["width": width * zoom * density, "height": height * zoom * density],
         "cssVisualViewport": ["clientWidth": width, "zoom": zoom], "visualViewport": ["clientWidth": width * zoom * density]]
    }

    @Test func anOrdinaryPageIsOnePicture() throws {
        let shots = try #require(WholePageShots(metrics: metrics(967, 2310)))
        #expect(shots.scale == 1 && shots.clips == [CGRect(x: 0, y: 0, width: 967, height: 2310)])
        #expect(shots.params == [#"{"format":"png","captureBeyondViewport":true,"clip":{"x":0,"y":0,"width":967.0,"height":2310.0,"scale":1}}"#])
    }

    /// The clip is in the page's points: at 150 % the CSS size left out a third of the page, right and below.
    @Test func aZoomedPageIsTakenInFull() throws {
        let shots = try #require(WholePageShots(metrics: metrics(644, 2000, zoom: 1.5)))
        #expect(shots.clips == [CGRect(x: 0, y: 0, width: 966, height: 3000)])
        // 3,271.5 points: with half a point in it the picture comes without its colour profile.
        #expect(WholePageShots(metrics: metrics(644, 2181, zoom: 1.5))?.clips == [CGRect(x: 0, y: 0, width: 966, height: 3271)])
    }

    /// Chromium never answers for a picture over 16,384 pixels: 8,192 points at 2x.
    @Test func aLongPageComesInPartsThatMeet() throws {
        for (width, height) in [(967.0, 8192.0), (967, 8193), (967, 18_000), (1728, 30_000), (967, 90_000), (3000, 200_000)] {
            let shots = try #require(WholePageShots(metrics: metrics(width, height)))
            let k = shots.scale * 2
            #expect(shots.clips.allSatisfy { $0.height * 2 <= 16_384 && $0.width == CGFloat(width) && $0.height > 0 })
            for (a, b) in zip(shots.clips, shots.clips.dropFirst()) {
                #expect(a.maxY == b.minY)
                #expect((b.minY * k).truncatingRemainder(dividingBy: 1) == 0, "they meet between two pixels")
            }
            #expect(shots.clips.reduce(0) { $0 + $1.height } * k * CGFloat(width) * k <= WholePageShots.mostPixels * 1.01)
            #expect(shots.params.allSatisfy { $0.hasSuffix(#""scale":1}}"#) }, "one Chromium scales loses its colours")
            #expect(shots.clips.last?.maxY == CGFloat(height) || k == WholePageShots.leastDensity, "to its end, unless nobody could read it")
        }
        #expect(WholePageShots(metrics: metrics(967, 8192))?.clips.count == 1)
        #expect(WholePageShots(metrics: metrics(967, 8193))?.clips.count == 2)
        #expect(WholePageShots(metrics: metrics(967, 12_000))?.scale == 1, "a long article keeps every pixel")
    }

    @Test func answersWithoutASizeGiveNone() {
        #expect(WholePageShots(metrics: [:]) == nil)
        #expect(WholePageShots(metrics: metrics(0, 500)) == nil)
        // An older answer has no zoom and no device pixels.
        #expect(WholePageShots(metrics: ["cssContentSize": ["width": 900.0, "height": 20_000.0]])?.clips.map(\.height) == [16_384, 3616])
    }

    /// The clipboard's second kind is not packed: 200 MB for a page of 50 million pixels.
    @Test func onlyAPictureOfOrdinarySizeIsCopiedAsTIFFToo() {
        #expect(WholePageShots.copiesTIFF(width: 3456, height: 2160))
        #expect(!WholePageShots.copiesTIFF(width: 1934, height: 16_384))
    }
}
