import Foundation
import HashCore
import Testing

/// The toolbar's buttons (Arc 1.170/1.171). A split pane's bar follows focus and hover (bug-178).
struct ToolbarCompositionTests {
    /// The bar's ← → and ↻ read a little heavier than its other glyphs: 15.5 pt medium, where Hash drew them 15 pt
    /// regular, and 16 pt semibold read too big and 17 pt heavy too bold (the owner's eye on 9 Dec 2026, bug-1400). The
    /// sidebar's header draws the same, and its toggle and the site's lock stay regular.
    @Test(.bug(id: "bug-1400"))
    func theNavigationGlyphsAreBiggerAndHeavier() {
        #expect(ToolbarComposition.navigationGlyphPointSize == 15.5)
        #expect(ToolbarComposition.navigationGlyphWeight == .medium)
        // A narrow sidebar's are smaller with their 28 pt boxes, as Arc's are (bug-1400).
        #expect(ToolbarComposition.narrowNavigationGlyphPointSize == 13.5)
        #expect(ToolbarComposition.narrowNavigationGlyphPointSize < ToolbarComposition.navigationGlyphPointSize)
        // Its ••• take the same size but more weight than its arrows (9 Dec 2026).
        #expect(ToolbarComposition.narrowNavigationGlyphWeight == .semibold)
        #expect(ToolbarComposition.narrowMoreGlyphWeight == .bold)
        #expect(ToolbarComposition.navigationGlyphWeight == .medium)
    }

    /// The sidebar toggle is medium, as heavy as the ← → ↻ beside it, in the bar and in the sidebar's header: regular
    /// read lighter and smaller than Arc's toggle (bug-1597, the owner's choice on 13 Dec 2026 over bug-1400's regular).
    @Test(.bug(id: "bug-1597"))
    func theSidebarToggleTakesTheArrowsWeight() {
        #expect(ToolbarComposition.toggleGlyphWeight == .medium)
        #expect(ToolbarComposition.toggleGlyphWeight == ToolbarComposition.navigationGlyphWeight)
    }

    /// The sidebar's address pill: Copy URL, Reader and Extensions take the navigation's medium, where they were regular
    /// and read thinner than the ← → ↻ beside them (bug-1475, after bug-1400 made the navigation medium).
    @Test(.bug(id: "bug-1400"))
    func theAddressPillsButtonsTakeTheNavigationsWeight() {
        #expect(ToolbarComposition.urlPillGlyphWeight == .medium)
        #expect(ToolbarComposition.urlPillGlyphWeight == ToolbarComposition.navigationGlyphWeight)
    }

    /// The Little Window's puzzle piece and Copy Link take the address pill's medium, where they were regular and read
    /// thinner than the main window's toolbar and sidebar (bug-1905).
    @Test
    func theLittleWindowsButtonsTakeTheAddressPillsWeight() {
        #expect(ToolbarComposition.littleWindowGlyphWeight == .medium)
        #expect(ToolbarComposition.littleWindowGlyphWeight == ToolbarComposition.urlPillGlyphWeight)
    }

    typealias T = ToolbarComposition

    private func bar(_ kind: T.Kind, split: Bool = false, sidebar: Bool = false, focused: Bool = true, hovered: Bool = false,
                     back: Bool = false, forward: Bool = false, loading: Bool = false, pinned: [String] = []) -> T {
        T(kind: kind, inSplit: split, sidebarVisible: sidebar, focusedPane: focused, hovered: hovered, canGoBack: back,
          canGoForward: forward, isLoading: loading, pinnedExtensions: pinned)
    }

    /// The full bar with the sidebar hidden: the toggle first, then ← → ↻ (bug-50).
    @Test(.bug(id: "bug-50"))
    func theFullBar() {
        let full = bar(.normal, back: true, loading: true, pinned: ["a", "b"])
        // Toggle, ← → and ↻ (an ✕ while loading); Downloads, pinned extensions, Extensions, Add.
        #expect(full.left == [.toggleSidebar, .back(enabled: true), .forward(enabled: false), .reload(loading: true, enabled: true)])
        #expect(full.right == [.downloads, .pinnedExtension("a"), .pinnedExtension("b"), .extensions, .addSplit])
    }

