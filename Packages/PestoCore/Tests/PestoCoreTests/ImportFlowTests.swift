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
        Array(sequence(first: ImportPage.first(mode)) { $0.next(mode, offersPins: pins) })
    }

    @Test func theFirstLaunchGoesFromWelcomeToReady() {
        #expect(pages(.firstLaunch) == ImportPage.allCases)
        #expect(pages(.welcomeAgain) == pages(.firstLaunch))
        #expect(pages(.firstLaunch, pins: false) == ImportPage.allCases.filter { $0 != .pins }, "enough favorites came over")
        #expect(pages(.importing) == [.pick], "the import from the menu has its own way on")
        #expect(ImportPage.running.next(.importing, offersPins: true) == nil)
    }

    /// Every page but the first has a way back, and it ends at the first.
    @Test(arguments: [true, false])
    func backGoesTheSameWayButPastTheImportThatIsOver(pins: Bool) {
        let way = Array(sequence(first: ImportPage.ready) { $0.back(offersPins: pins) })
        #expect(way == [.ready, .address, .color] + (pins ? [.pins] : []) + [.setup, .pick, .alone, .privacy, .spaces, .welcome])
        #expect(ImportPage.bring.back(offersPins: pins) == .pick && ImportPage.running.back(offersPins: pins) == .bring)
    }

    @Test func skippingGoesPastTheIntroAndPastTheImport() {
        #expect(ImportPage.allCases.filter(\.isIntro) == [.spaces, .privacy, .alone])
        #expect(ImportPage.afterIntro == .pick && ImportPage.afterImport == .setup)
        #expect(ImportMode.firstLaunch.endTitle(needsRestart: true) == "Start Browsing" && ImportMode.welcomeAgain.endTitle(needsRestart: false) == "Start Browsing")
        #expect(ImportMode.welcomeAgain.endTitle(needsRestart: true) == "Restart Pesto", "the pages that are open start again")
    }

    @Test func aDotForEachStep() {
        for pins in [true, false] {
            let dots = pages(.firstLaunch, pins: pins).compactMap { $0.dot(offersPins: pins) }
            #expect(dots == dots.sorted() && Set(dots) == Set(0..<ImportPage.dots(offersPins: pins)), "none is left out")
        }
        #expect(ImportPage.pick.dot(offersPins: true) == ImportPage.running.dot(offersPins: true), "the import is one step")
        #expect(ImportPage.welcome.dot(offersPins: true) == nil && ImportPage.ready.dot(offersPins: true) == nil)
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

    @Test func theOfferIsOnThreeCards() {
        var o = arc
        #expect(o.cards(tabs: 9).map(\.detail) == ["4 spaces, 9 tabs", "macOS asks first", "5 of 6"] && o.cards(tabs: 9).allSatisfy(\.isOn))
        #expect(o.cards(tabs: 1)[0].detail == "4 spaces, 1 tab")
        o.off = [.favorites, .archive, .settings]
        #expect(o.cards(tabs: 9)[0].isOn, "its spaces still come")
        o.spaces.picked = 0
        o.extensions.picked = 0
        #expect(o.cards(tabs: 0).map(\.isOn) == [false, true, false])
        var dia = ImportOffer(browser: "Dia")
        dia.lockedSidebar = true
        #expect(dia.cards(tabs: 0) == [ImportCard(kind: .spaces, detail: "macOS asks first", isOn: true)])
        var firefox = ImportOffer(browser: "Firefox")
        firefox.passwords = .file(count: nil, name: "")
        #expect(firefox.cards(tabs: 0) == [ImportCard(kind: .passwords, detail: "Choose the exported file", isOn: false)])
        firefox.passwords = .file(count: 3, name: "logins.csv")
        #expect(firefox.cards(tabs: 0) == [ImportCard(kind: .passwords, detail: "logins.csv", isOn: true)])
        #expect(ImportOffer(browser: "Chrome").cards(tabs: 0).isEmpty)
    }

    /// "All 4" opens what a card brings. One with nothing to choose from has no list.
    @Test func aCardSaysHowMuchOfItsListIsPicked() {
        var o = arc
        #expect([ImportCard.Kind.spaces, .passwords, .extensions].map(o.listWords) == ["All 4", nil, "5 of 6"])
        #expect(o.alongside.map(\.part) == [.favorites, .archive, .settings])
        o.passwords = .keychain(.init(picked: 1, all: 2))
        #expect(o.listWords(.passwords) == "1 of 2")
        o.spaces.picked = 0
        #expect(o.listWords(.spaces) == "No spaces", "its favorites still come")
        o.off = [.archive, .settings]
        #expect(o.listWords(.spaces) == "Only Favorites")
        o.off.insert(.favorites)
        #expect(o.listWords(.spaces) == "None")
        var dia = ImportOffer(browser: "Dia")
        dia.lockedSidebar = true
        #expect(dia.listWords(.spaces) == nil)
        var one = ImportOffer(browser: "Chrome")
        one.spaces = .init(picked: 1, all: 1)
        #expect(one.listWords(.spaces) == nil)
    }

    /// There are no rows: the one line says what comes, why it didn't, and what stayed.
    @Test func theLineSaysWhatHappens() {
        var r = ImportRun(browser: "Dia", mode: .firstLaunch, parts: [.spaces, .passwords])
        #expect(r.detail == "Spaces and tabs")
        r[.spaces]?.state = .unlocking
        #expect(r.detail == "macOS asks for your password")
        r[.spaces]?.state = .failed(ImportRun.locked)
        r[.passwords]?.state = .done
        #expect(r.detail == "Passwords and sign-ins", "the last one until it is over")
        var all = ImportRun(browser: "Arc", mode: .importing, parts: [.spaces, .extensions, .settings])
        for part in [ImportPart.spaces, .extensions, .settings] { all[part]?.state = .done }
        #expect(all.detail == "Extensions", "Settings came first, with the spaces")
        r.finish()
        #expect(r.title == "Spaces didn’t come over" && r.detail == "Dia wasn’t unlocked. Everything else is in Pesto.")
        r[.spaces] = ImportStep(.spaces, state: .done, count: 2, report: ImportReport(.tabs, copied: 1, skipped: [ImportSkip(title: "A", url: "arc://a", reason: .notAWebPage)]))
        #expect(r.detail == "One thing stayed behind." && r.leftOut.count == 1)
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
        #expect(r.title == "Arc is now in Pesto" && r.detail == "Restart once to turn on your passwords and extensions.")
        #expect(r.leave?.title == "Later" && r.main?.title == "Restart")
        r[.passwords]?.count = 0
        #expect(r.detail == "Restart once to turn on your extensions.")
        r[.extensions]?.count = 0
        #expect(r.detail == "Restart once to finish.")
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
        r[.passwords]?.state = .failed(ImportRun.locked)
        r.finish()
        #expect(r.title == "Passwords didn’t come over" && r.detail == "Arc wasn’t unlocked. Everything else is in Pesto.")
        #expect(r.leave?.action == .skip && r.main?.action == .retry)
        var again = r
        again.retry()
        #expect(again.isRunning && again[.passwords]?.state == .waiting && again[.spaces]?.state == .done)
        r.skipFailed()
        #expect(r.failed == nil && r.title == "Arc is now in Pesto" && r.detail == "The rest stayed behind." && r.main?.action == .done)
    }

    @Test func aLockedDiaBringsNothingUntilItIsUnlocked() {
        var r = ImportRun(browser: "Dia", mode: .importing, parts: [.spaces, .passwords])
        r[.spaces]?.state = .failed(ImportRun.locked)
        r[.passwords]?.state = .failed(ImportRun.locked)
        r.finish()
        #expect(r.title == "Spaces didn’t come over" && r.detail == "Dia wasn’t unlocked. Nothing has come over yet." && r.main?.action == .retry)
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

    @Test func aFileThatCannotBeReadSaysWhy() {
        var r = run()
        r[.spaces]?.state = .done
        r[.passwords]?.state = .failed("Couldn’t be read")
        r.finish()
        #expect(r.detail == "They couldn’t be read. Everything else is in Pesto.")
    }

    @Test func whatStayedBehindIsListed() {
        let skip = ImportSkip(title: "A", url: "blob:x", reason: .onlyInItsBrowser)
        #expect(ImportStep(.spaces, state: .done, count: 4, report: ImportReport(.tabs, copied: 40, skipped: [skip, skip])).hasLeftOut)
        #expect(!ImportStep(.favorites, state: .done, count: 11, report: ImportReport(.favorites, copied: 11)).hasLeftOut)
    }
}
