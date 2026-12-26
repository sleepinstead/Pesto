import Foundation
import PestoCore
import Testing

struct SpringValueTests {
    private func run(_ spring: inout SpringValue, _ seconds: Double, from now: Double = 0, frame: Double = 1.0 / 60) -> [Double] {
        stride(from: frame, through: seconds, by: frame).map { t in
            spring.step(frame, now: now + t)
            return spring.value
        }
    }

    @Test func itSlowsIntoPlaceAndNeverPassesIt() {
        var s = SpringValue(0)
        s.go(to: 100, response: 0.5, due: 0)
        let way = run(&s, 1.5)
        #expect(way == way.sorted() && way.allSatisfy { $0 <= 100 })
        #expect(s.value == 100 && !s.isMoving)
    }

    /// Turned round on its way, it goes on from where it is with the speed it has: no jump, and no stop.
    @Test func turnedRoundItKeepsItsPlaceAndItsSpeed() {
        var s = SpringValue(0)
        s.go(to: 100, response: 0.5, due: 0)
        _ = run(&s, 0.1)
        let place = s.value, speed = s.velocity
        s.go(to: 0, response: 0.5, due: 0)
        #expect(s.value == place && s.velocity == speed && speed > 0)
        s.step(1.0 / 240, now: 0.2)
        #expect(s.value > place, "it still goes on for a moment")
        _ = run(&s, 1.5, from: 0.2)
        #expect(s.value == 0)
    }

    @Test func aSlowFrameEndsUpWhereFastOnesDo() {
        var fast = SpringValue(0), slow = SpringValue(0)
        fast.go(to: 1, response: 0.4, due: 0)
        slow.go(to: 1, response: 0.4, due: 0)
        _ = run(&fast, 0.2, frame: 0.01)
        _ = run(&slow, 0.2, frame: 0.05)
        #expect(abs(fast.value - slow.value) < 1e-6)
    }

    @Test func itWaitsForItsTurn() {
        var s = SpringValue(5)
        s.go(to: 9, response: 0.4, due: 0.3)
        _ = run(&s, 0.25)
        #expect(s.value == 5 && s.isMoving && s.goal == 9)
        _ = run(&s, 1.5, from: 0.25)
        #expect(s.value == 9)
    }
}

struct SetupStageTests {
    private func stage(_ page: ImportPage, plays: Bool = true, still: Bool = false, _ facts: (inout SetupStage.Facts) -> Void = { _ in }) -> SetupStage {
        var s = SetupStage(page: page, plays: plays, still: still)
        var f = SetupStage.Facts()
        f.browsers = 8
        f.hasMain = true
        facts(&f)
        s.facts = f
        settle(&s)
        return s
    }
    /// What `each` sees after every frame.
    private func run(_ s: inout SetupStage, _ seconds: Double, _ each: (SetupStage) -> Void = { _ in }) {
        for _ in 0..<Int((seconds * 60).rounded()) {
            s.step(1.0 / 60)
            each(s)
        }
    }
    private func settle(_ s: inout SetupStage) {
        for _ in 0..<600 where !s.step(1.0 / 60) { return }
        Issue.record("it never comes to rest")
    }
    private func tiles(_ s: SetupStage) -> [CGPoint] { (0..<8).map { CGPoint(x: s.motion.value(.tile($0), .x), y: s.motion.value(.tile($0), .y)) } }

    @Test func theFilmShowsTheLogoThenTheWindowThenTheWords() {
        var s = SetupStage(page: .welcome, plays: true, still: false)
        #expect(s.film == 0 && !s.motion.isSeen(.logo) && !s.motion.isSeen(.window))
        run(&s, 0.9)
        #expect(s.film == 1 && s.motion.alpha(.logo) > 0.9 && !s.motion.isSeen(.window))
        run(&s, 0.4)
        #expect(s.film == 2 && s.motion.isSeen(.window))
        settle(&s)
        #expect(s.film == 3 && s.motion.value(.logo, .y) == 126)
        var t = SetupStage(page: .welcome, plays: true, still: false)
        t.skipFilm()
        settle(&t)
        #expect(t.film == 3 && t.motion.value(.logo, .y) == 126 && t.motion.isSeen(.window))
    }

    @Test func theSitesGatherInTheirSpaces() {
        var s = stage(.welcome)
        s.go(to: .spaces)
        run(&s, 0.6)
        #expect(!s.isArranged)
        settle(&s)
        #expect(s.isArranged && Set(tiles(s).map(\.x)) == [392, 640, 888])
        #expect((0..<8).allSatisfy { s.motion.value(.tile($0), .label) == 1 })
    }

