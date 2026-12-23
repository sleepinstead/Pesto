import Foundation

/// The sidebar's menu for several tabs picked with ⌘/⇧-click (bug-356), in the tab menu's order (TabMenu): Duplicate and
/// Mute, where they go, their links, then closing them. A row that never works on several tabs isn't in it.
///
/// With five or more picks Open in Split View stays, dimmed. Move to Space ▸ lists the spaces, the picks' own one checked,
/// then New Space…. Mute is dimmed with nothing playing; with every pick muted it says Unmute. Share 2 Items… copies a link
/// anyone can open, which carries the picks after its # (FolderShareLink.picked). Copy Links copies what ⇧⌘C does with tabs
/// picked, every link one per line (bug-322). Rows are identifiers; `title` names them.
///
/// With a folder among the picks (bug-1972) the tab-only rows go, and Delete deletes the folders, archiving their tabs, as
/// Delete Folder does, and archives the tabs.
public enum PickedTabsMenu {
    public static let sections: [[String]] = [
        ["duplicate", "mute"],
        ["openInSplitView", "newFolder", "moveTo"],
        ["copyLinks", "share"],
        ["archive"],
    ]

    /// A split holds at most four panes (Arc's); past that Open in Split View is dimmed. With
    /// "More than four panes in a split" on, `Picks.paneLimit` is eight (bug-498).
    public static let maxPanes = SplitPaneLimit.arc

    /// What the menu is opened on.
    public struct Picks: Equatable, Sendable {
        public var count: Int
        /// Whether an Easel is among the picks: Arc then leaves out the tab-only rows.
        public var anyEasel: Bool
        /// Whether every pick is muted already, so the row unmutes them.
        public var allMuted: Bool
        /// Whether a pick plays sound or is muted, so Mute has something to do.
        public var anySound: Bool
        /// Whether a pick is in a split already (a split doesn't nest).
        public var anyInSplit: Bool
        /// The most panes a split holds (`SplitPaneLimit`).
        public var paneLimit: Int
        /// Settings ▸ Tabs ▸ "Open folders on cards": the row that makes Arc's folder makes Dia's group
        /// (`TabGroupEdits.newGroup(with:)`) and says so.
        public var cards: Bool
        /// Whether a folder is among the picks (bug-1972): Arc leaves out the tab-only rows, dims Open in Split View and
        /// ends in Delete.
        public var anyFolder: Bool

        public init(count: Int, anyEasel: Bool = false, allMuted: Bool = false,
                    anySound: Bool = false, anyInSplit: Bool = false, paneLimit: Int = PickedTabsMenu.maxPanes,
                    cards: Bool = false, anyFolder: Bool = false) {
            self.count = count
            self.anyEasel = anyEasel
            self.allMuted = allMuted
            self.anySound = anySound
            self.anyInSplit = anyInSplit
            self.paneLimit = paneLimit
            self.cards = cards
            self.anyFolder = anyFolder
        }
    }

    public static func shows(_ id: String, for picks: Picks) -> Bool {
        switch id {
        case "mute", "duplicate": !picks.anyEasel && !picks.anyFolder
        case "openInSplitView": picks.anyFolder || picks.count >= 2 && !picks.anyInSplit
        default: true
        }
    }

    /// Open in Split View is dimmed past four panes or with a folder picked, and Mute with nothing to mute.
    public static func isEnabled(_ id: String, for picks: Picks) -> Bool {
        switch id {
        case "openInSplitView": !picks.anyFolder && picks.count <= picks.paneLimit
        case "mute": picks.anySound || picks.allMuted
        default: true
        }
    }

    public static func title(_ id: String, for picks: Picks) -> String {
        let n = picks.count
        return switch id {
        case "copyLinks": "Copy Links"
        case "share": "Share \(n) Items…"
        case "mute": picks.allMuted ? "Unmute" : "Mute"
        case "openInSplitView": "Open in Split View"
        case "duplicate": "Duplicate"
        case "moveTo": "Move to Space"
        case "newFolder": picks.cards ? "New Group with \(n) \(picks.anyEasel || picks.anyFolder ? "Items" : "Tabs")" : "New Folder with \(n) Items"
        case "archive": picks.anyFolder ? "Delete" : picks.anyEasel ? "Close Items" : "Close Tabs"
        default: id
        }
    }

    /// The rows that show, in sections, as the menu draws them.
    public static func shown(for picks: Picks) -> [[String]] {
        sections.map { $0.filter { shows($0, for: picks) } }.filter { !$0.isEmpty }
    }

    /// The order Move to ▸ (a space, or New Space…) moves the picks in, one at a time, so they keep their sidebar order
    /// there. Each pinned pick joins the end of the space's Pinned, so they go top first; each Today pick goes to the top
    /// of its Today (SidebarStore.moveTabs), so they go bottom first. Pesto moved every pick top first, and the Today picks
    /// landed in reverse. `picks`: in sidebar order.
    public static func moveOrder(_ picks: [(id: UUID, pinned: Bool)]) -> [UUID] {
        picks.filter(\.pinned).map(\.id) + picks.filter { !$0.pinned }.reversed().map(\.id)
    }
}
