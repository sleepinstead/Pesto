import CoreGraphics
import Testing
@testable import PestoCore

@Suite struct SplitDropIntentTests {
    /// A tab rushed across the page opens no room at the edges it passes, only where it slows down.
    @Test(.bug(id: "bug-2314")) func aRushingDragOpensNoRoomUntilItSlowsDown() {
        var intent = SplitDropIntent(), t = 0.0
        for i in 0..<20 {
            let opens = intent.settles(at: CGPoint(x: Double(i) * 20, y: 0), time: t)
            #expect(!opens, "1200 points a second")
            t += 1 / 60
        }
        var opened = false
        for _ in 0..<6 { opened = intent.settles(at: CGPoint(x: 400, y: 0), time: t); t += 1 / 60 }
        #expect(opened)
    }

    @Test func aSlowDragSettlesFromItsSecondStep() {
        var intent = SplitDropIntent()
        let first = intent.settles(at: .zero, time: 0), second = intent.settles(at: CGPoint(x: 5, y: 0), time: 1 / 60)
        #expect(!first && second)
    }
}
