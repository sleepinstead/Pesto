import PestoCore
import Testing

/// Sidebar rows tell accessibility which tab is open and whether a folder is open, as Arc's do (bug-1084 bug-1085).
struct SidebarRowAccessibilityTests {
    @Test(.bug(id: "bug-1085"))
    func theOpenTabsRowIsSelected() {
        #expect(SidebarRowAccessibility.selected(openInWindow: true))
        #expect(!SidebarRowAccessibility.selected(openInWindow: false))
    }

    @Test(.bug(id: "bug-1084"))
    func aFolderOffersTheActionThatTurnsIt() {
        #expect(SidebarRowAccessibility.folderAction(expanded: false) == .expand)
        #expect(SidebarRowAccessibility.folderAction(expanded: true) == .collapse)
        #expect(SidebarRowAccessibility.FolderAction.expand.rawValue == "Expand" && SidebarRowAccessibility.FolderAction.expand.opens)
        #expect(SidebarRowAccessibility.FolderAction.collapse.rawValue == "Collapse" && !SidebarRowAccessibility.FolderAction.collapse.opens)
    }
}
