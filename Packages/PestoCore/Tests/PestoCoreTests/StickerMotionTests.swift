import Foundation
import Testing
@testable import PestoCore

/// The Add menu's stickers: what each does when it is picked, and that it always finds its way back.
struct StickerMotionTests {
    typealias M = StickerMotion
    private func run(_ m: inout M, from: Double, for time: Double, each: (Double, M) -> Void = { _, _ in }) {
        for i in 1...Int(time * 120) { let t = from + Double(i) / 120; m.advance(to: t); each(t, m) }
    }
    private let parts: [M.Part] = [.y, .x, .turn, .size, .squash, .flip, .caret, .left, .right, .leftTurn, .rightTurn, .door, .ribbon, .crossX, .crossY, .area, .flash, .photo]
        + (0..<M.letters).map(M.Part.letter) + (0..<M.lines).map(M.Part.line) + (0..<M.writings).map(M.Part.writing)

    @Test func everyActEndsWhole() {
        for tile in AddPanelList.Tile.allCases {
            var m = M(tile)
            m.play(now: 0)
            #expect(m.isMoving)
            run(&m, from: 0, for: m.ends(after: 0))
            m.settle()
            #expect(!m.isMoving)
            #expect(m[.y] < -2 && m[.size] > 1.05, "\(tile) stands lifted off the menu")
            for i in 0..<M.letters { #expect(m[.letter(i)] == 1) }
            for i in 0..<M.lines { #expect(m[.line(i)] == 1) }
            for i in 0..<M.writings { #expect(m[.writing(i)] == 1) }
            #expect(m[.caret] == 0 && m[.flash] == 0 && m[.door] == 0 && m[.ribbon] == 0)
            #expect(m[.photo] == (tile == .capture ? 1 : 0))
        }
    }

    /// At any moment of the act: no jump, and the same picture as before in the end.
    @Test func leavingHalfwayGoesBackToRest() {
        for tile in AddPanelList.Tile.allCases {
            for at in [0.05, 0.2, 0.33, 0.5, 0.75, 1.1] {
                var m = M(tile)
                m.play(now: 0)
                run(&m, from: 0, for: at)
                m.advance(to: at)
                let was = m
                m.leave(now: at)
                for part in parts { #expect(abs(m[part] - was[part]) < 1.5, "\(tile) \(part) at \(at)") }
                run(&m, from: at, for: 3)
                m.settle()
                for part in parts where part != .flip { #expect(m[part] == M(tile)[part], "\(tile) \(part) after leaving at \(at)") }
                #expect(m[.flip].truncatingRemainder(dividingBy: 360) == 0, "the strip lies face up")
                for i in 0..<M.pages { #expect([0, 180].contains(m[.page(i)]), "no page stands in the air") }
            }
        }
    }

    @Test func theAddressTypesItselfFromTheLeft() {
        var m = M(.newTab)
        m.play(now: 0)
        run(&m, from: 0, for: 0.3)
        #expect((0..<M.letters).allSatisfy { m[.letter($0)] == 0 } && m[.caret] == 1, "empty after it turned over")
        run(&m, from: 0.3, for: 0.35)
        #expect(m[.letter(0)] > 0.8 && m[.letter(7)] == 0)
    }

    @Test func thePhotoComesAfterTheFlash() {
        var m = M(.capture), flashed = false
        m.play(now: 0)
        run(&m, from: 0, for: 2) { _, m in
            if m[.flash] > 0.5 { flashed = true }
            if !flashed { #expect(m[.photo] == 0) }
        }
        #expect(flashed && m[.photo] > 0.9)
    }

    /// A window that wasn't on screen gets one late frame: the act is over, not half done.
    @Test func oneLateFrameShowsTheEnd() {
        var m = M(.split), smooth = M(.split)
        m.play(now: 0); smooth.play(now: 0)
        m.advance(to: 0.7)
        run(&smooth, from: 0, for: 0.7)
        #expect(abs(m[.left] - smooth[.left]) < 0.01, "each cue in its own moment")
        m.advance(to: 60)
        #expect(!m.isMoving)
    }

    @Test func aPressGivesAndComesBack() {
        var m = M(.note)
        m.press(true, now: 0)
        run(&m, from: 0, for: 0.3)
        #expect(m[.squash] > 0.95)
        m.press(false, now: 0.3)
        run(&m, from: 0.3, for: 3)
        #expect(abs(m[.squash]) < 0.01)
    }
}
