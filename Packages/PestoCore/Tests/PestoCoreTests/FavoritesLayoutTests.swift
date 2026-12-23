import CoreGraphics
import PestoCore
import Testing

/// The favorites grid: Dia's tiles (1.62, 2x captures of 22 Dec 2026: 41 pt tall, 6 pt apart, 6 pt from the sidebar's
/// edges) in Arc's columns ("Favorites grid columns and Peek"). The grid is 12 pt narrower
/// than the sidebar.
struct FavoritesLayoutTests {
    @Test func theTilesAreDias() {
        #expect(FavoritesLayout.tileHeight == 41 && FavoritesLayout.gap == 6)
        #expect(FavoritesLayout(count: 3, width: 264).rowHeight == 41)
    }

    /// Four favorites: one row while each keeps 41 pt, else 2 × 2 and never 3 + 1.
    @Test(.bug(id: "bug-12"), arguments: [
        (347, 4, 79), (276, 4, 61), (228, 4, 49), (194, 4, 41), (193, 2, 87), (140, 2, 61), (100, 2, 41), (99, 1, 87),
    ])
    func fourFavorites(sidebarWidth: Int, columns: Int, tileWidth: Int) {
        let grid = FavoritesLayout(count: 4, width: CGFloat(sidebarWidth - 12))
        #expect(grid.columns == columns)
        #expect(Int(grid.tileWidth) == tileWidth)
    }

    /// Arc's evening out: the widest grid keeps tiles at least as wide as tall, then takes the fewest columns that need no
    /// more rows: 5 → 3 + 2, 6 → 3 × 2, 7 → 4 + 3, 9 → 3 × 3.
    @Test(.bug(id: "bug-29"), arguments: [
        (347, [1, 2, 3, 4, 3, 3, 4, 4, 3]),
        (228, [1, 2, 3, 4, 3, 3, 4, 4, 3]),
        (180, [1, 2, 3, 2, 3, 3, 3, 3, 3]),
        (140, [1, 2, 2, 2, 2, 2, 2, 2, 2]),
        (90, [1, 1, 1, 1, 1, 1, 1, 1, 1]),
    ])
    func columnsByCount(sidebarWidth: Int, columnsByCount: [Int]) {
        for (i, expected) in columnsByCount.enumerated() {
            let grid = FavoritesLayout(count: i + 1, width: CGFloat(sidebarWidth - 12))
            #expect(grid.columns == expected, "\(i + 1) favorites at \(sidebarWidth) pt")
        }
    }

    @Test func tilesSitOnHalfPoints() {
        // 84.25 → 84.5, 252.75 → 253. Widths are not rounded.
        let grid = FavoritesLayout(count: 4, width: 331)
        #expect(grid.frame(at: 1).minX == 84.5)
        #expect(grid.frame(at: 3).minX == 253)
        #expect(grid.frame(at: 3).width == 78.25)
    }

    @Test func shortLastRowKeepsTileWidthFromTheLeft() {
        let grid = FavoritesLayout(count: 5, width: 331)
        #expect(grid.columns == 3 && grid.rows == 2)
        #expect(grid.frame(at: 3).minX == 0 && grid.frame(at: 3).minY == 47)
        #expect(grid.frame(at: 4).minX == grid.frame(at: 1).minX)
        #expect(grid.frame(at: 4).width == grid.frame(at: 0).width)
    }

    @Test func heightCountsRowsAndGaps() {
        #expect(FavoritesLayout(count: 0, width: 331).gridHeight == 0)
        #expect(FavoritesLayout(count: 0, width: 331).rows == 0)
        #expect(FavoritesLayout(count: 4, width: 331).gridHeight == 41)
        #expect(FavoritesLayout(count: 9, width: 331).gridHeight == 135, "3 rows of 41 and 2 gaps of 6")
    }

    /// bug-176: the slot under the pointer, across rows, with gaps going to the nearer tile.
    @Test(.bug(id: "bug-176"))
    func slotUnderThePointer() {
        let grid = FavoritesLayout(count: 5, width: 331)  // 3 + 2, tiles 106 wide, 47 pt row pitch
        #expect(grid.slot(at: CGPoint(x: 10, y: 10)) == 0)
        #expect(grid.slot(at: CGPoint(x: 120, y: 10)) == 1)
        #expect(grid.slot(at: CGPoint(x: 110, y: 10)) == 1, "a gap's right half goes to the tile after it")
        #expect(grid.slot(at: CGPoint(x: 108, y: 10)) == 0, "its left half to the tile before")
        #expect(grid.slot(at: CGPoint(x: 330, y: 10)) == 2)
        #expect(grid.slot(at: CGPoint(x: 10, y: 60)) == 3)
        #expect(grid.slot(at: CGPoint(x: 120, y: 60)) == 4)
        #expect(grid.slot(at: CGPoint(x: 300, y: 60)) == 4, "past the short last row: the last slot")
        #expect(grid.slot(at: CGPoint(x: -20, y: -20)) == 0)
        #expect(grid.slot(at: CGPoint(x: 400, y: 400)) == 4)
        #expect(FavoritesLayout(count: 0, width: 331).slot(at: .zero) == 0)
    }

    @Test(.bug(id: "bug-176"))
    func tilesMoveAlongPastTheOpenSlot() {
        #expect((0..<4).map { FavoritesLayout.slot(ofTile: $0, opening: nil) } == [0, 1, 2, 3])
        #expect((0..<4).map { FavoritesLayout.slot(ofTile: $0, opening: 0) } == [1, 2, 3, 4])
        #expect((0..<4).map { FavoritesLayout.slot(ofTile: $0, opening: 2) } == [0, 1, 3, 4])
        #expect((0..<4).map { FavoritesLayout.slot(ofTile: $0, opening: 4) } == [0, 1, 2, 3])
    }
}
