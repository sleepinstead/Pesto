import Foundation

/// The sidebar header with the toolbar hidden, by sidebar width (bug-287). Arc 1.17x keeps
/// three layouts (`SidebarHeaderWidthLayout`: regular, compact, narrow); measured live on an
/// offline Arc over AX, 9 Nov 2026, from 274 pt down to its 164 pt minimum:
///
/// - 212 pt and wider: the sidebar toggle after the traffic lights, then ← → ↻ as 32 pt
///   boxes 2 pt apart, ending 6 pt from the sidebar's edge. The toggle moves left to stay 2 pt
///   clear of ← (Arc's x 77 → 74 at 214, 73 at 213, 72 at 212).
/// - 211 pt and narrower: no toggle; ← → and "More options" (•••) as 28 pt boxes with no gap,
///   ending 6 pt from the edge, centred on the same line. ••• turns into ✕ while its popover
///   (Reload ⌘R, Toggle Sidebar ⌘S) is open. Each of 213, 212, 211, 210 and 209 was opened
///   on its own (the resize snapping skips some widths during a drag).
///
/// With the toolbar shown the header holds only the toggle, which is 28 pt under 212. On a
/// Developer Mode page it holds toggle + ← → ↻ again (← at width − 107) and goes narrow
/// below 212 the same way, ← → ••• included.
public enum SidebarHeaderLayout {
    public static let narrowBelow: Double = 212
    public static let edgeInset: Double = 6

    public static func isNarrow(width: Double) -> Bool { width < narrowBelow }

    /// Where the search button's 32 pt box starts: the header's right end on every page, so it doesn't jump between a
    /// website and a Developer Mode page (bug-2276). ← → ↻ stand before it (`navigationShift`). Nil where the row has no
    /// room for it beside the sidebar button.
    public static func searchX(width: Double, afterLights: Double, navigation: Bool, developer: Bool = false) -> Double? {
        guard !(isNarrow(width: width) && (navigation || developer)) else { return nil }
        let x = width - edgeInset - 2 - 32
        let first = developer ? width - 107 - searchRoom : navigation ? navButtons(width: width)[0].x - searchRoom : x
        return first >= afterLights + (isNarrow(width: width) ? 28 : 32) ? x : nil
    }

    /// How far ← → ↻ move left of their own places to leave the row's end to the search button.
    public static let searchRoom: Double = 36

    /// What the title row carries after the toggle (or in its place when narrow).
    public enum TitleRowButtons: Equatable {
        /// The toggle alone (28 pt when narrow).
        case toggleOnly
        /// ← → ↻, or ← → ••• when narrow.
        case navigation
        /// A Developer Mode page's ← → ↻⌄ (bug-1544).
        case developer
    }

    /// ← → ↻ stand in the title row only while the page has no bar of its own: with the toolbar hidden, a split's panes
    /// still carry a bar each with ← → (↻ on the focused one), so the row keeps only the toggle, as with the toolbar
    /// shown. The address field stays (Arc 1.177, offline over AX, 16 Dec 2026, bug-1796). A Developer Mode page keeps
    /// its row whatever the toolbar does (bug-1544); in a split that row was not measured, and it stays.
    public static func titleRowButtons(toolbarShown: Bool, splitShown: Bool, developerMode: Bool) -> TitleRowButtons {
        if developerMode { return .developer }
        return toolbarShown || splitShown ? .toggleOnly : .navigation
    }

    /// A narrow sidebar's ← → ••• sit this far in, docked or floating, 2 pt nearer the edge than Arc's docked 6 pt, so
    /// the row stays put when the sidebar floats (bug-1472). From the owner's 2x capture of Arc's floating sidebar beside
    /// Hash's (9 Dec 2026, bug-1400) Arc's ← starts 3 pt right of Hash's. By eye, 3 and 4.5 pt in read too far right, 5 and
    /// 5.5 pt a little too far left (10 Dec 2026).
    public static let narrowEdgeInset: Double = 4

    /// The nav buttons' boxes, left to right (← → ↻, or ← → ••• when narrow): x and size.
    public static func navButtons(width: Double) -> [(x: Double, size: Double)] {
        let narrow = isNarrow(width: width)
        let size = narrow ? 28.0 : 32.0, gap = narrow ? 0.0 : 2.0
        let inset = narrow ? narrowEdgeInset : edgeInset
        let first = width - inset - 3 * size - 2 * gap
        return (0..<3).map { (first + Double($0) * (size + gap), size) }
    }

    /// The boxes of the ones that show (← → ↻, or ← → ••• when narrow): they close up towards the row's end.
    public static func navButtons(width: Double, shown: [Bool]) -> [(x: Double, size: Double)] {
        closedUp(navButtons(width: width).map { (x: $0.x, width: $0.size) }, shown: shown).map { ($0.x, $0.width) }
    }

