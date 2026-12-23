import CoreGraphics
import PestoCore
import Testing

/// Shift + wheel (or a sideways wheel) over the sidebar switches spaces like Arc 1.171 (bug-93).
struct WheelSpaceSwitchTests {
    /// Feeds `(dx, time)` events and returns the steps they make.
    private func steps(_ events: [(CGFloat, Double)], inverted: Bool = false) -> [Int] {
        var wheel = WheelSpaceSwitch()
        return events.map { wheel.step(dx: $0.0, inverted: inverted, at: $0.1) }
    }

    @Test(.bug(id: "bug-93"))
    func oneSlowNotchDoesNothing() {
        #expect(steps([(-1, 10)]) == [0])
        // Notches further apart than the pause never add up.
        #expect(steps([(-1, 10), (-1, 10.065), (-1, 10.13), (-1, 10.2)]) == [0, 0, 0, 0])
    }

    @Test(.bug(id: "bug-93"))
    func aFlickSwitches() {
        #expect(steps([(-2, 10)]) == [1])
        #expect(steps([(-1, 10), (-1, 10.035)]) == [0, 1])
        #expect(steps([(-3, 10)]) == [1])
    }

    /// A positive delta (Shift + wheel one way, fingers right on a trackpad) goes back.
    @Test(.bug(id: "bug-93"))
    func directionFollowsTheSwipe() {
        #expect(steps([(2, 10)]) == [-1])
        #expect(steps([(1, 10), (1, 10.02)]) == [0, -1])
    }

    /// With natural scrolling (macOS's default) the deltas arrive flipped and the event says so;
    /// the same wheel turn still pages the same way (Arc 1.171 XORs the sign with
    /// isDirectionInvertedFromDevice; bug-93, reversed in Pesto 0.1.27).
    @Test(.bug(id: "bug-93"))
    func naturalScrollingPagesTheSameWay() {
        #expect(steps([(2, 10)], inverted: true) == [1])
        #expect(steps([(-2, 10)], inverted: true) == [-1])
        #expect(steps([(1, 10), (1, 10.02)], inverted: true) == [0, 1])
    }

    /// A turn subtracts from what had added up rather than starting afresh (Arc keeps one sum).
    @Test(.bug(id: "bug-93"))
    func aTurnCancelsOut() {
        #expect(steps([(-1, 10), (1, 10.02), (-1, 10.04)]) == [0, 0, 0])
        #expect(steps([(-0.8, 10), (0.5, 10.02), (-0.8, 10.04)]) == [0, 0, 1])
    }

    /// Arc forgets the sum after 0.05 s without a wheel event.
    @Test(.bug(id: "bug-93"))
    func aPauseForgets() {
        #expect(steps([(-1, 10), (-1, 10.045)]) == [0, 1])
        #expect(steps([(-1, 10), (-1, 10.055)]) == [0, 0])
    }

    /// One switch per quarter second, however fast the wheel spins (Arc: a 0.245 s burst of
    /// 3-line events switched once, a 0.254 s burst twice).
    @Test(.bug(id: "bug-93"))
    func coolsDownAfterASwitch() {
        let burst = (0..<11).map { (CGFloat(-3), 10 + Double($0) * 0.0245) }
        #expect(steps(burst).filter { $0 != 0 } == [1])
        let longer = (0..<12).map { (CGFloat(-3), 10 + Double($0) * 0.023) }
        #expect(steps(longer).filter { $0 != 0 } == [1, 1])
    }

    /// What adds up during the cooldown is dropped, so the next switch needs a flick of its own.
    @Test(.bug(id: "bug-93"))
    func theCooldownDropsWhatItSees() {
        #expect(steps([(-2, 10), (-1, 10.03), (-1, 10.06), (-1, 10.26)]) == [1, 0, 0, 0])
        #expect(steps([(-2, 10), (-1, 10.26), (-1, 10.28)]) == [1, 0, 1])
    }

    @Test(.bug(id: "bug-93"))
    func sidewaysDeltaOfZeroIsIgnored() {
        #expect(steps([(-1, 10), (0, 10.02), (-1, 10.04)]) == [0, 0, 1])
    }

    /// The wheel stops at either end; it doesn't wrap.
    @Test(.bug(id: "bug-93"), arguments: [
        (1, 0, 3, 1), (-1, 2, 3, 1), (1, 2, 3, nil), (-1, 0, 3, nil), (-1, 0, 1, nil), (1, 0, 1, nil), (0, 1, 3, nil),
    ] as [(Int, Int, Int, Int?)])
    func pagesLikeASwipeWithoutWrapping(step: Int, index: Int, count: Int, target: Int?) {
        #expect(WheelSpaceSwitch.target(step: step, index: index, count: count) == target)
    }

