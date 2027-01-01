import Foundation
import HashCore
import Testing

/// Every button of the sidebar can be changed (the owner, 29 Dec 2026: "every icon in the sidebar should be customizable").
struct SidebarButtonsTests {
    private func decode(_ json: String) throws -> AppSettings { try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8)) }

    @Test func asTheyWereUntilChanged() throws {
        for s in [AppSettings(), try decode("{}")] {
            #expect(SidebarButtons.Spot.allCases.map { s.sidebarButtons[$0] } == [.search, .profiles, .downloads])
            #expect(SidebarButtons.Fixed.allCases.allSatisfy(s.sidebarButtons.shows))
        }
    }

    @Test func theFileKeepsThem() throws {
        var s = AppSettings()
        s.sidebarButtons.set(.history, at: .bottomLeft)
        s.sidebarButtons.set(.nothing, at: .topRight)
        s.sidebarButtons.set(.forward, shown: false)
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s)).sidebarButtons == s.sidebarButtons)
        // What a later Hash might write resets neither the file nor the other buttons.
        let later = try decode(#"{"sidebarButtons": {"topRight": "teapot", "bottomLeft": "capture", "hidden": ["bell", "back"]}, "edgeToEdgeContent": true}"#)
        #expect(later.edgeToEdgeContent)
        #expect(SidebarButtons.Spot.allCases.map { later.sidebarButtons[$0] } == [.search, .capture, .downloads])
        #expect(SidebarButtons.Fixed.allCases.filter(later.sidebarButtons.shows) == [.sidebar, .forward, .refresh])
    }

    @Test func oneThatIsElsewhereChangesPlaces() {
        var b = SidebarButtons()
        b.set(.downloads, at: .bottomLeft)
        #expect(SidebarButtons.Spot.allCases.map { b[$0] } == [.search, .downloads, .profiles])
        b.set(.nothing, at: .topRight)
        b.set(.nothing, at: .bottomLeft)
        #expect(SidebarButtons.Spot.allCases.map { b[$0] } == [.nothing, .nothing, .profiles], "nothing can be at more than one")
        #expect(!b.has(.downloads) && b.has(.profiles))
        b.set(.profiles, at: .bottomRight)
        #expect(b[.bottomRight] == .profiles, "picking the same one again changes nothing")
    }

    @Test func eachHasAGlyphOfItsOwnAndDoesSomething() {
        for item in SidebarButtons.Item.allCases where item != .nothing {
            #expect(item.symbol != nil && (item.action != nil) == (item != .profiles), "\(item)")
        }
        #expect(Set(SidebarButtons.Item.allCases.map(\.symbol)).count == SidebarButtons.Item.allCases.count)
    }

    /// An incognito or Blank Window has no profiles to change to; any other button is there too.
    @Test func whereTheyShow() {
        for item in SidebarButtons.Item.allCases {
            #expect(item.isShown(standalone: false) == (item != .nothing), "\(item)")
            #expect(item.isShown(standalone: true) == (item != .nothing && item != .profiles), "\(item)")
        }
    }

    @Test func settingsHasAPageOfThem() throws {
        var s = AppSettings()
        for (spot, item) in [(SidebarButtons.Spot.topRight, SidebarButtons.Item.capture), (.bottomLeft, .settings), (.bottomRight, .history)] {
            let row = try #require(SettingsCatalog.row(spot.title, on: .sidebarButtons))
            guard case .choice(let titles, _, let set) = row.control else { return #expect(Bool(false), "a menu") }
            #expect(titles == SidebarButtons.Item.allCases.map(\.title))
            set(&s, try #require(SidebarButtons.Item.allCases.firstIndex(of: item)))
            #expect(s.sidebarButtons[spot] == item)
        }
        #expect(s.toolbar == AppSettings().toolbar, "the toolbar's stay as they are")
        for button in SidebarButtons.Fixed.allCases {
            let row = try #require(SettingsCatalog.row(button.title, on: .sidebarButtons))
            guard case .toggle(let get, let set) = row.control else { return #expect(Bool(false), "a switch") }
            #expect(get(s))
            set(&s, false)
            #expect(!s.sidebarButtons.shows(button))
        }
        #expect(!s.sidebarButtons.showsNavigation)
        for query in ["profile icon", "customize sidebar"] {
            #expect(SettingsSearch.results(for: query).contains { $0.page == .sidebarButtons }, "\(query)")
        }
        #expect(!SettingsCommands.actsOnBrowser("sidebarSettings"))
    }

    /// ← → ↻ stay at the row's end without the ones that are off, with the same gaps.
    @Test func theRowClosesUp() {
        typealias L = SidebarHeaderLayout
        #expect(L.navButtons(width: 220, shown: [true, true, true]).map(\.x) == [114, 148, 182])
        #expect(L.navButtons(width: 220, shown: [true, true, false]).map(\.x) == [148, 182])
        #expect(L.navButtons(width: 220, shown: [true, false, true]).map(\.x) == [148, 182])
        #expect(L.navButtons(width: 220, shown: [false, true, false]).map(\.x) == [182])
        // Narrow, ••• stays: it has the sidebar button and Reload.
        #expect(L.navButtons(width: 164, shown: [false, true, true]).map(\.x) == [104, 132])
        let dev = L.developerButtons(width: 260)
        #expect(L.developerButtons(width: 260, shown: [true, true, true]).map(\.x) == dev.map(\.x))
        let arrows = L.developerButtons(width: 260, shown: [true, true, false])
        #expect(arrows.map(\.width) == [32, 32] && arrows[1].x + 32 == 254 && arrows[1].x - arrows[0].x == 34)
        #expect(L.developerButtons(width: 260, shown: [false, false, true]).map(\.x) == dev.suffix(2).map(\.x))
    }
}