    /// With no extension installed the button is still there, to add one (bug-226).
    @Test(.bug(id: "bug-226"))
    func theSlidersShowWithoutExtensions() {
        #expect(bar(.normal, sidebar: true).right == [.downloads, .extensions, .addSplit])
        #expect(bar(.normal, split: true).right == [.minimizePane, .closePane])
    }

    /// The sidebar's URL field (toolbar hidden): pins while they fit, Copy Link, then the sliders,
    /// with or without extensions (bug-226).
    @Test(.bug(id: "bug-226"))
    func theURLFieldHasTheSlidersWithoutExtensions() {
        #expect(T.urlFieldAccessories(pinnedExtensions: [], fieldWidth: 224) == [.copyURL, .extensions])
        #expect(T.urlFieldAccessories(pinnedExtensions: ["a", "b"], fieldWidth: 224)
            == [.pinnedExtension("a"), .pinnedExtension("b"), .copyURL, .extensions])
        // Too many to leave the address its room: they go in the grid over the favorites.
        #expect(T.urlFieldAccessories(pinnedExtensions: ["a", "b", "c", "d", "e"], fieldWidth: 224) == [.copyURL, .extensions])
    }

    /// With the sidebar shown its header carries the toggle and the bar has none (bug-50).
    @Test(.bug(id: "bug-50"))
    func theShownSidebarCarriesTheToggle() {
        // Arc 1.171, bug-50: the sidebar's header has the toggle, the bar none.
        #expect(bar(.normal, sidebar: true).left == [.back(enabled: false), .forward(enabled: false), .reload(loading: false, enabled: true)])
        #expect(bar(.noTab, sidebar: true).left.first == .back(enabled: false))
        #expect(bar(.developer, sidebar: true).left.isEmpty)
    }

    /// Dia 1.62: grip, ← → ↻ and the address, then minimize and close. Extensions are on the split's strip (Add).
    @Test(.bug(id: "bug-178")) func aSplitPanesBar() {
        let pane = bar(.normal, split: true, back: true, loading: true, pinned: ["a"])
        #expect(pane.left == [.grip, .back(enabled: true), .forward(enabled: false), .reload(loading: true, enabled: true)])
        #expect(pane.right == [.minimizePane, .closePane])
        #expect(!pane.dimmed)
    }

    /// A right-click on a working ↻ shows the reload menu (bug-517), a split pane's too: the pane's
    /// bar focuses its page first, so Force Refresh and Clear Cookies act on that pane.
    @Test func everyWorkingReloadHasTheMenu() {
        #expect(bar(.normal).reloadMenu)
        #expect(bar(.normal, split: true).reloadMenu)
        #expect(bar(.normal, split: true, focused: false, hovered: true).reloadMenu)
        #expect(bar(.normal, split: true, focused: false).reloadMenu)
        // No ↻ (the developer bar) or a greyed one: no menu.
        #expect(!bar(.developer).reloadMenu)
        #expect(!bar(.noTab).reloadMenu)
    }

    /// Dia keeps an unfocused pane's controls where they are and draws them faint, so a click that focuses it moves
    /// nothing; the pointer over the bar brings them back.
    @Test(.bug(id: "bug-178")) func anUnfocusedPaneIsFaint() {
        let focused = bar(.normal, split: true, back: true), other = bar(.normal, split: true, focused: false, back: true)
        #expect(other.left == focused.left && other.right == focused.right)
        #expect(other.dimmed)
        #expect(bar(.normal, split: true, focused: false, hovered: true, back: true) == focused)
        #expect(!bar(.normal, focused: false).dimmed, "a page alone is never faint")
        #expect(T.dimmedOpacity == 0.36)
    }

    @Test(.bug(id: "bug-178")) func hoverChangesNothingOutsideASplit() {
        let a = bar(.normal, pinned: ["a"])
        #expect(bar(.normal, hovered: true, pinned: ["a"]) == a)
        #expect(bar(.normal, focused: false, pinned: ["a"]) == a)
    }

    @Test(.bug(id: "bug-178")) func anEmptyPaneHasGreyedNavigation() {
        for focused in [true, false] {
            for hovered in [true, false] {
                let pane = bar(.emptyPane, split: true, focused: focused, hovered: hovered, pinned: ["a"])
                #expect(pane.left == [.grip, .back(enabled: false), .forward(enabled: false), .reload(loading: false, enabled: false)])
                #expect(pane.right == [.minimizePane, .closePane])
            }
        }
    }

    /// The empty page's bar: greyed ← → ↻, and Extensions and Add where a page's bar has them, whether the window has no
    /// tab or an empty one.
    @Test func anEmptyPagesBarIsDias() {
        for kind in [T.Kind.noTab, .emptyPane] {
            let hidden = bar(kind, pinned: ["a"]), shown = bar(kind, sidebar: true, pinned: ["a"])
            let nav: [T.Item] = [.back(enabled: false), .forward(enabled: false), .reload(loading: false, enabled: false)]
            #expect(hidden.left == [.toggleSidebar] + nav)
            #expect(shown.left == nav)
            #expect(hidden.right == [.downloads, .extensions, .addSplit] && shown.right == hidden.right)
        }
    }

    /// The developer bar: one Developer button whose list has the tools (DeveloperMenuRows), then Extensions, the pinned
    /// extensions and the Add button every bar has (the owner's pick of four designs, 27 Dec 2026).
    @Test(.bug(id: "bug-88"))
    func theDeveloperBar() {
        let dev = bar(.developer, pinned: ["a", "b"])
        #expect(dev.left == [.toggleSidebar])
        #expect(dev.right == [.developerMenu, .extensions, .pinnedExtension("a"), .pinnedExtension("b"), .addSplit])
    }

    /// A split pane on a site in Developer Mode is a split pane first, with the Developer button before its last two.
    @Test func theDeveloperBarInASplit() {
        let pane = bar(.developer, split: true, back: true, pinned: ["a"]), plain = bar(.normal, split: true, back: true, pinned: ["a"])
        #expect(pane.left == plain.left)
        #expect(pane.right == [.developerMenu, .minimizePane, .closePane])
        #expect(pane.reloadMenu)
        #expect(bar(.developer, split: true, focused: false).dimmed)
    }
}

