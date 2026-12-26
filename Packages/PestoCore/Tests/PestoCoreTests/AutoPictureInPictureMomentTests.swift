import PestoCore
import Foundation
import Testing

struct AutoPictureInPictureMomentTests {

    /// Arc opens the automatic Picture in Picture on a tab switch, not on a space switch (bug-703).
    @Test(.bug(id: "bug-703"))
    func aTabSwitchOpensItAndASpaceSwitchDoesNot() {
        let home = UUID(), work = UUID()
        #expect(AutoPictureInPictureMoment.opensOnLeaving(from: home, to: home), "another tab in the same space")
        #expect(!AutoPictureInPictureMoment.opensOnLeaving(from: home, to: work), "another space")
        #expect(AutoPictureInPictureMoment.opensOnLeaving(from: nil, to: home), "the window's first pages")
    }

    /// Settings' "Also when you switch to another space" (bug-1044, not in Arc): a space switch opens it too; off, as Arc
    /// (bug-703) and as files from before the switch load.
    @Test(.bug(id: "bug-1044"))
    func aSpaceSwitchOpensItWhenAskedTo() {
        let home = UUID(), work = UUID()
        #expect(AutoPictureInPictureMoment.opensOnLeaving(from: home, to: work, alsoOnSpaceSwitch: true))
        #expect(!AutoPictureInPictureMoment.opensOnLeaving(from: home, to: work, alsoOnSpaceSwitch: false), "off: Arc's way")
        #expect(AutoPictureInPictureMoment.opensOnLeaving(from: home, to: home, alsoOnSpaceSwitch: false), "a tab switch, either way")
        #expect(!AppSettings().autoPictureInPictureOnSpaceSwitch, "off by default")
        let old = try! JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(!old.autoPictureInPictureOnSpaceSwitch, "an older settings file keeps Arc's way")
    }

    /// bug-1052: YouTube playing, another tab opens its Picture in Picture, another space doesn't. That is Arc's way (bug-703),
    /// so it stays the default; the switch from bug-1044 makes the space switch open it too, as the reporter expected.
    @Test(.bug(id: "bug-1052"))
    func aSpaceSwitchFollowsTheSettingAndATabSwitchAlwaysOpensIt() {
        let youtube = UUID(), other = UUID()
        let settings = AppSettings()
        #expect(settings.autoPictureInPicture, "automatic Picture in Picture is on")
        #expect(AutoPictureInPictureMoment.opensOnLeaving(from: youtube, to: youtube,
                                                           alsoOnSpaceSwitch: settings.autoPictureInPictureOnSpaceSwitch), "another tab")
        #expect(!AutoPictureInPictureMoment.opensOnLeaving(from: youtube, to: other,
                                                            alsoOnSpaceSwitch: settings.autoPictureInPictureOnSpaceSwitch), "another space, by default: Arc's way")
        var on = settings
        on.autoPictureInPictureOnSpaceSwitch = true
        #expect(AutoPictureInPictureMoment.opensOnLeaving(from: youtube, to: other,
                                                           alsoOnSpaceSwitch: on.autoPictureInPictureOnSpaceSwitch), "another space, with the switch on")
    }

    /// Watching in full screen, every swipe to another desktop put the video in Picture in Picture over that one, and every
    /// swipe back took it home (bug-2305): what is full screen stays there.
    @Test(.bug(id: "bug-2305"))
    func aFullScreenWindowOutOfSightOpensNothing() {
        #expect(!AutoPictureInPictureMoment.opensOutOfSight(windowFullScreen: true, pageFullScreen: false), "the window, by its green button")
        #expect(!AutoPictureInPictureMoment.opensOutOfSight(windowFullScreen: true, pageFullScreen: true), "the video")
        #expect(!AutoPictureInPictureMoment.opensOutOfSight(windowFullScreen: false, pageFullScreen: true), "the video, on its way there")
        #expect(AutoPictureInPictureMoment.opensOutOfSight(windowFullScreen: false, pageFullScreen: false), "a window under another app's")
    }

    /// bug-1044 (0.1.64): Meet in Work, a switch to Personal opened no window when a video of Personal was in Picture in
    /// Picture: Chrome opens a call's window only when none is up, and Pesto asked before the video had gone home. The
    /// call waits for that window to close; a video tab left, or a call with nothing coming home, goes at once.
    @Test(.bug(id: "bug-1044"))
    func aCallWaitsForAVideoComingHomeToCloseItsWindow() {
        #expect(AutoPictureInPictureMoment.callWaitsForWindow(isCall: true, videoComesHome: true))
        #expect(!AutoPictureInPictureMoment.callWaitsForWindow(isCall: true, videoComesHome: false), "no window up: asked at once")
        #expect(!AutoPictureInPictureMoment.callWaitsForWindow(isCall: false, videoComesHome: true),
                "a video left: its own request, which replaces the window")
    }

    /// A tab that still says it's in Picture in Picture with no window up has lost its window once the window had
    /// time to come, and leaving it asks for the window again (bug-2210: Hotstar's next episode closed it unheard).
    @Test(.bug(id: "bug-2210"))
    func aPageInPictureInPictureWithNoWindowUpHasLostIt() {
        let entered = Date(timeIntervalSinceReferenceDate: 1000)
        let later = entered.addingTimeInterval(AutoPictureInPictureMoment.windowGrace)
        #expect(AutoPictureInPictureMoment.lostWindow(inPictureInPictureSince: entered, now: later, windowUp: false))
        #expect(!AutoPictureInPictureMoment.lostWindow(inPictureInPictureSince: entered, now: later, windowUp: true),
                "its window is up")
        #expect(!AutoPictureInPictureMoment.lostWindow(inPictureInPictureSince: entered, now: entered.addingTimeInterval(0.5),
                                                       windowUp: false),
                "just entered: the window is still on its way")
        #expect(!AutoPictureInPictureMoment.lostWindow(inPictureInPictureSince: nil, now: later, windowUp: false),
                "not in Picture in Picture")
    }
}
