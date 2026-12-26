import Foundation
import PestoCore
import Testing

struct ImportStageTests {
    /// Two favorites, then a space of two tabs, one that stays, and one of one tab.
    private var scene: ImportScene {
        var s = ImportScene()
        s.tabs = [(nil, true), (nil, true), (0, true), (0, true), (1, false), (2, true)].map { ImportScene.Tab(space: $0.0, comes: $0.1) }
        s.grounds = [RGB(1, 0, 0), RGB(0, 1, 0), RGB(0, 0, 1)]
        s.extensions = 3
        return s
    }
    private func stage(_ page: ImportPage, still: Bool = false) -> ImportStage {
        var s = ImportStage(still: still)
        s.facts.browsers = 8
        s.facts.browser = 2
        s.facts.scene = scene
        if page != .pick { s.go(to: .bring) }
        if page == .running {
            s.go(to: .running)
            s.facts.act = .opening
        }
        settle(&s)
        return s
    }
    private func run(_ s: inout ImportStage, _ seconds: Double, _ each: (ImportStage) -> Void = { _ in }) {
        for _ in 0..<Int((seconds * 60).rounded(.up)) {
            s.step(1.0 / 60)
            each(s)
        }
    }
    private func settle(_ s: inout ImportStage) {
        for _ in 0..<900 where !s.step(1.0 / 60) { return }
        Issue.record("it never comes to rest")
    }
    /// An act as the import plays it: what comes next waits until it was seen.
    private func play(_ s: inout ImportStage, _ act: ImportAct) {
        let time = ImportStage.seconds(act, s.facts.scene, isPesto: s.isPesto)
        s.facts.act = act
        run(&s, time + 0.05)
    }

    @Test func thePickedBrowsersWindowComesUpAsFarAsItIsPicked() {
        #expect(!stage(.pick).motion.isSeen(.window))
        let bring = stage(.bring), runs = stage(.running)
        #expect(bring.motion.value(.window, .y) == 838 && bring.motion.value(.browser(2), .y) == 92)
        #expect(!bring.motion.isSeen(.browser(0)) && bring.motion.isSeen(.browser(2)))
        #expect(runs.motion.value(.window, .y) == 306 && runs.motion.isSeen(.badge) && !runs.motion.isSeen(.browser(2)), "its logo is under its window now")
        #expect(!runs.isPesto && runs.motion.value(.window, .old) == 1)
    }

    @Test func itsTabsGoIntoTheSidebarAndTheRestStaysBehind() {
        var s = stage(.running)
        play(&s, .sidebar)
        settle(&s)
        #expect(s.isPesto && s.taken == 5 && s.space == 0, "back in the first space")
        #expect((0..<2).map { s.motion.value(.tab($0), .x) } == [8, 69])
        #expect((2..<4).map { s.motion.value(.tab($0), .y) } == [152, 192])
        #expect(!s.motion.isSeen(.tab(4)) && !s.motion.isSeen(.tab(5)), "one wasn't picked, one is in another space")
        #expect(s.motion.value(.window, .red) == 255 && s.motion.isSeen(.heading(0)) && !s.motion.isSeen(.heading(2)))
        #expect(s.motion.isSeen(.mark(0)) && !s.motion.isSeen(.mark(1)) && s.motion.isSeen(.mark(2)), "a space nothing comes from isn't there")
        #expect(s.motion.value(.sheet, .y) == 6, "no strip is left over the page")
    }

