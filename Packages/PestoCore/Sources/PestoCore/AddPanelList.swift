import Foundation

/// Dia's Add pop-up: a field and, until something is typed, tiles of what can go beside this page. Typing lists what Return
/// opens there: the address or the search first, then open tabs and visited pages that match.
public enum AddPanelList {
    public enum Tile: String, Equatable, Sendable, CaseIterable {
        case webpage, note, capture

        public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    public enum Row: Equatable, Sendable {
        case tiles([Tile])
        /// What is typed, as an address when it reads as one.
        case go(String, isAddress: Bool)
        case entry(SearchPanelList.Entry)
    }

    public static let openTabs = 5, visitedPages = 3

    /// Incognito keeps no notes, and there is nothing to capture without a page.
    public static func tiles(hasPage: Bool, incognito: Bool) -> [Tile] {
        Tile.allCases.filter { $0 == .note ? !incognito : $0 == .capture ? hasPage : true }
    }

    public static func rows(query: String, tiles: [Tile], open: [SearchPanelList.Entry], visited: [SearchPanelList.Entry]) -> [Row] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return [.tiles(tiles)] }
        let words = SearchPanelList.words(typed), listed = Set(open.map(\.url))
        return [.go(typed, isAddress: TypedURL.looksLikeURL(typed))]
            + SearchPanelList.ranked(open, words).prefix(openTabs).map(Row.entry)
            + SearchPanelList.ranked(visited.filter { !listed.contains($0.url) }, words).prefix(visitedPages).map(Row.entry)
    }

    /// The tile the arrows move to. Left and right go along the row and stop at its ends; from the field, down goes to the
    /// first and up from any goes back to the field (nil).
    public enum Step: Equatable, Sendable { case left, right, down, up, next, previous }
    public static func moved(from now: Int?, _ step: Step, count: Int) -> Int? {
        guard count > 0 else { return nil }
        switch step {
        case .left: return now.map { max(0, $0 - 1) }
        case .right: return now.map { min(count - 1, $0 + 1) }
        case .down: return now ?? 0
        case .up: return nil
        case .next: return now.map { $0 + 1 < count ? $0 + 1 : nil } ?? 0
        case .previous: return now.map { $0 > 0 ? $0 - 1 : nil } ?? count - 1
        }
    }
}
