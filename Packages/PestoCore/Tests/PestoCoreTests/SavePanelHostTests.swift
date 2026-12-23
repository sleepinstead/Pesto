import PestoCore
import Testing

/// Which of Pesto's windows a download's save panel opens on (bug-1459).
struct SavePanelHostTests {
    typealias C = SavePanelHost.Candidate
    let fullScreenElsewhere = C(visible: true, onActiveSpace: false, hasSheet: false)
    let littleWindow = C(visible: true, onActiveSpace: true, hasSheet: false)

    @Test(.bug(id: "bug-1459"))
    func aFullScreenWindowOnAnotherSpaceIsPassedOverForTheWindowInFront() {
        // Pesto's frontmost window is the browser window, full screen on its own Space; the Little Window the download
        // came from is on the desktop in front. The sheet on the browser window brought its Space forward.
        #expect(SavePanelHost.pick([fullScreenElsewhere, littleWindow]) == .sheet(on: 1))
    }

    @Test(.bug(id: "bug-1459"))
    func withNoWindowOnTheSpaceInFrontThePanelOpensOnItsOwn() {
        #expect(SavePanelHost.pick([fullScreenElsewhere]) == .ownPanel)
        #expect(SavePanelHost.pick([]) == .ownPanel)
        #expect(SavePanelHost.pick([C(visible: false, onActiveSpace: true, hasSheet: false)]) == .ownPanel)
    }

    @Test(.bug(id: "bug-1459"))
    func theWindowInFrontKeepsThePanelAndOneWithASheetGetsAPanelBesideIt() {
        // As before: the key window takes the sheet; one already showing a sheet gets the panel on its own, not a
        // sheet on some other window.
        #expect(SavePanelHost.pick([littleWindow, fullScreenElsewhere]) == .sheet(on: 0))
        #expect(SavePanelHost.pick([C(visible: true, onActiveSpace: true, hasSheet: true), littleWindow]) == .ownPanel)
    }
}