    /// Previous Space (⌥⌘←) on the first space goes to the last, as Next Space on the last goes to the first (bug-1408).
    /// It opened the Library there; with one space there is nowhere to go.
    @Test(.bug(id: "bug-1408"))
    func previousSpaceOnTheFirstSpaceWrapsToTheLastLikeArc() {
        for count in 2...5 {
            #expect(WheelSpaceSwitch.menuTarget(step: -1, index: 0, count: count) == count - 1)
        }
        #expect(WheelSpaceSwitch.menuTarget(step: -1, index: 2, count: 3) == 1)
        #expect(WheelSpaceSwitch.menuTarget(step: -1, index: 0, count: 1) == nil)
    }

    /// Next Space (⌥⌘→, Spaces ▸ Next Space, the command bar) on the last space wraps to the first; the wheel's page
    /// (Shift + wheel, a mouse's forward button) stops there.
    @Test(.bug(id: "bug-1082"))
    func nextSpaceOnTheLastSpaceWrapsToTheFirst() {
        for count in 2...5 {
            #expect(WheelSpaceSwitch.menuTarget(step: 1, index: count - 1, count: count) == 0)
            #expect(WheelSpaceSwitch.target(step: 1, index: count - 1, count: count) == nil)
        }
        #expect(WheelSpaceSwitch.menuTarget(step: 1, index: 1, count: 3) == 2)
    }

    /// A window with one space of its own (incognito, Blank) has nothing to page to, and neither has any window with
    /// "Swipe between spaces" off.
    @Test(.bug(id: "bug-1003"))
    func aSwipePagesOnlyWhereThereAreSpaces() {
        #expect(SpaceSwipeLanding.pagesSpaces(standalone: false, swipeOff: false))
        #expect(!SpaceSwipeLanding.pagesSpaces(standalone: true, swipeOff: false))
        #expect(!SpaceSwipeLanding.pagesSpaces(standalone: false, swipeOff: true))
    }

    /// Shift + wheel pages whether macOS hands it over turned sideways (macOS 26) or with its vertical lines and
    /// Shift held (macOS 15, bug-925); without Shift a vertical wheel only scrolls the list.
    @Test(.bug(id: "bug-925"))
    func shiftWheelPagesWhetherOrNotMacOSTurnedItSideways() {
        // A sideways wheel, or Shift + wheel macOS already turned sideways.
        #expect(WheelSpaceSwitch.pagingDelta(dx: -3, dy: 0, shift: false) == -3)
        #expect(WheelSpaceSwitch.pagingDelta(dx: -3, dy: 0, shift: true) == -3)
        // Shift + wheel left vertical: its lines page, as the turned-sideways event would.
        #expect(WheelSpaceSwitch.pagingDelta(dx: 0, dy: -10, shift: true) == -10)
        // Turned sideways with the vertical delta kept as well: the sideways one.
        #expect(WheelSpaceSwitch.pagingDelta(dx: -3, dy: -3, shift: true) == -3)
        // A plain vertical wheel scrolls the list; so does nothing at all.
        #expect(WheelSpaceSwitch.pagingDelta(dx: 0, dy: -10, shift: false) == nil)
        #expect(WheelSpaceSwitch.pagingDelta(dx: 0, dy: 0, shift: true) == nil)
        // A 10-line flick of it switches, as a sideways one does.
        var wheel = WheelSpaceSwitch()
        #expect(wheel.step(dx: WheelSpaceSwitch.pagingDelta(dx: 0, dy: -10, shift: true)!, inverted: false, at: 1) == 1)
    }

