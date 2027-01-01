import HashCore
import Testing

/// Hash opened again while it runs (its Dock icon, Raycast, `open -a Hash`).
struct ReopenWindowTests {
    /// A Little Window was in front before switching away: macOS puts it back in front with the keyboard as Hash comes
    /// forward, and the reopen event keeps it in front instead of raising the browser window over it.
    @Test func theWindowWithTheKeyboardStaysInFront() {
        #expect(ReopenWindow.on(hashWindowOnScreen: true, hashWindowHasKeyboard: true) == .keyWindow)
    }

    /// A Raycast hotkey brought Hash forward (its menu bar showed) with none of its windows in front or holding the
    /// keyboard: the front one of Hash's windows comes forward, as before 1.0. It left the windows as they were.
    @Test(.bug(id: "bug-1789"))
    func withNoWindowHoldingTheKeyboardTheFrontOneComesForward() {
        #expect(ReopenWindow.on(hashWindowOnScreen: true, hashWindowHasKeyboard: false) == .frontWindow)
    }

    /// Nothing of Hash's on screen (the last browser window closed, Hash in the menu bar, every window minimized): the
    /// browser window comes back, as before.
    @Test func withNothingOnScreenTheBrowserWindowComesBack() {
        #expect(ReopenWindow.on(hashWindowOnScreen: false, hashWindowHasKeyboard: false) == .browserWindow)
        #expect(ReopenWindow.on(hashWindowOnScreen: false, hashWindowHasKeyboard: true) == .browserWindow)
    }

    /// Every window of Hash's minimized and a click on the Dock icon: the window minimized last comes back, as in Arc and
    /// every Mac app. Hash brings it back itself: AppKit would only if nothing else of Hash's were ordered in, and Chrome's
    /// windows that hold pages stay ordered in, unseen (bug-2069: once an installed site's window had opened, Chrome's own
    /// app delegate had taken the reopen from Hash's and the window stayed in the Dock).
    @Test(.bug(id: "bug-2069"))
    func withNothingOnScreenTheMinimizedWindowComesBack() {
        #expect(ReopenWindow.on(hashWindowOnScreen: false, hashWindowHasKeyboard: false, hashWindowMinimized: true) == .minimizedWindow)
        // Something of Hash's on screen: that one comes in front, and the minimized windows stay in the Dock.
        #expect(ReopenWindow.on(hashWindowOnScreen: true, hashWindowHasKeyboard: false, hashWindowMinimized: true) == .frontWindow)
        #expect(ReopenWindow.on(hashWindowOnScreen: true, hashWindowHasKeyboard: true, hashWindowMinimized: true) == .keyWindow)
        // Nothing minimized either (the last window closed, Hash in the menu bar): the browser window, as before.
        #expect(ReopenWindow.on(hashWindowOnScreen: false, hashWindowHasKeyboard: false, hashWindowMinimized: false) == .browserWindow)
    }

    /// What counts as one of Hash's windows on screen: shown, not minimized, not faded out. Chrome's window that holds a
    /// profile's pages is ordered in at alpha 0 and is never seen, so it doesn't; nor is a minimized window.
    @Test(.bug(id: "bug-2069"))
    func onlyAShownWindowCountsAsOnScreen() {
        #expect(ReopenWindow.countsOnScreen(visible: true, minimized: false, alpha: 1))
        #expect(!ReopenWindow.countsOnScreen(visible: true, minimized: false, alpha: 0))
        #expect(!ReopenWindow.countsOnScreen(visible: false, minimized: true, alpha: 1))
        #expect(!ReopenWindow.countsOnScreen(visible: false, minimized: false, alpha: 1))
    }
}
