import CoreGraphics
import Foundation
import Testing
@testable import HashCore

/// Capture over the page: the frame, the picture that jumps out of its place, Full Page's screens and the surface below.
struct CaptureStageTests {
    typealias S = CaptureStage
    static let page = CGSize(width: 948, height: 704)
    private func stage() -> S { S(page: Self.page) }
    private func run(_ s: inout S, from: Double, for time: Double, each: (Double, S) -> Void = { _, _ in }) {
        for i in 1...Int(time * 120) { let t = from + Double(i) / 120; s.advance(to: t); each(t, s) }
    }
    private func frame(_ s: S) -> CGRect { CGRect(x: s[.left], y: s[.top], width: s[.right] - s[.left], height: s[.bottom] - s[.top]) }

    // MARK: The frame

    @Test func theFirstFrameAppearsInItsPlaceAndTheNextOneStretches() {
        var s = stage()
        let a = CGRect(x: 100, y: 100, width: 200, height: 80), b = CGRect(x: 500, y: 300, width: 300, height: 200)
        s.aim(at: a, now: 0)
        #expect(frame(s) == a, "one that wasn't there doesn't travel")
        run(&s, from: 0, for: 0.5)
        #expect(s[.frame] > 0.99 && s[.veil] > 0.99)
        s.aim(at: b, now: 0.5)
        var widest = 0.0
        run(&s, from: 0.5, for: 0.12) { _, s in widest = max(widest, frame(s).width) }
        #expect(widest > 330, "the right edge runs ahead of the left")
        run(&s, from: 0.62, for: 2)
        #expect(abs(frame(s).minX - 500) < 0.5 && abs(frame(s).width - 300) < 0.5)
    }

    @Test func nothingUnderThePointerLeavesThePageGrey() {
        var s = stage()
        s.aim(at: CGRect(x: 10, y: 10, width: 50, height: 50), now: 0)
        s.lose(now: 0.3)
        run(&s, from: 0.3, for: 1)
        #expect(s[.frame] < 0.01 && s[.veil] > 0.99)
    }

    @Test func theSizeIsBesideAnAreaOnlyWhileItIsDrawn() {
        var s = stage()
        s.drag(to: CGRect(x: 10, y: 10, width: 300, height: 200), now: 0)
        run(&s, from: 0, for: 0.5)
        #expect(s[.chip] > 0.99 && S.size(CGSize(width: 299.6, height: 200)) == "300 × 200")
        s.take(CGRect(x: 10, y: 10, width: 300, height: 200), bar: 50, now: 0.5)
        run(&s, from: 0.5, for: 0.5)
        #expect(s[.chip] < 0.01)
    }

    @Test func eachStickerShowsWhatItWouldTake() {
        var s = stage()
        s.preview(.page, now: 0)
        run(&s, from: 0, for: 2)
        #expect(frame(s).minX > 0 && frame(s).maxY < 704, "the page as it is, all round")
        s.preview(.full, now: 2)
        run(&s, from: 2, for: 2)
        #expect(frame(s).maxY > 704 + S.line + S.corner, "goes on under the page's edge")
        s.preview(.area, now: 4)
        run(&s, from: 4, for: 2)
        #expect(CGRect(origin: .zero, size: Self.page).insetBy(dx: 40, dy: 40).contains(frame(s)))
    }

    // MARK: The picture

    /// It starts to the point where it was, and lands clear of the bar and inside the page.
    @Test func thePictureJumpsOutOfItsPlace() {
        for rect in [CGRect(x: 178, y: 118, width: 462, height: 254), CGRect(x: 700, y: 20, width: 90, height: 24), CGRect(x: 3, y: 3, width: 60, height: 690)] {
            var s = stage()
            s.take(rect, bar: 50, now: 0)
            #expect(s[.photo] == 1 && s[.x] == rect.midX && s[.y] == rect.midY && s[.scale] == 1 && s[.turn] == 0)
            run(&s, from: 0, for: 3)
            let w = s.picture.width * s[.scale], h = s.picture.height * s[.scale]
            #expect(abs(s[.x] - 474) < 0.5 && s[.y] - h / 2 > 8 && s[.y] + h / 2 < 704 - 18 - 50 - 20 && w < 600)
            #expect(s[.veil] > 0.99 && s[.frame] < 0.01 && s[.flash] < 0.01)
        }
        #expect(S.spot(for: CGSize(width: 90, height: 24), whole: false, bar: 50, in: Self.page).scale == 1, "a small one stays as big as it is")
    }

