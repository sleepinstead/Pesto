import CoreGraphics

/// Where a space's favorite tiles go in a grid `width` points wide (the sidebar less 8 pt each side).
///
/// Arc 1.171 (AX frames, 1–9 favorites at sidebar widths 100–347, 31 Oct): at most as many
/// columns (up to four) as keep a tile at least as wide as it is tall (47 pt), then the fewest
/// that need no more rows: one favorite fills the row, five go 3 + 2, nine 3 × 3, four at
/// 200 pt 2 × 2 (bug-29). A short last row keeps the tile width, from the left.
///
/// Settings ▸ Tabs ▸ Favorites per row (Discord #help, Abid, 8 Dec 2026; not in Arc): Arc never puts more than four
/// side by side, however wide the sidebar. Set to 5–8, the tiles are at least 32 pt wide, 6 pt
/// apart, square while narrower than tall, with no evening out of the rows, with that many columns at most, as many as the
/// width fits: a 230 pt sidebar fits five, Arc's widest (500 pt) eight.
public struct FavoritesLayout: Equatable {
    public static let tileHeight: CGFloat = 41
    public static let gap: CGFloat = 6
    /// The tiles past Arc's four per row.
    public static let narrowGap: CGFloat = 6
    public static let narrowMinTileWidth: CGFloat = 32
    /// Arc's most favorites per row, and what Settings ▸ Tabs ▸ Favorites per row offers past it.
    public static let arcPerRow = 4
    public static let perRowRange: ClosedRange<Int> = 4...8

    /// A stored Favorites per row as the grid uses it: within `perRowRange`.
    public static func clampedPerRow(_ n: Int) -> Int { min(perRowRange.upperBound, max(perRowRange.lowerBound, n)) }

    public let count: Int
    public let width: CGFloat
    /// A lower Tab height (Discussions bug-637, `TabSize.tileHeight`) makes the tiles shorter, not narrower: the
    /// columns stay Arc's.
    public let size: TabSize

    public init(count: Int, width: CGFloat, size: TabSize = .arc) {
        self.count = count
        self.width = width
        self.size = size
    }

    public init(count: Int, width: CGFloat, density: SidebarDensity) {
        self.init(count: count, width: width, size: TabSize(height: density.tabHeight))
    }

    /// Favorites per row past Arc's four.
    public var dense: Bool { size.favoritesPerRow > Self.arcPerRow }

    /// The space between two tiles, across and down.
    public var spacing: CGFloat { dense ? Self.narrowGap : Self.gap }

    /// A tile's height: Dia's 41 at the standard tab height, 32 at 32 (`TabSize.tileHeight`). In the dense
    /// grid, its width when that is less, so the tiles stay square.
    public var rowHeight: CGFloat { dense ? min(size.tileHeight, tileWidth.rounded(.down)) : size.tileHeight }

    public var columns: Int {
        let dense = dense, gap = spacing, least = dense ? Self.narrowMinTileWidth : Self.tileHeight
        let widest = (1...size.favoritesPerRow).last { (width - CGFloat($0 - 1) * gap) / CGFloat($0) >= least } ?? 1
        guard count > 0, !dense else { return widest }
        let rows = (count + widest - 1) / widest
        return (count + rows - 1) / rows
    }

    public var rows: Int { (count + columns - 1) / columns }

    public var tileWidth: CGFloat { (width - CGFloat(columns - 1) * spacing) / CGFloat(columns) }

    /// The tiles' height, 0 with no favorites.
    public var gridHeight: CGFloat {
        rows == 0 ? 0 : CGFloat(rows) * rowHeight + CGFloat(rows - 1) * spacing
    }

    public func frame(at index: Int) -> CGRect {
        let n = columns
        let r = index / n, c = index % n, cw = tileWidth
        // Arc puts each tile on a half point (84.75 → 85 at 347 pt).
        let x = (CGFloat(c) * (cw + spacing) * 2).rounded() / 2
        return CGRect(x: x, y: CGFloat(r) * (rowHeight + spacing), width: cw, height: rowHeight)
    }

    /// The slot a tile dragged over the grid would land in: the one under `point`, a gap going to
    /// the nearer side, a point past the last tile to the last slot (bug-176). This grid counts the
    /// open slot among its tiles.
    public func slot(at point: CGPoint) -> Int {
        guard count > 0 else { return 0 }
        let row = min(max(Int(((point.y + spacing / 2) / (rowHeight + spacing)).rounded(.down)), 0), rows - 1)
        let column = min(max(Int(((point.x + spacing / 2) / (tileWidth + spacing)).rounded(.down)), 0), columns - 1)
        return min(row * columns + column, count - 1)
    }

    /// Where the tile at `index` goes while slot `open` is held for a drop: the tiles from the
    /// open slot on move one slot along, so the grid reads as if the dragged tile were in it.
    public static func slot(ofTile index: Int, opening open: Int?) -> Int {
        guard let open, index >= open else { return index }
        return index + 1
    }
}
