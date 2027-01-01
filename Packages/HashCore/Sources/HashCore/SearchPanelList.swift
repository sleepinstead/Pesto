import Foundation

/// Dia's search panel (⇧⌘A, the magnifying glass at the top of the sidebar): open tabs, tabs closed lately and, once
/// something is typed, visited pages, with links to the longer lists under them. What it lists, in which order.
public enum SearchPanelList {
    public struct Entry: Equatable, Sendable {
        public enum Target: Equatable, Sendable {
            case open(UUID), closed(UUID), visited(String)
        }
        public let target: Target
        public let title: String
        public let url: String
        /// The space an open tab is in, when that isn't the space in front.
        public let place: String?
        public let date: Date?
        private let ownIconKey: String?
        /// Its icon in the favicon cache: a tab's own, else the one its address has (bug-2301), found only for a row that shows.
        public var iconKey: String? { ownIconKey ?? FaviconKey.rowKey(for: url) }
        /// What a search looks in, folded once for all the letters typed.
        fileprivate let titleKey: String, urlKey: String

        public init(_ target: Target, title: String, url: String, iconKey: String? = nil, place: String? = nil, date: Date? = nil) {
            self.target = target
            self.title = title
            self.url = url
            self.place = place
            self.date = date
            ownIconKey = iconKey
            (titleKey, urlKey) = (SearchPanelList.fold(title), SearchPanelList.fold(url))
        }
    }

    public enum Section: String, Equatable, Sendable, CaseIterable {
        case open, closed, visited

        public var title: String {
            switch self {
            case .open: return "Open Tabs"
            case .closed: return "Recently Closed"
            case .visited: return "History"
            }
        }
        public var more: String { self == .open ? "Show All" : "Show More" }
    }

    public enum Link: String, Equatable, Sendable, CaseIterable {
        case history, bookmarks

        public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
        public var symbol: String {
            switch self {
            case .history: return "clock"
            case .bookmarks: return "bookmark"
            }
        }
    }

    public enum Row: Equatable, Sendable {
        case heading(String)
        case entry(Entry)
        case more(Section)
        case back(Section)
        case separator
        case link(Link)
        case none(String)
    }

    /// Rows a section shows beside the others, and the most one shows by itself.
    public static let short = 5, long = 200

    /// The rows for what is typed. `only` is the section Show All opened, with the way back at its top. `visited`, the longest
    /// list by far, is asked for only once there is something to look for.
    public static func rows(open: [Entry], closed: [Entry], visited: @autoclosure () -> [Entry], query: String, only: Section? = nil, links: [Link] = Link.allCases) -> [Row] {
        let words = self.words(query)
        func found(_ section: Section) -> [Entry] {
            let all: [Entry]
            switch section {
            case .open: all = open
            case .closed: all = closed
            // Pages open or closed lately are listed above already.
            case .visited:
                guard !words.isEmpty else { return [] }
                let listed = Set((open + closed).map(\.url))
                all = visited().filter { !listed.contains($0.url) }
            }
            return ranked(all, words)
        }
        if let only {
            let hits = found(only).prefix(long)
            return [.back(only)] + (hits.isEmpty ? [.none("No Results")] : hits.map(Row.entry))
        }
        var out: [Row] = []
        for section in Section.allCases {
            let hits = found(section)
            guard !hits.isEmpty else { continue }
            out.append(.heading(section.title))
            out += hits.prefix(short).map(Row.entry)
            if hits.count > short { out.append(.more(section)) }
        }
        if words.isEmpty {
            if !out.isEmpty, !links.isEmpty { out.append(.separator) }
            return out + links.map(Row.link)
        }
        return out.isEmpty ? [.none("No Results")] : out
    }

    /// The first row the arrows and Return can be on.
    public static func isSelectable(_ row: Row) -> Bool {
        switch row {
        case .heading, .separator, .none: return false
        case .entry, .more, .back, .link: return true
        }
    }

