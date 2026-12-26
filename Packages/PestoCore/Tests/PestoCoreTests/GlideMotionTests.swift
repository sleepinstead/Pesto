import CoreGraphics
import Testing
@testable import PestoCore

struct GlideMotionTests {
    /// Nothing that only makes room, comes out or goes away passes its place; what a hand throws does, a little.
    @Test func onlyAThrowSwings() {
        let quiet = [GlideMotion.row, .card, .highlight, .bar(out: true), .bar(out: false), .bar(out: true, atOnce: true),
                     .drop(speed: .zero), .drop(speed: CGVector(dx: 100, dy: 100))]
        #expect(quiet.allSatisfy { $0.bounce == 0 })
        #expect(GlideMotion.drop(speed: CGVector(dx: -900, dy: 0)).bounce == 0.2)
        #expect(quiet.allSatisfy { (0.05...0.4).contains($0.response) })
    }

    @Test func aBarKeepsTheTimesOfItsSetting() {
        #expect(GlideMotion.bar(out: true).response == ToolbarAutoHide.revealDuration && GlideMotion.bar(out: false).response == ToolbarAutoHide.hideDuration)
        #expect(GlideMotion.bar(out: true, atOnce: true).response < GlideMotion.bar(out: true).response)
    }

    /// Core Animation counts a spring's speed in ways a second towards its place.
    @Test func aThrowIsCountedInWays() {
        #expect(GlideMotion.push(500, way: 100) == 5 && GlideMotion.push(-500, way: -100) == 5 && GlideMotion.push(-500, way: 100) == -5)
        #expect(GlideMotion.push(5000, way: 0.2) == 0 && GlideMotion.push(9000, way: 2) == 30)
    }

    @Test func pastTheEndItFollowsLess() {
        #expect(GlideMotion.held(40, in: 0...100, length: 100) == 40)
        let near = GlideMotion.held(110, in: 0...100, length: 100), far = GlideMotion.held(200, in: 0...100, length: 100)
        #expect(near > 100 && near < 110 && far > near && far < 120)
        #expect(GlideMotion.held(-50, in: 0...100, length: 100) < 0)
    }

    @Test func aPointersSpeedIsItsLastMoment() {
        var speed = PointerSpeed()
        #expect(speed.speed(at: 0) == .zero)
        speed.add(CGPoint(x: 500, y: 0), at: 0)
        for i in 1...6 { speed.add(CGPoint(x: 10 * i, y: -5 * i), at: 1 + Double(i) * 0.01) }
        let v = speed.speed(at: 1.06)
        #expect(abs(v.dx - 1000) < 1 && abs(v.dy + 500) < 1)
        // It rested before it let go.
        #expect(speed.speed(at: 1.3) == .zero)
    }
}
