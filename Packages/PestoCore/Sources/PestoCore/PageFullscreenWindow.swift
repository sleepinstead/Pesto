/// A main window's full screen for a page's own (a video's full-screen button, requestFullscreen), as in Arc
/// and Chrome: the window goes full screen with the page, and comes back when the page leaves it (Esc, the
/// player's button, or its tab closing with ⌘W, bug-636). A window the user had made full screen first stays.
public struct PageFullscreenWindow: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case stay, enter, leave
    }

    /// The window is full screen because a page asked: it is not remembered for the next launch (bug-426).
    public private(set) var enteredForPage = false
    /// The window is on its way out of full screen, about 0.7 s in which AppKit still calls it full screen and drops
    /// what is asked of it.
    private var leaving = false
    /// A page went full screen on that way out: the window goes back in with it once it has left (bug-2306).
    private var askedOnTheWayOut = false

    public init() {}

    /// A page in the window went in or out of its full screen. `closing`: the window is closing or being put
    /// in the menu bar, which takes it out of full screen itself.
    public mutating func page(fullscreen: Bool, windowFullscreen: Bool, closing: Bool) -> Step {
        askedOnTheWayOut = fullscreen && leaving && !closing
        if fullscreen {
            guard !windowFullscreen, !closing else { return .stay }
            enteredForPage = true
            return .enter
        }
        guard enteredForPage, windowFullscreen, !closing else { return .stay }
        enteredForPage = false
        return .leave
    }

    /// The window starts to leave full screen, however it does.
    public mutating func windowLeavesFullScreen() { leaving = true }

    /// The window left full screen, however it did. `true`: a page asked for it on the way out, and keeps its own full
    /// screen while the window goes back in.
    @discardableResult
    public mutating func windowLeftFullScreen() -> Bool {
        defer { (leaving, askedOnTheWayOut) = (false, false) }
        enteredForPage = askedOnTheWayOut
        return askedOnTheWayOut
    }

    /// AppKit failed to take the window out, so it is full screen still: for the page that asked on the way, if one did.
    public mutating func windowFailedToLeaveFullScreen() {
        if askedOnTheWayOut { enteredForPage = true }
        (leaving, askedOnTheWayOut) = (false, false)
    }

    /// AppKit announced the window's entry and then failed it (windowDidFailToEnterFullScreen), so the window is
    /// still a window. `true`: a page took it there, and leaves its own full screen, as in Chrome. Before this the
    /// video stayed in its full-screen form filling a window, and the user's own full screen after it was the
    /// page's: not remembered for the next launch, and gone when a video in it left.
    public mutating func windowFailedToEnterFullScreen() -> Bool {
        defer { enteredForPage = false }
        return enteredForPage
    }
}

extension ExclusiveAccessNotice {
    /// The toast for a page's own full screen in a browser window, from what that does to the window: Arc says
    /// "To exit full screen, press ⎋." only when the page takes the window full screen with it. In a window the user
    /// had already made full screen it says nothing, every time (bug-1373, the reporter's Arc against Pesto). Pesto showed it
    /// on each video's F there.
    public static func pageFullscreenToast(_ step: PageFullscreenWindow.Step) -> Toast? {
        step == .enter ? fullscreen.toast(inLittleWindow: false) : nil
    }
}
