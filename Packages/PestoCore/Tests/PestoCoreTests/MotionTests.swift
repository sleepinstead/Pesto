import CoreGraphics
import Testing
@testable import PestoCore

struct MotionCurveTests {
    @Test func aCurveStartsAndEndsWhereItSays() {
        for curve in [MotionCurve.ease, .easeIn, .easeOut, .easeInOut, ButtonMotion.corner.curve, DialogMotion.arrive.curve] {
            #expect(curve.value(at: -1) == 0 && curve.value(at: 0) == 0 && curve.value(at: 1) == 1 && curve.value(at: 2) == 1)
        }
        #expect(abs(MotionCurve.easeInOut.value(at: 0.5) - 0.5) < 0.001)
        #expect(MotionCurve.easeIn.value(at: 0.3) < 0.3 && MotionCurve.easeOut.value(at: 0.3) > 0.3)
    }

    /// Nothing threw them, so a dialog, its picture and a button's corners stop at their place and don't pass it.
    @Test func whatOnlyComesInDoesNotPassItsPlace() {
        for step in [ButtonMotion.corner, DialogMotion.arrive, DialogMotion.picture, DialogMotion.pop, DialogMotion.settle, DialogMotion.menu, DialogMotion.part(1)] {
            #expect(stride(from: 0.0, to: step.end, by: 0.01).allSatisfy { step.value(at: $0) <= 1 })
            #expect(step.value(at: step.end) == 1)
        }
    }
}

struct ButtonAnswerTests {
    let colors = DialogPalette.dark.button(.main)

    @Test func thePointerRoundsAndLightsIt() {
        var answer = ButtonAnswer()
        #expect(answer.roundness(at: 5) == 0 && answer.fill(colors, at: 5) == colors.rest && !answer.isMoving(at: 5))
        answer.set(hovered: true, pressed: false, at: 10, still: false)
        #expect(answer.isMoving(at: 10.05) && (0..<1).contains(answer.roundness(at: 10.02)))
        #expect(answer.roundness(at: 11) == 1 && answer.fill(colors, at: 11) == colors.hover && !answer.isMoving(at: 11))
        answer.set(hovered: true, pressed: true, at: 12, still: false)
        #expect(answer.fill(colors, at: 13) == colors.press && answer.scale(0.96, at: 13) == 0.96)
        answer.set(hovered: false, pressed: false, at: 14, still: false)
        #expect(answer.roundness(at: 15) == 0 && answer.fill(colors, at: 15) == colors.rest && answer.scale(0.96, at: 15) == 1)
    }

    /// The pointer leaves halfway: it turns back from where it is, with no jump.
    @Test func itTurnsBackFromWhereItIs() {
        var answer = ButtonAnswer()
        answer.set(hovered: true, pressed: false, at: 0, still: false)
        let halfway = answer.roundness(at: 0.05)
        answer.set(hovered: false, pressed: false, at: 0.05, still: false)
        #expect(abs(answer.roundness(at: 0.05) - halfway) < 0.001 && halfway > 0)
    }

    /// Reduce motion: the corners are there at once and only the colour fades.
    @Test func withReduceMotionItOnlyFades() {
        var answer = ButtonAnswer()
        answer.set(hovered: true, pressed: false, at: 0, still: true)
        #expect(answer.roundness(at: 0) == 1 && answer.fill(colors, at: 0) == colors.rest && answer.isMoving(at: 0.05))
    }
}

struct ToastPoseTests {
    /// Only its place changes: the whole toast comes down, past nothing, and goes back up.
    @Test func itSlidesDownAndBackUp() {
        let ways = [stride(from: 0, through: ToastPose.arrives, by: 0.01).map { ToastPose.arriving(from: .away(still: false), at: $0, still: false) },
                    stride(from: 0, through: ToastPose.leaves, by: 0.01).map { ToastPose.leaving(at: $0, still: false) }.reversed()]
        for way in ways {
            #expect(way.allSatisfy { $0.alpha == 1 && (0...1).contains($0.above) })
            #expect(zip(way, way.dropFirst()).allSatisfy { $0.above >= $1.above })
        }
        #expect(ToastPose.arriving(from: .away(still: false), at: 0, still: false).above == 1 && ToastPose.arriving(from: .away(still: false), at: ToastPose.arrives, still: false) == .rest)
        #expect(ToastPose.leaving(at: 0, still: false) == .rest && ToastPose.leaving(at: ToastPose.leaves, still: false).above == 1)
    }

    /// The next toast while the last one leaves takes over where that one is.
    @Test func itTurnsBackWhereItIs() {
        let leaving = ToastPose.leaving(at: 0.12, still: false), back = ToastPose.arriving(from: leaving, at: 0, still: false)
        #expect(back == leaving && leaving.above > 0 && leaving.above < 1)
        #expect(ToastPose.arriving(from: leaving, at: ToastPose.arrives, still: false) == .rest)
    }

    /// Reduce motion gets fades only.
    @Test func withReduceMotionItStaysInPlace() {
        for t in stride(from: 0, through: 0.5, by: 0.02) {
            for pose in [ToastPose.arriving(from: .away(still: true), at: t, still: true), .leaving(at: t, still: true)] {
                #expect(pose.above == 0)
            }
        }
        #expect(ToastPose.arriving(from: .away(still: true), at: 0, still: true).alpha == 0 && ToastPose.leaving(at: 1, still: true).alpha == 0)
    }
}

struct ToastMorphTests {
    @Test func theCardGlidesAndNeverTurnsBack() {
        let way = stride(from: 0, through: ToastMorph.card.end, by: 0.01).map { ToastMorph.moved(at: $0, still: false) }
        #expect(way.first == 0 && ToastMorph.moved(at: ToastMorph.card.end, still: false) == 1)
        #expect(zip(way, way.dropFirst()).allSatisfy { $0 <= $1 } && way.allSatisfy { (0...1).contains($0) })
        // No jump: a sixtieth of a second never takes more than a sixth of the way.
        #expect(stride(from: 0, through: 0.42, by: 0.005).allSatisfy { ToastMorph.moved(at: $0 + 1.0 / 60, still: false) - ToastMorph.moved(at: $0, still: false) < 1.0 / 6 })
        #expect(ToastMorph.moved(at: 0, still: true) == 1)
    }

    /// Interrupted, each part goes on from as much of it as there was.
    @Test func partsFadeFromWhatThereWas() {
        #expect(ToastMorph.going(from: 0.6, at: 0) == 0.6 && ToastMorph.going(from: 1, at: 1) == 0)
        #expect(ToastMorph.coming(at: 0) == 0 && ToastMorph.coming(from: 0.6, at: 0) == 0.6 && ToastMorph.coming(at: 1) == 1)
        #expect(ToastMorph.coming(from: 1, at: 0.1) == 1)
    }
}
