import CoreGraphics
import PestoCore
import Foundation
import Testing

/// The first launch's intro before the onboarding cover (bug-1877): Pesto's four colours come in, circle the middle
/// and curl into Pesto's mark, which lands where the cover shows it.
struct FirstLaunchIntroTests {
    typealias Intro = FirstLaunchIntro

    @Test(.bug(id: "bug-1877"))
    func playsOnlyOnTheFirstLaunchOnceWithoutReduceMotion() {
        #expect(Intro.start(firstRun: true, played: false, reduceMotion: false) == .plays)
        // File ▸ Import… runs the same window from the import step: no show.
        #expect(Intro.start(firstRun: false, played: false, reduceMotion: false) == .notFirstLaunch)
        // Quit during onboarding: the next launch goes straight to the cover.
        #expect(Intro.start(firstRun: true, played: true, reduceMotion: false) == .alreadyPlayed)
        #expect(Intro.start(firstRun: true, played: false, reduceMotion: true) == .reduceMotion)
        #expect(!Intro.Start.reduceMotion.plays && Intro.Start.plays.plays)
    }

    @Test(.bug(id: "bug-1877"))
    func introPlayedIsSavedAndStaysOnThisMac() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(old.introPlayed == false, "a settings.json from before the intro still gets it on a first launch")
        var s = AppSettings()
        s.introPlayed = true
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s)).introPlayed)
        // Another Mac's settings never say the intro played here.
        #expect(s.forSync().introPlayed == false)
        #expect(AppSettings().applyingSynced(s).introPlayed == false)
        #expect(s.applyingSynced(AppSettings()).introPlayed)
    }

    @Test(.bug(id: "bug-1877"))
    func theFourColoursComeInOneAtATimeAndCircleTheMiddle() {
        // Nothing but the dark at first.
        #expect(Intro.dots(at: 0.4).allSatisfy { $0.opacity == 0 && $0.size == 0 && $0.rippleOpacity == 0 })
        // One more colour at each beat, in the mark's order, each sending out a ripple.
        for (k, at) in Intro.Beat.dots.enumerated() {
            let d = Intro.dots(at: at + 0.2)
            #expect(d.filter { $0.opacity == 1 }.map(\.colour) == Array(0...k))
            #expect(d[k].rippleOpacity > 0 && d[k].ripple > Intro.dotSize / 2)
        }
        // Grown in with a little overshoot, then its own size; the ripple gone.
        let first = Intro.Beat.dots[0]
        #expect(Intro.dots(at: first + Intro.Beat.pop * 0.85)[0].size > Intro.dotSize * 1.05)
        #expect(Intro.dots(at: first + Intro.Beat.ripple)[0].size == Intro.dotSize)
        #expect(Intro.dots(at: first + Intro.Beat.ripple)[0].rippleOpacity == 0)
        // Each circles on the orbit, straight out from its place in the mark, and keeps turning one way until the
        // mark is whole.
        var last = Intro.spin(at: 0)
        for t in stride(from: 0.0, to: Intro.Beat.curl.lowerBound, by: 0.05) {
            for d in Intro.dots(at: t) {
                #expect(abs(hypot(d.center.x - Intro.heroCenter.x, d.center.y - Intro.heroCenter.y) - Intro.orbit) < 1e-9)
                let a = (Double(d.colour) * 90 + 45 + Intro.spin(at: t)) * .pi / 180
                #expect(abs(atan2(d.center.y - Intro.heroCenter.y, d.center.x - Intro.heroCenter.x) - atan2(sin(a), cos(a))) < 1e-9)
            }
            #expect(Intro.spin(at: t) >= last)
            last = Intro.spin(at: t)
        }
        #expect(Intro.spin(at: 0) == Intro.spinFrom && Intro.spin(at: Intro.Beat.spin.upperBound) == 0)
        #expect(Intro.Beat.spin.upperBound < Intro.Beat.settle.lowerBound, "the mark is still before it moves to the cover")
        // The curl takes them over.
        #expect(Intro.dots(at: Intro.Beat.curl.upperBound).isEmpty)
    }

    @Test func logoSettlesOntoTheCover() {
        #expect(Intro.mark(at: Intro.Beat.curl.lowerBound - 0.01) == nil)
        #expect(Intro.mark(at: Intro.Beat.curl.lowerBound)?.opacity == 0)
        let hero = Intro.mark(at: Intro.Beat.settle.lowerBound)!
        #expect(hero.opacity == 1)
        #expect(hero.rect.midX == Intro.heroCenter.x && hero.rect.midY == Intro.heroCenter.y)
        #expect(abs(hero.rect.width - Intro.heroSize) < 1e-9)
        #expect(Intro.mark(at: Intro.Beat.settle.upperBound)?.rect == Intro.coverMark)
        #expect(Intro.frame(at: Intro.length - 0.01).cover.mark == 0 && Intro.frame(at: Intro.length - 0.01).mark != nil)
        #expect(Intro.frame(at: Intro.length).cover.mark == 1 && Intro.frame(at: Intro.length).mark == nil)
    }

    @Test(.bug(id: "bug-1877"))
    func theCoversWordsComeInAfterTheMarkLandsAndItEndsByItself() {
        let landing = Intro.frame(at: Intro.Beat.stageOut.lowerBound)
        #expect(landing.cover.title == 0 && landing.cover.body == 0 && landing.cover.button == 0 && landing.stage == 1)
        // Title, then words, then the button.
        let mid = Intro.frame(at: 4.6)
        #expect(mid.cover.title > mid.cover.body && mid.cover.body > mid.cover.button)
        #expect(!Intro.frame(at: Intro.length - 0.01).ended)
        let end = Intro.frame(at: Intro.length)
        #expect(end.ended && end.cover == .shown && end.stage == 0 && end.dots.isEmpty && end.show == 0)
        #expect(Intro.length < 5.5, "a short intro: Dia's runs 17.5 s")
        // Nothing jumps back: the cover only comes in, the stage only goes.
        var last = Intro.frame(at: 0)
        for t in stride(from: 0.0, through: Intro.length, by: 0.05) {
            let f = Intro.frame(at: t)
            #expect((0...1).contains(f.stage))
            #expect(f.cover.title >= last.cover.title && f.cover.body >= last.cover.body && f.cover.button >= last.cover.button)
            #expect(f.stage <= last.stage)
            last = f
        }
    }

    @Test(.bug(id: "bug-1877"))
    func escapeFadesTheShowAndBringsTheCoverInAtOnce() {
        #expect(Intro.frame(at: 1.0, skippedAt: 1.0) == Intro.frame(at: 1.0))
        let mid = Intro.frame(at: 1.0 + Intro.skipFade / 2, skippedAt: 1.0)
        #expect(abs(mid.show - 0.5) < 1e-9 && abs(mid.cover.title - 0.5) < 1e-9 && abs(mid.cover.mark - 0.5) < 1e-9)
        #expect(mid.dots == Intro.dots(at: 1.0), "the show holds still as it fades")
        let done = Intro.frame(at: 1.0 + Intro.skipFade, skippedAt: 1.0)
        #expect(done.ended && done.cover == .shown && done.mark == nil && done.dots.isEmpty)
        // Not skipped, or skipped once it has ended: the show's own frames.
        #expect(Intro.frame(at: 5, skippedAt: nil) == Intro.frame(at: 5))
        #expect(Intro.frame(at: 8, skippedAt: 8) == Intro.frame(at: 8))
    }

    @Test func everyFadeIsEaseInEaseOut() {
        #expect(Intro.ease(0) == 0 && Intro.ease(1) == 1 && Intro.ease(0.5) == 0.5)
        #expect(Intro.ease(0.1) < 0.1 && Intro.ease(0.9) > 0.9)
    }
}
