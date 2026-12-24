import CoreGraphics
import PestoCore
import Testing

/// Picked tabs dragged in the sidebar float as one stack with their count, as in Arc and Dia.
struct SidebarDragStackTests {
    /// A drag of several picked tabs floats them as one stack with their count, as Arc and Dia show it: the row in
    /// front, one card behind it, two once 5 or more fold, and the count in a badge on the row's top right corner. One
    /// tab floats its row alone, with no count.
    @Test func severalPickedTabsFloatAsOneStackWithTheirCount() {
        let row = CGSize(width: 304, height: 38)
        #expect(SidebarDragStack.stack(row: row, count: 1, label: 7) == nil)

        let two = SidebarDragStack.stack(row: row, count: 2, label: 7)
        #expect(two?.cards == [CGRect(x: 4, y: 4, width: 304, height: 38)])

        // Three tabs: one card behind, 4 pt further right and down.
        guard let three = SidebarDragStack.stack(row: row, count: 3, label: 7) else { Issue.record("no stack"); return }
        #expect(three.cards == two?.cards)
        // One digit: a round badge, 6 pt past the row's top right corner.
        #expect(three.badge == CGRect(x: 304 + 6 - 18, y: -6, width: 18, height: 18))
        #expect(three.frame == CGRect(x: 0, y: -6, width: 310, height: 48))
        #expect(SidebarDragStack.stack(row: row, count: 4, label: 7) == three)

        // Five fold: two cards behind, back first, each 4 pt further right and down.
        guard let five = SidebarDragStack.stack(row: row, count: 5, label: 7) else { Issue.record("no stack"); return }
        #expect(five.cards == [CGRect(x: 8, y: 8, width: 304, height: 38), CGRect(x: 4, y: 4, width: 304, height: 38)])
        #expect(five.badge == three.badge)
        #expect(five.frame == CGRect(x: 0, y: -6, width: 312, height: 52))

        // Twelve tabs show two cards behind, as five do, and a badge wide enough for "12".
        guard let twelve = SidebarDragStack.stack(row: row, count: 12, label: 13.4) else { Issue.record("no stack"); return }
        #expect(twelve.cards == five.cards)
        #expect(twelve.badge.width == 24 && twelve.badge.maxX == three.badge.maxX)
        #expect(twelve.frame == five.frame)
    }

    /// The stack's row names what it carries, not only the pressed tab: the picked tabs in list order, the order they
    /// land in. Up to 4 by their titles, "B, C, D"; 5 or more fold, and it names the first and counts the rest, "B and
    /// 11 more". One tab shows its own title.
    @Test func theStackNamesItsPickedTabsAndFoldedNamesTheFirstAndCountsTheRest() {
        #expect(SidebarDragStack.stackTitle([]) == nil)
        #expect(SidebarDragStack.stackTitle(["B"]) == nil)
        #expect(SidebarDragStack.stackTitle(["B", "C"]) == "B, C")
        #expect(SidebarDragStack.stackTitle(["B", "C", "D"]) == "B, C, D")
        #expect(SidebarDragStack.stackTitle(["B", "C", "D", "G"]) == "B, C, D, G")
        #expect(SidebarDragStack.stackTitle(["B", "C", "D", "G", "H"]) == "B and 4 more")
        #expect(SidebarDragStack.stackTitle("BCDEFGHIJKLM".map(String.init)) == "B and 11 more")
    }
}
