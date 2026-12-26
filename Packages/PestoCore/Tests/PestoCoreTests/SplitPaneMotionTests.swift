import CoreGraphics
import Foundation
import Testing
@testable import PestoCore

@Suite struct SplitPaneMotionTests {
    let a = UUID(), b = UUID(), c = UUID()
    let area = CGRect(x: 0, y: 0, width: 1010, height: 600)
    var one: [UUID: CGRect] { [a: area] }
    var two: [UUID: CGRect] { [a: CGRect(x: 0, y: 0, width: 500, height: 600), b: CGRect(x: 510, y: 0, width: 500, height: 600)] }

    private func run(_ m: inout SplitPaneMotion, _ seconds: Double, _ each: (SplitPaneMotion) -> Void = { _ in }) {
        for _ in 0..<Int(seconds * 60) { m.step(1 / 60); each(m) }
    }
    private func opened() -> SplitPaneMotion {
        var m = SplitPaneMotion()
        m.go(from: one, to: two, entering: [b: SplitPaneMotion.seam(of: b, with: two, without: one, gap: 10)!])
        return m
    }

    /// A new pane slides open beside the others, which make room for it without a jump.
    @Test(.bug(id: "bug-2314")) func aNewPaneOpensBetweenItsNeighboursWithTheGapKept() {
        var m = opened()
        #expect(m.frame(a) == area)
        #expect(m.frame(b)!.width == 0)
        var last = 1010.0
        run(&m, 1) { m in
            let a = m.frame(self.a)!, b = m.frame(self.b)!
            #expect(a.maxX <= max(last, 500.5) + 0.001, "it never goes back")
            #expect(last - a.maxX < 120, "no frame jumps")
            if b.width > 0 { #expect(abs(b.minX - a.maxX - 10) < 0.2 && abs(b.maxX - 1010) < 0.2) }
            last = a.maxX
        }
        #expect(m.frame(a) == two[a] && m.frame(b) == two[b] && m.alpha(b) == 1)
        #expect(!m.isActive)
    }

    /// A closed pane shuts between the others and is gone.
    @Test(.bug(id: "bug-2314")) func aClosedPaneShutsAndGoes() {
        var m = SplitPaneMotion(), gone: Set<UUID> = []
        m.go(from: two, to: [b: area], leaving: [a: SplitPaneMotion.seam(of: a, with: two, without: [b: area], gap: 10)!])
        #expect(m.leaving == [a])
        for _ in 0..<60 { gone.formUnion(m.step(1 / 60)) }
        #expect(gone == [a] && m.frame(a) == nil && m.frame(b) == area && !m.isActive)
    }

    /// Turned round on its way, a pane goes on from where it is with the speed it has.
    @Test func aChangeOnTheWayTurnsRoundWithoutAJump() {
        var m = opened()
        run(&m, 0.1)
        let before = m.frame(a)!
        m.go(from: two, to: one, leaving: [b: SplitPaneMotion.seam(of: b, with: two, without: one, gap: 10)!])
        #expect(m.frame(a) == before)
        m.step(1 / 60)
        #expect(abs(m.frame(a)!.maxX - before.maxX) < 60)
        // The pane that leaves and comes back again before it is gone is the same one.
        m.go(from: one, to: two)
        #expect(m.leaving.isEmpty)
        run(&m, 1)
        #expect(m.frame(b) == two[b] && m.alpha(b) == 1)
    }

    /// A pane dragged by its bar stays under the pointer while the others move out of its way.
    @Test(.bug(id: "bug-2314")) func aPaneInTheHandFollowsThePointer() {
        var m = SplitPaneMotion()
        m.take(a, at: CGPoint(x: 100, y: 580), frame: two[a]!, in: area, time: 0)
        m.drag(to: CGPoint(x: 340, y: 580), time: 0.1)
        #expect(m.frame(a)!.minX == 240)
        // They trade places: the other one goes, this one stays in the hand.
        m.go(from: two, to: [a: two[b]!, b: two[a]!])
        run(&m, 1)
        #expect(m.frame(a)!.minX == 240 && m.frame(b) == two[a] && m.lift(a) == 1 && m.held == a && m.isActive)
        m.release(to: two[b]!, time: 1)
        run(&m, 1)
        #expect(m.frame(a) == two[b] && m.lift(a) == 0 && !m.isActive)
    }

    /// Let go in a throw, a pane keeps the hand's speed; let go at rest, it only settles.
    @Test(.bug(id: "bug-2314")) func aReleaseKeepsTheHandsSpeed() {
        func afterRelease(at time: Double) -> Double {
            var m = SplitPaneMotion()
            m.take(a, at: CGPoint(x: 100, y: 580), frame: two[a]!, in: area, time: 0)
            for i in 1...5 { m.drag(to: CGPoint(x: 100 + Double(i) * 30, y: 580), time: Double(i) / 60) }
            m.release(to: two[a]!, time: time)
            let x = m.frame(a)!.minX
            m.step(1 / 60)
            return m.frame(a)!.minX - x
        }
        #expect(afterRelease(at: 5 / 60) > 5)
        #expect(afterRelease(at: 1) < 0)
    }

    /// A pane pulled past the split's edge gives a little and no more.
    @Test func thePaneGivesALittlePastTheEdge() {
        var m = SplitPaneMotion()
        m.take(a, at: CGPoint(x: 100, y: 580), frame: two[a]!, in: area, time: 0)
        m.drag(to: CGPoint(x: -100, y: 380), time: 0.1)
        let f = m.frame(a)!
        #expect(f.minX < -10 && f.minX > -60 && f.minY < -10 && f.minY > -60)
    }

    /// With Reduce Motion the panes don't travel, they fade.
    @Test func reduceMotionOnlyFades() {
        var m = SplitPaneMotion()
        m.go(from: one, to: two, entering: [b: .zero], still: true)
        #expect(m.frame(a) == two[a] && m.frame(b) == two[b] && m.alpha(b) == 0)
        run(&m, 1)
        #expect(m.alpha(b) == 1 && !m.isActive)
    }

    @Test func aPaneInTheMiddleComesFromTheLineBetweenTheTwo() {
        let three = [a: CGRect(x: 0, y: 0, width: 330, height: 600), c: CGRect(x: 340, y: 0, width: 330, height: 600), b: CGRect(x: 680, y: 0, width: 330, height: 600)]
        let s = SplitPaneMotion.seam(of: c, with: three, without: two, gap: 10)!
        #expect(s.origin.x == 510 && s.size.width == -10 && s.size.height == 600)
    }

    @Test func aStackedPaneComesFromUnderItsNeighbour() {
        let stacked = [a: CGRect(x: 0, y: 305, width: 500, height: 295), c: CGRect(x: 0, y: 0, width: 500, height: 295), b: two[b]!]
        let s = SplitPaneMotion.seam(of: c, with: stacked, without: two, gap: 10)!
        #expect(s.origin == CGPoint(x: 0, y: 0) && s.size == CGSize(width: 500, height: -10))
    }

    @Test func aDraggedPaneThatClosesLeavesTheHand() {
        var m = SplitPaneMotion()
        m.take(a, at: CGPoint(x: 100, y: 580), frame: two[a]!, in: area, time: 0)
        m.go(from: two, to: [b: area], leaving: [a: two[a]!])
        #expect(m.held == nil)
        run(&m, 1)
        #expect(!m.isActive)
    }

    /// A tab dragged over the page opens room for itself by sliding the pane aside, and gives it back the same way.
    @Test(.bug(id: "bug-1828")) func theRoomForADraggedTabSlidesOpenAndShut() {
        var m = opened()
        run(&m, 0.12)
        #expect(m.frame(b)!.width > 100 && m.frame(b)!.width < 450)
        run(&m, 1)
        m.go(from: two, to: one, leaving: [b: SplitPaneMotion.seam(of: b, with: two, without: one, gap: 10)!])
        run(&m, 0.12)
        #expect(m.frame(a)!.width > 560 && m.frame(a)!.width < 1000)
        run(&m, 1)
        #expect(m.frame(a) == area && !m.isActive)
    }

    /// A moving pane never has half a point of height, which made its page climb out of its card.
    @Test(.bug(id: "bug-1668")) func aMovingPaneKeepsWholePointsOfHeight() {
        let f = SplitPaneMotion.drawn(CGRect(x: 10.3, y: 20.4, width: 99.9, height: 300.3), scale: 2)
        #expect(f == CGRect(x: 10.5, y: 20, width: 99.5, height: 301))
    }

    /// A pane settles with a small bounce, and the gap to its neighbour stays as wide all the way.
    @Test func aPaneSettlesWithASmallBounceAndTheGapKept() {
        var m = opened(), past = 0.0
        for _ in 0..<90 {
            m.step(1.0 / 60)
            guard let l = m.frame(a), let r = m.frame(b) else { continue }
            if r.width > 0 { #expect(abs(r.minX - l.maxX - 10) < 0.001) }
            past = max(past, r.width - two[b]!.width)
        }
        #expect(past > 4 && past < two[b]!.width * 0.04)
        #expect(m.frame(b) == two[b] && !m.isActive)
    }

    /// Two panes that shut a gap between them never run into each other.
    @Test func panesThatShutAGapDontBounceIntoEachOther() {
        let c = UUID(), l = CGRect(x: 10, y: 10, width: 326, height: 700), r = CGRect(x: 684, y: 10, width: 326, height: 700)
        var m = SplitPaneMotion()
        m.go(from: [a: l, c: CGRect(x: 346, y: 10, width: 328, height: 700), b: r], to: two, leaving: [c: CGRect(x: 510, y: 10, width: 0, height: 700)])
        run(&m, 1) { #expect($0.frame(self.b)!.minX - $0.frame(self.a)!.maxX > 9.99) }
        #expect(!m.isActive)
    }

    /// A growing pane lays its page out a little ahead, one that shrinks or rests doesn't.
    @Test func onlyAGrowingPaneLaysItsPageOutAhead() {
        var m = SplitPaneMotion()
        m.go(from: two, to: one, leaving: [b: two[b]!])
        run(&m, 0.1)
        #expect(m.lead(a).width > 20 && m.lead(a).height == 0)
        run(&m, 1)
        #expect(m.lead(a) == .zero)
        var opening = opened()
        run(&opening, 0.1)
        #expect(opening.lead(a) == .zero)
    }

    /// The pane that makes way dips under the one in the hand, and both are full size again at the end.
    @Test func thePaneThatMakesWayDipsUnderTheOneInTheHand() {
        var m = SplitPaneMotion()
        m.take(a, at: CGPoint(x: two[a]!.midX, y: two[a]!.maxY - 10), frame: two[a]!, in: area, time: 0)
        run(&m, 0.4)
        #expect(m.scale(a) < 0.96)
        m.go(from: two, to: [a: two[b]!, b: two[a]!])
        var least = 1.0
        for _ in 0..<60 { m.step(1.0 / 60); least = min(least, m.scale(b)) }
        #expect(least < 0.96 && m.scale(b) == 1)
        m.release(to: two[b]!, time: 2)
        run(&m, 1.2)
        #expect(m.scale(a) == 1 && !m.isActive)
    }

    /// A pane grows as it comes in and shrinks as it goes; one opened from a dragged tab's card starts as big as the card.
    @Test func aPaneGrowsInAndShrinksAway() {
        var m = opened()
        #expect(m.scale(b) < 0.95)
        run(&m, 1)
        #expect(m.scale(b) == 1)
        m.go(from: two, to: one, leaving: [b: two[b]!])
        run(&m, 0.1)
        #expect(m.scale(b) < 0.99)
        var dropped = SplitPaneMotion()
        dropped.go(from: one, to: two, entering: [b: CGRect(x: 600, y: 200, width: 216, height: 238)], pops: false)
        #expect(dropped.scale(b) == 1)
    }

    /// Another tab or space shows at once, only a change of the split on screen moves.
    @Test func onlyTheSplitOnScreenMoves() {
        #expect(SplitPaneMotion.animates(from: [a], to: [a, b]))
        #expect(!SplitPaneMotion.animates(from: [a, b], to: [c]))
    }
}
