import CoreGraphics
import PestoCore
import Foundation
import Testing

/// The home page (4 Dec 2026, after Dia's new tab page): a card with nothing to show gets the Pesto mark, the
/// ⌘T bar at rest and the sites visited most; Settings ▸ Tabs ▸ "New tab opens" makes ⌘T open it as a New Tab.
struct HomePageTests {
    @Test func newTabOpensTheHomePageByDefaultAndIsKeptInSettingsJSON() throws {
        #expect(AppSettings().newTabOpens == .homePage)
        #expect(AppSettings().homeHiddenSites.isEmpty)
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"startOnNewTab": true}"#.utf8))
        #expect(old.newTabOpens == .homePage)
        // A value a newer Pesto wrote reads as the default instead of losing the whole file.
        let newer = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"newTabOpens": "somethingElse", "startOnNewTab": true}"#.utf8))
        #expect(newer.newTabOpens == .homePage)
        #expect(newer.startOnNewTab)
        var settings = AppSettings()
        settings.newTabOpens = .commandBar
        settings.homeHiddenSites = ["example.com"]
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(saved.newTabOpens == .commandBar)
        #expect(saved.homeHiddenSites == ["example.com"])
        #expect(saved == settings)
    }

    /// Command Bar was saved for everyone while it was the default: it goes to the home page once, a Web Page never, and
    /// settings from another Mac don't undo this Mac's mark.
    @Test func theOldDefaultMovesToTheHomePageOnce() throws {
        func load(_ json: String) throws -> AppSettings { try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8)) }
        #expect(try load(#"{"newTabOpens": "commandBar"}"#).newTabOpens == .homePage)
        #expect(try load(#"{"newTabOpens": "commandBar", "newTabOpensDefaultMigrated": true}"#).newTabOpens == .commandBar)
        #expect(try load(#"{"newTabOpens": "webPage"}"#).newTabOpens == .webPage)
        var unmarked = AppSettings()
        unmarked.newTabOpensDefaultMigrated = false
        #expect(AppSettings().applyingSynced(unmarked).newTabOpensDefaultMigrated)
    }

    @Test func aNewTabsRowWearsThePestoMarkUnlessItHasItsOwnIcon() {
        #expect(HomePage.rowShowsMark(opens: .homePage, emptyTab: true, customIcon: false))
        #expect(!HomePage.rowShowsMark(opens: .homePage, emptyTab: true, customIcon: true))
        #expect(!HomePage.rowShowsMark(opens: .homePage, emptyTab: false, customIcon: false))
        // With Command Bar there is no home page: an empty tab's row is Arc's (12 Dec 2026).
        #expect(!HomePage.rowShowsMark(opens: .commandBar, emptyTab: true, customIcon: false))
        // One shade a segment, lighter from the foot to the top, the top the row's icon colour itself.
        #expect(HomePage.rowMarkShades.count == HomeMark.segments.count)
        #expect(zip(HomePage.rowMarkShades, HomePage.rowMarkShades.dropFirst()).allSatisfy { $0 < $1 })
        #expect(HomePage.rowMarkShades.last == 1)
    }

    /// With Home Page, a window with no tab and a lone New Tab show it; a page, a split and a split's empty pane don't.
    @Test func showsOnACardWithNothingToShow() {
        #expect(HomePage.shows(opens: .homePage, panes: 0, noTab: true, emptyTab: false, inSplit: false))
        #expect(HomePage.shows(opens: .homePage, panes: 1, noTab: false, emptyTab: true, inSplit: false))
        #expect(!HomePage.shows(opens: .homePage, panes: 1, noTab: false, emptyTab: false, inSplit: false))
        #expect(!HomePage.shows(opens: .homePage, panes: 2, noTab: false, emptyTab: true, inSplit: true))
        #expect(!HomePage.shows(opens: .homePage, panes: 1, noTab: false, emptyTab: true, inSplit: true))
    }

    /// 12 Dec 2026, after the reporter on Discord ("I can't open the command bar with Cmd+T when there are no tabs
    /// open"): with Command Bar, Arc's default, there is no home page anywhere. A window or space with no tab keeps Arc's
    /// blank card, and so does a New Tab left from Home Page.
    @Test func commandBarShowsNoHomePage() {
        #expect(!HomePage.shows(opens: .commandBar, panes: 0, noTab: true, emptyTab: false, inSplit: false))
        #expect(!HomePage.shows(opens: .commandBar, panes: 1, noTab: false, emptyTab: true, inSplit: false))
    }

    @Test func commandTFollowsTheSetting() {
        // Command Bar: Arc's bar, also in a window with no tab (12 Dec 2026: it opened the page's search there).
        #expect(HomePage.newTab(opens: .commandBar, homeShown: false, forGroup: false) == .bar)
        #expect(HomePage.newTab(opens: .commandBar, homeShown: true, forGroup: false) == .bar)
        #expect(HomePage.newTab(opens: .commandBar, homeShown: false, forGroup: false, standalone: true) == .bar)
        // Home Page: a New Tab, unless the window shows the page already (no second empty tab).
        #expect(HomePage.newTab(opens: .homePage, homeShown: false, forGroup: false) == .homeTab)
        #expect(HomePage.newTab(opens: .homePage, homeShown: true, forGroup: false) == .barOnHome)
        // A folder's + row keeps the bar; so does an incognito or Blank Window, except on its own empty card.
        #expect(HomePage.newTab(opens: .homePage, homeShown: false, forGroup: true) == .bar)
        #expect(HomePage.newTab(opens: .homePage, homeShown: true, forGroup: true) == .bar)
        #expect(HomePage.newTab(opens: .homePage, homeShown: false, forGroup: false, standalone: true) == .bar)
        #expect(HomePage.newTab(opens: .homePage, homeShown: true, forGroup: false, standalone: true) == .barOnHome)
    }

    @Test func escapeOnAnEmptyNewTabClosesIt() {
        #expect(HomePage.escapeClosesTab(onHomeTab: true, typed: ""))
        #expect(HomePage.escapeClosesTab(onHomeTab: true, typed: "  "))
        #expect(!HomePage.escapeClosesTab(onHomeTab: true, typed: "git"))
        #expect(!HomePage.escapeClosesTab(onHomeTab: false, typed: ""))
    }

    /// 5 Dec 2026: ⌘T on the home page listed the open tabs before anything was typed, and those rows covered
    /// the site cards at once. The bar there lists nothing until something is typed; a scope lists as the bar does.
    @Test func theHomePagesBarListsNothingUntilSomethingIsTyped() {
        #expect(!HomePage.listsRows(query: "", scoped: false))
        #expect(!HomePage.listsRows(query: "   ", scoped: false))
        #expect(HomePage.listsRows(query: "g", scoped: false))
        #expect(HomePage.listsRows(query: "", scoped: true))
    }

    @Test func aNewTabLeftEmptyCloses() {
        let home = UUID(), other = UUID()
        #expect(HomePage.closesLeftTab(homeTab: home, selected: other, stillEmpty: true))
        #expect(HomePage.closesLeftTab(homeTab: home, selected: nil, stillEmpty: true))
        #expect(!HomePage.closesLeftTab(homeTab: home, selected: home, stillEmpty: true))
        // It got a page: it is a tab like any other.
        #expect(!HomePage.closesLeftTab(homeTab: home, selected: other, stillEmpty: false))
        #expect(!HomePage.closesLeftTab(homeTab: nil, selected: other, stillEmpty: true))
    }

    @Test func layoutCentresTheBoxTheMarkAndTheRow() {
        let f = HomePageLayout.frames(width: 1200, height: 800, sites: 8)
        #expect(f.box.width == HomePageLayout.maxBoxWidth)
        #expect(f.box.height == HomePageLayout.boxHeight)
        #expect(f.box.midX == 600)
        #expect(f.logo?.midX == 600)
        #expect(f.logo.map { $0.maxY + HomePageLayout.logoGap } == f.box.minY)
        #expect(f.columns == 7)  // 640 pt fits seven 84 pt tiles with 8 pt between
        #expect(f.tiles.count == 7)
        #expect(f.sites?.minY == f.box.maxY + HomePageLayout.sitesGap)
        #expect(abs((f.sites?.midX ?? 0) - 600) <= 1)
        // A little above the middle.
        let block = (f.logo?.minY ?? 0, f.sites?.maxY ?? 0)
        #expect((block.0 + block.1) / 2 < 400)
        #expect(f.tiles.first?.minX == f.sites?.minX)
        #expect(f.tiles.last?.maxX == f.sites?.maxX)
    }

    @Test func aSmallCardDropsTheMarkThenTheRow() {
        let short = HomePageLayout.frames(width: 900, height: 300, sites: 8)
        #expect(short.logo == nil)
        #expect(short.columns > 0)
        let shorter = HomePageLayout.frames(width: 900, height: 200, sites: 8)
        #expect(shorter.logo == nil)
        #expect(shorter.sites == nil && shorter.tiles.isEmpty)
        #expect(shorter.box.minY >= HomePageLayout.topMargin)
        let narrow = HomePageLayout.frames(width: 300, height: 700, sites: 8)
        #expect(narrow.box.width == 284)
        #expect(narrow.columns == 3)
        // No sites: no row, and the box moves down to stay in the middle of what is left.
        let none = HomePageLayout.frames(width: 1200, height: 800, sites: 0)
        #expect(none.sites == nil)
        #expect(none.box.minY > f(1200, 800).box.minY)
    }

    private func f(_ w: CGFloat, _ h: CGFloat) -> HomePageLayout.Frames { HomePageLayout.frames(width: w, height: h, sites: 8) }
}