    @Test func thePictureFitsAnyPage() {
        for page in [CGSize(width: 380, height: 300), CGSize(width: 684, height: 474), CGSize(width: 2400, height: 1300)] {
            for picture in [page, CGSize(width: page.width, height: 4 * page.height), CGSize(width: 40, height: 40)] {
                let s = S.spot(for: picture, whole: picture.height > page.height, bar: 90, in: page)
                #expect(picture.width * s.scale <= page.width - 40 && s.y - picture.height * s.scale / 2 > 0)
                #expect(s.y + picture.height * s.scale / 2 < page.height - 18 - 90, "clear of the bar")
            }
        }
    }

    @Test func retakePutsThePictureBackInThePage() {
        var s = stage()
        let rect = CGRect(x: 178, y: 118, width: 462, height: 254)
        s.take(rect, bar: 50, now: 0)
        run(&s, from: 0, for: 0.25)
        let was = (s[.x], s[.y], s[.scale])
        s.putBack(now: 0.25)
        #expect(s[.x] == was.0 && s[.y] == was.1 && s[.scale] == was.2, "from where it is")
        run(&s, from: 0.25, for: 2)
        #expect(abs(s[.x] - rect.midX) < 0.5 && abs(s[.y] - rect.midY) < 0.5 && abs(s[.scale] - 1) < 0.01 && s[.photo] < 0.01)
    }

    @Test func aChosenPictureFliesToWhereItGoes() {
        for (action, target) in [(CaptureBar.Action.copy, CGPoint(x: 474, y: -10)), (.save, CGPoint(x: -190, y: 690)), (.message, CGPoint(x: 1500, y: -300))] {
            var s = stage()
            s.take(CGRect(x: 178, y: 118, width: 462, height: 254), bar: 50, now: 0)
            run(&s, from: 0, for: 1)
            s.send(action, to: target, now: 1)
            var least = Double.infinity
            run(&s, from: 1, for: 1) { _, s in if s[.photo] > 0.3 { least = min(least, hypot(s[.x] - target.x, s[.y] - target.y)) } }
            #expect(least < 120, "\(action) comes to \(least) from its place")
            #expect(s[.photo] < 0.01 && s[.veil] < 0.01 && s[.surface] < 0.01, "and the page has its colours back")
        }
    }

    // MARK: Full Page

    @Test func aLongPageIsCutInScreens() {
        let screen = Self.page
        let three = S.pieces(of: CGSize(width: 948, height: 2112), screen: screen)
        #expect(three.map(\.minY) == [0, 704, 1408] && three.allSatisfy { $0.height == 704 })
        #expect(S.pieces(of: CGSize(width: 948, height: 704), screen: screen).count == 1)
        #expect(S.pieces(of: CGSize(width: 948, height: 760), screen: screen).count == 1, "a little more than a screen is one")
        #expect(S.pieces(of: CGSize(width: 948, height: 1000), screen: screen).count == 2)
        #expect(S.pieces(of: .zero, screen: screen).isEmpty)
        // A page zoomed to half has pixels twice as wide.
        #expect(S.pieces(of: CGSize(width: 1896, height: 4224), screen: screen).map(\.height) == [1408, 1408, 1408])
    }

    @Test func anEndlessPageShowsItsBeginningMiddleAndEnd() {
        let pieces = S.pieces(of: CGSize(width: 948, height: 16_384), screen: Self.page), all = pieces.reduce(0) { $0 + $1.height }
        #expect(pieces.count == 3 && pieces[0].minY == 0 && pieces[2].maxY == 16_384)
        #expect(all / 948 < 3.21, "never a thread")
        #expect(pieces[0].maxY < pieces[1].minY && pieces[1].maxY < pieces[2].minY)
    }

    /// Each screen leaves the page where it was, and the three make one picture without a gap.
    @Test func theScreensSnapIntoOnePicture() {
        var s = stage()
        let whole = S.fullTime(3)
        s.takeFull([704, 704, 704], bar: 50, now: 0)
        #expect(abs(whole - 1.95) < 0.001)
        var seen = Set<Int>()
        run(&s, from: 0, for: whole) { t, s in
            for i in 0..<3 where s[.tile(i)] == 1 && seen.insert(i).inserted {
                #expect(abs(s[.tileY(i)] - 352) < 12 && s[.tileScale(i)] > 0.95, "screen \(i) starts on the page")
                #expect(abs(s[.scroll] - Double(i) * 704) < 60, "as it goes by")
            }
            #expect(s[.photo] == 0 || t >= whole)
        }
        #expect(seen.count == 3)
        for i in 0..<2 {
            let a = s[.tileY(i)] + 352 * s[.tileScale(i)], b = s[.tileY(i + 1)] - 352 * s[.tileScale(i + 1)]
            #expect(abs(a - b) < 12, "screen \(i) meets the next: \(a) and \(b)")
        }
        run(&s, from: whole, for: 3)
        #expect((0..<3).allSatisfy { s[.tile($0)] == 0 } && s[.photo] == 1 && s[.plane] < 0.01)
        #expect(s.picture == CGSize(width: 948, height: 2112))
    }

