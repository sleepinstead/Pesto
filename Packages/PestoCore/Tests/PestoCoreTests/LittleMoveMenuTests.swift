import CoreGraphics
import PestoCore
import Testing

/// The Little Window's "Open in" menu, measured on Arc 1.172.1 (bug-331).
struct LittleMoveMenuTests {
    let window = CGRect(x: 100, y: 200, width: 1400, height: 900)

    /// 46 pt rows under a 46 pt header (Arc 1.168's were 54 pt), the whole list while it fits.
    @Test(.bug(id: "bug-331"))
    func rowsAre46PointsTall() {
        #expect(LittleMoveMenu.rowHeight == 46)
        #expect(LittleMoveMenu.headerHeight == 46)
        #expect(LittleMoveMenu.listHeight(rows: 2) == 92)
        #expect(LittleMoveMenu.listHeight(rows: 7) == 322)
    }

    /// Past 350 pt the list scrolls instead of dropping spaces (Pesto used to show the first six).
    @Test(.bug(id: "bug-331"))
    func longListsScroll() {
        #expect(LittleMoveMenu.listHeight(rows: 8) == 350)
        #expect(LittleMoveMenu.listHeight(rows: 30) == 350)
        // Down to the tenth of ten: the last row's bottom meets the list's.
        let o = LittleMoveMenu.scrollOffset(showing: 9, from: 0, rows: 10)
        #expect(o == CGFloat(10 * 46 - 350))
        // Back up to the first: the top again.
        #expect(LittleMoveMenu.scrollOffset(showing: 0, from: o, rows: 10) == 0)
        // A row already in view doesn't move the list.
        #expect(LittleMoveMenu.scrollOffset(showing: 3, from: 0, rows: 10) == 0)
        #expect(LittleMoveMenu.scrollOffset(showing: 4, from: 0, rows: 5) == 0)
    }

    /// Nothing matches the filter: "No results" in 64 pt.
    @Test(.bug(id: "bug-331"))
    func noResults() {
        #expect(LittleMoveMenu.listHeight(rows: 0) == 64)
        #expect(LittleMoveMenu.frame(rows: 0, in: window).height == 110)
    }

    /// 244 pt wide, 4 pt below the window's top and 4 pt in from its right edge (Pesto had it 240 pt,
    /// flush with the top, 8 pt in).
    @Test(.bug(id: "bug-331"))
    func hangsFromTheWindowsTopRightCorner() {
        let f = LittleMoveMenu.frame(rows: 10, in: window)
        #expect(f.width == 244)
        #expect(f.maxX == window.maxX - 4)
        #expect(f.maxY == window.maxY - 4)
        #expect(f.height == 396)
        #expect(LittleMoveMenu.frame(rows: 2, in: window).height == 138)
    }

    /// The space "Open in" names leads the list, the rest keep the sidebar's order.
    @Test(.bug(id: "bug-331"))
    func theTargetSpaceComesFirst() {
        #expect(LittleMoveMenu.order(["Home", "Work", "Alpha", "Bravo"], target: "Work") == ["Work", "Home", "Alpha", "Bravo"])
        #expect(LittleMoveMenu.order(["Home", "Work"], target: "Home") == ["Home", "Work"])
        #expect(LittleMoveMenu.order(["Home", "Work"], target: "Gone") == ["Home", "Work"])
    }

    /// With one space the menu has nowhere to send the page, so there's no ⌄.
    @Test(.bug(id: "bug-331"))
    func oneSpaceHasNoChevron() {
        #expect(!LittleMoveMenu.showsChevron(spaces: 1))
        #expect(LittleMoveMenu.showsChevron(spaces: 2))
    }

    @Test(.bug(id: "bug-798"))
    func spaceIconStaysWhiteWhereWhiteReads() {
        #expect(LittleMoveMenu.iconColor(onTile: "#226149") == .white)
        #expect(LittleMoveMenu.iconColor(onTile: "#3634FF") == .white)
    }

    /// On a light tile the icon keeps the space's hue, as Arc's light-Mac tiles do.
    @Test(.bug(id: "bug-798"))
    func spaceIconOnALightTileIsTheSpaceColourDarkened() throws {
        let icon = LittleMoveMenu.iconColor(onTile: "#FFE0D3")
        let peach = try #require(HexColor.components("#FFE0D3"))
        #expect(icon != .white)
        #expect(abs(SpaceTheme.hsb(icon.r, icon.g, icon.b).h - SpaceTheme.hsb(peach.r, peach.g, peach.b).h) < 0.02)
        #expect(icon.r + icon.g + icon.b < peach.r + peach.g + peach.b)
    }

    /// A space icon reads on its tile: white on a dark space colour, a dark shade of the space colour on a
    /// light one, where white was barely visible (a peach and a mint tile).
    @Test(.bug(id: "bug-798"), arguments: ["#FFE0D3", "#D9F2E8", "#226149", "#34C759", "#3634FF", "#FFFFFF", "#000000", "#888888"])
    func spaceIconReadsOnItsTile(tile: String) throws {
        let fill = try #require(HexColor.components(tile))
        let icon = LittleMoveMenu.iconColor(onTile: tile)
        #expect(ColorContrast.contrast((icon.r, icon.g, icon.b), fill) >= 4.5, "icon on \(tile)")
    }
}
