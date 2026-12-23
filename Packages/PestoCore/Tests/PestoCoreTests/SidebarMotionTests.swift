import PestoCore
import Foundation
import Testing

/// The sidebar's ⌘S motion against Dia 1.62.2's frames (23 Dec 2026).
struct SidebarMotionTests {
    /// What was left of the page edge's 548 px travel (274 pt at 2x) in consecutive 60 fps frames: one hide, two shows.
    static let dia: [[Double]] = [[217, 151, 103, 69, 46, 30, 19, 12, 7, 4, 2, 1, 0], [209, 145, 99, 66, 44, 28, 18, 11, 6, 3, 2, 1, 0],
                                  [213, 148, 101, 67, 45, 29, 18, 11, 6, 4, 2, 1, 0]]

    @Test func followsDiasFrames() {
        for run in Self.dia {
            // The recording's frames fall anywhere against the spring's start: the best phase has to fit every one.
            var worst = Double.infinity
            for phase in stride(from: 0, through: 0.09, by: 0.0001) {
                var off = 0.0
                for (k, left) in run.enumerated() {
                    let p = SidebarMotion.progress(at: phase + Double(k) / 60)
                    off = max(off, abs((1 - p) * 548 - left))
                }
                worst = min(worst, off)
            }
            #expect(worst < 2, "\(worst) px off")
        }
    }

    @Test func startsAtRestAndEndsInPlace() {
        #expect(SidebarMotion.progress(at: 0) == 0)
        #expect(SidebarMotion.speed(at: 0) == 0)
        #expect(SidebarMotion.progress(at: SidebarMotion.duration) == 1)
        // The last step into place is too small to see on the widest sidebar.
        #expect((1 - SidebarMotion.progress(at: SidebarMotion.duration - 1e-6)) * 600 < 0.6)
        // It never passes its end.
        #expect((0...300).allSatisfy { SidebarMotion.progress(at: Double($0) / 1000) <= 1 })
    }

    /// Dia's favorites in the sidebar: 11 %, 76 %, 91 % and 99 % there in the frames 31, 65, 82 and 98 ms in, all there after.
    @Test func theContentsFadeWithinTheFirstTenthOfASecond() {
        for (t, seen) in [(0.031, 0.11), (0.065, 0.76), (0.082, 0.915), (0.098, 0.99), (0.115, 1.0)] {
            #expect(abs(SidebarMotion.fadeProgress(at: t) - seen) < 0.13)
        }
        #expect(SidebarMotion.fadeProgress(at: 0) == 0)
    }

    /// ⌘S pressed again mid-way turns the card around without a jump in its place or its speed.
    @Test func turnedAroundItKeepsItsSpeed() {
        var out = SidebarMotion.Slide(started: 0)
        let p = out.progress(atFrame: 0.05, interval: 0.05)!
        let v = out.speed
        #expect(v > 0)
        // Back over the share it has done: the same speed, now away from where it goes.
        let back = SidebarMotion.Slide(started: 1, velocity: -v / p)
        #expect(abs(back.speed * p + v) < 1e-9)
        let step = 1e-5
        #expect(abs(SidebarMotion.progress(at: step, velocity: back.velocity) * p / step + v) < 0.05)
        #expect(SidebarMotion.progress(at: SidebarMotion.duration, velocity: back.velocity) == 1)
    }

    /// A stall before the display link's first tick used to skip most of the ⌘S slide. Anchored to the first drawn frame it
    /// sets off one display interval in, however long the stall, and plays to its end.
    @Test(.bug(id: "bug-1957")) func aDelayedFirstFrameDoesNotSnapTheSlide() {
        for (interval, stall) in [(1.0 / 120, 0.045), (1.0 / 120, 0.4), (1.0 / 60, 0.05)] {
            var slide = SidebarMotion.Slide(started: 10)
            let first = slide.progress(atFrame: 10 + stall, interval: interval)
            #expect(first != nil && abs(first! - SidebarMotion.progress(at: interval)) < 1e-9)
            var frames = [first!], frame = 10 + stall
            while let p = slide.progress(atFrame: frame + interval, interval: interval) {
                frame += interval
                frames.append(p)
            }
            #expect(abs(Double(frames.count) * interval - SidebarMotion.duration) <= 2 * interval)
            #expect(frames.last! > 0.99)
        }
        var instant = SidebarMotion.Slide(started: 30, duration: 0)
        #expect(instant.progress(atFrame: 30.008, interval: 1.0 / 120) == nil)
    }

    /// The sidebar button is at one spot in the window, in the sidebar's row and in the page's bar, at any page margin.
    @Test func theSidebarButtonStandsStill() {
        #expect(PaneBar.toggleCentre == 99)
        for margin in [0.0, 5, 10] { #expect(margin + PaneBar.toggleX(cardX: margin, width: 36) + 18 == PaneBar.toggleCentre) }
    }

    @Test func theBarsButtonsGoFromTheSidebarButtonToTheBarsEdge() {
        #expect(SidebarMotion.lead(hidden: 112, docked: 2.5, shown: 0) == 112)
        #expect(SidebarMotion.lead(hidden: 112, docked: 2.5, shown: 1) == 2.5)
        #expect(SidebarMotion.lead(hidden: 100, docked: 0, shown: 0.25) == 75)
    }

    /// In a bar with no buttons of its own the address jumped to the card's edge as the sidebar came out, over the traffic
    /// lights.
    @Test func theAddressSlidesInABarWithoutButtons() {
        #expect(SidebarMotion.addressLead(buttonsEnd: nil, beside: 110, gap: 6, shown: 0) == 116)
        #expect(SidebarMotion.addressLead(buttonsEnd: nil, beside: 110, gap: 6, shown: 0.5) == 58)
        #expect(SidebarMotion.addressLead(buttonsEnd: nil, beside: 110, gap: 6, shown: 1) == 0)
        #expect(SidebarMotion.addressLead(buttonsEnd: 90, beside: 110, gap: 6, shown: 0.5) == 96)
    }
}