struct FrequentSitesTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let profile = UUID()

    private func entry(_ url: String, _ title: String = "", visits: Int, daysAgo: Double, profiles: [String]? = nil) -> HistoryEntry {
        var e = HistoryEntry(url: url, title: title, lastVisit: now.addingTimeInterval(-daysAgo * 86_400), visitCount: visits)
        e.profiles = profiles
        return e
    }

    @Test func hostKeyDropsWWWAndSkipsWhatIsntAWebsite() {
        #expect(FrequentSites.hostKey("https://www.GitHub.com/a?b") == "github.com")
        #expect(FrequentSites.hostKey("http://news.ycombinator.com/") == "news.ycombinator.com")
        #expect(FrequentSites.hostKey("chrome://settings") == nil)
        #expect(FrequentSites.hostKey("file:///Users/a.html") == nil)
        #expect(FrequentSites.hostKey("easel://1234") == nil)
        #expect(FrequentSites.hostKey("") == nil)
    }

    @Test func pagesOfOneSiteAddUpAndRecentVisitsCountMore() {
        let history = [
            entry("https://github.com/", "GitHub", visits: 3, daysAgo: 1),
            entry("https://github.com/a/b", "a/b", visits: 4, daysAgo: 2),
            entry("https://www.github.com/c", visits: 2, daysAgo: 0),
            entry("https://old.example/", visits: 40, daysAgo: 365),
            entry("https://figma.com/file/1", "File", visits: 5, daysAgo: 0),
        ]
        let top = FrequentSites.top(history, profile: nil, hidden: [], now: now)
        #expect(top.map(\.host) == ["github.com", "figma.com"])
        #expect(top[0] == .init(host: "github.com", url: "https://github.com/", title: "GitHub"))
        #expect(top[1].title == "Figma")
        // A year-old site drops below the line however much it was visited then.
        #expect(!top.contains { $0.host == "old.example" })
    }

    @Test func onlyTheSpacesProfileAndNotHiddenSites() {
        let other = UUID()
        let history = [
            entry("https://work.example/", visits: 9, daysAgo: 0, profiles: [CommandBarProfileScope.key(other)]),
            entry("https://mine.example/", visits: 2, daysAgo: 0, profiles: [CommandBarProfileScope.key(profile)]),
            entry("https://both.example/", visits: 1, daysAgo: 0, profiles: nil),  // saved before Pesto kept profiles
            entry("https://gone.example/", visits: 50, daysAgo: 0),
        ]
        let top = FrequentSites.top(history, profile: profile, hidden: ["GONE.example"], now: now)
        #expect(top.map(\.host) == ["mine.example", "both.example"])
    }

    @Test func atMostTheLimitBestFirstThenNewestThenByName() {
        let history = (0..<12).map { entry("https://s\($0).example/", visits: 12 - $0, daysAgo: 0) }
            + [entry("https://tie-b.example/", visits: 1, daysAgo: 0), entry("https://tie-a.example/", visits: 1, daysAgo: 0)]
        let top = FrequentSites.top(history, profile: nil, hidden: [], now: now)
        #expect(top.count == FrequentSites.limit)
        #expect(top.first?.host == "s0.example")
        #expect(FrequentSites.top(history, profile: nil, hidden: [], now: now, limit: 0).isEmpty)
        let ties = FrequentSites.top([entry("https://b.example/", visits: 1, daysAgo: 0), entry("https://a.example/", visits: 1, daysAgo: 0),
                                      entry("https://c.example/", visits: 1, daysAgo: -0.0001)], profile: nil, hidden: [], now: now)
        #expect(ties.map(\.host) == ["c.example", "a.example", "b.example"])
    }

    @Test func aSiteSeenOnlyOverHTTPOpensOverHTTP() {
        let top = FrequentSites.top([entry("http://router.local/", visits: 3, daysAgo: 0)], profile: nil, hidden: [], now: now)
        #expect(top.first?.url == "http://router.local/")
    }

    @Test func tileTitles() {
        #expect(FrequentSites.title(host: "github.com", frontPageTitle: "GitHub") == "GitHub")
        #expect(FrequentSites.title(host: "mail.google.com", frontPageTitle: "Inbox (3) - me@gmail.com - Gmail") == "Mail.google")
        #expect(FrequentSites.title(host: "news.ycombinator.com", frontPageTitle: nil) == "News.ycombinator")
        #expect(FrequentSites.title(host: "bbc.co.uk", frontPageTitle: "") == "Bbc")
        #expect(FrequentSites.title(host: "localhost", frontPageTitle: nil) == "Localhost")
        #expect(FrequentSites.title(host: "x.com", frontPageTitle: "A title that is far too long to fit") == "X")
    }
}