    /// Back brings the page as it was left, and what still happens on a page doesn't happen on the next.
    @Test func backFindsThemGatheredAndAPageLeftEarlyKeepsNothing() {
        var s = stage(.privacy, plays: false)
        s.go(to: .spaces)
        #expect(s.isBack && s.isArranged)
        s.go(to: .privacy)
        s.go(to: .alone)
        s.go(to: .pick)
        settle(&s)
        #expect(!s.isArranged && (0..<8).allSatisfy { !s.motion.isSeen(.tile($0)) } && !s.motion.isSeen(.window))
    }

    @Test func theSidebarFoldsAfterAMomentAndNeverUnderThePointer() {
        var s = stage(.privacy, plays: false)
        s.go(to: .alone)
        run(&s, 0.9)
        #expect(s.motion.value(.window, .folded) == 0)
        run(&s, 1.5)
        #expect(s.motion.value(.window, .folded) == 1)
        s.isNear = true
        settle(&s)
        #expect(s.motion.value(.window, .folded) == 0)
        s.isNear = false
        settle(&s)
        #expect(s.motion.value(.window, .folded) == 1)

        var t = stage(.privacy, plays: false)
        t.go(to: .alone)
        t.isNear = true
        run(&t, 3)
        #expect(t.motion.value(.window, .folded) == 0, "the pointer rested on it before it folded")
    }

