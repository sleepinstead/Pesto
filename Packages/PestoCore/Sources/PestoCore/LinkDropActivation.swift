import Foundation

/// Whether a link dragged from another app onto a Pesto window brings Pesto to the front, as Arc decides it (bug-1332,
/// the reporter's comparison on bug-1296). Pesto had it the other way round on both.
public enum LinkDropActivation {
    /// Where the link was let go.
    public enum Target: Equatable, Sendable {
        /// A window that shows no page: the link opens in a new tab there (bug-1296), and the window comes forward.
        case emptyWindow
        /// A page, which takes the link: Pesto stays where it was behind the other app. Chromium focuses the page as it
        /// takes a drop, and with Pesto in the background that brought the whole app to the front.
        case page
        /// A page's edge, where the link makes a split (bug-419): left where it was, as a drop on the page is.
        case split
    }

    /// Whether the drop brings Pesto forward. `pestoIsActive` is whether Pesto was the active app when the drag was let go:
    /// a drag inside Pesto leaves it in front whatever it is dropped on.
    public static func bringsPestoForward(_ target: Target, pestoIsActive: Bool) -> Bool {
        if pestoIsActive { return true }
        return target == .emptyWindow
    }

    /// Whether activations are refused while the page takes the drop, so its focus doesn't bring Pesto forward.
    public static func refusesActivationWhilePageTakesIt(pestoIsActive: Bool) -> Bool {
        !bringsPestoForward(.page, pestoIsActive: pestoIsActive)
    }
}
