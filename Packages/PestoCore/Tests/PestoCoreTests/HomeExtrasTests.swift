import Foundation
import Testing
@testable import PestoCore

/// 5 Dec 2026: the home page's extras, each switched on and off from the page to try combinations.
struct HomeExtrasTests {
    /// The page starts as it was before it had switches for them: the mark, the New Note tile and the tips on, the
    /// greeting, the clock and the sites off. Each switch moves its own and no other.
    @Test func theGreetingTheClockAndTheSitesStartOff() {
        let c = HomePageChoices()
        #expect(HomeExtra.allCases.filter(c.shows) == [.logo, .note, .tips])
        for e in HomeExtra.allCases {
            var d = c
            d.set(e, !c.shows(e))
            #expect(HomeExtra.allCases.filter { d.shows($0) != c.shows($0) } == [e])
        }
        #expect(Set(HomeExtra.allCases.map(\.title)).count == HomeExtra.allCases.count)
    }

    /// An incognito window has no sites or notes, and the New Note tile no switch while the sites have its place.
    @Test func onlySwitchesThatDoSomethingAreOffered() {
        var c = HomePageChoices()
        #expect(c.offered(isPrivate: false) == HomeExtra.allCases)
        #expect(c.offered(isPrivate: true) == [.logo, .clock, .greeting, .tips])
        c.sites = true
        #expect(c.offered(isPrivate: false).contains(.note))
        c.add(FrequentSites.Site(host: "figma.com", url: "https://figma.com/", title: "Figma"))
        #expect(!c.offered(isPrivate: false).contains(.note))
    }

    /// Over the search from the bottom up: the name, the greeting, the clock. Without the mark they come down to the search;
    /// a short card loses the clock first and never cuts one off.
    @Test func whatStandsOverTheSearchFitsOrGoes() throws {
        let full = HomeHeader.tops(barTop: 281, logo: true, name: 16, greeting: 31, clock: 62)
        let name = try #require(full.name), greeting = try #require(full.greeting), clock = try #require(full.clock)
        #expect(name + 16 <= 281 - HomeMark.gapToBar - HomeMark.height)
        #expect(greeting + 31 <= name && clock + 62 <= greeting && clock >= 8)
        let bare = HomeHeader.tops(barTop: 281, logo: false, name: 16, greeting: 31, clock: 62)
        #expect(bare.name! > name && bare.name! + 16 < 281)
        let short = HomeHeader.tops(barTop: 180, logo: true, name: 16, greeting: 31, clock: 62)
        #expect(short.greeting != nil && short.clock == nil)
        let tiny = HomeHeader.tops(barTop: 139, logo: true, name: 16, greeting: 31, clock: 0)
        #expect(tiny.greeting == nil && tiny.name == nil)
        #expect(HomeHeader.tops(barTop: 281, logo: true, name: 0, greeting: 0, clock: 62).clock != nil)
    }

    /// The time as the Mac's region writes it, and the wait for the next minute, whole at the minute itself.
    @Test func theClockTurnsWithTheMinute() throws {
        let at = Date(timeIntervalSince1970: 1_800_018_000 + 45), utc = try #require(TimeZone(identifier: "UTC"))
        #expect(HomeClock.text(at, locale: Locale(identifier: "en_GB"), timeZone: utc) == "13:00")
        #expect(HomeClock.text(at, locale: Locale(identifier: "en_US"), timeZone: utc).hasPrefix("1:00"))
        #expect(HomeClock.untilNextMinute(at) == 15)
        #expect(HomeClock.untilNextMinute(at.addingTimeInterval(15)) == 60)
    }