    @Test func aKeyDuringTheScreensHasThePictureAtOnce() {
        var s = stage()
        s.takeFull([704, 704], bar: 50, now: 0)
        run(&s, from: 0, for: 0.5)
        #expect(!s.isWhole)
        s.makeWhole(now: 0.5)
        #expect(s.isWhole && s[.tile(0)] == 0 && s[.scale] == s.spot.scale)
        s.send(.copy, to: .zero, now: 0.5)
        run(&s, from: 0.5, for: 3)
        #expect(!s.isMoving && s[.photo] == 0 && s[.tile(1)] == 0, "nothing comes back later")
    }

    // MARK: The surface

    @Test func theSurfaceTurnsFromOneThingIntoTheNext() {
        var s = stage()
        s.show(.pick, size: CGSize(width: 374, height: 128), items: 3, now: 0)
        #expect(s[.drop] == 30 && s[.item(.pick, 0)] == 0, "it comes up from under its place")
        run(&s, from: 0, for: 2)
        #expect(abs(s.surface.maxY - (704 - 18)) < 0.5 && abs(s.surface.width - 374) < 0.5 && s[.item(.pick, 2)] > 0.99)
        s.show(.done, size: CGSize(width: 590, height: 50), items: 5, now: 2)
        run(&s, from: 2, for: 0.06)
        #expect(s[.face(.done)] == 0 && s[.face(.pick)] < 0.6, "the old words leave before the new ones come")
        run(&s, from: 2.06, for: 2)
        #expect(s[.face(.pick)] == 0 && s[.face(.done)] == 1 && abs(s.surface.height - 50) < 0.5 && abs(s.surface.maxY - 686) < 0.5)
        s.show(nil, now: 4.1)
        run(&s, from: 4.1, for: 1)
        #expect(s[.surface] < 0.01)
    }

    // MARK: Reduce Motion

    /// Nothing travels: a step is in its place at once and only fades.
    @Test func withReduceMotionEverythingOnlyFades() {
        var s = stage()
        s.still = true
        s.show(.pick, size: CGSize(width: 374, height: 128), items: 3, now: 0)
        #expect(s[.width] == 374 && s[.drop] == 0 && s[.item(.pick, 1)] == 1 && s[.surface] == 0)
        s.takeFull([704, 704, 704], bar: 50, now: 0.5)
        #expect(s[.scale] == s.spot.scale && s[.x] == s.spot.x && s[.photo] < 0.01 && (0..<3).allSatisfy { s[.tile($0)] == 0 })
        run(&s, from: 0.5, for: 1)
        #expect(s[.photo] > 0.99 && s[.flash] == 0)
        let was = (s[.x], s[.y], s[.scale], s[.turn])
        s.send(.save, to: CGPoint(x: -200, y: 700), now: 1.5)
        run(&s, from: 1.5, for: 1)
        #expect(s[.x] == was.0 && s[.y] == was.1 && s[.scale] == was.2 && s[.turn] == was.3 && s[.photo] < 0.01)
    }

    @Test func aStepTakenBackAtAnyMomentDoesNotJump() {
        for at in stride(from: 0.03, to: 2.6, by: 0.11) {
            var s = stage()
            s.takeFull([704, 704, 704], bar: 50, now: 0)
            run(&s, from: 0, for: at)
            s.advance(to: at)
            let was = s
            s.putBack(now: at)
            for part in [S.Part.x, .y, .scale, .turn, .photo, .tile(0), .tile(1), .tile(2), .tileX(1), .scroll] { #expect(s[part] == was[part], "\(part) at \(at)") }
            run(&s, from: at, for: 3)
            #expect(s[.photo] < 0.01 && s[.plane] < 0.01 && (0..<3).allSatisfy { s[.tile($0)] < 0.01 }, "gone after \(at)")
        }
    }
}
