import PestoCore
import Foundation
import Testing

/// What a group can hold.
struct GroupNestingTests {
    /// A group holds a group and a ⌘-click group too; a Tidy Tabs group holds only tabs and splits, and
    /// sits in no group.
    @Test func aTidyTabsGroupHoldsOnlyTabsAndSplits() {
        var link = SidebarItem.folder("Group 1", parent: nil)
        link.linkGroup = true
        let folder = SidebarItem.folder("Trip", parent: nil), tidy = SidebarItem.tabGroup("Reading", parent: nil)
        let tab = SidebarItem.tab("https://t.example", parent: nil), split = SidebarItem.split(parent: nil)
        for group in [folder, link] {
            for item in [tab, split, folder, link] { #expect(GroupNesting.holds(item, in: group)) }
            #expect(!GroupNesting.holds(tidy, in: group), "a Tidy Tabs group sits at the top of Today")
        }
        #expect(GroupNesting.holds(tab, in: tidy) && GroupNesting.holds(split, in: tidy))
        for item in [folder, link, tidy] { #expect(!GroupNesting.holds(item, in: tidy)) }
    }
}
