import CoreGraphics
import Foundation

/// Which buttons Arc's toolbar carries, in order, for a pane's state; PaneToolbarView makes
/// and places the views. Measured against Arc 1.170: the full bar is sidebar toggle ← → ↻ on
/// the left and pinned extensions, Extensions, Split View on the right; the developer bar swaps
/// the navigation for copy · divider · Capture Window, Capture · divider · Console, Network,
/// Inspect (Arc's Toggle Console, Toggle Network Panel and Inspect Element, bug-88; Capture
/// Window is Arc's Capture in Portrait Mode, bug-1295). The toggle is there only while the sidebar is hidden or floating: otherwise
/// the sidebar's header carries it (Arc 1.171, bug-50). With the sidebar on the right (bug-464)
/// the toggle ends the bar instead, on the side the sidebar comes from.
///
/// A split pane's bar is Dia's (1.62, measured 22 Dec 2026): a grip, ← → ↻ and the address on the left, minimize and close
/// on the right. The split's name, its options and Add are on the strip over the panes (`SplitStrip`). A pane that has
/// neither the focus nor the pointer draws its controls faint (`dimmed`); they stay where they are.
///
/// The Extensions button (a puzzle piece) opens the list of extensions; it is there with none installed too, to add one.
/// The site's own controls open from the address, and from the sliders in the sidebar's URL field (bug-226).
/// Which buttons there are and their order is Settings ▸ Toolbar's (`ToolbarOptions`).
public struct ToolbarComposition: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case noTab, emptyPane, normal, developer }

    /// How faint an unfocused split pane's controls are, and a greyed ← → ↻ against a live one (Dia 1.62).
    public static let dimmedOpacity: Double = 0.36
    public static let disabledOpacity: Double = 0.52

    /// The bar's ← → and ↻ are 15.5 pt medium, where Pesto drew them 15 pt regular: 16 pt semibold read a little too big
    /// and too bold, and 17 pt heavy much too bold (the owner's eye on 9 Dec 2026, bug-1400). The sidebar's header draws its
    /// ← → ↻ the same, and the toggle takes their weight (bug-1597); the site's lock stays regular.
    public static let navigationGlyphPointSize: Double = 15.5
    /// ↻ (and the double-headed ↻) is drawn a little smaller than ← →: at 15.5 pt arrow.clockwise's ring is 7.35 pt out
    /// from its centre where Arc's icon-browser-navigation-reload's is 6.977, and the reporter's side-by-side screenshots on
    /// bug-942 show Pesto's ↻ about a pixel wider (bug-1733). 14.75 pt brings the ring to Arc's. ✕ keeps the arrows' size.
    public static let reloadGlyphPointSize: Double = 14.75
    /// A narrow sidebar's ← → ••• shrink with their 28 pt boxes, as Arc's do: on the owner's capture of both (9 Dec 2026,
    /// bug-1400) Arc's ← is 57 px wide beside the toggle and 50 px in the narrowest sidebar, 0.88 of it.
    public static let narrowNavigationGlyphPointSize: Double = 13.5
    public static let navigationGlyphWeight: GlyphWeight = .medium
    /// The sidebar toggle is medium, as heavy as the ← → ↻ beside it, in the bar and in the sidebar's header. Regular read
    /// lighter and smaller than Arc's toggle on Risengan's side-by-side recordings of both (bug-1597; the owner chose medium,
    /// 13 Dec 2026, over the regular of bug-1400).
    public static let toggleGlyphWeight: GlyphWeight = .medium
    /// A narrow sidebar's arrows are semibold, where its regular views keep them medium: bold read too heavy on them
    /// (the owner's eye, 9 Dec 2026, bug-1400). Its ••• take bold.
    public static let narrowNavigationGlyphWeight: GlyphWeight = .semibold
    public static let narrowMoreGlyphWeight: GlyphWeight = .bold
    /// The sidebar's address pill draws its Copy URL, Reader and Extensions glyphs as heavy as the ← → ↻ beside them:
    /// regular, they read thinner than the navigation (bug-1475), and the bar's own address field already draws its link
    /// medium. Their sizes (14 and 15 pt) stay.
    public static let urlPillGlyphWeight: GlyphWeight = navigationGlyphWeight
    /// The Little Window's puzzle piece and Copy Link take the address pill's weight, as the main window's buttons do:
    /// regular, they read thinner than the main toolbar's and the sidebar's (bug-1905).
    public static let littleWindowGlyphWeight: GlyphWeight = urlPillGlyphWeight

    /// An SF Symbol weight, so the app decides the drawing from PestoCore without importing AppKit.
    public enum GlyphWeight: String, Equatable, Sendable { case regular, medium, semibold, bold, heavy }

    /// Reader (bug-1202, not in Arc): its button while the page has an article (ReaderArticle.offersReader), filled
    /// while Reader is open, and only with Settings' "Show the Reader button" on (bug-1253).
    public enum ReaderButton: Equatable, Sendable {
        case none, offered, open

        var item: Item? { self == .none ? nil : .reader(open: self == .open) }

        /// The button only with Settings ▸ General ▸ "Show the Reader button" on (bug-1253), off by default.
        public func shown(_ setting: Bool) -> ReaderButton { setting ? self : .none }
    }

    public enum Item: Equatable, Sendable {
        case toggleSidebar
        /// Reader's button (ReaderButton): after the Extensions button and the pinned extensions, before Split View (bug-1253).
        case reader(open: Bool)
        case back(enabled: Bool)
        case forward(enabled: Bool)
        /// An ✕ while the page loads.
        case reload(loading: Bool, enabled: Bool)
        case copyURL
        /// A rule between the developer bar's groups: the first after Copy, the second before Console.
        case divider
        /// The developer bar's Capture Window (Arc's picture glyph): Capture in Portrait Mode (bug-1295).
        case captureWindow
        /// The developer bar's Capture (Arc's camera): Capture… (⇧⌘2).
        case capture
        case secondDivider
        case console
        case network
        case inspect
        case pinnedExtension(String)
        /// Pop-ups Chromium blocked on the page (BlockedPopups): Chrome's address-bar icon,
        /// before the translate button.
        case blockedPopups
        case extensions
        case search
        case newTab
        case downloads
        case addSplit
        /// A split pane's six dots: dragged, the pane moves; clicked, its options.
        case grip
        case minimizePane
        case closePane
    }

    public var left: [Item] = []
    public var right: [Item] = []
    /// A right-click (or ⌃-click) on ↻ shows the reload menu (bug-517): every working ↻, a split
    /// pane's too, whose bar focuses its page as the menu opens so the commands act on that pane.
    public var reloadMenu = false
    /// An unfocused split pane the pointer isn't over.
    public var dimmed = false

    /// `hovered`: the pointer is over this bar, which brings an unfocused pane's controls back to full ink.
    /// `blockedPopups`: Chromium holds back pop-ups the page opened (BlockedPopups.waiting).
    /// `reader`: Reader's button (bug-1202).
    public init(kind: Kind, inSplit: Bool, sidebarVisible: Bool, sidebarSide: SidebarSide = .left, focusedPane: Bool,
                hovered: Bool = false, canGoBack: Bool, canGoForward: Bool, isLoading: Bool, pinnedExtensions: [String],
                blockedPopups: Bool = false, reader: ReaderButton = .none, options: ToolbarOptions = ToolbarOptions(),
                downloading: Bool = false) {
        dimmed = inSplit && !focusedPane && !hovered
        let toggles = !inSplit && !sidebarVisible
        defer { if toggles, sidebarSide == .right { right.append(.toggleSidebar) } }
        if toggles, sidebarSide == .left { left.append(.toggleSidebar) }
        if inSplit { left.append(.grip) }
        switch kind {
        case .noTab, .emptyPane:
            left += Self.navigation(options, [.back(enabled: false), .forward(enabled: false), .reload(loading: false, enabled: false)])
        case .normal:
            left += Self.navigation(options, [.back(enabled: canGoBack), .forward(enabled: canGoForward), .reload(loading: isLoading, enabled: true)])
        case .developer:
            right += [.copyURL, .divider, .captureWindow, .capture, .secondDivider, .console, .network, .inspect]
        }
        let hasPage = kind == .normal || kind == .developer
        if hasPage, blockedPopups { right.append(.blockedPopups) }
        if inSplit {
            // The split's strip has Extensions, Downloads and Add.
            if hasPage, let item = reader.item { right.append(item) }
            right += [.minimizePane, .closePane]
        } else if kind == .developer {
            right += [.extensions] + pinnedExtensions.map(Item.pinnedExtension)
            if let item = reader.item { right.append(item) }
            right.append(.addSplit)
        } else {
            for button in options.order where options.shows(button) {
                switch button {
                case .back, .forward, .reload: break
                case .search: right.append(.search)
                case .newTab: right.append(.newTab)
                case .copyLink: if hasPage { right.append(.copyURL) }
                case .capture: if hasPage { right.append(.capture) }
                case .reader: if hasPage, let item = reader.item { right.append(item) }
                case .downloads: if options.showsDownloads(sidebarShown: sidebarVisible, downloading: downloading) { right.append(.downloads) }
                case .pinnedExtensions: if hasPage { right += pinnedExtensions.map(Item.pinnedExtension) }
                case .extensions: right.append(.extensions)
                case .add: right.append(.addSplit)
                }
            }
        }
        reloadMenu = left.contains { if case .reload(_, true) = $0 { true } else { false } }
    }

    private static func navigation(_ options: ToolbarOptions, _ items: [Item]) -> [Item] {
        zip(ToolbarOptions.Button.navigation, items).filter { options.shows($0.0) }.map(\.1)
    }

    /// The sidebar's URL field while the toolbar is hidden, shown on hover over the header: the
    /// pinned extensions while they leave the address its room (else they go in the grid over the
    /// favorites), Copy Link, then the Site Control Center's sliders (Arc 1.171, bug-226).
    /// Reader's button (bug-1202, not in Arc) comes last while the page has an article (bug-1253).
    public static func urlFieldAccessories(pinnedExtensions: [String], fieldWidth: CGFloat, reader: ReaderButton = .none) -> [Item] {
        let pins = PinnedExtensionGrid.fitsInURLField(count: pinnedExtensions.count, fieldWidth: fieldWidth) ? pinnedExtensions : []
        return pins.map(Item.pinnedExtension) + [.copyURL, .extensions] + (reader.item.map { [$0] } ?? [])
    }
}
