import Foundation

/// What Hash does when it is opened again while it runs: a click on its Dock icon, or a launcher (Raycast, Spotlight,
/// `open -a Hash`) starting it, both of which send the reopen event after bringing Hash forward. Coming forward, macOS
/// usually has the window used last in front already, a Little Window too, and Hash leaves the order alone: it raised the
/// browser window over a Little Window every time, and getting back to it took a window switch. But a launcher's hotkey
/// can bring Hash forward with no window of its own in front (bug-1789: Hash's menu bar showed, its window stayed behind the
/// other app's), so the window with the keyboard is still ordered front, or, when none has it, the front one of Hash's
/// windows on screen. With nothing of Hash's on screen, the window minimized last comes back, as in every Mac app. Hash
/// brings it back itself: AppKit restores a minimized window only when nothing else of the app is ordered in, and
/// Chrome's windows that hold pages always are, unseen (bug-2069). Otherwise the browser window comes back: macOS has
/// nothing to bring back when the last browser window was closed (Hash only hides it) or put away in the menu bar.
public enum ReopenWindow: Equatable {
    /// The browser window, Little Window or Settings window with the keyboard comes in front, its Space shown. It was
    /// the one in front already when macOS brought Hash forward, so nothing goes over a Little Window.
    case keyWindow
    /// None of Hash's windows has the keyboard: the front one of them on screen comes in front and takes it.
    case frontWindow
    /// The browser window, Little Window or Settings window minimized last comes back out of the Dock.
    case minimizedWindow
    /// The browser window in use, shown (brought back if it was closed or put away).
    case browserWindow

    /// `hashWindowOnScreen`: a browser window, Little Window or Settings window counts as on screen (countsOnScreen).
    /// Panels (command bars, menus, a Peek) and Picture in Picture don't count: nothing to come back to.
    /// `hashWindowHasKeyboard`: one of those windows is the key window.
    /// `hashWindowMinimized`: one of those windows is minimized.
    public static func on(hashWindowOnScreen: Bool, hashWindowHasKeyboard: Bool, hashWindowMinimized: Bool = false) -> ReopenWindow {
        guard hashWindowOnScreen else { return hashWindowMinimized ? .minimizedWindow : .browserWindow }
        return hashWindowHasKeyboard ? .keyWindow : .frontWindow
    }

    /// Whether one of Hash's windows is on screen for the reopen: shown, not minimized and not faded out. Chrome's window
    /// that holds a profile's pages is ordered in at alpha 0, never seen, and doesn't count.
    public static func countsOnScreen(visible: Bool, minimized: Bool, alpha: Double) -> Bool {
        visible && !minimized && alpha > 0
    }
}
