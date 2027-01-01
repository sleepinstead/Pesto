import Foundation
import Testing
@testable import HashCore

/// Settings as data: every page is reachable, and every control writes what it reads.
@Suite struct SettingsCatalogTests {
    private static let rows = SettingsPage.allCases.flatMap { page in
        SettingsCatalog.sections(page).flatMap(\.rows).map { (page, $0) }
    }

    @Test func everyPageHasSomethingAndAWayThere() {
        #expect(SettingsPage.sections == [.general, .appearance, .sidebar, .toolbar, .tabs, .links, .profiles, .downloads, .privacy, .extensions, .shortcuts, .advanced])
        for page in SettingsPage.allCases {
            #expect(!SettingsCatalog.sections(page).isEmpty, "\(page)")
            guard let parent = page.parent, page != .profile else { continue }   // these open from the list of them
            #expect(parent.parent == nil, "\(page) is one row deep")
            let opened = SettingsCatalog.sections(parent).flatMap(\.rows).contains {
                if case .page(page) = $0.control { return true }
                return false
            }
            #expect(opened, "\(parent) has a row for \(page)")
        }
        #expect(Set(SettingsPage.allCases.map(\.title)).count == SettingsPage.allCases.count)
        #expect(SettingsPage.peek.path == "links/peek" && SettingsPage.privacy.path == "privacy")
    }

    /// The owner's own pages (24 Dec 2026): how Hash looks was a box on General, and downloads were split between Toolbar and each profile.
    @Test func appearanceAndDownloadsHaveTheirOwnPages() throws {
        for title in ["Theme", "Darken light websites", "Sites kept light", "Page edges", "Rounded corners"] {
            #expect(SettingsCatalog.row(title, on: .appearance) != nil && SettingsCatalog.row(title, on: .general) == nil, "\(title)")
        }
        #expect(SettingsCatalog.sections(.downloads).first?.hosted == .downloads, "where each profile saves its files")
        #expect(SettingsCatalog.row("Downloads button", on: .downloads) != nil && SettingsCatalog.row("Downloads button", on: .toolbar) == nil)
        #expect(SettingsCatalog.entries.filter { $0.title == "Download location" }.map(\.page) == [.downloads])
        #expect(Set(SettingsPage.sections.map(\.symbol)).count == SettingsPage.sections.count, "a symbol each")
    }

