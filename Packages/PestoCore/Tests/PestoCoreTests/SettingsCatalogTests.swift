import Foundation
import Testing
@testable import PestoCore

/// Settings as data: every page is reachable, and every control writes what it reads.
@Suite struct SettingsCatalogTests {
    private static let rows = SettingsPage.allCases.flatMap { page in
        SettingsCatalog.sections(page).flatMap(\.rows).map { (page, $0) }
    }

    @Test func everyPageHasSomethingAndAWayThere() {
        #expect(SettingsPage.sections == [.general, .tabs, .toolbar, .sidebar, .privacy, .profiles, .extensions, .shortcuts, .advanced])
        for page in SettingsPage.allCases {
            #expect(!SettingsCatalog.sections(page).isEmpty, "\(page)")
            guard let parent = page.parent, page != .profile else { continue }   // a profile opens from the list of them
            #expect(parent.parent == nil, "\(page) is one row deep")
            let opened = SettingsCatalog.sections(parent).flatMap(\.rows).contains {
                if case .page(page) = $0.control { return true }
                return false
            }
            #expect(opened, "\(parent) has a row for \(page)")
        }
        #expect(Set(SettingsPage.allCases.map(\.title)).count == SettingsPage.allCases.count)
        #expect(SettingsPage.folders.path == "sidebar/folders" && SettingsPage.privacy.path == "privacy")
    }

    @Test func rowsHaveTheirOwnNamesAndNoPageIsAWall() {
        for page in SettingsPage.allCases {
            let titles = SettingsCatalog.sections(page).flatMap(\.rows).map(\.title)
            #expect(Set(titles).count == titles.count, "\(page)")
            #expect(titles.count <= 24, "\(page) has \(titles.count) rows")
        }
    }