    /// Smoothing tools (Vorssaint, Mos) send a side wheel's notch as small precise events with no gesture phase
    /// (bug-746). Those page by AppKit's line equivalent (`deltaX`); a trackpad's or Magic Mouse's phased events stay
    /// the swipe's, and a smoothed vertical wheel scrolls the list.
    @Test(.bug(id: "bug-746"))
    func aSmoothedSideWheelPagesInLines() {
        func lines(precise: Bool = true, phased: Bool = false, dx: CGFloat, dy: CGFloat = 0, lineDX: CGFloat = 0,
                   shift: Bool = false) -> CGFloat? {
            WheelSpaceSwitch.sidebarLines(precise: precise, phased: phased, scrollingDX: dx, scrollingDY: dy,
                                          lineDX: lineDX, shift: shift)
        }
        // A smoothed sideways notch: its line equivalent, in its direction.
        #expect(lines(dx: -5, lineDX: -0.5) == -0.5)
        #expect(lines(dx: 5, lineDX: 0.5) == 0.5)
        // Three such frames add up to a switch, as a flick of a plain wheel does.
        var wheel = WheelSpaceSwitch()
        let steps = (0..<3).map { wheel.step(dx: lines(dx: -5, lineDX: -0.5) ?? 0, inverted: false, at: 1 + Double($0) * 0.01) }
        #expect(steps == [0, 0, 1])
        // A trackpad or Magic Mouse swipe (phased, or its momentum) stays the swipe's.
        #expect(lines(phased: true, dx: -5, lineDX: -0.5) == nil)
        // A smoothed vertical wheel scrolls the list.
        #expect(lines(dx: 0, dy: 5, lineDX: 0) == nil)
        // A plain wheel keeps its rule (bug-93, bug-925).
        #expect(lines(precise: false, dx: 2) == 2)
        #expect(lines(precise: false, dx: 0, dy: -2) == nil)
        #expect(lines(precise: false, dx: 0, dy: -2, shift: true) == -2)
    }

    /// A Wacom pen's Pan/Scroll button dragged sideways over the sidebar sends line-unit wheel events that carry a
    /// gesture phase. Up to 0.1.59 they paged spaces like any sideways wheel (Arc switches on them too); 0.1.60 handed
    /// every phased event to the trackpad's swipe (bug-746), which only follows pixel deltas, so the pen did nothing (bug-1083).
    /// Only a precise phased event is the swipe's; a phased line event pages like a wheel again.
    @Test(.bug(id: "bug-1083"))
    func aPhasedLineWheelPagesLikeAWheel() {
        func lines(precise: Bool, phased: Bool, dx: CGFloat, dy: CGFloat = 0, lineDX: CGFloat = 0) -> CGFloat? {
            WheelSpaceSwitch.sidebarLines(precise: precise, phased: phased, scrollingDX: dx, scrollingDY: dy,
                                          lineDX: lineDX, shift: false)
        }
        #expect(lines(precise: false, phased: true, dx: -3) == -3, "the pen's sideways drag pages")
        #expect(lines(precise: false, phased: true, dx: 2) == 2)
        #expect(lines(precise: false, phased: true, dx: 0, dy: -3) == nil, "the pen's vertical drag scrolls the list")
        #expect(lines(precise: true, phased: true, dx: -5, lineDX: -0.5) == nil, "a trackpad swipe stays the swipe's")
        var wheel = WheelSpaceSwitch()
        #expect(wheel.step(dx: lines(precise: false, phased: true, dx: -3) ?? 0, inverted: false, at: 1) == 1,
                "one pen drag of three lines switches a space")
    }

    /// Settings ▸ Advanced ▸ "Swipe between spaces in the sidebar" off stopped a trackpad's or Magic Mouse's swipe
    /// (0.1.61), but a mouse's sideways wheel, Shift + wheel and a smoothing tool's sideways events still paged
    /// spaces: the wheel path never read the switch (bug-1003, reported again on 0.1.62). Off, no wheel pages; every
    /// one of them is left to the list, as over a sidebar with one space.
    @Test(.bug(id: "bug-1003"))
    func swipeBetweenSpacesOffStopsTheWheel() {
        func lines(precise: Bool = false, phased: Bool = false, dx: CGFloat, dy: CGFloat = 0, lineDX: CGFloat = 0,
                   shift: Bool = false, swipeOff: Bool) -> CGFloat? {
            WheelSpaceSwitch.sidebarLines(precise: precise, phased: phased, scrollingDX: dx, scrollingDY: dy,
                                          lineDX: lineDX, shift: shift, swipeOff: swipeOff)
        }
        // On: as before.
        #expect(lines(dx: -3, swipeOff: false) == -3, "a sideways wheel pages")
        #expect(lines(dx: 0, dy: -2, shift: true, swipeOff: false) == -2, "Shift + wheel pages")
        #expect(lines(precise: true, dx: -4, lineDX: -0.4, swipeOff: false) == -0.4, "a smoothed sideways wheel pages")
        #expect(lines(phased: true, dx: -3, swipeOff: false) == -3, "a pen's sideways drag pages")
        // Off: none of them.
        #expect(lines(dx: -3, swipeOff: true) == nil, "a sideways wheel scrolls the list")
        #expect(lines(dx: 0, dy: -2, shift: true, swipeOff: true) == nil, "Shift + wheel scrolls the list")
        #expect(lines(precise: true, dx: -4, lineDX: -0.4, swipeOff: true) == nil, "a smoothed sideways wheel")
        #expect(lines(phased: true, dx: -3, swipeOff: true) == nil, "a pen's sideways drag")
    }
}
