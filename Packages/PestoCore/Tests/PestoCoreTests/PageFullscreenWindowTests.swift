import PestoCore
import Testing

/// A main window's full screen for a page's own (a video's full-screen button), as in Arc and Chrome.
struct PageFullscreenWindowTests {
    @Test(.bug(id: "bug-636")) func aWindowTheVideoTookFullScreenComesBack() {
        var w = PageFullscreenWindow()
        #expect(w.page(fullscreen: true, windowFullscreen: false, closing: false) == .enter)
        #expect(w.enteredForPage, "not remembered for the next launch (bug-426): the video took it there")
        // ⌘W on the video's tab: its page leaves full screen with it.
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .leave)
        #expect(!w.enteredForPage)
        // The window's own word that it left changes nothing more.
        #expect(w.page(fullscreen: false, windowFullscreen: false, closing: false) == .stay)
    }

    @Test(.bug(id: "bug-636")) func aWindowTheUserMadeFullScreenStays() {
        var w = PageFullscreenWindow()
        #expect(w.page(fullscreen: true, windowFullscreen: true, closing: false) == .stay)
        #expect(!w.enteredForPage)
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .stay)
    }

    @Test(.bug(id: "bug-636")) func aClosingWindowLeavesItsFullScreenItself() {
        // ⌘Q putting the window in the menu bar, or the window closing, closes its pages first: the window
        // takes itself out of full screen once, so a page leaving on the way doesn't toggle it as well.
        var w = PageFullscreenWindow()
        _ = w.page(fullscreen: true, windowFullscreen: false, closing: false)
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: true) == .stay)
        #expect(w.enteredForPage, "still the page's full screen, so it isn't remembered for the next launch")
        w.windowLeftFullScreen()
        #expect(!w.enteredForPage)
    }

    @Test(.bug(id: "bug-636")) func theUserLeavingFirstForgetsThePage() {
        // The green button or ⌃⌘F while the video is full screen: the window is the user's again.
        var w = PageFullscreenWindow()
        _ = w.page(fullscreen: true, windowFullscreen: false, closing: false)
        w.windowLeftFullScreen()
        #expect(w.page(fullscreen: false, windowFullscreen: false, closing: false) == .stay)
        #expect(w.page(fullscreen: true, windowFullscreen: true, closing: false) == .stay)
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .stay)
    }

    /// Back from Picture in Picture, a video's full-screen button pressed while the window was still leaving the full screen
    /// the video had before: AppKit still calls that window full screen, so nothing was asked of it, and once it had left
    /// it took the video out again (bug-2306).
    @Test(.bug(id: "bug-2306")) func aPageAskingWhileTheWindowLeavesGetsItBack() {
        var w = PageFullscreenWindow()
        #expect(w.page(fullscreen: true, windowFullscreen: false, closing: false) == .enter)
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .leave)
        w.windowLeavesFullScreen()
        #expect(w.page(fullscreen: true, windowFullscreen: true, closing: false) == .stay, "AppKit drops what is asked on the way out")
        let again = w.windowLeftFullScreen()
        #expect(again, "now it goes back in, with the page")
        #expect(w.enteredForPage, "the page's full screen, not the user's")
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .leave)
        w.windowLeavesFullScreen()
        let onceMore = w.windowLeftFullScreen()
        #expect(!onceMore, "asked once, it goes once")
    }

    @Test(.bug(id: "bug-2306")) func aPageThatChangedItsMindDoesNotBringTheWindowBack() {
        var w = PageFullscreenWindow()
        w.windowLeavesFullScreen()
        _ = w.page(fullscreen: true, windowFullscreen: true, closing: false)
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .stay)
        let left = w.windowLeftFullScreen()
        #expect(!left)
        // The user leaving with the green button while a video is full screen: nobody asked on the way out.
        _ = w.page(fullscreen: true, windowFullscreen: false, closing: false)
        w.windowLeavesFullScreen()
        let byUser = w.windowLeftFullScreen()
        #expect(!byUser)
    }

    @Test(.bug(id: "bug-2306")) func aWindowThatCouldNotLeaveKeepsThePageThatAsked() {
        var w = PageFullscreenWindow()
        w.windowLeavesFullScreen()
        _ = w.page(fullscreen: true, windowFullscreen: true, closing: false)
        w.windowFailedToLeaveFullScreen()
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .leave, "it is the page's now")
    }

    @Test func aFailedEntryTakesThePageOutOfItsFullScreen() {
        // AppKit announced the window's entry and then failed it (a locked screen): the window stays a window, so
        // the video that asked leaves its full screen, as in Chrome, and the window is the user's again.
        var w = PageFullscreenWindow()
        #expect(w.page(fullscreen: true, windowFullscreen: false, closing: false) == .enter)
        let pageLeaves = w.windowFailedToEnterFullScreen()
        #expect(pageLeaves, "the page doesn't stay in its full-screen form in a window")
        #expect(!w.enteredForPage, "the user's own full screen after it is remembered for the next launch (bug-426)")
        #expect(w.page(fullscreen: false, windowFullscreen: false, closing: false) == .stay)
        // The user's own full screen afterwards, and a video in it: the window stays when the video leaves.
        #expect(w.page(fullscreen: true, windowFullscreen: true, closing: false) == .stay)
        #expect(w.page(fullscreen: false, windowFullscreen: true, closing: false) == .stay,
                "the window the user made full screen stays when the video leaves")
    }

    @Test func aFailedEntryNoPageAskedForLeavesThePagesAlone() {
        // The green button or ⌃⌘F failing: no page took the window there.
        var user = PageFullscreenWindow()
        let userPageLeaves = user.windowFailedToEnterFullScreen()
        #expect(!userPageLeaves)
        // AppKit can send windowDidExitFullScreen before windowDidFailToEnterFullScreen: the page left with the first.
        var exited = PageFullscreenWindow()
        _ = exited.page(fullscreen: true, windowFullscreen: false, closing: false)
        exited.windowLeftFullScreen()
        let exitedPageLeaves = exited.windowFailedToEnterFullScreen()
        #expect(!exitedPageLeaves)
    }
}
