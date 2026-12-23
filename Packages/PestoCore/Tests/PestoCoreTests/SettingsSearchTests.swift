import Testing
@testable import PestoCore

/// Settings search (bug-1089): what a query finds, in what order, and where picking it goes.
@Suite struct SettingsSearchTests {
    private func entry(_ page: SettingsPage, _ title: String, section: String = "", detail: String = "") -> SettingsEntry {
        SettingsEntry(page: page, section: section, title: title, detail: detail)
    }

    @Test(.bug(id: "bug-1089"))
    func everyWordStartsAWord() {
        let rows = [entry(.toolbar, "Switch to Dark Mode"), entry(.advanced, "Bookmarks bar")]
        #expect(SettingsSearch.results(for: "dark", in: rows).map(\.title) == ["Switch to Dark Mode"])
        #expect(SettingsSearch.results(for: "DARK mo", in: rows).map(\.title) == ["Switch to Dark Mode"])
        // "ark" is inside "Dark" and "Bookmarks" but starts no word.
        #expect(SettingsSearch.results(for: "ark", in: rows).isEmpty)
        // Every word has to be found: "dark bookmarks" is in neither row alone.
        #expect(SettingsSearch.results(for: "dark bookmarks", in: rows).isEmpty)
    }

    /// bug-1678: someone who writes "favourites" looked for Share across spaces and found nothing, because
    /// every word has to start a word of the entry. British spellings find Settings' American ones.
    @Test(.bug(id: "bug-1678"))
    func britishSpellingsFindTheirSettings() {
        #expect(SettingsSearch.results(for: "favourites").map(\.title).contains("Share across spaces"))
        #expect(SettingsSearch.results(for: "share favourite").first?.title == "Share across spaces")
        let rows = [entry(.toolbar, "Accent color"), entry(.tabs, "Link behavior"), entry(.toolbar, "Gray icons"),
                    entry(.advanced, "Customize toolbar"), entry(.toolbar, "Centered title")]
        #expect(SettingsSearch.results(for: "colour", in: rows).map(\.title) == ["Accent color"])
        #expect(SettingsSearch.results(for: "Behaviour", in: rows).map(\.title) == ["Link behavior"])
        #expect(SettingsSearch.results(for: "grey", in: rows).map(\.title) == ["Gray icons"])
        #expect(SettingsSearch.results(for: "customise", in: rows).map(\.title) == ["Customize toolbar"])
        #expect(SettingsSearch.results(for: "centred", in: rows).map(\.title) == ["Centered title"])
        // Only whole spellings change: "our" and "hour" stay what they are.
        #expect(SettingsSearch.results(for: "our", in: [entry(.tabs, "Your tabs"), entry(.tabs, "Our tabs")]).map(\.title) == ["Our tabs"])
    }

    @Test(.bug(id: "bug-1089"))
    func caseAccentsAndPunctuationDontCount() {
        let rows = [entry(.privacy, "Block trackers", detail: "Uses uBlock Origin’s lists, no café tracking")]
        #expect(SettingsSearch.results(for: "cafe", in: rows).count == 1)
        #expect(SettingsSearch.results(for: "origins", in: rows).isEmpty)
        #expect(SettingsSearch.results(for: "  origin  ", in: rows).count == 1)
        #expect(SettingsSearch.results(for: "", in: rows).isEmpty)
        #expect(SettingsSearch.results(for: "  ", in: rows).isEmpty)
    }

