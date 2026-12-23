import PestoCore
import Testing

/// The sidebar's rows hold still under a drag, as Arc's do (bug-1760).
struct SidebarDragStillTests {
    @Test(.bug(id: "bug-1760"))
    func theRowsBesideArcsLineStayInPlace() {
        // Pesto moved them 3 pt apart.
        #expect(SidebarDragStill.lineNudge == 0)
    }

    @Test(.bug(id: "bug-1760"))
    func noRowTakesTheHoverUnderADrag() {
        // The row under a dragged tab showed its fill and ✕, which cut its title shorter.
        #expect(!SidebarDragStill.hovers(dragging: true))
        #expect(SidebarDragStill.hovers(dragging: false))
    }
}
