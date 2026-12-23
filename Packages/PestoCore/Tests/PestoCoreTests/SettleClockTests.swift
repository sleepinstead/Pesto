import Foundation
import Testing
@testable import PestoCore

/// The settle after a swipe counts its time from the first frame it draws, not from the release (bug-613).
@Suite struct SettleClockTests {
    /// On bug-613's side-by-side recording Pesto's sidebar stood still for a frame when the fingers lifted, then jumped
    /// 25 to 46 points in one frame, where Arc's picked up speed over three frames. The release switches the space,
    /// which keeps the main thread from drawing for a frame or two, and a spring timed from the release had already
    /// run that long when it first drew. Timed from its first frame it starts with one frame's step, however long
    /// the release took.
    @Test(.bug(id: "bug-613"))
    func aSlowReleaseDoesNotJumpTheSettle() {
        let frame = 1.0 / 60
        let release = 100.0
        // The release frame takes 50 ms: the first frame drawn is three frames on.
        let firstFrame = release + 3 * frame
        var clock = SettleClock(started: release)
        let t1 = clock.elapsed(atFrame: firstFrame, interval: frame)
        let omega = 2 * Double.pi / SidebarSpring.response
        let step = { (t: TimeInterval) in 1 - (1 + omega * t) * exp(-omega * t) }
        // One frame's way, as if the settle had begun the frame before it drew.
        #expect(abs(t1 - frame) < 1e-9)
        #expect(step(t1) < step(frame) + 1e-9)
        // The next frames follow on from it, a frame apart.
        #expect(abs(clock.elapsed(atFrame: firstFrame + frame, interval: frame) - 2 * frame) < 1e-9)
        #expect(abs(clock.elapsed(atFrame: firstFrame + 2 * frame, interval: frame) - 3 * frame) < 1e-9)
        // Timed from the release, the first frame would have shown three frames' way at once: the jump.
        #expect(step(firstFrame - release) - step(t1) > 0.1)
    }

    /// Before its first frame the settle is where the release left it: a turn-around (the sidebar swiped back
    /// mid-settle) starts from there, at the release speed.
    @Test func beforeItsFirstFrameTheSettleHasNotMoved() {
        let clock = SettleClock(started: 10)
        #expect(clock.elapsed(now: 10.2) == 0)
        var drawn = clock
        _ = drawn.elapsed(atFrame: 10.05, interval: 1.0 / 120)
        #expect(abs(drawn.elapsed(now: 10.1) - (0.05 + 1.0 / 120)) < 1e-9)
    }

    /// Dia's page settle after a swipe, what was left of its way in consecutive 60 fps frames (px at 2x, 23 Dec 2026), and
    /// the critically damped spring picking up from the first of them. The tint settles on the same one.
    @Test(.bug(id: "bug-613"))
    func theTintSettlesOnTheSameSpring() {
        let omega = 2 * Double.pi / SidebarSpring.response
        for (run, pace) in [([74.0, 54, 38, 27, 19, 14, 10, 7, 5, 3, 2], 0.24), ([102.0, 75, 54, 39, 28, 20, 14, 10, 7, 5, 3], 0.28)] {
            for (k, left) in run.enumerated() {
                let t = Double(k) / 60
                #expect(abs(run[0] * (1 + pace * omega * t) * exp(-omega * t) - left) < 1)
            }
        }
    }
}