    private static func closedUp(_ boxes: [(x: Double, width: Double)], shown: [Bool]) -> [(x: Double, width: Double)] {
        var out: [(x: Double, width: Double)] = [], shift = 0.0
        for i in boxes.indices.reversed() {
            let box = boxes[i]
            if shown[i] { out.insert((box.x + shift, box.width), at: 0) }
            else if i > 0 { shift += box.x + box.width - boxes[i - 1].x - boxes[i - 1].width }
        }
        return out
    }

    /// How far Arc's title-row hover boxes sit above the traffic lights' centre, in points, with the glyph dropped back by the
    /// same amount so it stays on the lights (bug-876). From the reporter's pixel-aligned captures (bug-942, 1 px = 1 pt): the
    /// lights fill y 18..31, every box in Developer Mode's row (toggle, ← → ⌄) y 8..39, its glyph y 18..31 (bug-1730).
    public static let titleRowBoxRaise: Double = 1

    /// A title-row box's top (in a flipped header) for a box `height` tall on a row whose lights are centred at `centre`.
    public static func titleRowBox(centre: Double, height: Double) -> (y: Double, glyphDrop: Double) {
        (centre - titleRowBoxRaise - height / 2, titleRowBoxRaise)
    }

    /// A Developer Mode site's title row (← → ↻ ⌄), every box 32 pt tall.
    public static let developerButtonHeight: Double = 32

    /// A Developer Mode site's ← → ↻ ⌄ with the row not narrow: x and width, left to right. Arc's, from pixel-aligned
    /// captures of Arc and Hash (bug-1730, from bug-942): ← and → are the toggle's 32 pt squares 2 pt apart, ← at width − 107;
    /// ↻ and ⌄ are one split button 2 pt after →, ↻ 19 pt and ⌄ 14 pt, ending `edgeInset` from the edge.
    public static func developerButtons(width: Double) -> [(x: Double, width: Double)] {
        let chevron = 14.0, reload = 19.0, square = 32.0, gap = 2.0
        let chevronX = width - edgeInset - chevron
        let reloadX = chevronX - reload
        let forwardX = reloadX - gap - square
        let backX = forwardX - gap - square
        return [(backX, square), (forwardX, square), (reloadX, reload), (chevronX, chevron)]
    }

    /// The boxes of the ones that show, of ← → ↻: ⌄ is ↻'s other half and goes with it.
    public static func developerButtons(width: Double, shown: [Bool]) -> [(x: Double, width: Double)] {
        closedUp(developerButtons(width: width), shown: shown + shown.suffix(1))
    }

    /// How far a header button takes clicks and hover past its drawn 32 pt box, left and right: half of the 2 pt
    /// gap Arc leaves between them, so the pointer moving from one to the next is always over one (bug-818). Nothing
    /// draws there; the 28 pt narrow boxes touch already and take none.
    public static let hitOutset: Double = 1

    /// The horizontal stretches the regular layout's buttons take clicks over (toggle, ←, →, ↻), with `hitOutset`.
    public static func hitSpans(width: Double, afterLights: Double, developer: Bool = false) -> [ClosedRange<Double>] {
        let toggle = toggleX(width: width, afterLights: afterLights, developer: developer)
        return ([(toggle, 32.0)] + navButtons(width: width).map { ($0.x, $0.size) }).map { ($0.0 - hitOutset)...($0.0 + $0.1 + hitOutset) }
    }

    /// The toggle's x in the regular layout: right after the traffic lights (`afterLights`),
    /// or further left when ← comes within 2 pt of it. On a Developer Mode page Arc's ← sits
    /// 1 pt further left (Arc: 71 beside ← at 105 for 212 pt).
    public static func toggleX(width: Double, afterLights: Double, developer: Bool = false, toggleSize: Double = 32) -> Double {
        let back = developer ? width - 107 : navButtons(width: width)[0].x
        return min(afterLights, back - 2 - toggleSize)
    }
}

/// The popover under the narrow header's ••• (Arc 1.17x, 1x window capture, 9 Nov 2026).
public enum SidebarMoreMenu {
    /// One row: the key action it runs (its shortcut is the registry's), Arc's title for it, and whether it needs a page
    /// (dimmed with no tab, as Arc's Reload is).
    public struct Row: Equatable, Sendable {
        public let action: String
        public let title: String
        public let needsTab: Bool
    }

    /// The rows, top to bottom. Reload and Toggle Sidebar (Arc 1.17x, 9 Nov 2026); on a Developer Mode page Force Reload
    /// ⇧⌘R and Clear Cookies between them (the reporter's Arc screenshot, bug-1336).
    public static func rows(developerMode: Bool) -> [Row] {
        let reload = Row(action: "reload", title: "Reload", needsTab: true)
        let toggle = Row(action: "toggleSidebar", title: "Toggle Sidebar", needsTab: false)
        guard developerMode else { return [reload, toggle] }
        return [reload, Row(action: "hardReload", title: "Force Reload", needsTab: true),
                Row(action: "clearCookies", title: "Clear Cookies", needsTab: true), toggle]
    }
}