    /// Dia's search box, 652 wide with a 19 pt corner, in one row: the field and its arrow, the arrow's middle on the
    /// field's. The suggestions grow it by their own height, their margins included.
    @Test func theSearchBoxIsOneRow() {
        #expect(RiseLayout.barRadius == 19)
        #expect(RiseLayout.barHeight(list: 0) == 61)
        #expect(abs(RiseLayout.barHeight / 2 - RiseLayout.fieldRow / 2) < 0.5)
        let list = CommandBarLayout.height(rows: 5, field: 0)
        #expect(RiseLayout.barHeight(list: list) == RiseLayout.fieldRow + list)
    }

    /// Dia's tiles: the sticker's middle 68 pt under the box and the name's 116 pt under. The sites take their place.
    @Test func theNoteTileSitsUnderTheBoxUnlessSitesDo() throws {
        let bar = RiseLayout.barFrame(cardWidth: 1000, cardHeight: 800)
        let tile = try #require(RiseLayout.noteTile(cardWidth: 1000, cardHeight: 800, sites: 0))
        #expect(tile.minY + 35 == bar.maxY + 68)
        #expect(abs(tile.midX - bar.midX) <= 1)
        #expect(RiseLayout.noteTile(cardWidth: 1000, cardHeight: 800, sites: 1) == nil)
        #expect(RiseLayout.noteTile(cardWidth: 1000, cardHeight: 330, sites: 0) == nil)
    }

    /// The mark is the app icon's arch: within its box, wider than tall, the same on both sides, hollow between its feet.
    @Test func theMarkIsTheIconsArch() {
        let r = CGRect(x: 0, y: 0, width: HomeMark.width, height: HomeMark.height)
        let arch = HomeMark.arch(in: r)
        #expect(r.insetBy(dx: -0.5, dy: -0.5).contains(arch.boundingBoxOfPath))
        #expect(arch.boundingBoxOfPath.width > 80 && arch.boundingBoxOfPath.height > 61)
        #expect(arch.contains(CGPoint(x: r.midX, y: 20)))
        #expect(!arch.contains(CGPoint(x: r.midX, y: 58)))
        for p in [CGPoint(x: 9, y: 55), CGPoint(x: 22, y: 30), CGPoint(x: 5, y: 20)] {
            #expect(arch.contains(p) == arch.contains(CGPoint(x: r.width - p.x, y: p.y)))
        }
        #expect(RiseLayout.markAboveBar > HomeMark.height + HomeMark.gapToBar)
    }

