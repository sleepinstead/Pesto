import CoreGraphics
import Foundation
import Testing
@testable import HashCore

/// Capture's three stickers: each puts on its act when it is picked and always finds its way back.
struct CaptureStickerMotionTests {
    typealias M = CaptureStickerMotion
    private func run(_ m: inout M, from: Double, for time: Double, each: (Double, M) -> Void = { _, _ in }) {
        for i in 1...Int(time * 120) { let t = from + Double(i) / 120; m.advance(to: t); each(t, m) }
    }
    private let parts: [M.Part] = [.y, .turn, .squash, .round, .flip, .pieceY, .pieceSize, .pieceTurn, .pieceEdge, .lids, .flash, .photo, .photoTurn, .photoShows, .length, .sway]

    @Test func everyActEndsWhole() {
        for mode in CaptureMode.allCases {
            var m = M(mode)
            m.play(now: 0)
            #expect(m.isMoving)
            run(&m, from: 0, for: m.ends(after: 0))
            m.settle()
            #expect(!m.isMoving && m[.y] < 0, "\(mode) stands lifted")
            #expect(m[.pieceY] == 0 && m[.pieceSize] == 1 && m[.pieceEdge] == 0, "the piece is back in its hole")
            #expect(m[.lids] == 0 && m[.flash] == 0 && m[.length] == 0 && m[.sway] == 0)
            #expect(m[.photoShows] == (mode == .page ? 1 : 0))
        }
    }

    @Test func leavingHalfwayGoesBackToRest() {
        for mode in CaptureMode.allCases {
            for at in [0.05, 0.2, 0.33, 0.5, 0.75, 1.1, 1.36] {
                var m = M(mode)
                m.play(now: 0)
                run(&m, from: 0, for: at)
                m.advance(to: at)
                let was = m
                m.leave(now: at)
                for part in parts { #expect(abs(m[part] - was[part]) < 1.5, "\(mode) \(part) at \(at)") }
                run(&m, from: at, for: 3)
                m.settle()
                for part in parts where part != .flip { #expect(m[part] == M(mode)[part], "\(mode) \(part) after leaving at \(at)") }
                #expect(m[.flip].truncatingRemainder(dividingBy: 360) == 0, "the piece lies face up")
            }
        }
    }

    @Test func theCrossGoesRoundBeforeThePieceComesOut() {
        var m = M(.area)
        m.play(now: 0)
        run(&m, from: 0, for: 1.5) { t, m in
            if t < 0.43 { #expect(m[.pieceY] == 0) }
            if t > 0.5, t < 0.8 { #expect(m[.round] > 0.95 && m[.pieceY] < -8) }
        }
        #expect(M.cross(0) == CGPoint(x: 72, y: 53) && M.cross(1) == CGPoint(x: 72, y: 53))
        #expect(M.cross(84.0 / 168) == CGPoint(x: 24, y: 17), "half way it is at the opposite corner")
        for i in 0..<168 { let a = M.cross(Double(i) / 168), b = M.cross(Double(i + 1) / 168); #expect(hypot(a.x - b.x, a.y - b.y) < 1.01) }
    }

    @Test func thePageComesOutOfItsSlotAndGoesBack() {
        var m = M(.full), most = 0.0
        m.play(now: 0)
        run(&m, from: 0, for: 1.2) { _, m in most = max(most, m[.length]) }
        #expect(most > 1 && m[.length] > 0.95)
        run(&m, from: 1.2, for: 2)
        #expect(abs(m[.length]) < 0.02)
    }
}