    /// Two spaces' rows in the same place were an unreadable heap.
    @Test func neverTwoSpacesAtOnce() {
        var s = stage(.running)
        s.facts.act = .sidebar
        func shown(_ s: ImportStage, _ id: SetupActor) -> Bool { ImportStage.clear(s.motion.alpha(id)) > 0.02 && s.motion.value(id, .y) > 100 }
        run(&s, 8) { #expect(!(shown($0, .tab(2)) && shown($0, .tab(5))) && !(shown($0, .heading(0)) && shown($0, .heading(2)))) }
    }

    @Test func theRowsStartHigherWithoutFavorites() {
        var s = stage(.running)
        s.facts.scene.tabs.removeFirst(2)
        play(&s, .sidebar)
        settle(&s)
        #expect(s.motion.value(.heading(0), .y) == 52 && s.motion.value(.tab(0), .y) == 91)
    }

    @Test func thePasswordIsTypedOnlyOnceItMayBe() {
        var s = stage(.running)
        s.facts.act = .unlocking
        run(&s, 20)
        #expect(!s.isTyped && s.dots == 0 && !s.isPesto, "macOS still asks")
        play(&s, .passwords)
        #expect(s.isTyped && s.dots == 9 && s.isPesto)
        play(&s, .extensions)
        #expect(s.extensions == 3)
    }

    @Test func theOldLogoBecomesPestosAtTheEndAndOnlyThen() {
        var s = stage(.running)
        play(&s, .sidebar)
        #expect(!s.motion.isSeen(.logo))
        s.facts.act = .stopped
        settle(&s)
        #expect(!s.motion.isSeen(.logo) && s.motion.isSeen(.badge))
        s.facts.act = .over
        settle(&s)
        #expect(s.motion.isSeen(.logo) && !s.motion.isSeen(.badge) && s.motion.value(.window, .x) == 640)
    }

    /// A window that was covered has no frames: what it missed is there, and not played late.
    @Test func whatWasMissedIsMadeUpFor() {
        var s = stage(.running)
        s.facts.act = .sidebar
        s.facts.act = .extensions
        #expect(s.taken == 5 && s.isPesto)
        s.facts.act = .over
        #expect(s.extensions == 3)
    }

    @Test func cancelledItIsTheOldBrowserAgain() {
        var s = stage(.running)
        s.facts.act = .sidebar
        run(&s, 2)
        #expect(s.isPesto)
        s.go(to: .bring)
        s.facts.act = nil
        settle(&s)
        #expect(!s.isPesto && s.taken == 0 && s.motion.value(.window, .y) == 838 && s.motion.value(.tab(0), .y) == 7 && s.motion.value(.sheet, .x) == 0)
    }

    @Test func anotherBrowserWithFewerTabsKeepsNoneOfTheOnesBefore() {
        var s = stage(.bring)
        #expect(s.motion.isSeen(.tab(5)))
        s.facts.scene.tabs.removeLast(4)
        settle(&s)
        #expect(!s.motion.isSeen(.tab(5)) && s.motion.isSeen(.tab(1)))
    }

    /// Reduce motion: nothing travels, what comes and goes fades.
    @Test func withReduceMotionNothingTravels() {
        var s = ImportStage(still: true)
        s.facts.browsers = 8
        s.facts.browser = 2
        s.go(to: .bring)
        run(&s, 0.05)
        #expect(s.motion.value(.window, .y) == 838 && s.motion.alpha(.window) < 1)
    }

    @Test func aSpacesColourStaysLight() {
        // Arc's own dark theme turned the whole small window grey.
        let none = ImportScene.ground(nil, at: 1)
        #expect(ImportScene.ground(RGB(0.11, 0.12, 0.13), at: 1) == none && ImportScene.ground(.black, at: 1) == none)
        #expect(ImportScene.ground(nil, at: 5) == none && ImportScene.ground(nil, at: 0) != none)
        for color in [RGB(0.1, 0.2, 0.7), RGB(0.9, 0.1, 0.1), RGB(0.02, 0.3, 0.1), RGB(1, 0.8, 0)] {
            let ground = ImportScene.ground(color, at: 0)
            #expect(min(ground.r, ground.g, ground.b) > 0.77)
            // The channel that led still does.
            #expect((ground.r > ground.b) == (color.r > color.b))
        }
        let pale = RGB(0.86, 0.91, 0.99)
        #expect(ImportScene.ground(pale, at: 0) == pale)
    }

    @Test func theImportSaysWhatItsWindowDoes() {
        var r = ImportRun(browser: "Arc", mode: .importing, parts: [.spaces, .favorites, .passwords, .extensions])
        #expect(r.act == .opening)
        for (part, state, act) in [(ImportPart.spaces, ImportStep.State.unlocking, ImportAct.opening), (.spaces, .working, .sidebar), (.passwords, .unlocking, .unlocking),
                                   (.passwords, .working, .passwords), (.extensions, .working, .extensions)] {
            r[part]?.state = state
            #expect(r.act == act)
            r[part]?.state = .done
        }
        r[.passwords]?.state = .failed(ImportRun.locked)
        r.finish()
        #expect(r.act == .stopped)
        r.skipFailed()
        #expect(r.act == .over)
        r = ImportRun(browser: "Arc", mode: .importing, parts: [.spaces, .passwords])
        r[.spaces]?.state = .done
        _ = r.stop()
        #expect(r.act == .stopped)
    }
}
