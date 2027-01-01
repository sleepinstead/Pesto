import Foundation

/// Whether a link dragged from another app onto a Hash window brings Hash to the front, as Arc decides it (bug-1332,
/// the reporter's comparison on bug-1296). Hash had it the other way round on both.
public enum LinkDropActivation {
    /// Where the link was let go.
    public enum Target: Equatable, Sendable {
        /// A window that shows no page: the link opens in a new tab there (bug-1296), and the window comes forward.
        case emptyWindow
        /// A page, which takes the link: Hash stays where it was behind the other app. Chromium focuses the page as it
        /// takes a drop, and with Hash in the background that brought the whole app to the front.
        case page
        /// A page's edge, where the link makes a split (bug-419): left where it was, as a drop on the page is.
        case split
    }

    /// Whether the drop brings Hash forward. `hashIsActive` is whether Hash was the active app when the drag was let go:
    /// a drag inside Hash leaves it in front whatever it is dropped on.
    public static func bringsHashForward(_ target: Target, hashIsActive: Bool) -> Bool {
        if hashIsActive { return true }
        return target == .emptyWindow
    }

    /// Whether activations are refused while the page takes the drop, so its focus doesn't bring Hash forward.
    public static func refusesActivationWhilePageTakesIt(hashIsActive: Bool) -> Bool {
        !bringsHashForward(.page, hashIsActive: hashIsActive)
    }
}