    /// settings.json without "homePage", or with only some of it, loads the rest as the defaults, and what's stored
    /// comes back as it was.
    @Test func theChoicesLoadWithDefaultsForWhatIsMissingAndRoundTrip() throws {
        let none = try JSONDecoder().decode(HomePageChoices.self, from: Data("{}".utf8))
        #expect(none == HomePageChoices())
        // Switches an older version wrote (whatsNew, tip, defaultBrowser, iPhoneTabs) are passed over.
        let some = try JSONDecoder().decode(HomePageChoices.self, from: Data(#"{"greeting": true, "whatsNew": "nonsense", "tip": false, "defaultBrowser": false, "iPhoneTabs": true}"#.utf8))
        #expect(some.greeting && !some.sites && some.shortcutTips && some.logo && some.note)
        let off = try JSONDecoder().decode(HomePageChoices.self, from: Data(#"{"logo": false, "clock": true, "note": false, "shortcutTips": false}"#.utf8))
        #expect(HomeExtra.allCases.filter(off.shows) == [.clock])
        var c = HomePageChoices()
        c.add(FrequentSites.Site(host: "figma.com", url: "https://figma.com/", title: "Figma"))
        c.defaultBrowserTrial = DefaultBrowserTrial(started: Date(timeIntervalSince1970: 1_800_000_000), previousApp: "/Applications/Safari.app")
        c.defaultBrowserSnoozedUntil = Date(timeIntervalSince1970: 1_800_100_000)
        let back = try JSONDecoder().decode(HomePageChoices.self, from: JSONEncoder().encode(c))
        #expect(back == c)
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(settings.homePage == HomePageChoices())
    }

    /// Review, 11 Dec 2026: one hand-edited or damaged site in settings.json drops only that one, not every card.
    @Test func aBadAddedSiteLosesOnlyItself() throws {
        let json = #"{"pinnedSites": [{"host": "a.com", "url": "https://a.com/", "title": "A"}, {"host": "b.com"}, 7, {"host": "c.com", "url": "https://c.com/", "title": "C"}]}"#
        let c = try JSONDecoder().decode(HomePageChoices.self, from: Data(json.utf8))
        #expect(c.pinnedSites.map(\.host) == ["a.com", "c.com"])
        let notAList = try JSONDecoder().decode(HomePageChoices.self, from: Data(#"{"pinnedSites": "x"}"#.utf8))
        #expect(notAList.pinnedSites.isEmpty)
    }

    /// Review, 11 Dec 2026: the row shows eight at most, so Add Website… stops at eight rather than saving a ninth that
    /// never shows; a site already there can still be added again (it moves to the end).
    @Test func addingStopsAtEight() {
        func s(_ h: String) -> FrequentSites.Site { .init(host: h, url: "https://\(h)/", title: h) }
        var c = HomePageChoices()
        for i in 0..<FrequentSites.limit { #expect(c.canAdd(s("s\(i)"))); c.add(s("s\(i)")) }
        #expect(!c.canAdd(s("ninth")))
        c.add(s("ninth"))
        #expect(c.pinnedSites.count == FrequentSites.limit && !c.pinnedSites.contains(s("ninth")))
        #expect(c.canAdd(s("s0")))
        c.add(s("s0"))
        #expect(c.pinnedSites.last == s("s0") && c.pinnedSites.count == FrequentSites.limit)
    }

    /// Review, 11 Dec 2026: Set Pesto as Default ends a week's try left from before, so the page never asks "You've had Pesto
    /// as your default browser for a week" right after it, and the bar's snooze goes too.
    @Test func settingPestoAsDefaultEndsAnOldTry() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var c = HomePageChoices()
        c.defaultBrowserTrial = DefaultBrowserTrial(started: start, previousApp: "/Applications/Safari.app")
        c.defaultBrowserSnoozedUntil = start
        let later = start.addingTimeInterval(9 * 86_400)
        #expect(HomeDefaultBrowser.bar(isDefault: true, snoozedUntil: nil, trial: c.defaultBrowserTrial, previousName: "Safari", now: later)
                == .trialEnded(previous: "Safari"))
        c.chosePestoAsDefault()
        #expect(c.defaultBrowserTrial == nil && c.defaultBrowserSnoozedUntil == nil)
        #expect(HomeDefaultBrowser.bar(isDefault: true, snoozedUntil: nil, trial: c.defaultBrowserTrial, previousName: "Safari", now: later) == .none)
    }

    /// Add Website… (right-click the page): what's typed becomes a card at the end of the row, and the row turns on.
    @Test func aTypedWebsiteBecomesACardAndTurnsTheRowOn() {
        let figma = HomePage.site(typed: " figma.com ")
        #expect(figma == FrequentSites.Site(host: "figma.com", url: "https://figma.com/", title: "Figma"))
        // The page as typed, and the name given (11 Dec 2026: a card can open a page, not only a front page).
        #expect(HomePage.site(typed: "http://www.example.org/page?x=1") == FrequentSites.Site(host: "example.org", url: "http://www.example.org/page?x=1", title: "Example"))
        #expect(HomePage.site(typed: "GitHub.com/example/pesto", name: " Pesto repo ")
            == FrequentSites.Site(host: "github.com", url: "https://github.com/example/pesto", title: "Pesto repo"))
        #expect(HomePage.site(typed: "") == nil)
        #expect(HomePage.site(typed: "not a site") == nil)
        #expect(HomePage.site(typed: "word") == nil)
        #expect(HomePage.site(typed: "ftp://files.example.com") == nil)
        var c = HomePageChoices()
        #expect(!c.sites)
        c.add(figma!)
        c.add(FrequentSites.Site(host: "github.com", url: "https://github.com/", title: "GitHub"))
        c.add(figma!)
        #expect(c.sites && c.pinnedSites.map(\.host) == ["github.com", "figma.com"])
    }

    /// A card's right-click (10 Dec 2026): Edit… changes its address and name where it sits, Remove keeps it
    /// away, Move Left and Move Right step it along the row.
    @Test func aCardIsEditedInPlaceRemovedAndMoved() {
        let alpha = FrequentSites.Site(host: "alpha.example", url: "https://alpha.example/", title: "Alpha")
        let mail = FrequentSites.Site(host: "mail.example", url: "https://mail.example/inbox", title: "Mail")
        let beta = FrequentSites.Site(host: "beta.example", url: "https://beta.example/", title: "Beta")
        // A visited card edited to another site: pinned in its place, the old host hidden, the row's order kept.
        var e = HomeSites.edit(alpha, to: mail, row: ["beta.example", "alpha.example", "gamma.example"], pinned: [beta], hidden: ["mail.example"])
        #expect(e.pinned == [beta, mail])
        #expect(e.order == ["beta.example", "mail.example", "gamma.example"])
        #expect(e.hidden == ["alpha.example"])
        #expect(HomeSites.arrange(top: [alpha, beta], pinned: e.pinned, hidden: e.hidden, order: e.order).map(\.host) == ["beta.example", "mail.example"])
        // A pinned card renamed: the same pin, its name changed, nothing hidden.
        let renamed = FrequentSites.Site(host: "beta.example", url: "https://beta.example/", title: "B")
        e = HomeSites.edit(beta, to: renamed, row: ["beta.example"], pinned: [beta, mail], hidden: [])
        #expect(e.pinned == [renamed, mail] && e.order == ["beta.example"] && e.hidden.isEmpty)
        // Edited to a site already on the row: one card for it, where the edited one was.
        e = HomeSites.edit(alpha, to: beta, row: ["beta.example", "alpha.example"], pinned: [beta], hidden: [])
        #expect(e.pinned == [beta] && e.order == ["beta.example"] && e.hidden == ["alpha.example"])
        let r = HomeSites.remove(mail, pinned: [beta, mail], hidden: ["x.example"])
        #expect(r.pinned == [beta] && r.hidden == ["x.example", "mail.example"])
        #expect(HomeSites.move("b", by: 1, in: ["a", "b", "c"]) == ["a", "c", "b"])
        #expect(HomeSites.move("b", by: -1, in: ["a", "b", "c"]) == ["b", "a", "c"])
        #expect(HomeSites.move("c", by: 1, in: ["a", "b", "c"]) == nil)
        #expect(HomeSites.move("a", by: -1, in: ["a", "b", "c"]) == nil)
    }

    /// The Default Browser bar (after Dia's, 10 Dec 2026): it asks while another browser has the links, until its
    /// × or its switch puts it away; a week's try runs quietly, then asks whether to keep Pesto or switch back.
    @Test func theDefaultBrowserBarAsksTriesForAWeekThenAsksToKeepIt() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func bar(_ isDefault: Bool, snoozedUntil: Date? = nil, trial: DefaultBrowserTrial? = nil, at t: Date = now) -> HomeDefaultBrowser.Bar {
            HomeDefaultBrowser.bar(isDefault: isDefault, snoozedUntil: snoozedUntil, trial: trial, previousName: "Google Chrome", now: t)
        }
        #expect(bar(false) == .ask)
        #expect(bar(true) == .none)
        // Its × keeps it away for a week, then it asks again: it can't be switched off (10 Dec 2026).
        let snoozed = HomeDefaultBrowser.snooze(from: now)
        #expect(bar(false, snoozedUntil: snoozed, at: now.addingTimeInterval(6 * 86400)) == .none)
        #expect(bar(false, snoozedUntil: snoozed, at: now.addingTimeInterval(7 * 86400)) == .ask)
        let trial = DefaultBrowserTrial(started: now, previousApp: "/Applications/Google Chrome.app")
        #expect(bar(true, trial: trial, at: now.addingTimeInterval(6 * 86400)) == .none)
        #expect(bar(true, trial: trial, at: now.addingTimeInterval(7 * 86400)) == .trialEnded(previous: "Google Chrome"))
        // Another browser took the links back during the week: the bar asks again as before.
        #expect(bar(false, trial: trial, at: now.addingTimeInterval(86400)) == .ask)
        #expect(HomeDefaultBrowser.switchBackLabel(previous: "Google Chrome") == "Switch Back to Chrome")
        #expect(HomeDefaultBrowser.switchBackLabel(previous: "Brave Browser") == "Switch Back to Brave")
        #expect(HomeDefaultBrowser.switchBackLabel(previous: nil) == "Switch Back")
    }

    @Test func theGreetingFollowsTheHour() {
        #expect(HomeGreeting.text(hour: 4) == "Good night")
        #expect(HomeGreeting.text(hour: 5) == "Good morning")
        #expect(HomeGreeting.text(hour: 13) == "Good afternoon")
        #expect(HomeGreeting.text(hour: 18) == "Good evening")
        #expect(HomeGreeting.text(hour: 23) == "Good night")
    }

    @Test func aDraggedRowKeepsItsOrderAheadOfNewSitesAndSkipsOnesThatWent() {
        func site(_ h: String) -> FrequentSites.Site { .init(host: h, url: "https://\(h)/", title: h) }
        let top = ["a", "b", "c", "d"].map(site)
        // No order: the pins first, then the most visited.
        #expect(HomeSites.arrange(top: top, pinned: [site("p")], hidden: []).map(\.host) == ["p", "a", "b", "c", "d"])
        // Dragged into c, p, a: those first in that order, then the others as they rank; a host that went is skipped.
        #expect(HomeSites.arrange(top: top, pinned: [site("p")], hidden: [], order: ["c", "gone", "p", "a"]).map(\.host)
                == ["c", "p", "a", "b", "d"])
        // Hidden stays hidden whatever the order, and the limit still holds.
        #expect(HomeSites.arrange(top: top, pinned: [], hidden: ["c"], order: ["c", "d"], limit: 3).map(\.host) == ["d", "a", "b"])
    }

    @Test func aDraggedCardLandsInTheNearestSlotAndTheOthersCloseUp() {
        let slots = (0..<4).map { CGRect(x: CGFloat($0) * 92, y: 0, width: 84, height: 86) }
        #expect(HomeSites.dropIndex(x: -50, slots: slots) == 0)
        #expect(HomeSites.dropIndex(x: 92 + 42 + 40, slots: slots) == 1)
        #expect(HomeSites.dropIndex(x: 2 * 92 + 42 - 20, slots: slots) == 2)
        #expect(HomeSites.dropIndex(x: 10_000, slots: slots) == 3)
        #expect(HomeSites.dropIndex(x: 10, slots: []) == 0)
        #expect(HomeSites.moving(["a", "b", "c", "d"], from: 0, to: 2) == ["b", "c", "a", "d"])
        #expect(HomeSites.moving(["a", "b", "c", "d"], from: 3, to: 0) == ["d", "a", "b", "c"])
        #expect(HomeSites.moving(["a", "b"], from: 0, to: 9) == ["b", "a"])
        #expect(HomeSites.moving(["a", "b"], from: 5, to: 0) == ["a", "b"])
    }

    @Test func extrasStackUnderTheSitesAndStopWhereTheyNoLongerFit() {
        let tops = RiseLayout.stack(heights: [20, 60, 40, 20], top: 100, bottom: 200, gap: 10)
        #expect(tops == [100, 130, nil, nil])
        #expect(RiseLayout.stack(heights: [20], top: 100, bottom: 110) == [nil])
    }
}

struct HomeExtrasContentTests {
    /// The tip's shortcut comes as key caps (10 Dec 2026: keycaps like the tooltips').
    @Test func theTipTurnsOverOnlyThoseWithAShortcut() {
        let keys: (String) -> [String]? = { ["copyURL": ["⇧", "⌘", "C"], "toggleSidebar": ["⌘", "S"]][$0] }
        let first = HomeTips.tip(0, keys: keys)
        #expect(first?.keys == ["⌘", "S"] && first?.text == "shows or hides the sidebar")
        #expect(HomeTips.tip(1, keys: keys)?.keys == ["⇧", "⌘", "C"])
        #expect(HomeTips.tip(2, keys: keys)?.keys == ["⌘", "S"])
        #expect(HomeTips.tip(-1, keys: keys)?.keys == ["⇧", "⌘", "C"])
        #expect(HomeTips.tip(0, keys: { (_: String) -> [String]? in nil }) == nil)
    }

    /// The owner's list (10 Dec 2026): Hide Sidebar first, and no split view, recent tab, capture or meeting tips.
    @Test func theTipsStartWithTheSidebarAndLeaveOutFour() {
        #expect(HomeTips.all.first?.action == "toggleSidebar")
        #expect(HomeTips.tip(0, keys: { _ in "⌘S" })?.text == "shows or hides the sidebar")
        let actions = Set(HomeTips.all.map(\.action))
        #expect(actions.isDisjoint(with: ["addSplitView", "recentTab", "capturePage", "joinNextMeeting"]))
        #expect(HomeTips.all.map(\.action) == ["toggleSidebar", "newLittleWindow", "reopenClosedTab", "copyURL", "nextSpace", "pinTab",
                                                "pasteAndGo", "pictureInPicture"])
    }

