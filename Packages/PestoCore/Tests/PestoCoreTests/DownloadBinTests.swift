import Foundation
import PestoCore
import Testing

/// The download indicator over the Downloads button and the speed on Library ▸ Downloads, as in Arc 1.175 (bug-1172).
struct DownloadBinTests {
    /// While the download runs the badge stands alone where the file lands later; Pesto drew the file's white document
    /// there, under a grey ring.
    @Test(.bug(id: "bug-1172"))
    func theBadgeStandsInForTheFileWhileItRuns() {
        #expect(!DownloadBin.showsFile(running: true))
        #expect(DownloadBin.showsFile(running: false))
        #expect(DownloadBin.badgeSize == 20)
        #expect(DownloadBin.rowBadgeSize == 24)
        // Arc's blue, not the sidebar's ink.
        #expect(DownloadBin.ink == RGB(0x2A / 255.0, 0x2E / 255.0, 0xFF / 255.0))
    }

    /// With "Ask Where to Save Each File" the animation and the bin wait for the save panel's answer: a download with no
    /// file name yet is still asking, and one cancelled there never gets one. Pesto threw the file at the Downloads button
    /// while the panel was open, and after Cancel. A profile that doesn't ask has nothing to wait for (bug-491's bin).
    @Test(.bug(id: "bug-1645"))
    func theAnimationWaitsForTheSavePanel() {
        #expect(!DownloadBin.flies(asksWhereToSave: true, hasFileName: false))
        #expect(DownloadBin.flies(asksWhereToSave: true, hasFileName: true))
        #expect(DownloadBin.flies(asksWhereToSave: false, hasFileName: false))
        #expect(DownloadBin.flies(asksWhereToSave: false, hasFileName: true))
    }

    /// bug-1718, 0.1.71 on macOS 27): hovering the download's thumbnail over the Downloads button
    /// didn't open the downloads list; only the button under it did. The thumbnail hangs up and to the right of the
    /// button and takes its clicks as the button's once it has a file (bug-491), so its hover is the button's too: the list
    /// opens wherever a click would open the Library. Without a file it leaves the button beside it alone, as its clicks do.
    @Test(.bug(id: "bug-1718"))
    func theThumbnailOpensTheListOnHoverAsTheButtonDoes() {
        // A 28 pt button, its 32 pt bin 9 pt right and 12 pt up (a flipped view: y down), as LibraryButtonView lays them.
        let button = CGRect(x: 0, y: 0, width: 28, height: 28)
        let bin = CGRect(x: 7, y: -14, width: 32, height: 32)
        let area = DownloadBin.hoverArea(button: button, bin: bin, binHasFile: true)
        #expect(area.contains(CGPoint(x: 30, y: -8)), "the thumbnail's top right, outside the button")
        #expect(area.contains(CGPoint(x: 14, y: 14)), "the button")
        #expect(area.contains(bin) && area.contains(button))
        #expect(DownloadBin.hoverArea(button: button, bin: bin, binHasFile: false) == button)
        #expect(DownloadBin.hoverArea(button: button, bin: nil, binHasFile: true) == button)
    }

    /// Hovering a running download shows its speed, in the sizes the rows use.
    @Test(.bug(id: "bug-1172"))
    func aRunningDownloadShowsItsSpeed() {
        #expect(DownloadRow.speedText(9_700_000) == "9.7 MB/s")
        #expect(DownloadRow.speedText(3_000_000) == "3 MB/s")
        #expect(DownloadRow.speedText(512) == "512 bytes/s")
        #expect(DownloadRow.speedText(nil) == nil)
        #expect(DownloadRow.speedText(0) == nil)
        #expect(DownloadRow.speedText(.infinity) == nil)
    }

    /// A Little Window's download lands on the main window's Downloads button. With that window full screen on another
    /// Space, Pesto still threw the glyph at it: the flight's panel, a child window, brought the window into view for a
    /// moment. The glyph only flies at a window on the Space in front with its Downloads button shown.
    @Test(.bug(id: "bug-1459"))
    func theGlyphFliesOnlyAtAWindowOnTheSpaceInFront() {
        #expect(DownloadBin.flies(windowVisible: true, onActiveSpace: true, buttonShown: true))
        // Full screen on another Space: visible to AppKit, but not in front.
        #expect(!DownloadBin.flies(windowVisible: true, onActiveSpace: false, buttonShown: true))
        // Minimised or hidden, or the sidebar (and its Downloads button) out of sight.
        #expect(!DownloadBin.flies(windowVisible: false, onActiveSpace: false, buttonShown: true))
        #expect(!DownloadBin.flies(windowVisible: true, onActiveSpace: true, buttonShown: false))
    }
}

/// A download that starts flies into the sidebar's Downloads icon, and the Downloads menu opens from it.
@Suite struct DownloadStartTests {
    /// With a Downloads button in the toolbar too, the glyph flew there and the menu opened there: the one furthest right won.
    @Test func theSidebarsIconComesBeforeTheToolbars() {
        let sidebar = PanelButton(x: 260, comesFirst: true), toolbar = PanelButton(x: 1200)
        #expect(PanelButton.pick([toolbar, sidebar]) == 1)
        #expect(PanelButton.pick([sidebar, toolbar]) == 0)
        // Hidden sidebar: the toolbar's. None at all: nothing to fly at.
        #expect(PanelButton.pick([toolbar]) == 0)
        #expect(PanelButton.pick([]) == nil)
    }

    @Test func aPressedButtonOpensItsOwnMenu() {
        #expect(PanelButton.pick([PanelButton(x: 260, comesFirst: true), PanelButton(x: 1200, pressed: true)]) == 1)
    }

    /// Search and Extensions keep to the one furthest right.
    @Test func withoutAFirstOneTheRightmostWins() {
        #expect(PanelButton.pick([PanelButton(x: 40), PanelButton(x: 900), PanelButton(x: 300)]) == 1)
    }

    @Test func theMenuOpensAsTheGlyphLands() {
        #expect(DownloadBin.opensList(landed: true, panelOpen: false, dialogOpen: false, otherWindowInFront: false))
        #expect(!DownloadBin.opensList(landed: false, panelOpen: false, dialogOpen: false, otherWindowInFront: false))
        #expect(!DownloadBin.opensList(landed: true, panelOpen: true, dialogOpen: false, otherWindowInFront: false))
        #expect(!DownloadBin.opensList(landed: true, panelOpen: false, dialogOpen: true, otherWindowInFront: false))
        #expect(!DownloadBin.opensList(landed: true, panelOpen: false, dialogOpen: false, otherWindowInFront: true))
    }

    @Test func itGoesByItselfUnlessItIsUsed() {
        #expect(!DownloadBin.listLeaves(taken: false, idle: 3.9))
        #expect(DownloadBin.listLeaves(taken: false, idle: 4))
        #expect(!DownloadBin.listLeaves(taken: true, idle: 60))
    }

    /// It listed up to 100 downloads and grew to 620 pt.
    @Test func theMenuStaysSmall() {
        let full = ListPanelLayout.Small.height(downloads: DownloadBin.listed, links: 2)
        #expect(full == 308)
        #expect(ListPanelLayout.Small.width < ListPanelLayout.width)
    }
}

@Suite struct DownloadBinNoCheckTests {
    @Test(.bug(id: "bug-1747"))
    func theBadgeGoesWithNoCheck() {
        #expect(!DownloadBin.marksFinish(finished: true))
        #expect(!DownloadBin.marksFinish(finished: false))
    }
}