    @Test(.bug(id: "bug-1089"))
    func titlesRankAboveSectionsAboveDetails() {
        let rows = [
            entry(.tabs, "Open links in the background", detail: "A peek at the page first"),
            entry(.tabs, "Archive after", section: "Peek"),
            entry(.tabs, "Peek at links to other sites"),
            entry(.tabs, "Peek at links to other sites in every tab"),
        ]
        #expect(SettingsSearch.results(for: "peek", in: rows).map(\.title) == [
            "Peek at links to other sites", "Peek at links to other sites in every tab",
            "Archive after", "Open links in the background",
        ])
    }

    @Test(.bug(id: "bug-1089"))
    func theTabsNameFindsItsRows() {
        let rows = [entry(.privacy, "Block trackers"), entry(.advanced, "Sound effects")]
        #expect(SettingsSearch.results(for: "privacy", in: rows).map(\.title) == ["Block trackers"])
    }

    @Test(.bug(id: "bug-1089"))
    func shortcutGlyphsAreWords() {
        let rows = [entry(.tabs, "⌘-click Expand opens in the tab"), entry(.tabs, "Expand on click")]
        #expect(SettingsSearch.results(for: "⌘", in: rows).map(\.title) == ["⌘-click Expand opens in the tab"])
    }

    @Test(.bug(id: "bug-1089"))
    func aRowWithTheSameTitleOnATabShowsOnce() {
        let rows = [entry(.advanced, "Sound effects"), entry(.advanced, "Sound effects", section: "Sounds")]
        #expect(SettingsSearch.results(for: "sound", in: rows).count == 1)
    }

    /// Settings finds people's words for things, on the page that has them.
    @Test(.bug(id: "bug-1089"), arguments: [
        ("peek", SettingsPage.peek), ("little window", .littleWindow), ("plugin", .extensions), ("edge", .general), ("margin", .general),
        ("dark mode", .general), ("adblock", .privacy), ("pip", .tabs), ("customize toolbar", .toolbar), ("downloads", .toolbar),
        ("air traffic", .links), ("quit", .advanced), ("battery", .memory), ("markdown", .data), ("spelling", .profiles),
    ])
    func commonWordsFindTheirPage(query: String, page: SettingsPage) {
        #expect(SettingsSearch.results(for: query).contains { $0.page == page }, "\(query)")
    }

    @Test func aResultSaysWhereItIs() {
        #expect(SettingsEntry(page: .folders, section: "", title: "Open folders on cards", detail: "").trail == "Sidebar, Folders")
        #expect(SettingsEntry(page: .folders, section: "", title: "Folders", detail: "", listed: true).trail == "Sidebar")
        #expect(entry(.privacy, "Passkeys", section: "Data").trail == "Privacy, Data")
    }

    /// Under the list of sections, not on a page: search finds it and picking it opens Chromium's page.
    @Test func chromiumSettingsOpensATab() throws {
        let found = try #require(SettingsSearch.results(for: "chromium").first)
        #expect(found == SettingsCatalog.chromium && found.command == .chromiumSettings)
        #expect(found.trail == "Opens in a tab" && found.tile.symbol == "globe")
        #expect(SettingsSearch.results(for: "fonts").contains(SettingsCatalog.chromium))
    }

    /// A shortcut is found by its name and by its keys, after the settings.
    @Test func shortcutsByNameAndKeys() {
        let all = [SettingsSearch.Shortcut(id: "archive", name: "View Archive", menu: "History", keys: [KeyChord(key: "y", modifiers: KeyChord.Modifiers.command.rawValue)]),
                   SettingsSearch.Shortcut(id: "pin", name: "Pin Tab", keys: [KeyChord(key: "d", modifiers: KeyChord.Modifiers.command.rawValue)])]
        #expect(SettingsSearch.results(for: "command y", shortcuts: all).map(\.shortcut).last == "archive")
        let archive = SettingsSearch.results(for: "archive", shortcuts: all)
        #expect(archive.first?.shortcut == nil && archive.last?.shortcut == "archive" && archive.last?.page == .shortcuts && archive.last?.trail == "Shortcuts, History")
        #expect(SettingsSearch.results(for: " ", shortcuts: all).isEmpty)
    }

    /// A result has its row's own tile, a page the one of the row that opens it.
    @Test func resultsHaveTheirRowsTile() {
        #expect(SettingsCatalog.tile(of: .folders) == SettingsCatalog.row("Folders", on: .sidebar)?.tile)
        #expect(SettingsCatalog.tile(of: .general) == .init("gearshape", .gray))
        let row = SettingsCatalog.row("Theme", on: .general)
        #expect(SettingsCatalog.entries.first { $0.title == "Theme" }?.tile == row?.tile && row?.tile != nil)
    }
}