/// Arc's translate button (bug-310): on a page Chromium can translate, the first of the right-hand
/// buttons, left of the sliders; not on an unfocused split pane's essentials.
struct ToolbarTranslateTests {
    typealias T = ToolbarComposition
}

/// The blocked pop-ups button (bug-357): while Chromium holds back pop-ups, before the translate
/// button; on a split pane's bar too.
struct ToolbarBlockedPopupsTests {
    typealias T = ToolbarComposition

    @Test(.bug(id: "bug-357"))
    func blockedPopupsHaveTheButton() {
        let bar = T(kind: .normal, inSplit: false, sidebarVisible: true, focusedPane: true, canGoBack: false, canGoForward: false,
                    isLoading: false, pinnedExtensions: [], blockedPopups: true)
        #expect(bar.right == [.blockedPopups, .downloads, .extensions, .addSplit])
        let plain = T(kind: .normal, inSplit: false, sidebarVisible: true, focusedPane: true, canGoBack: false, canGoForward: false,
                      isLoading: false, pinnedExtensions: [])
        #expect(!plain.right.contains(.blockedPopups))
        let pane = T(kind: .normal, inSplit: true, sidebarVisible: true, focusedPane: false, canGoBack: false, canGoForward: false,
                     isLoading: false, pinnedExtensions: [], blockedPopups: true)
        #expect(pane.right == [.blockedPopups, .minimizePane, .closePane])
    }
}

/// Reader's button (bug-1202, not in Arc): while the page has an article, before the pinned extensions (Settings ▸ Toolbar
/// can move it), and last among the sidebar URL field's accessories (bug-1253), filled while Reader is open;
/// never on a page without one, an empty pane or the no-tab bar. It shows only
/// with Settings ▸ General ▸ "Show the Reader button" on, off by default (bug-1253).
struct ToolbarReaderTests {
    typealias T = ToolbarComposition