    static func words(_ query: String) -> [String] {
        fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    fileprivate static func fold(_ s: String) -> String {
        var folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        folded.makeContiguousUTF8()
        return folded
    }

    /// Whether `word` is in `text`, both folded. By bytes: a letter typed looks through every page visited, and
    /// `String.contains` took 28 ms for 6000 of them against 1 ms.
    private static func has(_ text: String, _ word: String) -> Bool {
        text.utf8.withContiguousStorageIfAvailable { t in
            word.utf8.withContiguousStorageIfAvailable { w in memmem(t.baseAddress!, t.count, w.baseAddress!, w.count) != nil }
        }.flatMap { $0 } ?? text.contains(word)
    }

    /// Every word somewhere in the title or the address; titles that start with the words first, then titles with a word that
    /// starts with them, and the given order within each.
    static func ranked(_ entries: [Entry], _ words: [String]) -> [Entry] {
        guard !words.isEmpty else { return entries }
        let phrase = words.joined(separator: " ")
        var groups: [[Entry]] = [[], [], []]
        for e in entries {
            guard words.allSatisfy({ has(e.titleKey, $0) || has(e.urlKey, $0) }) else { continue }
            let title = e.titleKey
            let starts = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            groups[title.hasPrefix(phrase) ? 0 : words.allSatisfy { w in starts.contains { $0.hasPrefix(w) } } ? 1 : 2].append(e)
        }
        return groups.flatMap { $0 }
    }
}

/// The highlighted row of a list the arrows move through: past either end it goes round, over rows that can't be picked.
public enum ListSelection {
    public static func moved(from now: Int?, by step: Int, count: Int, selectable: (Int) -> Bool) -> Int? {
        guard count > 0, step != 0 else { return now }
        var i = now ?? (step > 0 ? -1 : count)
        for _ in 0..<count {
            i = (i + step % count + count) % count
            if selectable(i) { return i }
        }
        return nil
    }
}

/// Where a pop-up panel stands by the button that opened it: above or below it, lined up with one of its sides, and never past
/// the screen's edge.
public enum PopoverPlacement {
    public enum Side: Equatable, Sendable { case above, below }

    /// Which way a panel opens from a button at `anchor` in `window` (y up): towards the window's middle.
    public static func opens(from anchor: CGRect, in window: CGRect) -> (side: Side, alignedRight: Bool) {
        (anchor.midY < window.midY ? .above : .below, anchor.midX > window.midX)
    }

    /// `side`, or the other one when `height` only fits there: a picker as tall as this under the sidebar's last row.
    public static func side(preferring side: Side, height: CGFloat, anchor: CGRect, gap: CGFloat = 6, screen: CGRect, margin: CGFloat = 8) -> Side {
        let above = screen.maxY - margin - (anchor.maxY + gap), below = anchor.minY - gap - (screen.minY + margin)
        let (here, there) = side == .above ? (above, below) : (below, above)
        return here < height && there > here ? (side == .above ? .below : .above) : side
    }

    /// Where a panel hangs from while its button isn't on screen: the page's top corner on the button's side,
    /// `clear` of the toolbar and the window's lights.
    public static func corner(in b: CGRect, right: Bool, clear: CGFloat, flipped: Bool) -> CGRect {
        let inset: CGFloat = 12
        return CGRect(x: right ? b.maxX - inset : b.minX + inset, y: flipped ? b.minY + clear : b.maxY - clear, width: 0, height: 0)
    }

    /// A panel opened with the right button at `point` (y up): below and right of it, moved back onto the screen where it
    /// doesn't fit, as a menu is, and only then shorter.
    public static func atPointer(size: CGSize, point: CGPoint, screen: CGRect, margin: CGFloat = 8) -> CGRect {
        let room = screen.insetBy(dx: margin, dy: margin), height = min(size.height, room.height)
        return CGRect(x: max(room.minX, min(point.x, room.maxX - size.width)).rounded(), y: max(room.minY, point.y - height).rounded(),
                      width: size.width, height: height)
    }

    public static func frame(size: CGSize, anchor: CGRect, side: Side, alignedRight: Bool, gap: CGFloat = 6, screen: CGRect, margin: CGFloat = 8) -> CGRect {
        let room = side == .above ? screen.maxY - margin - (anchor.maxY + gap) : anchor.minY - gap - (screen.minY + margin)
        let height = min(size.height, max(80, room))
        let x = min(max(alignedRight ? anchor.maxX - size.width : anchor.minX, screen.minX + margin), screen.maxX - margin - size.width)
        let y = side == .above ? anchor.maxY + gap : anchor.minY - gap - height
        return CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: height)
    }
}