    @Test(.bug(id: "bug-2326"))
    func developerModeHasASwitchOnTabs() throws {
        let row = try #require(SettingsCatalog.row("Developer Mode", on: .tabs))
        guard case .toggle(let get, let set) = row.control else { return #expect(Bool(false), "a switch") }
        var s = AppSettings()
        #expect(get(s))
        set(&s, false)
        #expect(!s.developerModeEnabled)
    }

    @Test func rowsHaveTheirOwnNamesAndNoPageIsAWall() {
        for page in SettingsPage.allCases {
            let titles = SettingsCatalog.sections(page).flatMap(\.rows).map(\.title)
            #expect(Set(titles).count == titles.count, "\(page)")
            #expect(titles.count <= 24, "\(page) has \(titles.count) rows")
        }
    }

    /// The owner's choice (24 Dec 2026): "Import", not "Import…".
    @Test func buttonsHaveNoDots() {
        for (page, row) in Self.rows {
            if case .button(let title, _) = row.control { #expect(!title.contains("…") && !title.contains("..."), "\(page) \(row.title): \(title)") }
        }
    }

    /// As in Dia (the owner, 24 Dec 2026: "not everywhere an icon is needed"): content blocking, and the toolbar's buttons, whose
    /// glyph is what the row is about. A box has them on all its rows or on none, so its names line up.
    @Test func iconsOnlyWhereTheySayMore() {
        for page in SettingsPage.allCases {
            for section in SettingsCatalog.sections(page) {
                let tiles = section.rows.filter { if case .app(.toolbarButtons) = $0.control { return false } else { return true } }.map { $0.tile != nil }
                let expected = section.title == "Content blocking" || section.title == "Left buttons"
                #expect(tiles.allSatisfy { $0 == expected }, "\(page) \(section.title)")
            }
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
        #expect(pictures("Theme", .appearance) == [.themeAutomatic, .themeLight, .themeDark])
        #expect(pictures("Add new tabs", .tabs) == [.tabsAtTop, .tabsAtBottom])
        #expect(pictures("Position", .sidebar) == [.sidebarLeft, .sidebarRight])
        #expect(pictures("Show in", .toolbar) == [.addressInToolbar, .addressInSidebar])
    }

    /// The switches that became pictures write the setting they always did.
    @Test func picturesThatWereSwitches() throws {
        for (title, page, path) in [("Add new tabs", SettingsPage.tabs, \AppSettings.newTabsAtTop), ("Four panes", .splitView, \.splitGrid),
                                    ("Style", .sidebar, \.playerWithArtwork)] {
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
        let entry = try #require(SettingsCatalog.entries.first { $0.title == "Links to other sites from every tab" })
        var s = AppSettings()
        s.peekLinksToOtherSites = false
        #expect(SettingsCatalog.target(for: entry, in: s).highlight == "Links to other sites from pinned tabs")
        s.peekLinksToOtherSites = true
        #expect(SettingsCatalog.target(for: entry, in: s).highlight == "Links to other sites from every tab")
        #expect(SettingsCatalog.target(for: entry, in: s).page == .peek)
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
        h.open(.init(.links))
        h.open(.init(.peek))
        h.open(.init(.peek))
        h.back()
        #expect(h.current.page == .links && h.canGoForward)
        h.forward()
        #expect(h.current.page == .peek && !h.canGoForward)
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

    /// Deleted from its own page, Settings stayed on it and showed Default's, Rename and all.
    @Test func aDeletedProfilesPageGivesWayToTheList() {
        let work = UUID(), home = UUID()
        var h = SettingsHistory()
        h.open(.init(.profiles))
        h.open(.init(.profile, profile: home))
        h.open(.init(.profiles))
        h.open(.init(.profile, profile: work))
        h.forget(profile: work)
        #expect(h.current == .init(.profiles))
        h.back()
        #expect(h.current.profile == home, "Back leaves the list, not to the list again")
        h.forget(profile: work)
        #expect(h.current.profile == home, "another profile's page stays")
        h.forget(profile: home)
        #expect(h.current == .init(.profiles) && !h.canGoForward)
        h.back()
        #expect(h.current == .init(.general) && !h.canGoBack)
    }

    /// Spaces are gone (the owner, 29 Dec 2026): what was set for one is set for a profile, and nothing says "space".
    @Test func whatASpaceHadIsOnProfiles() {
        for words in ["profile color", "default container", "archive tabs", "delete profile", "remove profile", "rename profile"] {
            #expect(SettingsSearch.results(for: words).contains { $0.page == .profiles }, "\(words)")
        }
        let said = SettingsCatalog.entries.filter { ($0.title + " " + $0.detail).lowercased().contains(#/\bspaces?\b/#) }
        #expect(said.map(\.title) == ["Page edges", "Full-screen videos in their own Space"], "the room around pages, and macOS' own Spaces")
    }

    /// The owner found Settings cluttered (24 Dec 2026): what belongs together is on one page, and only long lists open another.
    @Test func whatBelongsTogetherIsOnOnePage() {
        func has(_ page: SettingsPage, _ titles: String...) {
            for t in titles { #expect(SettingsCatalog.row(t, on: page) != nil, "\(page) has “\(t)”") }
        }
        has(.general, "Restore windows from last time", "Warn before quitting", "Keep in the menu bar", "Search engine", "Quick Actions", "Recent tabs")
        has(.tabs, "New tab opens", "Add new tabs", "Load when Hash opens", "Picture in Picture when you leave a video")
        has(.links, "Switch to new tabs right away", "Link rules", "Installed sites")
        has(.sidebar, "Tab height", "Favorites per row", "Show in the sidebar")
        has(.profiles, "Swipe to switch profiles", "Haptic feedback when switching")
        has(.advanced, "Free memory from unused tabs", "Power saving")
        #expect(SettingsPage.allCases.count - SettingsPage.sections.count <= 12, "pages behind a row")
        for page in SettingsPage.sections where page != .toolbar {
            #expect(SettingsCatalog.sections(page).flatMap(\.rows).count <= 16, "\(page) is short enough to look through")
        }
    }

    /// The owner took these out of Settings (24 Dec 2026).
    @Test func whatWasTakenOutIsNotListed() {
        for title in ["Liquid Glass", "Sidebar controls", "Glow on the open tab", "Outline when it floats", "Outline in the site’s colors", "Stretch the last row",
                      "Fit more in a narrow sidebar", "Open folders on cards", "Site icons on folders", "Loaded tabs stay in sight", "New folders at the top",
                      "Emoji and more icons"] {
            #expect(!SettingsCatalog.entries.contains { $0.title == title }, "\(title)")
        }
    }

    /// A settings.json from before, and one another Mac still sends, load as if those were never there, and saving drops them.
    @Test func whatWasTakenOutIsReadPast() throws {
        let old = Data(#"""
        {"tabHeight": 40, "liquidGlassSidebarControls": true, "glassStyle": "clear", "sidebarGlassActiveOnly": true,
         "sidebarGlassMonochromeTint": true, "sidebarGlassOpacity": 20, "selectedTabGlow": "full", "floatingSidebarOutline": false,
         "favoriteLogoOutline": true, "stretchLastFavoritesRow": true, "narrowSidebar": true, "folderCards": true,
         "siteIconsOnFolders": false, "moreFolderIcons": true, "showLoadedTabsInClosedFolders": true, "newFoldersAtTop": true,
         "recentGroupColors": ["#12A5A8", 3]}
        """#.utf8)
        let kept = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"tabHeight": 40}"#.utf8))
        let loaded = try JSONDecoder().decode(AppSettings.self, from: old)
        #expect(loaded == kept && loaded.tabHeight == 40, "the rest as it was")
        #expect(SettingsMerge.merge(base: kept, local: kept, remote: loaded, remoteData: old) == kept)
        let saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(loaded)) as? [String: Any])
        for key in ["liquidGlassSidebarControls", "glassStyle", "sidebarGlassOpacity", "selectedTabGlow", "narrowSidebar", "folderCards",
                    "moreFolderIcons", "newFoldersAtTop", "recentGroupColors"] {
            #expect(saved[key] == nil, "\(key)")
        }
    }

    /// The pages that are lists were built on the first look at them, which took a moment.
    @Test func pagesAreMadeAhead() {
        #expect(Set(SettingsPage.sections).isSubset(of: SettingsPage.madeAhead))
        #expect(Set(SettingsPage.allCases).subtracting(SettingsPage.madeAhead) == [.profile, .performance])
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
