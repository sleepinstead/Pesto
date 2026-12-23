import CoreGraphics
import Foundation
import PestoCore
import Testing

struct FirstLaunchTests {
    /// 0.0.1 never showed its welcome: a new data folder started from `AppSettings()`, which says it was seen.
    @Test(.bug(id: "bug-2261"))
    func aNewInstallShowsTheWelcomeUntilItIsDone() throws {
        var s = FirstLaunch.settings()
        #expect(FirstLaunch.showsWelcome(s, tabs: 0))
        // Quit on the way: the next launch reads this back and shows it again.
        s = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(FirstLaunch.showsWelcome(s, tabs: 0))
        s.hasSeenImportPrompt = true
        #expect(!FirstLaunch.showsWelcome(s, tabs: 0))
    }

    @Test func nobodyWhoUsesPestoAlreadySeesIt() throws {
        #expect(!FirstLaunch.showsWelcome(FirstLaunch.settings(), tabs: 3), "a sidebar with tabs whose settings.json is gone")
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(!FirstLaunch.showsWelcome(old, tabs: 0), "a settings.json from before the welcome was kept in it")
    }

    /// One clicked in Mail while the welcome was up brought up the browser window, with every command in it off.
    @Test(.bug(id: "bug-2262"))
    func aLinkFromAnotherAppWaitsForTheWelcome() {
        #expect(FirstLaunch.holds(link: "https://example.com/", welcoming: true))
        #expect(FirstLaunch.holds(link: "file:///Users/me/a.html", welcoming: true))
        #expect(!FirstLaunch.holds(link: "pesto://settings", welcoming: true))
        #expect(!FirstLaunch.holds(link: "https://example.com/", welcoming: false))
    }

    @Test func nothingElseDiffersInANewInstall() {
        var s = FirstLaunch.settings()
        s.hasSeenImportPrompt = true
        #expect(s == AppSettings())
    }
}

struct ImportFlowTests {
    private func pages(_ mode: ImportMode, pins: Bool = true) -> [ImportPage] {
        Array(sequence(first: ImportPage.first(mode)) { $0 == .pick ? .running : $0.next(mode, offersPins: pins) })
    }

    @Test func theFirstLaunchGoesFromWelcomeToLook() {
        #expect(pages(.firstLaunch) == [.welcome, .setup, .pick, .running, .pins, .look])
        #expect(pages(.welcomeAgain) == pages(.firstLaunch))
        #expect(pages(.firstLaunch, pins: false) == [.welcome, .setup, .pick, .running, .look], "enough favorites came over")
        #expect(pages(.importing) == [.pick, .running])
    }

    @Test func skippingTheImportGoesOnWithTheWelcome() {
        #expect(ImportPage.pick.next(.firstLaunch, offersPins: true) == .pins)
        #expect(ImportPage.pick.next(.importing, offersPins: true) == nil)
        #expect(ImportMode.firstLaunch.endTitle(needsRestart: true) == "Start Browsing" && ImportMode.welcomeAgain.endTitle(needsRestart: false) == "Start Browsing")
        #expect(ImportMode.welcomeAgain.endTitle(needsRestart: true) == "Restart Pesto", "the pages that are open start again")
        #expect(ImportMode.firstLaunch.leaveTitle == "Skip" && ImportMode.importing.leaveTitle == "Cancel")
    }

    @Test func onlyTheFirstLaunchCannotBeClosedAndNoImportUnderWay() {
        for page in ImportPage.allCases {
            #expect(!page.closes(.firstLaunch, running: false))
            #expect(page.closes(.importing, running: false) && page.closes(.welcomeAgain, running: false))
            #expect(!page.closes(.importing, running: true))
        }
    }

    /// Show Welcome in a Pesto that is in use must not take an empty space away.
    @Test func onlyANewInstallsEmptySpaceIsReplaced() {
        #expect(ImportMode.firstLaunch.replacesEmptySpaces)
        #expect(!ImportMode.welcomeAgain.replacesEmptySpaces && !ImportMode.importing.replacesEmptySpaces)
    }

    @Test func theCardIsInTheMiddleAndFitsASmallWindow() {
        #expect(ImportPlacement(window: CGSize(width: 1440, height: 900)).card == CGRect(x: 360, y: 230, width: 720, height: 440))
        #expect(ImportPlacement(window: CGSize(width: 640, height: 420)).card == CGRect(x: 24, y: 24, width: 592, height: 372))
        #expect(ImportPlacement(window: .zero).card.size == .zero)
    }