    /// Every row has an icon, and every icon named is a row's: a renamed row would lose its own without a word.
    @Test func everyRowHasAnIcon() {
        for (page, row) in Self.rows {
            if case .app(.toolbarButtons) = row.control { continue }   // a row for each button, with the button's glyph
            #expect(row.tile != nil, "\(page) \(row.title)")
        }
        for (page, title) in SettingsIcons.named {
            #expect(SettingsCatalog.row(title, on: page) != nil, "\(page) has no row “\(title)”")
        }
        for button in ToolbarOptions.Button.trailing { #expect(SettingsCatalog.toolbarRow(button).tile != nil) }
    }

    /// A choice made by picture has one for each option, and no picture stands for two things.
    @Test func pictureChoicesHaveOneForEachOption() {
        var used: [SettingsPicture] = []
        for (page, row) in Self.rows where !row.pictures.isEmpty {
            guard case .choice(let titles, _, _) = row.control else {
                Issue.record("\(page) \(row.title) isn’t a choice")
                continue
            }
            #expect(titles.count == row.pictures.count, "\(page) \(row.title)")
            #expect(titles.count <= 3, "more than three don’t fit beside a name")
            used += row.pictures
        }
        #expect(Set(used).count == used.count)
        #expect(Set(used) == Set(SettingsPicture.allCases))
        func pictures(_ title: String, _ page: SettingsPage) -> [SettingsPicture]? { SettingsCatalog.row(title, on: page)?.pictures }
        #expect(pictures("Theme", .general) == [.themeAutomatic, .themeLight, .themeDark])
        #expect(pictures("Add new tabs", .tabs) == [.tabsAtTop, .tabsAtBottom])
        #expect(pictures("Position", .sidebar) == [.sidebarLeft, .sidebarRight])
        #expect(pictures("Show in", .toolbar) == [.addressInToolbar, .addressInSidebar])
    }

    /// The switches that became pictures write the setting they always did.
    @Test func picturesThatWereSwitches() throws {
        for (title, page, path) in [("Add new tabs", SettingsPage.tabs, \AppSettings.newTabsAtTop), ("Four panes", .splitView, \.splitGrid),
                                    ("Style", .player, \.playerWithArtwork)] {
            let row = try #require(SettingsCatalog.row(title, on: page))
            guard case .choice(let titles, _, let set) = row.control else { return #expect(Bool(false), "\(title)") }
            let on = title == "Add new tabs" ? 0 : 1
            var s = AppSettings()
            set(&s, on)
            #expect(s[keyPath: path], "\(titles[on])")
            set(&s, 1 - on)
            #expect(!s[keyPath: path], "\(titles[1 - on])")
        }
    }

    private func kept(_ s: AppSettings) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
    }

    /// Flipping a switch, picking each choice and moving a slider reads back, through settings.json too.
    @Test func everyControlWritesWhatItReads() throws {
        for (page, row) in Self.rows {
            var s = AppSettings()
            switch row.control {
            case .toggle(let get, let set):
                let was = get(s)
                set(&s, !was)
                #expect(get(s) == !was, "\(page) \(row.title)")
                let back = try kept(s)
                #expect(get(back) == !was, "\(page) \(row.title) in the file")
                set(&s, was)
                #expect(get(s) == was, "\(page) \(row.title) back")
            case .choice(let titles, let get, let set):
                #expect(titles.count > 1 && titles.indices.contains(get(s)), "\(page) \(row.title)")
                for i in titles.indices {
                    set(&s, i)
                    let back = try kept(s)
                    #expect(get(s) == i && get(back) == i, "\(page) \(row.title) \(titles[i])")
                }
            case .checks(let checks, let label):
                #expect(label(s) == "Off")
                for c in checks { c.set(&s, true) }
                #expect(checks.allSatisfy { $0.get(s) }, "each is ticked on its own")
            case .slider(let range, _, let label, let get, let set):
                for v in [range.lowerBound, range.upperBound] {
                    set(&s, v)
                    #expect(get(s) == v && !label(s).isEmpty, "\(page) \(row.title)")
                }
            case .text(_, let get, let set):
                set(&s, "https://example.com")
                #expect(get(s) == "https://example.com")
            case .button, .page, .app: break
            }
        }
    }

    /// A row that hangs on another shows once that one is changed, and a search for it lights that one until then.
    @Test func hiddenRowsHangOnAShownOne() throws {
        for (page, row) in Self.rows {
            if let on = row.hangsOn { #expect(SettingsCatalog.row(on, on: page) != nil && on != row.title, "\(page) \(row.title)") }
            if !row.shows(AppSettings()) { #expect(row.hangsOn != nil, "\(page) \(row.title)") }
        }
        let entry = try #require(SettingsCatalog.entries.first { $0.title == "Site icons on folders" })
        var s = AppSettings()
        s.folderCards = false
        #expect(SettingsCatalog.target(for: entry, in: s).highlight == "Open folders on cards")
        s.folderCards = true
        #expect(SettingsCatalog.target(for: entry, in: s).highlight == "Site icons on folders")
        #expect(SettingsCatalog.target(for: entry, in: s).page == .folders)
        // Two deep: its parent is hidden as well while the address bar is in the sidebar.
        let wait = try #require(SettingsCatalog.entries.first { $0.title == "Slide in without waiting" })
        s.addressBarPlacement = .sidebar
        #expect(SettingsCatalog.target(for: wait, in: s).highlight == "Show in")
        let list = try #require(SettingsCatalog.entries.first { $0.title == "Settings file" })
        #expect(SettingsCatalog.target(for: list, in: s).highlight == nil)
    }

    @Test func backAndForward() {
        var h = SettingsHistory()
        #expect(h.current.page == .general && !h.canGoBack && !h.canGoForward)
        h.open(.init(.sidebar))
        h.open(.init(.folders))
        h.open(.init(.folders))
        h.back()
        #expect(h.current.page == .sidebar && h.canGoForward)
        h.forward()
        #expect(h.current.page == .folders && !h.canGoForward)
        h.back()
        h.open(.init(.privacy))
        #expect(!h.canGoForward, "a new page ends what was ahead")
        h.back()
        h.back()
        h.back()
        #expect(h.current.page == .general && !h.canGoBack)
        let a = UUID(), b = UUID()
        h.open(.init(.profile, profile: a))
        h.open(.init(.profile, profile: b))
        h.back()
        #expect(h.current.profile == a)
    }

    @Test func resettingTheToolbar() {
        var s = AppSettings()
        s.addressBarPlacement = .sidebar
        s.toolbar.set(.back, shown: false)
        s.toolbar.height = .tall
        s.setToolbarButton(.reader, shown: true)
        #expect(s.showReaderButton && s.showsToolbarButton(.reader) && !s.showsToolbarButton(.back))
        s.toolbarShowsFullURL = true
        s.resetToolbar()
        var plain = AppSettings()
        plain.addressBarPlacement = .sidebar
        #expect(s == plain, "all of it, but not where the address bar is")
    }

    @Test func spaceHeaderChoice() {
        #expect(SpaceHeaderChoice(AppSettings()) == .always)
        for choice in SpaceHeaderChoice.allCases {
            #expect(SpaceHeaderChoice(choice.applied(to: AppSettings())) == choice)
        }
        let arc = SpaceHeaderChoice.withTwoOrMoreSpaces.applied(to: AppSettings())
        #expect(arc.showSpaceHeader && !arc.showSpaceHeaderOnSingleSpace)
        // Never keeps the lone space icon as it was.
        var s = AppSettings()
        s.showSpaceHeaderOnSingleSpace = false
        let never = SpaceHeaderChoice.never.applied(to: s)
        #expect(!never.showSpaceHeader && !never.showSpaceHeaderOnSingleSpace)
        #expect(SpaceHeaderChoice(never) == .never)
    }

    @Test func unloadedTabFadeChoice() {
        #expect(UnloadedTabFadeChoice(AppSettings()).kinds.isEmpty)
        #expect(UnloadedTabFadeChoice(AppSettings()).title == "Off")
        var all = AppSettings()
        all.fadeUnloadedFavorites = true
        all.fadeUnloadedPinnedTabs = true
        all.fadeUnloadedTodayTabs = true
        #expect(UnloadedTabFadeChoice(all).kinds == Set(UnloadedTabFadeChoice.Kind.allCases))
        #expect(UnloadedTabFadeChoice(all).title == "Favorites, Pinned and Today")
        // Every set of ticks is kept as it is.
        for mask in 0..<8 {
            let kinds = Set(UnloadedTabFadeChoice.Kind.allCases.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element))
            #expect(UnloadedTabFadeChoice(UnloadedTabFadeChoice(kinds).applied(to: AppSettings())).kinds == kinds)
        }
        // The two-switch menu's names stay as they were.
        #expect(UnloadedTabFadeChoice([.pinned]).title == "Pinned tabs")
        #expect(UnloadedTabFadeChoice([.today]).title == "Today tabs")
        #expect(UnloadedTabFadeChoice([.pinned, .today]).title == "Pinned and Today")
        #expect(UnloadedTabFadeChoice([.favorites]).title == "Favorites")
        #expect(UnloadedTabFadeChoice([.favorites, .today]).title == "Favorites and Today")
        // A tick turns only its own switch.
        let both = UnloadedTabFadeChoice([.pinned, .today]).applied(to: AppSettings())
        let plus = UnloadedTabFadeChoice(both).toggling(.favorites).applied(to: both)
        #expect(plus.fadeUnloadedFavorites && plus.fadeUnloadedPinnedTabs && plus.fadeUnloadedTodayTabs)
        let today = UnloadedTabFadeChoice(plus).toggling(.pinned).toggling(.favorites).applied(to: plus)
        #expect(!today.fadeUnloadedFavorites && !today.fadeUnloadedPinnedTabs && today.fadeUnloadedTodayTabs)
    }

    @Test func pageEdges() {
        let arc = AppSettings()
        #expect(PageEdges.value(arc) == 5)
        #expect(PageEdges.label(arc) == "5 pt")
        let edge = PageEdges.applied(0, to: arc)
        #expect(edge.edgeToEdgeContent)
        #expect(edge.pageMargin == 5, "the margin waits for coming back")
        #expect(PageEdges.value(edge) == 0)
        #expect(PageEdges.label(edge) == "Edge to edge")
        let back = PageEdges.applied(4.4, to: edge)
        #expect(!back.edgeToEdgeContent && back.pageMargin == 4)
        #expect(PageEdges.applied(.nan, to: edge).pageMargin == 10)
        #expect(PageEdges.range == 0...10)
    }

    /// Performance, picked from a search, came up part-way down.
    @Test func aPageStartsAtItsTop() {
        #expect(SettingsHistory.startsAtTop(.general, from: nil, lights: false))
        #expect(SettingsHistory.startsAtTop(.performance, from: .general, lights: false))
        #expect(SettingsHistory.startsAtTop(.general, from: .tabs, lights: false))
        #expect(!SettingsHistory.startsAtTop(.advanced, from: .performance, lights: false), "back out of a row's page")
        #expect(!SettingsHistory.startsAtTop(.advanced, from: .general, lights: true), "to the row a search found")
    }
}
