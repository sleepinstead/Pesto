import CoreGraphics
import Testing
@testable import PestoCore

struct MenuPanelLayoutTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    /// The space's menu: ten rows and three lines. macOS's own is about 260 pt.
    @Test func menusAreCompact() {
        let height = 10 * MenuPanelLayout.row + 3 * MenuPanelLayout.separator + 2 * MenuPanelLayout.inset
        #expect(height <= 280)
        #expect(MenuPanelLayout.pickCorner < MenuPanelLayout.corner)
    }

    @Test func aSubmenuOpensBesideItsRowAndStaysOnTheScreen() {
        let parent = CGRect(x: 100, y: 300, width: 200, height: 300), row = CGRect(x: 106, y: 500, width: 188, height: 24)
        let size = CGSize(width: 220, height: 160)
        let right = MenuPanelLayout.submenu(size: size, row: row, parent: parent, screen: screen)
        #expect(right.minX == parent.maxX + MenuPanelLayout.beside)
        // Its first row is level with the row it came from.
        #expect(right.maxY == row.maxY + MenuPanelLayout.inset)
        let far = parent.offsetBy(dx: 1000, dy: 0)
        #expect(MenuPanelLayout.submenu(size: size, row: row.offsetBy(dx: 1000, dy: 0), parent: far, screen: screen).maxX == far.minX - MenuPanelLayout.beside)
        let low = MenuPanelLayout.submenu(size: size, row: CGRect(x: 106, y: 10, width: 188, height: 24), parent: parent, screen: screen)
        #expect(low.minY >= 8 && low.height == size.height)
        #expect(MenuPanelLayout.submenu(size: CGSize(width: 220, height: 4000), row: row, parent: parent, screen: screen).height == 884)
    }

    @Test func theWayToASubmenuCrossesOtherRows() {
        let submenu = CGRect(x: 304, y: 300, width: 200, height: 200), from = CGPoint(x: 200, y: 480)
        #expect(MenuPanelLayout.heads(from: from, to: CGPoint(x: 210, y: 470), toward: submenu))
        #expect(!MenuPanelLayout.heads(from: from, to: CGPoint(x: 200, y: 470), toward: submenu))
        #expect(!MenuPanelLayout.heads(from: from, to: CGPoint(x: 190, y: 480), toward: submenu))
        #expect(!MenuPanelLayout.heads(from: from, to: CGPoint(x: 202, y: 440), toward: submenu))
        #expect(MenuPanelLayout.heads(from: CGPoint(x: 700, y: 400), to: CGPoint(x: 690, y: 398), toward: submenu))
    }

    @Test func aClickLeavesTheMenuOpenAndADragPicks() {
        #expect(!MenuPanelLayout.picksOnRelease(held: 0.1, moved: 2))
        #expect(MenuPanelLayout.picksOnRelease(held: 0.6, moved: 0))
        #expect(MenuPanelLayout.picksOnRelease(held: 0.1, moved: 40))
    }

    @Test func typingFindsARow() {
        let rows: [String?] = ["Copy", nil, "Color", "Élan", "Close"]
        #expect(MenuPanelLayout.row(typed: "c", in: rows, after: nil) == 0)
        #expect(MenuPanelLayout.row(typed: "c", in: rows, after: 0) == 2)
        #expect(MenuPanelLayout.row(typed: "c", in: rows, after: 4) == 0)
        #expect(MenuPanelLayout.row(typed: "cl", in: rows, after: 0) == 4)
        #expect(MenuPanelLayout.row(typed: "e", in: rows, after: nil) == 3)
        #expect(MenuPanelLayout.row(typed: "z", in: rows, after: nil) == nil)
    }

    @Test func linesStandOnlyBetweenRows() {
        #expect(MenuPanelLayout.shown([.line, .item, .line, .line, .heading, .item, .line]) == [1, 2, 4, 5])
        #expect(MenuPanelLayout.shown([.line]).isEmpty)
    }
}
