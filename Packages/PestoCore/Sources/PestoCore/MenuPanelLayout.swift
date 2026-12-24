import CoreGraphics
import Foundation

/// A menu in the look of Pesto's pop-up lists (`ListPanelLayout`), as compact as macOS's: the lists' 37 pt rows made a tab's
/// menu fill the window (the owner, 24 Dec 2026). Its rows, where it opens and how the pointer moves in it.
/// Points are the screen's, y up.
public enum MenuPanelLayout {
    public static let row: CGFloat = 24
    public static let separator: CGFloat = 9
    public static let heading: CGFloat = 22
    public static let inset: CGFloat = 5
    public static let corner: CGFloat = 11
    /// The picked row's fill, its corners round the same middle as the menu's.
    public static let pickCorner: CGFloat = corner - inset
    public static let minWidth: CGFloat = 140, maxWidth: CGFloat = 380
    /// From a row's edge to its icon, and to its words with an icon before them.
    public static let lead: CGFloat = 9
    public static let icon: CGFloat = 16
    public static let iconGap: CGFloat = 6
    public static let indent: CGFloat = 12
    /// Between the words and what is at the row's end.
    public static let gap: CGFloat = 16
    /// Between a menu and the one beside it.
    public static let beside: CGFloat = 4
    static let margin: CGFloat = 8

    /// A menu whose top left corner is asked to be at `point`.
    public static func frame(size: CGSize, point: CGPoint, screen: CGRect) -> CGRect {
        PopoverPlacement.atPointer(size: size, point: point, screen: screen, margin: margin)
    }

    /// The menu a row opens: right of its own, the first row level with that row, or left where the screen ends.
    public static func submenu(size: CGSize, row: CGRect, parent: CGRect, screen: CGRect) -> CGRect {
        let room = screen.insetBy(dx: margin, dy: margin), right = parent.maxX + beside, left = parent.minX - beside - size.width
        let x = right + size.width <= room.maxX || left < room.minX ? min(right, room.maxX - size.width) : left
        let height = min(size.height, room.height)
        let top = min(room.maxY, max(row.maxY + inset, room.minY + height))
        return CGRect(x: x.rounded(), y: (top - height).rounded(), width: size.width, height: height)
    }

    /// Whether the pointer, moving from `last` to `now`, is on its way to the open submenu: the rows it crosses don't close it.
    public static func heads(from last: CGPoint, to now: CGPoint, toward submenu: CGRect) -> Bool {
        let right = submenu.midX > last.x, edge = right ? submenu.minX : submenu.maxX
        let run = now.x - last.x, whole = edge - last.x
        guard whole != 0, right ? run > 0 : run < 0 else { return false }
        let y = last.y + (now.y - last.y) * whole / run
        return y >= submenu.minY - 20 && y <= submenu.maxY + 20
    }

    /// Letting go picks a row only after a press that was held or dragged: a plain click leaves the menu open.
    public static func picksOnRelease(held: TimeInterval, moved: CGFloat) -> Bool { held > 0.35 || moved > 6 }

    /// The row whose name starts with what is typed; the next one after `current` for a single letter typed again.
    public static func row(typed: String, in titles: [String?], after current: Int?) -> Int? {
        func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let typed = fold(typed)
        guard !typed.isEmpty else { return nil }
        let hits = titles.indices.filter { titles[$0].map { fold($0).hasPrefix(typed) } == true }
        guard typed.count == 1, let current else { return hits.first }
        return hits.first { $0 > current } ?? hits.first
    }

    public enum Row: Equatable, Sendable { case item, line, heading }

    /// The rows worth showing: no line first, last or after another one.
    public static func shown(_ rows: [Row]) -> [Int] {
        var out: [Int] = []
        for (i, row) in rows.enumerated() {
            if row == .line, out.last.map({ rows[$0] == .line }) ?? true { continue }
            out.append(i)
        }
        if let last = out.last, rows[last] == .line { out.removeLast() }
        return out
    }
}
