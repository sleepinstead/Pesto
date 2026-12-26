import Foundation

/// The toolbar's Add menu: a field and, until something is typed, stickers of what can be made, other open tabs to put beside
/// this page, commands, and the browser's own places at its foot. Typing lists what Return opens there: the address or the
/// search first, then open tabs and visited pages that match.
public enum AddPanelList {
    /// The raw value is the command it runs.
    public enum Tile: String, Equatable, Sendable, CaseIterable {
        case newTab, split = "addSplitView", note = "newNote", capture = "capturePage"

        public var title: String {
            switch self {
            case .newTab: return "New Tab"
            case .split: return "Split View"
            case .note: return "Note"
            case .capture: return "Capture"
            }
        }

        /// Without a page there is nothing to split or capture, and incognito keeps no notes.
        public func isOn(_ facts: Facts) -> Bool {
            switch self {
            case .newTab: return true
            case .split, .capture: return facts.hasPage
            case .note: return !facts.incognito
            }
        }
    }

    /// The buttons at the menu's foot.
    public enum Place: String, Equatable, Sendable, CaseIterable {
        case history, downloads, importing, settings

        public var title: String { self == .importing ? "Import" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
        public var symbol: String {
            switch self {
            case .history: return "clock"
            case .downloads: return "arrow.down.to.line"
            case .importing: return "square.and.arrow.down"
            case .settings: return "gearshape"
            }
        }
        /// The command it runs.
        public var action: String {
            switch self {
            case .history: return HistoryPage.action
            case .downloads: return "viewDownloads"
            case .importing: return "importData"
            case .settings: return "settings"
            }
        }
    }

    /// A row that runs a command, whose shortcut shows at its end.
    public struct Command: Equatable, Sendable {
        public let action, title, symbol: String
    }

    /// The window it opens in, and the tab in front there.
    public struct Facts: Equatable, Sendable {
        /// A tab with a page in it, not an empty one.
        public var hasPage, incognito, blankWindow, pinned, favorite: Bool

        public init(hasPage: Bool, incognito: Bool = false, blankWindow: Bool = false, pinned: Bool = false, favorite: Bool = false) {
            (self.hasPage, self.incognito, self.blankWindow, self.pinned, self.favorite) = (hasPage, incognito, blankWindow, pinned, favorite)
        }
    }

    public enum Row: Equatable, Sendable {
        /// Every sticker; one that isn't in `on` is greyed.
        case tiles(on: [Tile])
        case heading(String)
        case separator
        /// An open tab to put beside this page.
        case beside(SearchPanelList.Entry)
        case command(Command)
        case places
        /// What is typed, as an address when it reads as one.
        case go(String, isAddress: Bool)
        case entry(SearchPanelList.Entry)
    }

    public static let openTabs = 5, visitedPages = 3, besideTabs = 3

    /// What the page itself can do. A favorite only leaves Favorites: Pin Tab would do the same (⌘D takes it out).
    static func page(_ f: Facts) -> [Command] {
        guard f.hasPage, !f.blankWindow else { return [] }
        let favorite = Command(action: "favoriteTab", title: f.favorite ? "Remove from Favorites" : "Add to Favorites", symbol: f.favorite ? "star.slash" : "star")
        return f.favorite ? [favorite] : [Command(action: "pinTab", title: f.pinned ? "Unpin Tab" : "Pin Tab", symbol: f.pinned ? "pin.slash" : "pin"), favorite]
    }

    /// A Blank Window has no folders.
    static func make(_ f: Facts) -> [Command] {
        [Command(action: "newFolder", title: "New Folder", symbol: "folder"),
         Command(action: "newSpace", title: "New Space…", symbol: "square.on.square"),
         Command(action: "newLittleWindow", title: "New Little Window", symbol: "macwindow.on.rectangle"),
         Command(action: "newIncognitoWindow", title: "New Incognito Window", symbol: "eyeglasses"),
         Command(action: "reopenClosedTab", title: "Reopen Closed Tab", symbol: "arrow.uturn.backward")]
            .filter { $0.action != "newFolder" || !f.blankWindow }
    }

    /// `open` is without the tabs that are on screen already.
    public static func rows(query: String, facts: Facts, open: [SearchPanelList.Entry], visited: [SearchPanelList.Entry]) -> [Row] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.isEmpty else {
            let words = SearchPanelList.words(typed), listed = Set(open.map(\.url))
            return [.go(typed, isAddress: TypedURL.looksLikeURL(typed))]
                + SearchPanelList.ranked(open, words).prefix(openTabs).map(Row.entry)
                + SearchPanelList.ranked(visited.filter { !listed.contains($0.url) }, words).prefix(visitedPages).map(Row.entry)
        }
        var out: [Row] = [.tiles(on: Tile.allCases.filter { $0.isOn(facts) })]
        if facts.hasPage, !open.isEmpty { out += [.heading("Open beside this page")] + open.prefix(besideTabs).map(Row.beside) }
        for group in [page(facts), make(facts)] where !group.isEmpty { out += [.separator] + group.map(Row.command) }
        return out + [.separator, .places]
    }

    // MARK: The arrows

    /// What the arrows are on: a line of the menu and, where the line holds several, which one. `column` is where they came
    /// from, so going down through the rows and back up ends on the same sticker.
    public struct Spot: Equatable, Sendable {
        public let line, cell, column: Int
        public init(line: Int, cell: Int = 0, column: Int? = nil) { (self.line, self.cell, self.column) = (line, cell, column ?? cell) }
    }

    public enum Step: Equatable, Sendable { case left, right, down, up, next, previous }

    /// `lines` holds each line's things, true for one that can be picked. Up from the first line goes back to the field (nil),
    /// and so does Tab past either end.
    public static func moved(from now: Spot?, _ step: Step, lines: [[Bool]]) -> Spot? {
        let all = lines.indices.flatMap { l in lines[l].indices.filter { lines[l][$0] }.map { Spot(line: l, cell: $0) } }
        let at = now.flatMap { n in all.firstIndex { $0.line == n.line && $0.cell == n.cell } }
        guard let now, let at else {
            switch step {
            case .down, .next: return all.first
            case .previous: return all.last
            case .left, .right, .up: return nil
            }
        }
        func nearest(in line: Int?) -> Spot? {
            line.flatMap { l in all.filter { $0.line == l }.min { abs($0.cell - now.column) < abs($1.cell - now.column) } }
                .map { Spot(line: $0.line, cell: $0.cell, column: now.column) }
        }
        func beside(_ i: Int) -> Spot { all.indices.contains(i) && all[i].line == now.line ? all[i] : now }
        switch step {
        case .left: return beside(at - 1)
        case .right: return beside(at + 1)
        case .down: return nearest(in: all.first { $0.line > now.line }?.line) ?? now
        case .up: return nearest(in: all.last { $0.line < now.line }?.line)
        case .next: return at + 1 < all.count ? all[at + 1] : nil
        case .previous: return at > 0 ? all[at - 1] : nil
        }
    }
}