    /// Nothing on screen jumps, however soon the next page is asked for.
    @Test func nothingJumpsHoweverFastThePagesTurn() {
        var s = stage(.welcome, plays: false), last = tiles(s), seen = Array(repeating: false, count: 8), window = 0.0
        func check(_ s: SetupStage) {
            let now = tiles(s)
            for i in 0..<8 {
                let shows = s.motion.isSeen(.tile(i))
                if shows, seen[i] { #expect(hypot(now[i].x - last[i].x, now[i].y - last[i].y) < 60) }
                seen[i] = shows
            }
            let w = s.motion.alpha(.window)
            #expect(abs(w - window) < 0.35)
            (last, window) = (now, w)
        }
        window = s.motion.alpha(.window)
        for page in [ImportPage.spaces, .privacy, .alone, .privacy, .spaces, .privacy, .alone, .pick, .alone] {
            s.go(to: page)
            run(&s, 0.13, check)
        }
        run(&s, 3, check)
        #expect(s.page == .alone && s.motion.alpha(.window) == 1)
    }

    @Test func aPagesWordsWaitForTheOldOnesToLeave() {
        var s = stage(.spaces, plays: false)
        s.show("spaces", parts: [(0, 0)])
        settle(&s)
        #expect(s.motion.alpha(.part(page: "spaces", 0)) == 1)
        s.go(to: .privacy)
        #expect(s.isTurning)
        s.hide("spaces", parts: 1)
        s.show("privacy", parts: [(0, 0.03)])
        run(&s, 0.12)
        #expect(!s.motion.isSeen(.part(page: "privacy", 0)))
        #expect(s.motion.alpha(.part(page: "spaces", 0)) < 0.2)
        settle(&s)
        #expect(!s.isTurning && s.isGone("spaces", parts: 1) && s.motion.value(.part(page: "privacy", 0), .y) == 0)
        s.forget("spaces", parts: 1)
        #expect(s.isGone("spaces", parts: 1))
    }

    // MARK: The import

    @Test func whatComesOverCrossesOneAfterTheOther() {
        var s = stage(.bring, plays: false) { $0.browser = 2 }
        #expect(s.motion.isSeen(.browser(2)) && !s.motion.isSeen(.browser(1)))
        s.facts.progress = 0
        s.go(to: .running)
        settle(&s)
        #expect(Set(tiles(s).map(\.x)) == [478] && s.motion.value(.browser(2), .x) == 478 && s.motion.value(.logo, .x) == 802)
        s.facts.progress = 0.5
        settle(&s)
        #expect(tiles(s).map(\.x) == [802, 802, 802, 802, 802, 478, 478, 478])
        s.facts.progress = nil
        settle(&s)
        #expect(s.motion.value(.logo, .x) == 640 && !s.motion.isSeen(.browser(2)) && !s.motion.isSeen(.rail))
        #expect(Set(tiles(s).map(\.x)) == [504, 640, 776], "round Pesto's logo")
    }

    @Test func anImportThatIsOverAtOnceIsStillSeenCrossing() {
        var s = stage(.bring, plays: false) { $0.browser = 0 }
        s.go(to: .running)
        s.facts.progress = 1
        for _ in 0..<60 { s.step(1.0 / 60) }
        #expect(tiles(s).first!.x > 700 && tiles(s).last!.x < 479, "the first is under way, the last waits")
        for _ in 0..<Int((SetupStage.carrying - 1) * 60) + 1 { s.step(1.0 / 60) }
        #expect(tiles(s).last!.x > 478, "all are off by then")
        s.facts.progress = nil
        s.facts.progress = 0.1
        s.step(1.0 / 60)
        settle(&s)
        #expect(tiles(s).map(\.x) == [802, 478, 478, 478, 478, 478, 478, 478], "tried again, it starts anew")
    }

    @Test func whatStayedBehindIsGrey() {
        var s = stage(.running, plays: false)
        s.facts.failed = true
        settle(&s)
        #expect(s.motion.value(.tile(0), .red) == 223 && s.motion.value(.tile(2), .red) != 223)
    }

    /// Continue keeps its place while Skip comes and goes beside it: both move, neither jumps to the other.
    @Test func theButtonsMakeRoomForEachOther() {
        var s = stage(.setup, plays: false)
        #expect(s.motion.value(.main, .x) == 640 && !s.motion.isSeen(.second))
        s.facts.hasSecond = true
        settle(&s)
        #expect(s.motion.value(.main, .x) == 710 && s.motion.value(.second, .x) == 538)
    }

    // MARK: The small window

    /// Moving the address slides the rows under it down, and nothing sideways.
    @Test func theAddressMakesRoomInTheSidebar() {
        var s = stage(.address, plays: false) { $0.favorites = 5 }
        #expect(s.motion.value(.window, .favorites) == 52 && s.motion.value(.window, .tabs) == 166)
        s.facts.addressInSidebar = true
        run(&s, 0.1)
        #expect(s.motion.value(.window, .x) == 640)
        settle(&s)
        #expect(s.motion.value(.window, .side) == 1 && s.motion.value(.window, .favorites) == 90 && s.motion.value(.window, .tabs) == 204)
        s.facts.favorites = 0
        settle(&s)
        #expect(s.motion.value(.window, .tabs) == 90)
    }

    @Test func theLastPageHasNoSmallWindow() {
        var s = stage(.address, plays: false)
        s.go(to: .ready)
        settle(&s)
        #expect(!s.motion.isSeen(.window) && s.motion.isSeen(.logo) && s.motion.isSeen(.glow(0)))
    }

    // MARK: Reduce motion

    @Test func withReduceMotionEverythingIsThereAndOnlyFades() {
        var s = stage(.welcome, still: true)
        #expect(s.film == 3)
        s.go(to: .spaces)
        #expect(s.isArranged)
        s.step(1.0 / 60)
        #expect(Set(tiles(s).map(\.x)).isSubset(of: [392, 640, 888]))
        #expect(s.motion.alpha(.tile(0)) < 1)
        settle(&s)
        #expect(s.motion.alpha(.tile(0)) == 1)
    }

    // MARK: The browsers

    @Test func theBrowsersStandInEqualRowsInTheMiddle() {
        let four = SetupBrowsers(count: 8)
        #expect(four.places.map(\.x) == [364, 548, 732, 916, 364, 548, 732, 916] && Set(four.places.map(\.y)) == [320, 496])
        for n in 1...18 {
            let places = SetupBrowsers(count: n).places
            #expect(places.count == n && abs(places.map(\.x).reduce(0, +) / Double(n) - 640) < 0.001, "\(n)")
            #expect(places.allSatisfy { $0.x > 100 && $0.x < 1180 && $0.y - 66 * $0.scale > 210 && $0.y + 85 * $0.scale < 690 }, "\(n) stay between the title and the button")
        }
    }

    @Test func theArrowsGoThroughThem() {
        let b = SetupBrowsers(count: 7)
        #expect(b.moved(from: 0, right: 1, down: 0) == 1 && b.moved(from: 0, right: -1, down: 0) == 0 && b.moved(from: 6, right: 1, down: 0) == 6)
        #expect(b.moved(from: 0, right: 0, down: 1) == 4 && b.moved(from: 6, right: 0, down: -1) == 2 && b.moved(from: 5, right: 0, down: 1) == 5)
    }
}
