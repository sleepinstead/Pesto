import Testing
@testable import PestoCore

/// Arc's address panel from the sidebar (bug-663), as measured in offline Arc 1.174.
struct SidebarAddressPanelTests {
    /// Arc's field for addresses of 22 to 101 characters (their widths in 13 pt medium) and its panel:
    /// 240 for short ones, the text's width as it grows, 610 at most; the panel 110 more.
    @Test(.bug(id: "bug-663"),
          arguments: [(0.0, 350.0), (160.0, 350.0), (244.9, 356.9), (387.7, 499.7), (667.8, 720.0)])
    func widthFollowsTheAddress(textWidth: Double, panel: Double) {
        #expect(abs(SidebarAddressPanel.width(textWidth: textWidth, available: 1700) - panel) < 0.01)
    }

    /// The command bar's rows under a 45 pt input row; no rows leave the input row.
    @Test(.bug(id: "bug-663"))
    func heightHoldsTheRows() {
        #expect(SidebarAddressPanel.height(rows: 5) == 281)
        #expect(SidebarAddressPanel.height(rows: 0) == SidebarAddressPanel.inputHeight)
        #expect(SidebarAddressPanel.height(rows: 1) == 45 + 8 + 44 + 8)
    }

    /// A narrow window keeps the panel inside it, 8 pt from its edge.
    @Test(.bug(id: "bug-663"))
    func narrowWindowKeepsItInside() {
        #expect(SidebarAddressPanel.width(textWidth: 667.8, available: 500) == 492)
        #expect(SidebarAddressPanel.width(textWidth: 0, available: 5) == 0)
    }
}
