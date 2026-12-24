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

    /// With "Ask Where to Save Each File" the list waits for the save panel's answer: a download with no file name yet is
    /// still asking, and one cancelled there never gets one. A profile that doesn't ask has nothing to wait for.
    @Test(.bug(id: "bug-1645"))
    func theListWaitsForTheSavePanel() {
        #expect(!DownloadBin.hasPlace(asksWhereToSave: true, hasFileName: false))
        #expect(DownloadBin.hasPlace(asksWhereToSave: true, hasFileName: true))
        #expect(DownloadBin.hasPlace(asksWhereToSave: false, hasFileName: false))
        #expect(DownloadBin.hasPlace(asksWhereToSave: false, hasFileName: true))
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
}

/// A download that finishes opens the Downloads menu from the sidebar's Downloads icon.
@Suite struct DownloadFinishTests {
    /// With a Downloads button in the toolbar too, the menu opened there: the one furthest right won.
    @Test func theSidebarsIconComesBeforeTheToolbars() {
        let sidebar = PanelButton(x: 260, comesFirst: true), toolbar = PanelButton(x: 1200)
        #expect(PanelButton.pick([toolbar, sidebar]) == 1)
        #expect(PanelButton.pick([sidebar, toolbar]) == 0)
        // Hidden sidebar: the toolbar's. None at all: nothing to hang from.
        #expect(PanelButton.pick([toolbar]) == 0)
        #expect(PanelButton.pick([]) == nil)
    }

    private func shows(setting: Bool = true, inView: Bool = true, fullscreen: Bool = false, panel: Bool = false, dialog: Bool = false,
                       other: Bool = false) -> Bool {
        DownloadBin.showsFinished(setting: setting, windowInView: inView, pageFullscreen: fullscreen, panelOpen: panel, dialogOpen: dialog,
                                  otherWindowInFront: other)
    }

    /// The menu opens by itself as a download finishes, with its switch in Settings ▸ Downloads on: never over a page in full
    /// screen (a video), another list or a dialog, nor behind a Little Window.
    @Test(.bug(id: "bug-2296"))
    func aFinishedDownloadShows() {
        #expect(shows())
        #expect(!shows(setting: false))
        #expect(!shows(fullscreen: true) && !shows(panel: true) && !shows(dialog: true) && !shows(other: true))
    }

    /// A Little Window's download finishes in the main window's list. With that window full screen on another Space, a panel
    /// opened over it brought the window into view.
    @Test(.bug(id: "bug-1459"))
    func onlyInAWindowOnTheSpaceInFront() {
        #expect(!shows(inView: false))
    }

    /// On unless switched off, also in settings saved before there was a switch, and found on the Downloads page.
    @Test func theSwitchIsOnUntilTurnedOff() throws {
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).showsFinishedDownloads)
        var off = AppSettings()
        off.showsFinishedDownloads = false
        #expect(try !JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(off)).showsFinishedDownloads)
    }

    /// It stays out while its menu is on its way and open, wherever the pointer is, and goes after.
    @Test(.bug(id: "bug-2296"))
    func theSidebarStaysOutUntilTheMenuCloses() {
        #expect(FloatingSidebarKeepOut(downloadShowing: true).staysOut(now: Date()))
        #expect(!FloatingSidebarKeepOut(downloadShowing: false).staysOut(now: Date()))
    }

    /// The menu and the sidebar both went in a tenth of a second, at the same moment ("very sudden and forced"). The menu
    /// fades into its button with the sidebar right behind it. Over two thirds of a second it was "way too slow".
    @Test(.bug(id: "bug-2297"))
    func theyLeaveOneAfterTheOther() {
        let leaves = DownloadBin.Leaving.self
        #expect(leaves.menuFade > 0.1 && leaves.menuFade <= 0.15)
        #expect(leaves.sidebarWait > 0 && leaves.sidebarWait <= leaves.menuFade)
        #expect(leaves.sidebarSlide >= 0.16 && leaves.sidebarWait + leaves.sidebarSlide <= 0.28)
        // A soft start, and a soft end.
        #expect(leaves.curve.x1 > leaves.curve.y1 && leaves.curve.y2 > leaves.curve.x2)
    }

    /// The sidebar came out in a tenth of a second and swung past its place, as for a pointer at the edge. For a download it
    /// comes at once and settles softly. Eased in over 0.45 s it was "really slow".
    @Test(.bug(id: "bug-2297"))
    func theSidebarComesAtOnceAndSettlesSoftly() {
        let comes = DownloadBin.Arriving.self
        #expect(comes.sidebarSlide >= 0.18 && comes.sidebarSlide <= 0.28)
        // Off at speed, slowing into its place, and never past it.
        #expect(comes.curve.y1 > comes.curve.x1 && comes.curve.y2 == 1 && comes.curve.x2 < 0.5)
        #expect(comes.menuFade <= 0.15 && comes.menuScale >= 0.9)
    }

    @Test func aPressedButtonOpensItsOwnMenu() {
        #expect(PanelButton.pick([PanelButton(x: 260, comesFirst: true), PanelButton(x: 1200, pressed: true)]) == 1)
    }

    /// Search and Extensions keep to the one furthest right.
    @Test func withoutAFirstOneTheRightmostWins() {
        #expect(PanelButton.pick([PanelButton(x: 40), PanelButton(x: 900), PanelButton(x: 300)]) == 1)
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