    private func bar(_ kind: T.Kind = .normal, split: Bool = false, focused: Bool = true, reader: T.ReaderButton) -> T {
        T(kind: kind, inSplit: split, sidebarVisible: true, focusedPane: focused, canGoBack: false, canGoForward: false,
          isLoading: false, pinnedExtensions: ["ublock"], blockedPopups: true, reader: reader)
    }

    @Test(.bug(id: "bug-1202"), .bug(id: "bug-1253"))
    func anArticlesButtonFollowsTheSliders() {
        #expect(bar(reader: .offered).right == [.blockedPopups, .reader(open: false), .downloads, .pinnedExtension("ublock"), .extensions, .addSplit])
        #expect(bar(reader: .open).right.contains(.reader(open: true)))
        // A split pane has no Split View button: Reader ends the page's buttons, before the split's own.
        #expect(bar(split: true, reader: .offered).right
                == [.blockedPopups, .reader(open: false), .minimizePane, .closePane])
        // The developer bar has the sliders first, then the pinned extensions; Reader follows them.
        #expect(bar(.developer, reader: .offered).right
                == [.developerMenu, .blockedPopups, .extensions, .pinnedExtension("ublock"),
                    .reader(open: false), .addSplit])
        #expect(!bar(reader: .none).right.contains { if case .reader = $0 { true } else { false } })
    }

    /// Off by default, as Arc has no Reader on the Mac: the button shows only with the setting on (bug-1253).
    @Test(.bug(id: "bug-1253"))
    func theButtonIsASetting() throws {
        for state in [T.ReaderButton.none, .offered, .open] {
            #expect(state.shown(false) == .none)
            #expect(state.shown(true) == state)
        }
        let older = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(!older.showReaderButton)
        #expect(!AppSettings().showReaderButton)
        var on = AppSettings()
        on.showReaderButton = true
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(on)).showReaderButton)
        #expect(SettingsSearch.results(for: "reader").contains { $0.page == .toolbarButtons })
    }

    @Test(.bug(id: "bug-1202"))
    func notWhereThereIsNoPage() {
        #expect(!bar(.emptyPane, reader: .offered).right.contains(.reader(open: false)))
        #expect(!bar(.noTab, reader: .offered).right.contains(.reader(open: false)))
    }

    @Test(.bug(id: "bug-1202"), .bug(id: "bug-1253"))
    func theSidebarsURLFieldHasItToo() {
        #expect(T.urlFieldAccessories(pinnedExtensions: [], fieldWidth: 224, reader: .offered) == [.copyURL, .extensions, .reader(open: false)])
        #expect(T.urlFieldAccessories(pinnedExtensions: [], fieldWidth: 224, reader: .open) == [.copyURL, .extensions, .reader(open: true)])
        #expect(T.urlFieldAccessories(pinnedExtensions: [], fieldWidth: 224) == [.copyURL, .extensions])
        // A Peek's field leaves Reader out: it is for the tab's own page (bug-1891 keeps the rest).
        #expect(PeekAddress.fieldAccessories(T.urlFieldAccessories(pinnedExtensions: [], fieldWidth: 224, reader: .offered)) == [.copyURL, .extensions])
    }
}

/// Hash's ↻ read a little bigger than Arc's (the reporter's screenshots on bug-942, bug-1733): arrow.clockwise's ring is 0.474 of its
/// point size out from its centre, Arc's 6.977 pt.
struct ReloadGlyphSizeTests {
    @Test("↻ is drawn at the size that gives Arc's ring",
          .bug(id: "bug-1733"))
    func reloadMatchesArcsRing() {
        let ring = ToolbarComposition.reloadGlyphPointSize * 7.35 / 15.5
        #expect(abs(ring - DoubleArrowGlyph.outerRadius) < 0.05)
        #expect(ToolbarComposition.reloadGlyphPointSize < ToolbarComposition.navigationGlyphPointSize)
        #expect(ToolbarComposition.navigationGlyphPointSize == 15.5)
    }
}