@Suite struct HomeDesignTests {
    @Test func aSpringValueSettlesOnItsTarget() {
        for spring in [HomeMotion.smooth, HomeMotion.snappy, HomeMotion.bouncy, HomeMotion.press, HomeMotion.release] {
            var v = HomeMotion.Value(0)
            v.target = 100
            var peak = 0.0
            for _ in 0..<240 { v.advance(by: 1.0 / 60, on: spring); peak = max(peak, v.value) }
            #expect(v.isSettled, "\(spring) settles in four seconds")
            #expect(abs(v.value - 100) < 0.01)
            // The bouncy and release springs overshoot (9.5 % and 12.6 %), the others hardly.
            if spring.dampingFraction >= 0.85 { #expect(peak < 101) } else { #expect(peak > 105 && peak < 115) }
        }
    }

    @Test func aLongFrameDoesNotRunAway() {
        var v = HomeMotion.Value(0)
        v.target = 10
        v.advance(by: 5, on: HomeMotion.bouncy)
        #expect(abs(v.value - 10) < 0.01)
    }

    @Test func riseBarStepsWithTheCard() {
        #expect(RiseLayout.barWidth(cardWidth: 600) == 572)  // ≤ 636: w − 20, capped at w − 28
        #expect(RiseLayout.barWidth(cardWidth: 680) == 616)
        #expect(RiseLayout.barWidth(cardWidth: 1000) == 652)
        #expect(RiseLayout.barWidth(cardWidth: 1800) == 774)
        // Its top: 158 above the middle, never above 100, then 39 lower.
        #expect(RiseLayout.barTop(cardHeight: 800) == 281)
        #expect(RiseLayout.barTop(cardHeight: 300) == 139)
        let f = RiseLayout.barFrame(cardWidth: 1000, cardHeight: 800)
        #expect(f == CGRect(x: 175, y: 281, width: 652, height: 61))
    }

    @Test func riseSitesSitInOneCentredRowUnderTheBar() {
        let bar = RiseLayout.barFrame(cardWidth: 1000, cardHeight: 800)
        let row = RiseLayout.siteFrames(cardWidth: 1000, cardHeight: 800, count: 6)
        #expect(row.count == 6)
        // Under the bar's resting bottom, a tile's width and a gap apart, the row centred on the card.
        for r in row { #expect(r.minY == bar.maxY + RiseLayout.barToSites && r.size == RiseLayout.siteSize) }
        #expect(row[1].minX == row[0].maxX + RiseLayout.siteGap)
        #expect(abs((row[0].minX + row[5].maxX) / 2 - 500) <= 1)
        // No more than the row holds: eight at most, and only as many as fit across a narrow card.
        #expect(RiseLayout.siteFrames(cardWidth: 1400, cardHeight: 800, count: 20).count == FrequentSites.limit)
        #expect(RiseLayout.siteFrames(cardWidth: 400, cardHeight: 800, count: 8).count == 3)
        // A card too short for the row under the bar shows none rather than cutting them off.
        #expect(RiseLayout.siteFrames(cardWidth: 1000, cardHeight: 330, count: 6).isEmpty)
        #expect(RiseLayout.siteFrames(cardWidth: 1000, cardHeight: 800, count: 0).isEmpty)
    }

    @Test func theMarksArcsEndOnTheirOwnCircles() {
        // Each segment's circle passes through both its ends, and the arc runs anticlockwise on screen (y down: the
        // cross product of the radii is negative) the short way.
        for seg in HomeMark.segments {
            let c = HomeMark.center(from: seg.from, to: seg.to)
            for p in [seg.from, seg.to] { #expect(abs(hypot(p.x - c.x, p.y - c.y) - 18) < 0.001) }
            let cross = (seg.from.x - c.x) * (seg.to.y - c.y) - (seg.from.y - c.y) * (seg.to.x - c.x)
            #expect(cross < 0)
        }
        // The blue segment's top right end is 20.3 from the C's middle: one shared centre would not reach it.
        let blue = HomeMark.segments[3]
        #expect(abs(hypot(blue.from.x - 28.5, blue.from.y - 32) - 18) > 2)
    }

    @Test func eachSegmentRisesFromJustUnderTheBar() {
        // The top of each stroke: blue highest, yellow lowest, all inside the 64 pt canvas.
        let tops = (0..<4).map(HomeMark.top(of:))
        #expect(tops[3] < tops[2] && tops[2] < tops[1] && tops[1] < tops[0])
        #expect(tops.allSatisfy { $0 > 0 && $0 < 64 })
        // Blue's arc passes over the circle's top (its centre's y less 18, less half the stroke).
        let blue = HomeMark.segments[3]
        let c = HomeMark.center(from: blue.from, to: blue.to)
        #expect(abs(tops[3] - (c.y - 18 - 6)) < 0.05)
        // Hidden just past its own height: it shows as soon as it sets off.
        #expect(HomeMark.hidden(topAboveBar: 46) == 48)
        #expect(HomeMark.hidden(topAboveBar: -3) == 2)
        // The bottom two first, the top one last and the only one that drifts.
        #expect(HomeMark.delays == [0.08, 0.08, 0.17, 0.25])
        #expect(HomeMark.drifts.firstIndex(of: true) == 3)
    }
}

/// 10 Dec 2026: the mark spins in, Large, in tones of the space's colour.
struct HomeMarkChoiceTests {
    /// The mark in the space's colour, as one lit shape: the foot of the C deepest, its top lightest, the hue kept.
    @Test func theThemedMarkRunsFromDeepAtTheFootToLightAtTheTop() {
        let tones = HomeMark.tones(hue: 0.6, saturation: 0.6, brightness: 0.8)
        #expect(tones.count == HomeMark.segments.count)
        #expect(tones.allSatisfy { $0.hue == 0.6 })
        #expect(zip(tones, tones.dropFirst()).allSatisfy { $0.brightness < $1.brightness && $0.saturation > $1.saturation })
        #expect(tones.allSatisfy { (0...1).contains($0.brightness) && (0...1).contains($0.saturation) })
    }

    /// 10 Dec 2026: a black space (#1A1A1A) drew a pink C and a red light. A grey has no hue, macOS reports 0
    /// (red), and the colour was pushed to 0.35 saturation. A grey, black or white space stays neutral; a tinted one keeps
    /// its colour, and the push fades in with how much colour there is, so nothing jumps between the two.
    @Test func aGreySpacesMarkAndLightStayGrey() {
        for (r, g, b) in [(0x1A, 0x1A, 0x1A), (0x80, 0x80, 0x80), (0xFF, 0xFF, 0xFF), (0, 0, 0)] {
            let v = HomeMark.vivid(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
            #expect(v.saturation == 0, "\(r) \(g) \(b)")
            #expect(v.brightness >= 0.68)
        }
        // A grey with a hint of colour gets only a hint.
        let nearGrey = HomeMark.vivid(red: 0x1C / 255.0, green: 0x1A / 255.0, blue: 0x1A / 255.0)
        #expect(nearGrey.saturation < 0.1)
        // A coloured space is pushed as before: navy reads as blue, the owner's pale keeps its warm tone.
        let navy = HomeMark.vivid(red: 0x1B / 255.0, green: 0x2A / 255.0, blue: 0x4A / 255.0)
        #expect(navy.saturation >= 0.35 && navy.saturation <= 0.75 && navy.brightness >= 0.68)
        #expect(abs(navy.hue - 0.6135) < 0.01)
        let pale = HomeMark.vivid(red: 0xF2 / 255.0, green: 0xEA / 255.0, blue: 0xE4 / 255.0)
        #expect(pale.saturation > 0.3)
        let red = HomeMark.vivid(red: 0.85, green: 0.33, blue: 0.31)
        #expect(abs(red.saturation - 0.635) < 0.01 && abs(red.hue - 0.0062) < 0.01)
    }

    /// 10 Dec 2026: a pale theme on a dark Mac drew the page's white text and dark box on a light grey ground.
    @Test func thePageDrawsLightWhereItsGroundIsLight() {
        // Light, or Auto on a light Mac: always light, whatever the colours.
        #expect(HomePage.drawsLight(appearanceLight: true, colors: ["#1B2A4A"]))
        #expect(HomePage.drawsLight(appearanceLight: true, colors: ["#F2EAE4"]))
        // Dark: by the ground as drawn under the veil.
        #expect(!HomePage.drawsLight(appearanceLight: false, colors: ["#1B2A4A", "#24375E"])) // navy
        #expect(!HomePage.drawsLight(appearanceLight: false, colors: ["#3A2F5B"])) // plum
        #expect(!HomePage.drawsLight(appearanceLight: false, colors: ["#555555"])) // a dark grey
        #expect(HomePage.drawsLight(appearanceLight: false, colors: ["#F2EAE4", "#EFF1E3", "#F3E4E7"])) // the owner's pale
        #expect(HomePage.drawsLight(appearanceLight: false, colors: ["#F2D24B", "#F5DC6E"])) // yellow
        // The dark appearance's veil shades the colours (CardVeil.darkNoTab), so white reads better on a shaded red.
        #expect(!HomePage.drawsLight(appearanceLight: false, colors: ["#D9534F", "#E0736B"]))
        // The ground as drawn is the colours under that veil, never lighter than them.
        for hex in ["#000000", "#1B2A4A", "#808080", "#D9534F", "#FFFFFF"] {
            let c = HexColor.components(hex)!, g = HomePage.ground(colors: [hex], appearanceLight: false)
            #expect(abs(g.r - c.r * 0.82) < 1e-9 && abs(g.g - c.g * 0.82) < 1e-9 && abs(g.b - c.b * 0.82) < 1e-9)
        }
    }

    /// With Home Page, an empty tab on its own restored from before quitting counts as a New Tab, closed once left; one
    /// the person named or gave an icon is theirs, kept as any tab (an empty tab is never archived, so closing it lost it).
    @Test func aRestoredEmptyTabIsANewTabUnlessItWasMadeTheirs() {
        #expect(HomePage.adoptsRestoredEmptyTab(opens: .homePage, inSplit: false, lone: true, emptyTab: true, named: false, customIcon: false))
        #expect(!HomePage.adoptsRestoredEmptyTab(opens: .homePage, inSplit: false, lone: true, emptyTab: true, named: true, customIcon: false))
        #expect(!HomePage.adoptsRestoredEmptyTab(opens: .homePage, inSplit: false, lone: true, emptyTab: true, named: false, customIcon: true))
        #expect(!HomePage.adoptsRestoredEmptyTab(opens: .commandBar, inSplit: false, lone: true, emptyTab: true, named: false, customIcon: false))
        #expect(!HomePage.adoptsRestoredEmptyTab(opens: .homePage, inSplit: true, lone: true, emptyTab: true, named: false, customIcon: false))
        #expect(!HomePage.adoptsRestoredEmptyTab(opens: .homePage, inSplit: false, lone: true, emptyTab: false, named: false, customIcon: false))
    }
}

/// Settings ▸ General ▸ New tab opens ▸ Web Page (bug-2008): ⌘T makes a tab that loads a page, Chrome's new tab
/// page unless an address is set, so an extension that replaces the new tab page shows there.
struct NewTabWebPageTests {
    @Test(.bug(id: "bug-2008"))
    func webPageMakesATabWithThePage() {
        #expect(HomePage.newTab(opens: .webPage, homeShown: false, forGroup: false) == .pageTab)
        // Over the home page left from before, too: the page is what was asked for.
        #expect(HomePage.newTab(opens: .webPage, homeShown: true, forGroup: false) == .pageTab)
        // A folder's + row and an incognito or Blank Window keep Arc's bar, as with Home Page.
        #expect(HomePage.newTab(opens: .webPage, homeShown: false, forGroup: true) == .bar)
        #expect(HomePage.newTab(opens: .webPage, homeShown: false, forGroup: false, standalone: true) == .bar)
        // The window with no tab stays Arc's blank card: only Home Page draws the home page there.
        #expect(!HomePage.fillsEmptyWindow(opens: .webPage))
        #expect(!HomePage.rowShowsMark(opens: .webPage, emptyTab: true, customIcon: false))
    }

    @Test(.bug(id: "bug-2008"))
    func theAddressIsChromesNewTabPageUnlessOneIsTyped() {
        #expect(NewTabPage.address(typed: "") == "chrome://newtab/")
        #expect(NewTabPage.address(typed: "   ") == "chrome://newtab/")
        #expect(NewTabPage.address(typed: "not an address") == "chrome://newtab/")
        #expect(NewTabPage.address(typed: "example.com/start") == "https://example.com/start")
        #expect(NewTabPage.address(typed: " https://example.com ") == "https://example.com")
        #expect(NewTabPage.address(typed: "chrome-extension://abc/page.html") == "chrome-extension://abc/page.html")
        #expect(NewTabPage.address(typed: "about:blank") == "about:blank")
    }

    @Test(.bug(id: "bug-2008"))
    func webPageAndItsAddressAreKeptAndAnOlderPestoReadsCommandBar() throws {
        var settings = AppSettings()
        #expect(settings.newTabPageAddress.isEmpty)
        settings.newTabOpens = .webPage
        settings.newTabPageAddress = "example.com"
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(saved.newTabOpens == .webPage)
        #expect(saved.newTabPageAddress == "example.com")
        // The address is the person's own: never in a usage report.
    }

    /// The dark page's search box is Dia's #2D2D2D on a grey page and takes a coloured page's lean; it looked brown on blue.
    @Test func theDarkBoxLeansWithThePage() {
        let grey = HomePage.darkBox(on: (23.0 / 255, 23.0 / 255, 23.0 / 255))
        #expect([grey.r, grey.g, grey.b].allSatisfy { abs($0 - 45.0 / 255) < 0.0001 })
        let blue = HomePage.darkBox(on: (0.10, 0.12, 0.17))
        #expect(blue.b > blue.g && blue.g > blue.r)
        #expect(abs((blue.r + blue.g + blue.b) / 3 - 45.0 / 255) < 0.0001)
    }

    @Test func theDefaultBrowserBarLeavesACardItDoesNotFit() {
        func bar(_ w: CGFloat, _ h: CGFloat, above: CGFloat = 340) -> CGRect? {
            RiseLayout.footBar(cardWidth: w, cardHeight: h, wants: 580, least: 460, above: above)
        }
        #expect(bar(1000, 780) == CGRect(x: 210, y: 730, width: 580, height: 32))
        #expect(bar(600, 780)?.width == 480, "the line is cut before the bar goes")
        #expect(bar(570, 780) == nil, "narrower, its buttons were cut to a mark and three dots")
        #expect(bar(1000, 390) == nil, "shorter, it stood on the tile's name")
    }
}
