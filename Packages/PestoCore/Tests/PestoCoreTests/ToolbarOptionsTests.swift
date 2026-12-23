import Foundation
import PestoCore
import Testing

/// Settings ▸ Toolbar: which buttons, in which order, and what the bar does with them.
struct ToolbarOptionsTests {
    typealias O = ToolbarOptions
    typealias T = ToolbarComposition

    private func bar(_ o: O, _ kind: T.Kind = .normal, sidebar: Bool = false, downloading: Bool = false) -> T {
        T(kind: kind, inSplit: false, sidebarVisible: sidebar, focusedPane: true, canGoBack: true, canGoForward: false, isLoading: false,
          pinnedExtensions: ["a"], reader: .offered, options: o, downloading: downloading)
    }

    @Test func theStandardBarHasDownloadsAndExtensionsBeforeAdd() {
        #expect(bar(O()).right == [.reader(open: false), .downloads, .pinnedExtension("a"), .extensions, .addSplit])
    }

    /// Opening the sidebar took the Downloads button off the toolbar.
    @Test(.bug(id: "bug-2288")) func theSidebarTakesNoButtonOffTheBar() throws {
        var o = O()
        #expect(bar(o, sidebar: true).right == bar(o, sidebar: false).right)
        for b in O.Button.allCases { o.set(b, shown: true) }
        for downloads in O.Downloads.allCases {
            o.downloads = downloads
            #expect(bar(o, sidebar: true, downloading: true).right == bar(o, sidebar: false, downloading: true).right)
        }
        // A file that hid it with the sidebar open keeps it now.
        #expect(try JSONDecoder().decode(O.self, from: Data(#"{"downloads":"automatic"}"#.utf8)).downloads == .always)
    }

    /// A long page title gives way before a button does; a split's narrow pane drops buttons as before.
    @Test(.bug(id: "bug-2288")) func aLongTitleTakesNoButtonOffThePagesBar() {
        #expect(ToolbarRoom.needed(address: 700, inSplit: false) == ToolbarRoom.minimumAddress)
        #expect(ToolbarRoom.needed(address: 60, inSplit: false) == 60)
        #expect(ToolbarRoom.needed(address: 700, inSplit: true) == 700)
    }

    @Test func everyButtonCanBeShownOrHidden() {
        var o = O()
        for b in O.Button.allCases { o.set(b, shown: true) }
        #expect(bar(o).right == [.search, .newTab, .copyURL, .capture, .reader(open: false), .downloads, .pinnedExtension("a"), .extensions, .addSplit])
        // Copy link, Capture, Reader and the pins act on a page.
        #expect(bar(o, .emptyPane).right == [.search, .newTab, .downloads, .extensions, .addSplit])
        for b in O.Button.allCases { o.set(b, shown: false) }
        #expect(bar(o).right.isEmpty)
        #expect(bar(o).left == [.toggleSidebar])
        o.set(.back, shown: true)
        #expect(bar(o).left == [.toggleSidebar, .back(enabled: true)])
        #expect(!bar(o).reloadMenu)
    }

    @Test func downloadsFollowTheirSetting() {
        var o = O()
        #expect(o.showsDownloads(downloading: false))
        o.downloads = .whileDownloading
        #expect(!o.showsDownloads(downloading: false))
        #expect(o.showsDownloads(downloading: true))
        o.downloads = .always
        o.set(.downloads, shown: false)
        #expect(!o.showsDownloads(downloading: true))
    }

    @Test func buttonsMove() {
        var o = O()
        o.move(.add, to: 0)
        #expect(o.order.first == .add && o.order.count == O.standardOrder.count)
        o.move(.add, to: 3)
        #expect(o.order.prefix(3) == [.search, .newTab, .add])
        o.move(.add, to: 99)
        #expect(o.order == O.standardOrder)
        o.move(.back, to: 0)
        #expect(o.order == O.standardOrder, "← → ↻ keep their place")
    }

    @Test func settingsKeepIt() throws {
        var s = AppSettings()
        s.toolbar.move(.extensions, to: 0)
        s.toolbar.set(.search, shown: true)
        (s.toolbar.height, s.toolbar.iconSize, s.toolbar.address) = (.tall, .large, .centered)
        s.toolbar.labelsAdd = false
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(AppSettings.self, from: data).toolbar == s.toolbar)
        // A settings.json from before has the standard toolbar.
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).toolbar == O())
    }

    @Test func aFileFromAnotherVersionStillLoads() throws {
        let json = #"{"order":["add","teleport","extensions","add"],"hidden":["add","teleport"],"height":"giant","labelsAdd":3}"#
        let o = try JSONDecoder().decode(O.self, from: Data(json.utf8))
        #expect(o.order.filter { [.add, .extensions].contains($0) } == [.add, .extensions])
        #expect(Set(o.order) == Set(O.standardOrder) && o.order.count == O.standardOrder.count)
        #expect(o.hidden == [.add])
        #expect(o.height == .regular && o.labelsAdd)
    }

    @Test func heights() {
        #expect(O.Height.allCases.map(\.points) == [36, 42, 48])
        #expect(O.IconSize.allCases.map(\.change) == [-1.5, 0, 1.5])
    }

    /// At the sidebar header's right end, before ← → ↻ when the toolbar is hidden, and not over the sidebar button.
    @Test func theHeadersSearchButton() {
        let x = { (w: Double, nav: Bool) in SidebarHeaderLayout.searchX(width: w, afterLights: 83, navigation: nav) }
        #expect(x(270, false) == 230)
        #expect(x(200, false) == 160)
        #expect(x(140, false) == nil)
        #expect(x(270, true) == 230)
        #expect(x(240, true) == nil)
        #expect(x(200, true) == nil)
        #expect(SidebarHeaderLayout.searchX(width: 300, afterLights: 83, navigation: false, developer: true) == 260)
    }
}