    /// 11 Dec 2026: the row isn't filled up to eight from history. Nothing shows until a site is added, then only
    /// the sites added, in the order they were added or dragged into, however few (siteFrames centres them).
    @Test func theRowHoldsOnlyTheSitesAdded() {
        func s(_ h: String) -> FrequentSites.Site { .init(host: h, url: "https://\(h)/", title: h) }
        #expect(HomeSites.row(added: []).isEmpty)
        #expect(HomeSites.row(added: [s("a"), s("b")]).map(\.host) == ["a", "b"])
        #expect(HomeSites.row(added: [s("a"), s("b"), s("c")], order: ["c", "gone", "a"]).map(\.host) == ["c", "a", "b"])
        // Still no more than eight, the most the row is ever drawn with.
        #expect(HomeSites.row(added: (0..<10).map { s("s\($0)") }).count == FrequentSites.limit)
        let two = RiseLayout.siteFrames(cardWidth: 1000, cardHeight: 800, count: 2)
        #expect(two.count == 2 && abs((two[0].minX + two[1].maxX) / 2 - 500) <= 1)
    }

    @Test func pinnedSitesComeFirstAndTheRowStaysItsLength() {
        func s(_ h: String) -> FrequentSites.Site { .init(host: h, url: "https://\(h)/", title: h) }
        let row = HomeSites.arrange(top: [s("a"), s("b"), s("c")], pinned: [s("c"), s("z"), s("h")], hidden: ["h"], limit: 3)
        #expect(row.map(\.host) == ["c", "z", "a"])
    }

    /// Typing right after ⌘T, the page's entrance brought the note back under the results (bug-2265).
    @Test(.bug(id: "bug-2265"))
    func theResultsCoverWhatIsUnderTheBox() {
        #expect(!RiseLayout.shows(underBox: true, searching: true))
        #expect(RiseLayout.shows(underBox: true, searching: false))
        #expect(RiseLayout.shows(underBox: false, searching: true))
    }
}
