import PestoCore
import CoreGraphics
import Testing

struct FolderPreviewRowsTests {
    /// The shown part of a scrolling preview: six rows and a bit (320 pt less the search field).
    let height: CGFloat = 271

    @Test func thePointerHoversTheRowItIsOn() {
        #expect(FolderPreviewRows.row(atY: 2, offset: 0, height: height, count: 10) == nil)
        #expect(FolderPreviewRows.row(atY: 4, offset: 0, height: height, count: 10) == 0)
        #expect(FolderPreviewRows.row(atY: 48.9, offset: 0, height: height, count: 10) == 0)
        #expect(FolderPreviewRows.row(atY: 49, offset: 0, height: height, count: 10) == 1)
        #expect(FolderPreviewRows.row(atY: 120, offset: 0, height: height, count: 10) == 2)
    }

    /// The list scrolls under a pointer that stays put: the row now under it is the hovered one,
    /// and only that one (bug-544).
    @Test(.bug(id: "bug-544"))
    func aScrollMovesTheHoverToTheRowNowUnderThePointer() {
        let still: CGFloat = 120
        #expect(FolderPreviewRows.row(atY: still, offset: 0, height: height, count: 10) == 2)
        #expect(FolderPreviewRows.row(atY: still, offset: 3 * FolderPreviewRows.rowPitch, height: height, count: 10) == 5)
        #expect(FolderPreviewRows.row(atY: still, offset: 100, height: height, count: 10) == 4)
    }

    @Test func nothingIsHoveredPastTheRowsOrOffTheList() {
        // Four rows end at 184 pt; the panel is taller than that only while filtering keeps it.
        #expect(FolderPreviewRows.row(atY: 190, offset: 0, height: height, count: 4) == nil)
        #expect(FolderPreviewRows.row(atY: -1, offset: 90, height: height, count: 10) == nil)
        #expect(FolderPreviewRows.row(atY: height, offset: 0, height: height, count: 10) == nil)
        #expect(FolderPreviewRows.row(atY: 10, offset: 0, height: height, count: 0) == nil)
    }

    /// The last tab is the last row the keys reach, and with no tab found there is none.
    @Test func theKeysStopOnTheLastTab() {
        #expect(FolderPreviewRows.keyboardRow(1 + 1, tabs: 2) == 1)
        #expect(FolderPreviewRows.keyboardRow(0, tabs: 2) == 0)
        #expect(FolderPreviewRows.keyboardRow(0, tabs: 0) == nil)
    }

    /// ↓ on the last row goes round to the first and ↑ on the first to the last (bug-1879).
    @Test(.bug(id: "bug-1879"))
    func theArrowsGoRoundPastEitherEnd() {
        #expect(FolderPreviewRows.step(from: 0, by: 1, tabs: 3) == 1)
        #expect(FolderPreviewRows.step(from: 2, by: 1, tabs: 3) == 0)
        #expect(FolderPreviewRows.step(from: 0, by: -1, tabs: 3) == 2)
        #expect(FolderPreviewRows.step(from: 2, by: -1, tabs: 3) == 1)
    }

    /// One row stays put either way, no row gives none, and a row past the end (a search that shortened the list) steps
    /// from the last.
    @Test(.bug(id: "bug-1879"))
    func oneRowOrNoneAndARowPastTheEnd() {
        #expect(FolderPreviewRows.step(from: 0, by: 1, tabs: 1) == 0)
        #expect(FolderPreviewRows.step(from: 0, by: 1, tabs: 0) == nil)
        #expect(FolderPreviewRows.step(from: 7, by: -1, tabs: 3) == 1)
    }
}
