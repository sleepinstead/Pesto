import CoreGraphics
import Testing
@testable import PestoCore

@Suite struct CommandBarLayoutTests {
    /// The field alone, then the rows with the same room over, beside and under them.
    @Test func theBarGrowsByWholeRows() {
        #expect(CommandBarLayout.height(rows: 0) == 62)
        let five: CGFloat = 298
        #expect(CommandBarLayout.height(rows: 5) == five, "8 over the rows, 5 of 44, 8 under")
        #expect(CommandBarLayout.height(rows: 3) - CommandBarLayout.height(rows: 2) == CommandBarLayout.row)
    }

    /// The glyph is centred over the icon tiles and the typed text starts where the titles do.
    @Test func theFieldLinesUpWithTheRows() {
        #expect(CommandBarLayout.glyphCenterX == 28)
        #expect(CommandBarLayout.textX == 54)
        #expect(CommandBarLayout.rowCorner + CommandBarLayout.inset == CommandBarLayout.corner)
    }

    @Test func aShortcutIsToldFromWords() {
        #expect(CommandBarLayout.isShortcut("⌘T") && CommandBarLayout.isShortcut("⌥⌘N"))
        #expect(!CommandBarLayout.isShortcut("Switch to Tab") && !CommandBarLayout.isShortcut("Quick Action"))
    }

    /// Over the sidebar's address and over a page's toolbar the rows are the same, under that field.
    @Test func everyBarHasTheSameRows() {
        for rows in 0...5 {
            let list = CommandBarLayout.height(rows: rows) - CommandBarLayout.field
            #expect(SidebarAddressPanel.height(rows: rows) - SidebarAddressPanel.inputHeight == Double(list))
            #expect(DeveloperBarPanel.height(rows: rows) - DeveloperBarPanel.inputHeight == Double(list))
            #expect(ToolbarAddressPanel.height(rows: rows, barHeight: 32) - 32 == Double(list))
        }
    }

    /// Little Window's card (⌥⌘N) is the bar with its five rows, inside the window's rim.
    @Test func theRowsFillTheCard() {
        #expect(LittleCard.size.height == CommandBarLayout.height(rows: CommandBarRowWindow.visibleRows) + 2 * LittleCard.rim)
    }

    @Test func aRowNamesItsAddressOnce() {
        #expect(CommandBarLayout.detail(title: "Example Domain", address: "example.com") == "example.com")
        #expect(CommandBarLayout.detail(title: "Example.com", address: "example.com") == nil)
        #expect(CommandBarLayout.detail(title: "Settings", address: nil) == nil)
        #expect(CommandBarLayout.detail(title: "http://shop.example/long.html", address: "shop.example/long.html") == nil, "⌘L lists the page's own address")
        #expect(CommandBarLayout.detail(title: "https://www.example.com/", address: "example.com") == nil)
        #expect(CommandBarLayout.detail(title: "https://example.com/a/very/long/path", address: "example.com/a/very…") == nil)
        #expect(CommandBarLayout.detail(title: "https://example.com/b", address: "example.com/a/very…") == "example.com/a/very…")
    }
}
