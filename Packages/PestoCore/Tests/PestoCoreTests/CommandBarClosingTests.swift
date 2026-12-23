import PestoCore
import Testing

struct CommandBarClosingTests {
    /// bug-429: ⌘L in window 1, then a click in window 2. The bar lost the keys to window 2 and
    /// closed, and closing gave them back to window 1 in the middle of window 2 taking them: typing and
    /// paste went to window 1's page until Pesto was left and reopened. Arc leaves them with window 2.
    @Test(.bug(id: "bug-429"))
    func anotherWindowKeepsTheKeysItTook() {
        #expect(!CommandBarClosing.lostKeys(to: .otherWindow).barsWindowTakesKeys)
    }

    /// bug-551: ⌘T, some typing, another app and back: the bar was gone with what was typed.
    /// Arc 1.173.1 (measured 18 Nov 2026) keeps it open, its text kept and its field focused again.
    @Test(.bug(id: "bug-551"))
    func leavingPestoKeepsTheBarOpen() {
        #expect(!CommandBarClosing.closesBar(lostKeysTo: .none))
    }

    /// bug-1427: after ⌘Tab away and back the bar was still open and its field took the keys, where the report
    /// said Arc's field isn't focused. Arc 1.176.1 (measured 9 Dec 2026, offline, with real keys: ⌘T, "abc", ⌘Tab to
    /// another app and back, "x") keeps the bar open with its field focused, and the "x" goes into it ("abcx"). So
    /// leaving Pesto neither closes the bar nor sends the keys anywhere else when Pesto comes back.
    @Test(.bug(id: "bug-1427"))
    func comingBackFromAnotherAppGivesTheBarItsKeys() {
        #expect(!CommandBarClosing.closesBar(lostKeysTo: .none), "the bar stays open")
        #expect(CommandBarClosing.lostKeys(to: .none).barsWindowTakesKeys, "and its window takes the keys back")
    }

    /// ⌘T, then ⌘Tab to another app within the grace (bug-1427): the bar's panel doesn't take the keys back
    /// from that app, or what's typed there went into Pesto's bar. A page made behind the bar while Pesto stays in front
    /// still gives them back, as before.
    @Test(.bug(id: "bug-1427"))
    func leavingPestoRightAfterOpeningLeavesTheKeysWithTheOtherApp() {
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.2, byClick: false, pestoActive: false))
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.01, byClick: false, pestoActive: false))
        #expect(CommandBarClosing.takesKeysBack(secondsOpen: 0.2, byClick: false, pestoActive: true))
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.2, byClick: true, pestoActive: true))
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.7, byClick: false, pestoActive: true))
    }

    /// 5 Dec 2026: with the home page's search open, another app and back put the bar's panel up in the screen's
    /// bottom left on every return. That bar is the page's own field and has no panel: the field takes the keys again.
    @Test func comingBackGivesTheHomePagesSearchItsFieldNotAPanel() {
        #expect(CommandBarClosing.keysOnPestoBack(barInPage: true) == .pageField)
        #expect(CommandBarClosing.keysOnPestoBack(barInPage: false) == .panel)
    }

    /// A click on the bar's window or another Pesto window still closes it.
    @Test func aClickInPestoClosesTheBar() {
        #expect(CommandBarClosing.closesBar(lostKeysTo: .barsWindow))
        #expect(CommandBarClosing.closesBar(lostKeysTo: .otherWindow))
    }

    /// A pick or Escape hands the keys back to the window's page, as before.
    @Test func closedByTheBarFocusesItsWindow() {
        #expect(CommandBarClosing.byBar.barsWindowTakesKeys)
    }

    /// A click on the bar's own window (its page, sidebar or Peek) closes the bar and keeps the page
    /// focused; leaving Pesto leaves the window ready for the keys when Pesto comes back.
    @Test func ownWindowOrNoWindowTakesThemBack() {
        #expect(CommandBarClosing.lostKeys(to: .barsWindow).barsWindowTakesKeys)
        #expect(CommandBarClosing.lostKeys(to: .none).barsWindowTakesKeys)
    }

    /// bug-807: a click outside the bar in the first 0.6 s after ⌘T didn't close it. The bar took the
    /// keys back from anything in that time, meant for the page a new tab makes taking them on its own.
    /// A click is the person's: it closes the bar whenever it comes.
    @Test(.bug(id: "bug-807"))
    func aClickRightAfterOpeningClosesTheBar() {
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.2, byClick: true))
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.59, byClick: true))
        // The page taking them while the bar opens (no click): the bar takes them back, as before.
        #expect(CommandBarClosing.takesKeysBack(secondsOpen: 0.2, byClick: false))
        #expect(!CommandBarClosing.takesKeysBack(secondsOpen: 0.7, byClick: false))
    }
}