    // MARK: What comes over

    private var arc: ImportOffer {
        var o = ImportOffer(browser: "Arc")
        o.spaces = .init(picked: 4, all: 4)
        o.favorites = 12
        o.archive = 126
        o.hasSettings = true
        o.passwords = .keychain(.init(picked: 1, all: 1))
        o.extensions = .init(picked: 5, all: 6)
        return o
    }

    @Test func aRowForEachThingTheBrowserHas() {
        #expect(arc.rows.map(\.part) == [.spaces, .favorites, .archive, .passwords, .extensions, .settings])
        #expect(arc.rows.map(\.value) == ["All 4", "12", "126", "", "5 of 6", ""])
        #expect(arc.rows[3].detail == "macOS asks for your password")
        #expect(arc.chosen == arc.rows.map(\.part))
        #expect(ImportOffer(browser: "Chrome").rows.isEmpty && ImportOffer(browser: "Chrome").chosen.isEmpty)
    }

    @Test func whatIsOffStaysBehind() {
        var o = arc
        o.off = [.favorites, .settings]
        o.spaces.picked = 0
        o.passwords = .keychain(.init(picked: 0, all: 1))
        #expect(o.chosen == [.archive, .extensions])
        #expect(o.rows[0].value == "None" && o.rows[1].control == .toggle(false))
        o.off.insert(.archive)
        o.extensions.picked = 0
        #expect(o.chosen.isEmpty, "Import is off")
    }

    @Test func severalProfilesAreChosenFromAList() {
        var o = arc
        o.passwords = .keychain(.init(picked: 2, all: 3))
        #expect(o.rows[3].control == .choose && o.rows[3].value == "2 of 3" && o.chosen.contains(.passwords))
        o.passwords = .keychain(.init(picked: 0, all: 3))
        #expect(!o.chosen.contains(.passwords))
    }

    @Test func firefoxPasswordsWaitForTheirFile() {
        var o = ImportOffer(browser: "Firefox")
        o.spaces = .init(picked: 1, all: 1)
        o.passwords = .file(count: nil, name: "")
        #expect(o.rows.map(\.value) == ["1", ""] && o.rows[1].control == .file(false) && o.rows[1].detail == "Export them from Firefox first")
        #expect(o.chosen == [.spaces])
        o.passwords = .file(count: 142, name: "logins.csv")
        #expect(o.rows[1] == ImportRow(part: .passwords, detail: "logins.csv", value: "142", control: .file(true)))
        #expect(o.chosen == [.spaces, .passwords])
    }

    /// Dia encrypts its sidebar: nothing is known of it before the password, so nothing is counted.
    @Test func aLockedSidebarIsOneRow() {
        var o = ImportOffer(browser: "Dia")
        o.lockedSidebar = true
        o.favorites = 8
        o.passwords = .keychain(.init(picked: 1, all: 1))
        #expect(o.rows.map(\.part) == [.spaces, .passwords])
        #expect(o.rows[0] == ImportRow(part: .spaces, detail: "macOS asks for your password", control: .toggle(true)))
        o.lockedSidebar = false
        #expect(o.chosen == [.passwords])
    }

    @Test func aFileSaysWhatItHolds() {
        #expect(ImportOffer.fileWords(bookmarks: 214, passwords: 142) == "214 bookmarks and 142 passwords")
        #expect(ImportOffer.fileWords(bookmarks: 1, passwords: 0) == "1 bookmark")
        #expect(ImportOffer.fileWords(bookmarks: 0, passwords: 0) == "Nothing to bring over")
    }

    // MARK: While it comes over

    private func run(_ mode: ImportMode = .importing, _ parts: [ImportPart] = [.spaces, .passwords, .extensions]) -> ImportRun {
        ImportRun(browser: "Arc", mode: mode, parts: parts)
    }
    private func all(_ run: ImportRun, _ state: ImportStep.State = .done) -> ImportRun {
        var run = run
        for i in run.steps.indices { run.steps[i].state = state }
        return run
    }

    @Test func theLineFillsAndNeverGoesBack() {
        var r = run()
        var last = r.progress
        #expect(last == 0)
        for i in r.steps.indices {
            for state in [ImportStep.State.working, .done] {
                r.steps[i].state = state
                #expect(r.progress > last)
                last = r.progress
            }
        }
        #expect(last == 1)
        #expect(r.title == "Importing from Arc" && r.leave?.action == .cancel && r.main == nil)
    }

    @Test func passwordsAndExtensionsNeedARestart() {
        var r = all(run())
        r.needsRestart = true
        r.finish()
        #expect(r.title == "Arc is now in Pesto" && r.detail == "Restart once to finish.")
        #expect(r.leave?.title == "Later" && r.main?.title == "Restart Pesto")
        // The welcome has more pages: it restarts at its end.
        var w = all(run(.firstLaunch))
        w.needsRestart = true
        w.finish()
        #expect(w.detail == "Everything came over." && w.leave == nil && w.main?.title == "Continue")
    }

    @Test func withoutARestartItIsDone() {
        var r = all(run(.importing, [.spaces]))
        r.finish()
        #expect(r.detail == "Everything came over." && r.leave == nil && r.main?.title == "Done" && r.progress == 1)
        var b = all(ImportRun(browser: "Bookmarks File", mode: .importing, parts: [.bookmarks]))
        #expect(b.title == "Importing your bookmarks")
        b.finish()
        #expect(b.title == "Your bookmarks are in Pesto")
    }

    @Test func passwordsThatStayLockedCanBeTriedAgainOrSkipped() {
        var r = all(run())
        r[.passwords]?.state = .failed("Not unlocked")
        r.finish()
        #expect(r.title == "Passwords didn’t come over" && r.detail == "Everything else is in Pesto.")
        #expect(r.leave?.action == .skip && r.main?.action == .retry)
        var again = r
        again.retry()
        #expect(again.isRunning && again[.passwords]?.state == .waiting && again[.spaces]?.state == .done)
        r.skipFailed()
        #expect(r.failed == nil && r.title == "Arc is now in Pesto" && r.detail == "The rest stayed behind." && r.main?.action == .done)
    }

    @Test func aLockedDiaBringsNothingUntilItIsUnlocked() {
        var r = ImportRun(browser: "Dia", mode: .importing, parts: [.spaces, .passwords])
        r[.spaces]?.state = .failed("Not unlocked")
        r[.passwords]?.state = .failed("Not unlocked")
        r.finish()
        #expect(r.title == "Spaces didn’t come over" && r.detail == "Nothing has come over yet." && r.main?.action == .retry)
        r.retry()
        r.add([.favorites, .archive, .passwords])
        #expect(r.steps.map(\.part) == [.spaces, .favorites, .archive, .passwords] && r.steps.allSatisfy { $0.state == .waiting })
    }

    @Test func extensionsThatFailAreNamedAndHoldNothingUp() {
        var r = all(run())
        r[.extensions]?.state = .failed("4 of 6")
        r.missingExtensions = ["Grammar", "Translate"]
        r.needsRestart = true
        r.finish()
        #expect(r.failed == nil && r.detail == "Grammar and 1 more couldn’t be copied." && r.main?.action == .restart)
    }

    @Test func cancelKeepsWhatIsInAndSaysSo() {
        var early = run()
        early[.spaces]?.state = .unlocking
        let stopped = early.stop()
        #expect(!stopped, "nothing is in Pesto: back to the list")
        var r = run()
        r[.spaces]?.state = .done
        r[.passwords]?.state = .unlocking
        let kept = r.stop()
        #expect(kept && r.isOver && r[.passwords]?.state == .waiting && r.title == "Import stopped" && r.detail == "What came over stays in Pesto." && r.main?.action == .done)
    }

    @Test func aRowSaysHowMuchCameAndWhatStayed() {
        #expect(ImportStep(.spaces, state: .done, count: 4).value == "4")
        #expect(ImportStep(.passwords, state: .unlocking).value == "Waiting for password")
        #expect(ImportStep(.passwords, state: .failed("Not unlocked")).value == "Not unlocked")
        #expect(ImportStep(.settings, state: .done).value == "" && ImportStep(.archive, count: 9).value == "")
        let skip = ImportSkip(title: "A", url: "blob:x", reason: .onlyInItsBrowser)
        let spaces = ImportStep(.spaces, state: .done, count: 4, report: ImportReport(.tabs, copied: 40, skipped: [skip, skip]))
        #expect(spaces.hasLeftOut && spaces.value == "4, 2 left out")
        let favorites = ImportStep(.favorites, state: .done, count: 11, report: ImportReport(.favorites, copied: 11, skipped: [skip]))
        #expect(favorites.value == "11 of 12")
        #expect(!ImportStep(.favorites, state: .done, count: 11, report: ImportReport(.favorites, copied: 11)).hasLeftOut)
    }
}
